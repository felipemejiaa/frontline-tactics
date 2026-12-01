class_name IA
extends Node
## Inteligencia artificial del enemigo. Juega el turno completo de su equipo:
## por cada unidad, si le conviene atacar ataca; si no, avanza hacia su objetivo.
## Cómo juega depende de la dificultad (ver Datos.DIFICULTADES):
## - Fácil: gana menos dinero y a veces elige ataques al azar.
## - Difícil: concentra el fuego, retira a sus heridos a curarse, usa habilidades y construye torres.
## La IA ve todo el mapa aunque haya niebla (hace "trampa" para que alcance el tiempo).

## Se emite cuando la IA decide atacar (ya se movió a la casilla desde donde ataca).
signal ataque_elegido(atacante: Unidad, objetivo: Unidad)

const PAUSA := 0.15  # segundos entre unidad y unidad, para que el jugador alcance a ver
const VIDA_PARA_RETIRARSE := 4

@export var equipo := "rojo"
var dificultad := "normal"

@onready var main: Node = get_parent()
@onready var mapa: GameMap = get_parent().get_node("GameMap")


func config() -> Dictionary:
	return Datos.DIFICULTADES[dificultad]


## Juega todas las unidades del equipo. Usar con: await ia.jugar_turno()
func jugar_turno() -> void:
	if config()["habilidades"]:
		await _usar_habilidades()
	for u in mapa.unidades_de(equipo):
		if not is_instance_valid(u) or u.ya_se_movio or main.juego_terminado:
			continue
		if main.has_method("enfocar"):
			await main.enfocar(u)
		await _jugar_unidad(u)
		await get_tree().create_timer(PAUSA).timeout
	# Se compra al final: así la base ya quedó libre si una unidad salió de ella.
	if not main.juego_terminado:
		_subir_de_edad()
		_construir_maravilla()
		_comprar_unidades()


func _jugar_unidad(u: Unidad) -> void:
	var alcance := mapa.calcular_alcance(u)
	var destinos: Array[Vector2i] = alcance["destinos"]
	var herida: bool = u.vida <= maxi(VIDA_PARA_RETIRARSE, u.datos()["vida_max"] / 3) and u.datos()["movimiento"] > 0

	# Milicia parada en el Centro Urbano: no se mueve (lo tapa), solo pega desde ahí.
	var en_centro: bool = u.datos().get("milicia", false) and u.celda == mapa.buscar_edificio("centro", equipo)
	if en_centro:
		destinos = [u.celda] as Array[Vector2i]

	# 1. ¿Le conviene atacar a alguien este turno?
	var ataque := _elegir_ataque(u, destinos)
	var retirarse: bool = config()["retirada"] and herida and (ataque.is_empty() or not ataque["destruye"])
	if not ataque.is_empty() and not retirarse:
		await main.mover(u, ataque["desde"])
		if not is_instance_valid(u):
			return
		if ataque["objetivo"] is String:  # el Centro Urbano del jugador
			await main.atacar_centro_animado(u)
		elif is_instance_valid(ataque["objetivo"]):
			ataque_elegido.emit(u, ataque["objetivo"])
			await main.ejecutar_ataque(u, ataque["objetivo"])
		return

	# 2. Si no, avanzar (o retirarse a curarse si está muy herida en difícil).
	if en_centro:
		main.reglas.marcar_lista(u)
		return
	var destino := _mejor_retirada(u, destinos) if retirarse else _mejor_acercamiento(u, destinos)
	if u.datos().get("milicia", false):
		var centro := mapa.buscar_edificio("centro", equipo)
		destino = centro if centro in destinos else _mas_cercano_a(u, destinos, _celdas_enemigas())
	await main.mover(u, destino)
	# 3. Si terminó sobre un edificio que no es suyo, lo captura.
	if is_instance_valid(u) and main.reglas.puede_capturar(u):
		main.reglas.capturar(u)


# ---------------------------------------------------------------- ataque

## Elige el ataque. Usa la misma vista previa del daño que ve el jugador.
## Devuelve {} si no le conviene atacar a nadie.
func _elegir_ataque(u: Unidad, destinos: Array[Vector2i]) -> Dictionary:
	var opciones := []
	for objetivo in _enemigos_de(u):
		for desde in destinos:
			# La asedio solo ataca sin moverse (como en Advanced Wars).
			if u.datos()["rango_min"] > 1 and desde != u.celda:
				continue
			if not main.reglas.puede_atacar_desde(u, desde, objetivo):
				continue
			var est: Dictionary = main.reglas.estimar(u, objetivo, desde)
			opciones.append({"desde": desde, "objetivo": objetivo, "destruye": est["destruye"],
				"puntaje": _puntaje_ataque(u, objetivo, desde, est)})
	# Golpear el Centro Urbano del jugador si está vacío y al alcance.
	var centro: Vector2i = main.reglas.centro_rival(equipo)
	if mapa.en_mapa(centro):
		for desde in destinos:
			if u.datos()["rango_min"] > 1 and desde != u.celda:
				continue
			if main.reglas.puede_atacar_centro_desde(u, desde):
				var golpe: int = main.reglas.dano_estructura(u)
				var vida_c: int = main.reglas.vida_centro.get(_equipo_rival(), 99)
				# a distancia: desde lo más lejos posible, así deja las casillas pegadas para los de cuerpo a cuerpo
				var lejos: bool = u.datos()["rango_max"] > 1 and mapa.distancia(desde, centro) == u.datos()["rango_max"]
				opciones.append({"desde": desde, "objetivo": "centro", "destruye": golpe >= vida_c,
					"puntaje": golpe * 2.0 + 4.0 + (40.0 if golpe >= vida_c else 0.0) + (3.0 if lejos else 0.0)})
	if opciones.is_empty():
		return {}
	if randf() < config()["torpeza"]:
		return opciones.pick_random()
	opciones.sort_custom(func(a, b): return a["puntaje"] > b["puntaje"])
	# Un ataque muy malo (pierde mucho más de lo que hace) no vale la pena.
	return opciones[0] if opciones[0]["puntaje"] > -5 else {}


## Entre más alto, mejor ataque: hacer mucho daño, recibir poco, rematar (sobre todo veteranos),
## atacar desde terreno con defensa. En difícil le da todavía más valor a rematar.
func _puntaje_ataque(_u: Unidad, objetivo: Unidad, desde: Vector2i, est: Dictionary) -> float:
	var puntaje: float = est["dano"] * 2.0 - est["contra"] * 1.5
	if est["destruye"]:
		puntaje += 12.0 + objetivo.rango * 3.0
		if dificultad == "dificil":
			puntaje += 8.0
	if est["muere"]:
		puntaje -= 15.0
	if objetivo.tipo == "maravilla":
		puntaje += 25.0  # ¡hay que tumbarla antes de que gane!
	elif objetivo.datos().get("construccion", false):
		puntaje -= 3.0  # las torres no se mueven: mejor pelear con lo que avanza
	puntaje += Datos.TERRENOS[mapa.terreno_en(desde)]["defensa"]
	return puntaje


# ---------------------------------------------------------------- movimiento

## Escoge la casilla alcanzable que queda más cerca (por camino real, no en línea recta)
## de su objetivo:
## - Infantería: edificios que no son suyos (ciudades para capturar y la base o cuartel enemigo).
## - Las demás: unidades enemigas.
func _mejor_acercamiento(u: Unidad, destinos: Array[Vector2i]) -> Vector2i:
	if u.datos()["movimiento"] == 0:
		return u.celda
	var objetivos: Array[Vector2i] = []
	var reglas_r: Reglas = main.reglas
	# Si el rival tiene una Maravilla, todos van por ella.
	var maravilla_rival := reglas_r.maravilla_de(_equipo_rival()) if reglas_r.modo_maravilla else null
	if maravilla_rival != null:
		return _mas_cercano_a(u, destinos, [maravilla_rival.celda] as Array[Vector2i])
	# Reliquias que no son nuestras (o sin nadie encima): las unidades rápidas y la mitad del resto van por ellas.
	if reglas_r.modo_reliquias and (u.tipo in ["caballeria", "dragon"] or u.celda.y % 2 == 0):
		var libres: Array[Vector2i] = []
		for c in reglas_r.reliquias:
			if not reglas_r.reliquia_vista(equipo, c):
				continue  # la IA tampoco sabe dónde están las que no ha encontrado
			var ocupante := mapa.unidad_en(c)
			if reglas_r.reliquias[c] != equipo and (ocupante == null or ocupante == u or ocupante.equipo != equipo):
				libres.append(c)
		if not libres.is_empty():
			return _mas_cercano_a(u, destinos, libres)
		# si faltan por encontrar, explora: puntos repartidos por el mapa lejos de lo que ya vio
		if reglas_r.reliquias_vistas[equipo].size() < reglas_r.reliquias.size() and u.tipo in ["caballeria", "dragon"]:
			var zonas: Array[Vector2i] = []
			for y in range(2, mapa.alto, 6):
				for x in range(2, mapa.ancho, 6):
					var c := Vector2i(x, y)
					if not mapa.en_mapa(c) or mapa.distancia(u.celda, c) <= 1:
						continue
					var cerca_de_algo := false
					for v in reglas_r.reliquias_vistas[equipo]:
						if mapa.distancia(v, c) < 4:
							cerca_de_algo = true
					for propia in mapa.unidades_de(equipo):
						if propia != u and mapa.distancia(propia.celda, c) < 3:
							cerca_de_algo = true
					if not cerca_de_algo:
						zonas.append(c)
			if not zonas.is_empty():
				return _mas_cercano_a(u, destinos, zonas)
	if u.tipo == "infanteria":
		for c in mapa.duenos:
			if mapa.dueno_en(c) != equipo and mapa.terreno_en(c) != "centro":  # el Centro Urbano no se captura
				var ocupante := mapa.unidad_en(c)
				if ocupante == null or ocupante == u:
					objetivos.append(c)
	if objetivos.is_empty():
		for e in _enemigos_de(u):
			objetivos.append(e.celda)
		var centro: Vector2i = main.reglas.centro_rival(equipo)
		if mapa.en_mapa(centro) and main.reglas.dano_estructura(u) > 0:
			objetivos.append_array(_puestos_de_asalto(u, centro))
	return _mas_cercano_a(u, destinos, objetivos)


## Casillas desde donde golpear el Centro Urbano enemigo: las de a distancia se quedan a su
## alcance máximo y las de cuerpo a cuerpo lo rodean, sin pisar casillas ya ocupadas.
func _puestos_de_asalto(u: Unidad, centro: Vector2i) -> Array[Vector2i]:
	var r: int = u.datos()["rango_max"]
	var puestos: Array[Vector2i] = []
	for c in Hex.en_radio(centro, r):
		if not mapa.en_mapa(c) or mapa.distancia(c, centro) != r:
			continue
		if u.datos()["costo_terreno"][mapa.terreno_en(c)] < 0:
			continue
		var ocupante := mapa.unidad_en(c)
		if ocupante == null or ocupante == u:
			puestos.append(c)
	if puestos.is_empty():
		puestos.append(centro)   # todo ocupado: al menos acercarse
	return puestos


## Ir al edificio propio libre más cercano para curarse.
func _mejor_retirada(u: Unidad, destinos: Array[Vector2i]) -> Vector2i:
	var refugios: Array[Vector2i] = []
	for c in mapa.edificios_de(equipo):
		var ocupante := mapa.unidad_en(c)
		if ocupante == null or ocupante == u:
			refugios.append(c)
	return _mas_cercano_a(u, destinos, refugios) if not refugios.is_empty() else _mejor_acercamiento(u, destinos)


func _mas_cercano_a(u: Unidad, destinos: Array[Vector2i], objetivos: Array[Vector2i]) -> Vector2i:
	if objetivos.is_empty():
		return u.celda
	var distancias := _distancias_desde(objetivos, u)
	var mejor := u.celda
	var mejor_dist: int = distancias.get(u.celda, 9999)
	for c in destinos:
		var d: int = distancias.get(c, 9999)
		if d < mejor_dist:
			mejor_dist = d
			mejor = c
	return mejor


## Mapa de "qué tan lejos está cada casilla de los objetivos" para el tipo de unidad u,
## teniendo en cuenta el terreno (ej. rodear montañas y agua). Ignora las otras unidades.
func _distancias_desde(objetivos: Array[Vector2i], u: Unidad) -> Dictionary:
	var costos_terreno: Dictionary = u.datos()["costo_terreno"]
	var dist := {}
	var pendientes: Array[Vector2i] = []
	for o in objetivos:
		dist[o] = 0
		pendientes.append(o)
	while not pendientes.is_empty():
		var idx := 0
		for i in range(1, pendientes.size()):
			if dist[pendientes[i]] < dist[pendientes[idx]]:
				idx = i
		var actual: Vector2i = pendientes.pop_at(idx)
		for vecino in Hex.vecinos(actual):
			if not mapa.en_mapa(vecino):
				continue
			var paso: int = costos_terreno[mapa.terreno_en(vecino)]
			if paso < 0:
				continue
			if mapa.terreno_en(vecino) == "centro" and mapa.dueno_en(vecino) not in ["", u.equipo]:
				continue   # al Centro Urbano enemigo no se entra
			var nuevo: int = dist[actual] + paso
			if not dist.has(vecino) or nuevo < dist[vecino]:
				dist[vecino] = nuevo
				if not pendientes.has(vecino):
					pendientes.append(vecino)
	return dist


# ---------------------------------------------------------------- compras

## Sube el Centro Urbano cuando le sobra el dinero (en fácil se queda en la Edad Imperial).
func _subir_de_edad() -> void:
	var reglas: Reglas = main.reglas
	if _quiere_subir() and reglas.creditos[equipo] >= reglas.costo_mejora(equipo):
		reglas.mejorar_centro(equipo)


## ¿Ya le toca subir de edad? Pasados unos turnos y con un mínimo de ejército, ahorra para mejorar.
func _quiere_subir() -> bool:
	var reglas: Reglas = main.reglas
	var tope := 2 if dificultad == "facil" else Datos.EDAD_MAX
	return reglas.edad[equipo] < tope and main.numero_turno >= 6 * reglas.edad[equipo] \
		and mapa.unidades_de(equipo).size() >= 3


## Compra lo que le gana al tipo de enemigo más común; si le faltan soldados para capturar,
## compra infantería. En difícil construye una torre si el jugador se acerca a su cuartel.
## Maravilla: en la Edad Arcana, con oro de sobra, la construye lo más lejos posible del enemigo.
func _construir_maravilla() -> void:
	var reglas: Reglas = main.reglas
	if reglas.modo_maravilla and reglas.maravilla_de(equipo) == null \
			and reglas.creditos[equipo] >= reglas.precio_de("maravilla", equipo) + 1000:
		var celdas_w := reglas.celdas_construccion(equipo, "maravilla")
		if not celdas_w.is_empty() and reglas.motivo_no_compra("maravilla", equipo) == "":
			var lejos := _celda_lejos_de_amenaza(celdas_w)
			if reglas.comprar("maravilla", equipo, lejos):
				if main.has_method("anunciar_maravilla"):
					main.anunciar_maravilla(equipo)
				return


func _comprar_unidades() -> void:
	var reglas: Reglas = main.reglas
	# Milicia: si el enemigo está en la puerta, recluta campesinos para estorbar (son baratos).
	if reglas.milicia_activa.get(equipo, false) and _centro_urbano_amenazado():
		var quiere: int = {"facil": 1, "normal": 2, "dificil": 3}.get(dificultad, 2)
		while reglas.cuantas_milicias(equipo) < quiere and reglas.comprar("milicia", equipo):
			pass
	var mias := mapa.unidades_de(equipo).size()
	var del_jugador := mapa.unidades_de(_equipo_rival()).size()
	var margen := 3 if dificultad == "dificil" else 1  # para que sea justo
	if mias >= config()["max_unidades"] or mias > del_jugador + margen - 1:
		return
	if _quiere_subir():  # ahorra para subir de edad
		return

	if dificultad == "dificil" and _centro_urbano_amenazado():
		var celdas := reglas.celdas_torre(equipo)
		if not celdas.is_empty() and reglas.comprar("torre", equipo, _celda_hacia_amenaza(celdas)):
			return
	# Normal y difícil levantan hasta 2 muros hacia el enemigo cuando su Centro Urbano está en peligro.
	if dificultad != "facil" and _centro_urbano_amenazado():
		var muros := 0
		for u in mapa.unidades_de(equipo):
			if u.tipo == "muro":
				muros += 1
		var celdas_m := reglas.celdas_construccion(equipo, "muro")
		if muros < 2 and not celdas_m.is_empty():
			reglas.comprar("muro", equipo, _celda_hacia_amenaza(celdas_m))

	var conteo := {}
	for r in mapa.unidades_de(_equipo_rival()):
		conteo[r.tipo] = conteo.get(r.tipo, 0) + 1
	var mas_comun := ""
	var cantidad := 0
	for t in conteo:
		if conteo[t] > cantidad:
			cantidad = conteo[t]
			mas_comun = t
	# Ejército variado: cada tipo vale más si le gana a lo que más tiene el jugador y menos
	# entre más de ese tipo ya tenga la máquina (así no compra solo caballeros).
	var propias := {}
	for u in mapa.unidades_de(equipo):
		propias[u.tipo] = propias.get(u.tipo, 0) + 1
	var contras: Array = Datos.pierde_contra(mas_comun, reglas.edad[equipo]) if mas_comun != "" else []
	var candidatos: Array = []
	for t in Datos.UNIDADES:
		var d: Dictionary = Datos.UNIDADES[t]
		if d.get("construccion", false) or d.get("milicia", false) or reglas.motivo_no_compra(t, equipo) != "":
			continue
		var puntos := 3.0 if t in contras else 1.0
		puntos -= 1.2 * propias.get(t, 0)
		if t == "infanteria" and propias.get(t, 0) < 2:
			puntos += 2.0   # siempre quiere un par de soldados para capturar aldeas
		puntos += randf() * 0.8
		candidatos.append([puntos, t])
	candidatos.sort_custom(func(x, y): return x[0] > y[0])
	for c in candidatos:
		if reglas.comprar(c[1], equipo):
			return


func _celdas_enemigas() -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	for e in mapa.unidades_de(_equipo_rival()):
		lista.append(e.celda)
	return lista


func _centro_urbano_amenazado() -> bool:
	var centro_urbano := mapa.buscar_edificio("centro", equipo)
	for e in mapa.unidades_de(_equipo_rival()):
		if mapa.distancia(e.celda, centro_urbano) <= 6:
			return true
	return false


func _celda_lejos_de_amenaza(celdas: Array[Vector2i]) -> Vector2i:
	var mejor := celdas[0]
	var mejor_d := -1
	for c in celdas:
		var d := 9999
		for e in mapa.unidades_de(_equipo_rival()):
			d = mini(d, mapa.distancia(c, e.celda))
		if d > mejor_d:
			mejor_d = d
			mejor = c
	return mejor


func _celda_hacia_amenaza(celdas: Array[Vector2i]) -> Vector2i:
	var mejor := celdas[0]
	var mejor_d := 9999
	for c in celdas:
		for e in mapa.unidades_de(_equipo_rival()):
			var d := mapa.distancia(c, e.celda)
			if d < mejor_d:
				mejor_d = d
				mejor = c
	return mejor


# ---------------------------------------------------------------- habilidades (difícil)

func _usar_habilidades() -> void:
	var reglas: Reglas = main.reglas
	# Bombardeo si hay un grupo de 2 o más unidades del jugador juntas.
	var mejor_centro := Vector2i(-1, -1)
	var mejor_cuenta := 1
	for e in mapa.unidades_de(_equipo_rival()):
		var cuenta := 0
		for otro in mapa.unidades_de(_equipo_rival()):
			if Hex.distancia(otro.celda, e.celda) <= 1:
				cuenta += 1
		if cuenta > mejor_cuenta:
			mejor_cuenta = cuenta
			mejor_centro = e.celda
	# En la Edad Medieval lanza flechas; en la Imperial, lluvia de meteoros (en la Arcana hay rayo y Cataclismo).
	var area_habilidad := "flechas" if reglas.edad[equipo] == 1 else ("meteoros" if reglas.edad[equipo] == 2 else "")
	if area_habilidad != "" and mejor_centro.x >= 0 and reglas.puede_pagar_habilidad(area_habilidad, equipo) \
			and reglas.creditos[equipo] >= reglas.precio_habilidad(area_habilidad, equipo) + 1000:
		if area_habilidad == "flechas":
			if main.has_method("animar_flechas") and mapa.se_ve(mejor_centro):
				await main.animar_flechas(mejor_centro, equipo)
		elif main.has_method("animar_meteoros"):
			await main.animar_meteoros(mejor_centro, equipo)
		reglas.usar_meteoros(equipo, mejor_centro, area_habilidad)
	# Edad Arcana: rayo celestial sobre el enemigo más valioso que pueda destruir (o el más herido).
	if reglas.edad[equipo] == 3 and reglas.puede_pagar_habilidad("rayo", equipo) \
			and reglas.creditos[equipo] >= reglas.precio_habilidad("rayo", equipo) + 1000:
		var victima: Unidad = null
		var mejor := 0.0
		for e in mapa.unidades_de(_equipo_rival()):
			if not mapa.se_ve(e.celda) and mapa.niebla_activa:
				continue
			var valor := float(e.datos()["precio"]) * (2.0 if e.vida <= reglas.dano_habilidad("rayo", e) else 0.6)
			if valor > mejor:
				mejor = valor
				victima = e
		if victima != null and mejor >= 1500.0:
			if main.has_method("animar_rayo"):
				var hecho := [false]
				await main.animar_rayo(victima, func(): hecho[0] = reglas.usar_rayo(equipo, victima))
				if not hecho[0]:
					reglas.usar_rayo(equipo, victima)
			else:
				reglas.usar_rayo(equipo, victima)
	# Bomba nuclear si tiene muchísimo dinero y 3 o más unidades del jugador juntas (sin propias cerca).
	if reglas.edad[equipo] == 3 and reglas.puede_pagar_habilidad("cataclismo", equipo) \
			and reglas.creditos[equipo] >= reglas.precio_habilidad("cataclismo", equipo) + 2000:
		var mejor_nuke := Vector2i(-1, -1)
		var mejor_valor := 2
		for e in mapa.unidades_de(_equipo_rival()):
			var enemigos := 0
			var propias := 0
			for c in reglas.area_cataclismo(e.celda):
				var u := mapa.unidad_en(c)
				if u != null:
					if u.equipo == equipo:
						propias += 1
					else:
						enemigos += 1
			if propias == 0 and enemigos > mejor_valor:
				mejor_valor = enemigos
				mejor_nuke = e.celda
		if mejor_nuke.x >= 0:
			if main.has_method("animar_cataclismo"):
				await main.animar_cataclismo(mejor_nuke)
			reglas.usar_cataclismo(equipo, mejor_nuke)
	# Curación a su unidad más valiosa si está muy herida.
	for u in mapa.unidades_de(equipo):
		if u.vida <= u.datos()["vida_max"] / 3 and u.datos()["precio"] >= 2500 and reglas.puede_pagar_habilidad("curacion", equipo) \
				and reglas.creditos[equipo] >= reglas.precio_habilidad("curacion", equipo) + 1000:
			if main.has_method("animar_curacion") and mapa.se_ve(u.celda):
				await main.animar_curacion(u, reglas.usar_curacion.bind(equipo, u))
			else:
				reglas.usar_curacion(equipo, u)
			break


func _enemigos_de(u: Unidad) -> Array[Unidad]:
	return mapa.unidades_de(_equipo_rival() if u.equipo == equipo else equipo)


func _equipo_rival() -> String:
	return "azul" if equipo == "rojo" else "rojo"
