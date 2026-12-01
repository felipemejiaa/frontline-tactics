class_name Reglas
extends Node
## Reglas del juego: créditos, compra, combate, captura, curación, habilidades y victoria.
## (Persona 1; ampliado con población, veteranía, flanqueo, habilidades y estadísticas.)
## Los turnos los sigue manejando main.gd; este nodo solo avisa y calcula.

signal creditos_cambiados(equipo: String, cantidad: int)
signal unidad_atacada(atacante: Unidad, objetivo: Unidad, dano: int, critico: bool)
signal unidad_danada(objetivo: Unidad, dano: int)      # daño que no viene de un ataque (bombardeo)
signal unidad_curada(unidad: Unidad, cantidad: int)
signal ciudad_capturada(celda: Vector2i, equipo: String)
signal habilidad_usada(nombre: String, equipo: String)
signal edad_subida(equipo: String, edad: int)
signal partida_terminada(ganador: String)
signal centro_danado(equipo: String, dano: int, vida: int)   # alguien golpeó un Centro Urbano
signal base_temporal_asignada(equipo: String, celda: Vector2i)
signal reliquia_tomada(celda: Vector2i, equipo: String)
signal reliquias_descubiertas(equipo: String, celdas: Array)

# ---- Valores que puedes ajustar ----
const EQUIPOS := ["azul", "rojo"]
const CREDITOS_INICIALES := 1000
const DEFENSA_POR_NIVEL := 0.1  # cada nivel de defensa del terreno quita 10 %
const BONO_FLANQUEO := 0.15     # +15 % por cada aliado pegado al objetivo
const BONO_RANGO := 0.1         # +10 % por cada estrella de veteranía
const SUERTE := 1               # el daño real varía entre -1 y +1 del estimado
const PROB_CRITICO := 0.10      # 10 % de probabilidad de golpe crítico...
const CRITICO_POR_RANGO := 0.05 # ...+5 % por cada estrella de veteranía
const MULT_CRITICO := 1.5       # un crítico hace 50 % más de daño
const TIPOS_EDIFICIO := ["centro", "cuartel", "aldea"]

var mapa: GameMap
var creditos := {}
var terminada := false
## Lo que gana cada equipo se multiplica por esto (la dificultad cambia el de la máquina).
var multiplicador_ingreso := {"azul": 1.0, "rojo": 1.0}
## Estadísticas para la pantalla final.
var estadisticas := {}
## Veces que cada equipo usó cada habilidad (el precio sube).
var usos_habilidad := {}
## Equipos con el radar activo este turno.
var halcon_activo := {}
## Truco de la expo: el jugador (azul) tiene dinero y población sin límite.
## Es "static" para que siga activo aunque se empiece otra partida.
static var dinero_infinito := false
const DINERO_TRUCO := 999999
## Dinero que tenía el jugador antes del truco, para devolvérselo al desactivarlo.
static var _creditos_antes_del_truco := -1
## Vida del Centro Urbano de cada equipo (se puede destruir a golpes).
var vida_centro := {}
## Edad (1 a 3) del Centro Urbano de cada equipo: decide qué unidades y habilidades hay.
var edad := {"azul": 1, "rojo": 1}
## Edad con la que empieza cada partida (las pruebas la suben para poder usarlo todo).
static var edad_inicial := 1
## Bono de daño temporal de cada equipo (Grito de guerra).
var bono_dano := {"azul": 0.0, "rojo": 0.0}
## Si la base se pierde o el enemigo la está capturando, se compra en un edificio elegido al azar.
var _base_temporal := {}
var _captura := {}    # celda -> puntos acumulados
var _centros_urbanos := {}  # equipo -> celda de su cuartel general


func iniciar(mapa_ref: GameMap) -> void:
	mapa = mapa_ref
	terminada = false
	_captura.clear()
	mapa.progreso_captura.clear()
	_centros_urbanos.clear()
	halcon_activo.clear()
	_base_temporal.clear()
	reliquias.clear()
	mapa.reliquias = reliquias
	reliquias_vistas = {"azul": {}, "rojo": {}}
	mapa.reliquias_vistas = reliquias_vistas["azul"]
	turnos_reliquias = {"azul": 0, "rojo": 0}
	turnos_maravilla = {"azul": 0, "rojo": 0}
	motivo_victoria = "conquista"
	turno = 1
	edad = {"azul": edad_inicial, "rojo": edad_inicial}
	mapa.edades = edad.duplicate()
	bono_dano = {"azul": 0.0, "rojo": 0.0}
	mapa.furia = {}
	_creditos_antes_del_truco = -1
	for e in EQUIPOS:
		creditos[e] = CREDITOS_INICIALES
		_centros_urbanos[e] = mapa.buscar_edificio("centro", e)
		estadisticas[e] = {"destruidas": 0, "perdidas": 0, "capturadas": 0, "compradas": 0,
			"gastado": 0, "habilidades": 0}
		usos_habilidad[e] = {}
		vida_centro[e] = vida_centro_max(e)
		if mapa.en_mapa(_centros_urbanos[e]):
			mapa.mostrar_vida_centro(_centros_urbanos[e], 1.0)
		creditos_cambiados.emit(e, creditos[e])
	aplicar_dinero_infinito()


## Activa o desactiva el truco según Reglas.dinero_infinito.
## Al desactivarlo, el jugador vuelve a tener el dinero que tenía antes.
func aplicar_dinero_infinito() -> void:
	if not creditos.has("azul"):
		return
	if dinero_infinito:
		if _creditos_antes_del_truco < 0:
			_creditos_antes_del_truco = creditos["azul"]
		creditos["azul"] = DINERO_TRUCO
	elif _creditos_antes_del_truco >= 0:
		creditos["azul"] = _creditos_antes_del_truco
		_creditos_antes_del_truco = -1
	creditos_cambiados.emit("azul", creditos["azul"])


func otro_equipo(equipo: String) -> String:
	return "rojo" if equipo == "azul" else "azul"


# ---------------- TURNOS Y CRÉDITOS ----------------
## main.gd lo llama cuando empieza el turno de un equipo: cobra y cura.
func al_empezar_turno(equipo: String) -> void:
	halcon_activo.erase(equipo)
	bono_dano[equipo] = 0.0
	mapa.furia[equipo] = false
	_sumar_creditos(equipo, ingreso_de(equipo))
	for u in mapa.unidades_de(equipo):
		u.bono_def = 0   # Muralla y Blindaje duran hasta el próximo turno de su dueño
		if u.paralizada:
			u.paralizada = false
			marcar_lista(u)
			continue
		var en_edificio_propio := mapa.dueno_en(u.celda) == equipo
		var max_vida: int = u.datos()["vida_max"]
		if en_edificio_propio and u.vida < max_vida:
			var cura := mini(Datos.CURACION, max_vida - u.vida)
			u.vida += cura
			unidad_curada.emit(u, cura)
	descubrir_reliquias(equipo)
	_contar_objetivos(equipo)


func ingreso_de(equipo: String) -> int:
	return int(mapa.ingreso_de(equipo) * multiplicador_ingreso.get(equipo, 1.0))


func celda_base(equipo: String) -> Vector2i:
	return mapa.buscar_edificio("cuartel", equipo)


## Dónde aparecen las unidades compradas. Normalmente en la base; pero si la base se perdió
## o el enemigo la está capturando, el juego elige al azar otro edificio propio libre
## (una "base temporal") para que el jugador pueda seguir defendiéndose.
func celda_compra(equipo: String) -> Vector2i:
	var base := celda_base(equipo)
	if mapa.en_mapa(base):
		var ocupante := mapa.unidad_en(base)
		if ocupante == null or ocupante.equipo == equipo:
			_base_temporal.erase(equipo)
			return base  # (si la ocupa una unidad propia, motivo_no_compra dice "Cuartel ocupado")
	var actual: Vector2i = _base_temporal.get(equipo, Vector2i(-1, -1))
	if mapa.en_mapa(actual) and mapa.dueno_en(actual) == equipo and mapa.unidad_en(actual) == null:
		return actual
	var opciones: Array[Vector2i] = []
	for c in mapa.edificios_de(equipo):
		if mapa.terreno_en(c) != "centro" and mapa.unidad_en(c) == null:
			opciones.append(c)
	if opciones.is_empty():  # sin ciudades libres: el propio Centro Urbano
		var centro_urbano := mapa.buscar_edificio("centro", equipo)
		if mapa.en_mapa(centro_urbano) and mapa.unidad_en(centro_urbano) == null:
			opciones.append(centro_urbano)
	if opciones.is_empty():
		_base_temporal.erase(equipo)
		return Vector2i(-1, -1)
	var elegida: Vector2i = opciones[randi() % opciones.size()]
	_base_temporal[equipo] = elegida
	base_temporal_asignada.emit(equipo, elegida)
	return elegida


func tiene_base_temporal(equipo: String) -> bool:
	return _base_temporal.has(equipo)


func _sumar_creditos(equipo: String, cantidad: int) -> void:
	creditos[equipo] += cantidad
	if dinero_infinito and equipo == "azul":
		creditos[equipo] = DINERO_TRUCO
	creditos_cambiados.emit(equipo, creditos[equipo])


# ---------------- POBLACIÓN Y COMPRA ----------------
func limite_poblacion(equipo: String) -> int:
	if dinero_infinito and equipo == "azul":
		return 99
	return mini(Datos.POBLACION_BASE + mapa.edificios_de(equipo).size(), Datos.TOPE_POBLACION[edad[equipo] - 1])


## Unidades que cuentan para la población (los muros no cuentan).
func poblacion(equipo: String) -> int:
	var n := 0
	for u in mapa.unidades_de(equipo):
		if not u.datos().get("sin_poblacion", false):
			n += 1
	return n


## Lo que cuesta una unidad hoy: sube con la edad del Centro Urbano.
func precio_de(tipo: String, equipo: String) -> int:
	return Datos.precio_unidad(tipo, edad[equipo])


## Devuelve "" si se puede comprar, o el motivo por el que no.
func motivo_no_compra(tipo: String, equipo: String) -> String:
	if terminada:
		return "La partida terminó"
	var edad_pedida := Datos.edad_de_unidad(tipo)
	if edad_pedida > edad[equipo]:
		return "Pide Edad " + Datos.EDADES[edad_pedida - 1]["romano"]
	if Datos.EDAD_MAX_UNIDAD.has(tipo) and edad[equipo] > Datos.EDAD_MAX_UNIDAD[tipo]:
		return "Obsoleta"
	if tipo == "maravilla":
		if not modo_maravilla:
			return "Desactivada en esta partida"
		if maravilla_de(equipo) != null:
			return "Ya tienes una"
	if creditos[equipo] < precio_de(tipo, equipo):
		return "Sin oro"
	if poblacion(equipo) >= limite_poblacion(equipo) and not Datos.UNIDADES[tipo].get("sin_poblacion", false):
		return "Población llena"
	if Datos.UNIDADES[tipo].get("construccion", false):
		return "" if not celdas_construccion(equipo, tipo).is_empty() else "Sin espacio junto al Centro Urbano"
	var base := celda_compra(equipo)
	if not mapa.en_mapa(base):
		return "Sin edificios libres"
	if mapa.unidad_en(base) != null:
		return "Cuartel ocupado"
	return ""


## Casillas libres cerca del cuartel general donde se puede construir una torre.
func celdas_torre(equipo: String) -> Array[Vector2i]:
	return celdas_construccion(equipo, "torre")


## Casillas libres cerca del Centro Urbano donde se puede construir (torre: 2 casillas; muro: 3).
func celdas_construccion(equipo: String, tipo: String) -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	var centro_urbano := mapa.buscar_edificio("centro", equipo)
	if not mapa.en_mapa(centro_urbano):
		return lista
	if tipo == "maravilla":
		return celdas_maravilla(equipo)
	var r := Datos.DISTANCIA_MURO if tipo == "muro" else Datos.DISTANCIA_TORRETA
	for c in Hex.en_radio(centro_urbano, r):
		if c == centro_urbano or not mapa.en_mapa(c):
			continue
		if mapa.unidad_en(c) == null and mapa.dueno_en(c) == "" and mapa.terreno_en(c) in ["llanura", "bosque"]:
			lista.append(c)
	return lista


## Casillas para la Maravilla: en tu mitad del mapa, cerca del medio (casi a la misma
## distancia de los dos Centros Urbanos).
func celdas_maravilla(equipo: String) -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	var propio := mapa.buscar_edificio("centro", equipo)
	var rival := mapa.buscar_edificio("centro", "rojo" if equipo == "azul" else "azul")
	if not mapa.en_mapa(propio) or not mapa.en_mapa(rival):
		return lista
	for y in mapa.alto:
		for x in mapa.ancho:
			var c := Vector2i(x, y)
			if mapa.unidad_en(c) != null or mapa.dueno_en(c) != "" or reliquias.has(c):
				continue
			if not mapa.terreno_en(c) in ["llanura", "bosque"]:
				continue
			var d_propio := mapa.distancia(c, propio)
			var d_rival := mapa.distancia(c, rival)
			if d_propio < d_rival and d_rival - d_propio <= Datos.COLUMNAS_MARAVILLA:
				lista.append(c)
	return lista


## Compra una unidad. Normalmente aparece en la base; la torre, en la casilla indicada.
func comprar(tipo: String, equipo: String, celda := Vector2i(-1, -1)) -> bool:
	if motivo_no_compra(tipo, equipo) != "":
		return false
	var destino := celda_compra(equipo)
	if Datos.UNIDADES[tipo].get("construccion", false):
		if not celda in celdas_construccion(equipo, tipo):
			return false
		destino = celda
	var precio := precio_de(tipo, equipo)
	var nueva := mapa.crear_unidad(tipo, equipo, destino)
	nueva.edad = edad[equipo]
	_sumar_creditos(equipo, -precio)
	estadisticas[equipo]["compradas"] += 1
	estadisticas[equipo]["gastado"] += precio
	marcar_lista(nueva)  # una unidad recién comprada no actúa ese turno
	return true


# ---------------- COMBATE ----------------
func puede_atacar(atacante: Unidad, objetivo: Unidad) -> bool:
	return puede_atacar_desde(atacante, atacante.celda, objetivo)


## ¿Podría atacar si estuviera en la casilla "desde"?
func puede_atacar_desde(atacante: Unidad, desde: Vector2i, objetivo: Unidad) -> bool:
	if atacante.equipo == objetivo.equipo:
		return false
	var datos := atacante.datos()
	if Datos.dano_base(atacante.tipo, objetivo.tipo) <= 0:
		return false  # según la tabla de daño, no lo puede atacar (ej. asedio contra dragón)
	var d: int = mapa.distancia(desde, objetivo.celda)
	return d >= datos["rango_min"] and d <= datos["rango_max"]


## Enemigos que la unidad puede atacar desde donde está.
func objetivos_de(u: Unidad) -> Array[Unidad]:
	var lista: Array[Unidad] = []
	if u.ya_ataco:
		return lista
	for e in mapa.unidades_de(otro_equipo(u.equipo)):
		if puede_atacar(u, e):
			lista.append(e)
	return lista


func calcular_dano(atacante: Unidad, objetivo: Unidad) -> int:
	return _dano(atacante, atacante.vida, atacante.celda, objetivo, objetivo.celda)


## Fórmula del daño. Se separa la vida y la casilla del atacante para poder
## estimar "qué pasaría si me muevo allá" sin mover nada.
func _dano(atacante: Unidad, vida_atacante: int, celda_atacante: Vector2i,
		objetivo: Unidad, celda_objetivo: Vector2i) -> int:
	var vida_max_obj: float = objetivo.datos()["vida_max"]
	var fuerza: float = float(vida_atacante) / float(atacante.datos()["vida_max"])
	# Daño base de la tabla de Advanced Wars (ver Datos.DANO_BASE).
	var mult := Datos.dano_base(atacante.tipo, objetivo.tipo) / 100.0
	mult *= 1.0 + BONO_RANGO * atacante.rango
	mult *= 1.0 + bono_dano.get(atacante.equipo, 0.0)
	mult *= 1.0 + BONO_FLANQUEO * aliados_flanqueando(atacante.equipo, celda_objetivo, celda_atacante, atacante)
	var defensa := nivel_defensa(objetivo, celda_objetivo) * DEFENSA_POR_NIVEL
	mult *= Datos.TIER_DANO[atacante.edad - 1] * Datos.TIER_RECIBIDO[objetivo.edad - 1]
	var dano: float = vida_max_obj * mult * fuerza * (1.0 - defensa)
	return maxi(1, int(round(dano)))


## Niveles de defensa de una unidad en una casilla: los del terreno, más un bono
## si está dentro de un edificio de su propio equipo (ver Datos.BONO_DEFENSA_PROPIO).
func nivel_defensa(u: Unidad, celda: Vector2i) -> int:
	if u.es_aerea():
		return u.bono_def
	var nivel: int = Datos.TERRENOS[mapa.terreno_en(celda)]["defensa"]
	if mapa.dueno_en(celda) == u.equipo:
		nivel += Datos.BONO_DEFENSA_PROPIO.get(u.tipo, 0)
	return nivel + u.bono_def


## Cuántos aliados del atacante están pegados al objetivo (sin contar al atacante).
func aliados_flanqueando(equipo: String, celda_objetivo: Vector2i, celda_atacante: Vector2i,
		atacante: Unidad = null) -> int:
	var n := 0
	for c in Hex.vecinos(celda_objetivo):
		if c == celda_atacante:
			continue
		var u := mapa.unidad_en(c)
		if u != null and u != atacante and u.equipo == equipo:
			n += 1
	return n


## Vista previa: qué pasaría si "atacante" ataca a "objetivo" desde la casilla "desde".
## Devuelve {dano, contra, destruye, muere, flanqueo}.
func estimar(atacante: Unidad, objetivo: Unidad, desde: Vector2i) -> Dictionary:
	var dano := _dano(atacante, atacante.vida, desde, objetivo, objetivo.celda)
	var vida_restante := objetivo.vida - dano
	var contra := 0
	if vida_restante > 0 and puede_atacar_desde(objetivo, objetivo.celda, _fantasma(atacante, desde)):
		contra = _dano(objetivo, vida_restante, objetivo.celda, atacante, desde)
	return {"dano": dano, "contra": contra, "destruye": vida_restante <= 0, "critico": prob_critico(atacante),
		"destruye_critico": objetivo.vida - int(ceil(dano * MULT_CRITICO)) <= 0,
		"muere": contra >= atacante.vida, "flanqueo": aliados_flanqueando(atacante.equipo, objetivo.celda, desde, atacante)}


## Copia temporal de una unidad en otra casilla (solo para calcular distancias).
func _fantasma(u: Unidad, celda: Vector2i) -> Unidad:
	var f := Unidad.new()
	f.tipo = u.tipo
	f.equipo = u.equipo
	f.celda = celda
	f.queue_free()
	return f


func atacar(atacante: Unidad, objetivo: Unidad) -> void:
	if terminada or atacante.ya_ataco or not puede_atacar(atacante, objetivo):
		return
	var golpe := _tirar_dados(atacante, calcular_dano(atacante, objetivo))
	objetivo.vida -= golpe["dano"]
	unidad_atacada.emit(atacante, objetivo, golpe["dano"], golpe["critico"])
	if objetivo.vida <= 0:
		_destruir(objetivo, atacante)
	elif puede_atacar(objetivo, atacante):  # contraataque
		var contra := _tirar_dados(objetivo, calcular_dano(objetivo, atacante))
		atacante.vida -= contra["dano"]
		unidad_atacada.emit(objetivo, atacante, contra["dano"], contra["critico"])
		if atacante.vida <= 0:
			_destruir(atacante, objetivo)
	if is_instance_valid(atacante) and atacante.vida > 0:
		marcar_lista(atacante)
	revisar_victoria()


## Un poco de azar para que no todos los ataques sean idénticos (nunca menos de 1).
func _con_suerte(dano: int) -> int:
	return maxi(1, dano + randi_range(-SUERTE, SUERTE))


func prob_critico(u: Unidad) -> float:
	return PROB_CRITICO + CRITICO_POR_RANGO * u.rango


## El "factor apuesta": suerte de ±1 y, a veces, un golpe crítico.
## Devuelve {dano, critico}.
func _tirar_dados(atacante: Unidad, dano_estimado: int) -> Dictionary:
	var dano := _con_suerte(dano_estimado)
	var critico := randf() < prob_critico(atacante)
	if critico:
		dano = int(ceil(dano * MULT_CRITICO))
	return {"dano": dano, "critico": critico}


func _destruir(victima: Unidad, verdugo: Unidad) -> void:
	estadisticas[victima.equipo]["perdidas"] += 1
	estadisticas[verdugo.equipo]["destruidas"] += 1
	verdugo.rango += 1  # veteranía
	_quitar(victima)


func _quitar(u: Unidad) -> void:
	reiniciar_captura(u.celda)
	mapa.eliminar_unidad(u)


# ---------------- CAPTURA ----------------
func puede_capturar(u: Unidad) -> bool:
	if u.tipo != "infanteria" or u.ya_ataco:
		return false
	if en_tregua() and _terreno_en(u.celda) == "centro":
		return false  # durante la tregua no se capturan Centros Urbanos
	return _terreno_en(u.celda) in TIPOS_EDIFICIO and _dueno_en(u.celda) != u.equipo


func puntos_para_capturar(celda: Vector2i) -> int:
	return Datos.PUNTOS_CAPTURA.get(mapa.terreno_en(celda), 20)


func capturar(u: Unidad) -> void:
	if terminada or not puede_capturar(u):
		return
	_captura[u.celda] = _captura.get(u.celda, 0) + u.vida
	var necesarios: int = puntos_para_capturar(u.celda)
	mapa.mostrar_progreso(u.celda, float(_captura[u.celda]) / necesarios, u.equipo)
	if _captura[u.celda] >= necesarios:
		_captura.erase(u.celda)
		mapa.mostrar_progreso(u.celda, 0.0, "")
		mapa.cambiar_dueno(u.celda, u.equipo)
		estadisticas[u.equipo]["capturadas"] += 1
		ciudad_capturada.emit(u.celda, u.equipo)
	marcar_lista(u)
	revisar_victoria()


## Si la infantería se va de una ciudad a medio capturar, se pierde el avance.
func reiniciar_captura(celda: Vector2i) -> void:
	_captura.erase(celda)
	mapa.mostrar_progreso(celda, 0.0, "")


# ---------------- HABILIDADES ----------------
func precio_habilidad(nombre: String, equipo: String) -> int:
	var usos: int = usos_habilidad.get(equipo, {}).get(nombre, 0)
	return int(Datos.HABILIDADES[nombre]["precio"] * (1.0 + 0.5 * usos))


## ¿Está disponible en la edad actual del equipo? (las comunes siempre)
func habilidad_disponible(nombre: String, equipo: String) -> bool:
	var e: int = Datos.HABILIDADES[nombre]["edad"]
	return e == 0 or e == edad[equipo]


func puede_pagar_habilidad(nombre: String, equipo: String) -> bool:
	return not terminada and habilidad_disponible(nombre, equipo) and creditos[equipo] >= precio_habilidad(nombre, equipo)


func _pagar_habilidad(nombre: String, equipo: String) -> void:
	var precio := precio_habilidad(nombre, equipo)
	_sumar_creditos(equipo, -precio)
	usos_habilidad[equipo][nombre] = usos_habilidad[equipo].get(nombre, 0) + 1
	estadisticas[equipo]["habilidades"] += 1
	estadisticas[equipo]["gastado"] += precio
	habilidad_usada.emit(nombre, equipo)


func usar_curacion(equipo: String, u: Unidad) -> bool:
	if not puede_pagar_habilidad("curacion", equipo) or u.equipo != equipo:
		return false
	var max_vida: int = u.datos()["vida_max"]
	if u.vida >= max_vida:
		return false
	_pagar_habilidad("curacion", equipo)
	var cura := mini(Datos.VIDA_REPARACION, max_vida - u.vida)
	u.vida += cura
	unidad_curada.emit(u, cura)
	return true


## Bombardeo (o Lluvia de flechas) en un área de 7 casillas alrededor de "centro".
## No destruye: deja mínimo 1 de vida.
func usar_meteoros(equipo: String, centro: Vector2i, nombre := "meteoros") -> bool:
	if not puede_pagar_habilidad(nombre, equipo) or not mapa.en_mapa(centro):
		return false
	_pagar_habilidad(nombre, equipo)
	var dano_area: int = Datos.HABILIDADES[nombre]["dano"]
	for c in Hex.en_radio(centro, 1):
		var u := mapa.unidad_en(c)
		if u != null and u.equipo != equipo:
			var dano := mini(dano_area, u.vida - 1)
			if dano > 0:
				u.vida -= dano
				unidad_danada.emit(u, dano)
	return true


## Casillas afectadas por una bomba nuclear: celda -> daño.
func area_cataclismo(centro: Vector2i) -> Dictionary:
	var area := {}
	var r := int(ceil(Datos.RADIO_NUCLEAR))
	for c in Hex.en_radio(centro, r):
		var dist := float(Hex.distancia(centro, c))
		if not mapa.en_mapa(c) or dist > Datos.RADIO_NUCLEAR:
			continue
		for escalon in Datos.DANO_NUCLEAR:
			if dist <= escalon[0]:
				area[c] = escalon[1]
				break
	return area


## Bomba nuclear: le pega a TODAS las unidades del área, también a las propias. Sí destruye.
func usar_cataclismo(equipo: String, centro: Vector2i) -> bool:
	if not puede_pagar_habilidad("cataclismo", equipo) or not mapa.en_mapa(centro):
		return false
	_pagar_habilidad("cataclismo", equipo)
	var area := area_cataclismo(centro)
	for c in area:
		var u := mapa.unidad_en(c)
		if u == null:
			continue
		var dano := mini(area[c], u.vida)
		u.vida -= dano
		unidad_danada.emit(u, dano)
		if u.vida <= 0:
			estadisticas[u.equipo]["perdidas"] += 1
			if u.equipo != equipo:
				estadisticas[equipo]["destruidas"] += 1
			_quitar(u)
	revisar_victoria()
	return true


func usar_marcha(equipo: String) -> bool:
	if not puede_pagar_habilidad("marcha", equipo):
		return false
	_pagar_habilidad("marcha", equipo)
	for u in mapa.unidades_de(equipo):
		if u.datos()["movimiento"] > 0:
			u.bono_mov += 2
	return true


func usar_halcon(equipo: String) -> bool:
	if not puede_pagar_habilidad("halcon", equipo):
		return false
	_pagar_habilidad("halcon", equipo)
	halcon_activo[equipo] = true
	return true


## Grito de guerra: todas tus unidades pegan más hasta tu próximo turno.
func usar_grito(equipo: String) -> bool:
	if not puede_pagar_habilidad("grito", equipo):
		return false
	_pagar_habilidad("grito", equipo)
	bono_dano[equipo] = Datos.BONO_GRITO
	mapa.furia[equipo] = true
	return true


## Fuego de asedio: daño fuerte a un solo enemigo (deja mínimo 1 de vida).
func usar_asedio(equipo: String, objetivo: Unidad) -> bool:
	if not puede_pagar_habilidad("asedio", equipo) or objetivo.equipo == equipo:
		return false
	_pagar_habilidad("asedio", equipo)
	var dano := mini(Datos.HABILIDADES["asedio"]["dano"], objetivo.vida - 1)
	if dano > 0:
		objetivo.vida -= dano
		unidad_danada.emit(objetivo, dano)
	return true


## Rayo celestial: un rayo gigante sobre un solo enemigo. Sí puede destruirlo.
func usar_rayo(equipo: String, objetivo: Unidad) -> bool:
	if not puede_pagar_habilidad("rayo", equipo) or objetivo == null or objetivo.equipo == equipo:
		return false
	_pagar_habilidad("rayo", equipo)
	var dano := mini(Datos.HABILIDADES["rayo"]["dano"], objetivo.vida)
	objetivo.vida -= dano
	unidad_danada.emit(objetivo, dano)
	if objetivo.vida <= 0:
		estadisticas[objetivo.equipo]["perdidas"] += 1
		estadisticas[equipo]["destruidas"] += 1
		_quitar(objetivo)
	revisar_victoria()
	return true


# ---------------- EDADES ----------------
## Cuánto cuesta subir a la siguiente edad (0 si ya está en la última).
func costo_mejora(equipo: String) -> int:
	var base: int = Datos.COSTO_EDAD.get(edad[equipo] + 1, 0)
	if edad[otro_equipo(equipo)] > edad[equipo]:  # el rival va adelante: más barato para alcanzarlo
		base = int(round(base * (1.0 - Datos.DESCUENTO_ALCANCE) / 50.0)) * 50
	return base


## "" si se puede mejorar el Centro Urbano, o el motivo por el que no.
func motivo_no_mejora(equipo: String) -> String:
	if terminada:
		return "La partida terminó"
	if edad[equipo] >= Datos.EDAD_MAX:
		return "Ya está en la última edad"
	if _dueno_en(_centros_urbanos[equipo]) != equipo:
		return "Perdiste el Centro Urbano"
	if creditos[equipo] < costo_mejora(equipo):
		return "Sin oro"
	return ""


func mejorar_centro(equipo: String) -> bool:
	if motivo_no_mejora(equipo) != "":
		return false
	var precio := costo_mejora(equipo)
	_sumar_creditos(equipo, -precio)
	estadisticas[equipo]["gastado"] += precio
	edad[equipo] += 1
	mapa.poner_edad(equipo, edad[equipo])
	# el Centro Urbano se refuerza con la nueva edad
	vida_centro[equipo] = mini(vida_centro.get(equipo, 0) + Datos.VIDA_CENTRO_POR_EDAD, vida_centro_max(equipo))
	if mapa.en_mapa(_centros_urbanos.get(equipo, Vector2i(-1, -1))):
		mapa.mostrar_vida_centro(_centros_urbanos[equipo], float(vida_centro[equipo]) / vida_centro_max(equipo))
	edad_subida.emit(equipo, edad[equipo])
	return true


# ---------------- ATACAR EL CENTRO URBANO ----------------
## Además de capturarlo, el Centro Urbano enemigo se puede destruir a golpes (tarda más).
## Solo se le puede pegar si no hay ninguna unidad encima (si la hay, hay que atacar a la unidad).
func centro_rival(equipo: String) -> Vector2i:
	var c: Vector2i = _centros_urbanos.get(otro_equipo(equipo), Vector2i(-1, -1))
	return c if mapa.en_mapa(c) and _dueno_en(c) == otro_equipo(equipo) else Vector2i(-1, -1)


func dano_estructura(u: Unidad) -> int:
	var base: int = Datos.DANO_ESTRUCTURA.get(u.tipo, 0)
	if base <= 0:
		return 0
	return maxi(1, int(round(base * float(u.vida) / u.datos()["vida_max"] * (1.0 + BONO_RANGO * u.rango))))


func puede_atacar_centro_desde(u: Unidad, desde: Vector2i) -> bool:
	if en_tregua():
		return false
	var centro := centro_rival(u.equipo)
	if not mapa.en_mapa(centro) or mapa.unidad_en(centro) != null or dano_estructura(u) <= 0:
		return false
	var d := mapa.distancia(desde, centro)
	return d >= u.datos()["rango_min"] and d <= u.datos()["rango_max"]


func atacar_centro(u: Unidad) -> void:
	if terminada or u.ya_ataco or not puede_atacar_centro_desde(u, u.celda):
		return
	var rival := otro_equipo(u.equipo)
	var dano := dano_estructura(u)
	vida_centro[rival] = maxi(0, vida_centro[rival] - dano)
	mapa.mostrar_vida_centro(_centros_urbanos[rival], float(vida_centro[rival]) / vida_centro_max(rival))
	centro_danado.emit(rival, dano, vida_centro[rival])
	marcar_lista(u)
	revisar_victoria()


# ---------------- OBJETIVOS: TREGUA, MARAVILLA Y RELIQUIAS ----------------
## Turno actual (lo pone main.gd) y cuántos turnos dura la tregua (0 = sin tregua).
var turno := 1
var turnos_tregua := 0
## Formas de ganar opcionales (se eligen en "Nueva partida").
var modo_maravilla := false
var modo_reliquias := false
## Reliquias del mapa: celda -> dueño ("" = de nadie).
var reliquias := {}
## Reliquias que ya encontró cada reino (están escondidas hasta que alguien se acerca).
var reliquias_vistas := {"azul": {}, "rojo": {}}
## Turnos seguidos que cada reino lleva controlando todas las reliquias / con su Maravilla en pie.
var turnos_reliquias := {"azul": 0, "rojo": 0}
var turnos_maravilla := {"azul": 0, "rojo": 0}
## Por qué terminó la partida: "conquista", "maravilla" o "reliquias".
var motivo_victoria := "conquista"


func en_tregua() -> bool:
	return turno <= turnos_tregua


func turnos_tregua_restantes() -> int:
	return maxi(0, turnos_tregua - turno + 1)


## Vida máxima del Centro Urbano: crece con la edad.
func vida_centro_max(equipo: String) -> int:
	return Datos.VIDA_CENTRO + Datos.VIDA_CENTRO_POR_EDAD * (edad.get(equipo, 1) - 1)


func maravilla_de(equipo: String) -> Unidad:
	for u in mapa.unidades_de(equipo):
		if u.tipo == "maravilla":
			return u
	return null


func reliquias_de(equipo: String) -> int:
	var n := 0
	for c in reliquias:
		if reliquias[c] == equipo:
			n += 1
	return n


## Esconde las reliquias por todo el mapa, en pares: cada una tiene su gemela en el lado
## espejo, así los dos reinos las tienen igual de lejos. Prefiere los bosques.
func colocar_reliquias() -> void:
	reliquias.clear()
	reliquias_vistas = {"azul": {}, "rojo": {}}
	var azul: Vector2i = _centros_urbanos.get("azul", Vector2i(-1, -1))
	var rojo: Vector2i = _centros_urbanos.get("rojo", Vector2i(-1, -1))
	if not mapa.en_mapa(azul) or not mapa.en_mapa(rojo):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(azul) + str(rojo) + str(mapa.terrenos.size()) + str(mapa.terreno_en(Vector2i(mapa.ancho / 2, mapa.alto / 2))))
	var sirve := func(c: Vector2i) -> bool:
		if not mapa.en_mapa(c) or reliquias.has(c) or mapa.unidad_en(c) != null or mapa.dueno_en(c) != "":
			return false
		if not mapa.terreno_en(c) in ["llanura", "bosque"]:
			return false
		if mapa.distancia(c, azul) < Datos.DISTANCIA_RELIQUIAS or mapa.distancia(c, rojo) < Datos.DISTANCIA_RELIQUIAS:
			return false
		for r in reliquias:
			if mapa.distancia(c, r) < Datos.DISTANCIA_RELIQUIAS:
				return false
		return true
	var candidatas: Array[Vector2i] = []
	for y in mapa.alto:
		for x in mapa.ancho:
			candidatas.append(Vector2i(x, y))
	for par in Datos.NUM_RELIQUIAS / 2:
		var mejor := Vector2i(-1, -1)
		var mejor_puntos := -1.0
		for c in candidatas:
			var e := mapa.espejo(c)
			if e == c or not sirve.call(c) or not mapa.en_mapa(e) or not sirve.call(e) or mapa.distancia(c, e) < Datos.DISTANCIA_RELIQUIAS:
				continue
			var puntos := rng.randf() + (0.6 if mapa.terreno_en(c) == "bosque" else 0.0)
			if puntos > mejor_puntos:
				mejor_puntos = puntos
				mejor = c
		if not mapa.en_mapa(mejor):
			break
		reliquias[mejor] = ""
		reliquias[mapa.espejo(mejor)] = ""
	mapa.reliquias = reliquias
	mapa.reliquias_vistas = reliquias_vistas["azul"]


## ¿Ya encontró este reino la reliquia de esa casilla?
func reliquia_vista(equipo: String, c: Vector2i) -> bool:
	return reliquias_vistas.get(equipo, {}).has(c)


## Las unidades de un reino descubren las reliquias que tienen cerca. Devuelve las nuevas.
func descubrir_reliquias(equipo: String) -> Array[Vector2i]:
	var nuevas: Array[Vector2i] = []
	if not modo_reliquias:
		return nuevas
	for c in reliquias:
		if reliquia_vista(equipo, c):
			continue
		for u in mapa.unidades_de(equipo):
			if mapa.distancia(u.celda, c) <= Datos.DISTANCIA_DESCUBRIR_RELIQUIA:
				reliquias_vistas[equipo][c] = true
				nuevas.append(c)
				break
	if not nuevas.is_empty():
		mapa.reliquias_vistas = reliquias_vistas["azul"]
		reliquias_descubiertas.emit(equipo, nuevas)
	return nuevas


## Una unidad (no construcciones) que se para en una reliquia la toma para su reino.
func tomar_reliquia(u: Unidad) -> void:
	if not modo_reliquias or not reliquias.has(u.celda) or u.datos().get("construccion", false):
		return
	if reliquias[u.celda] == u.equipo:
		return
	var antes: String = reliquias[u.celda]
	reliquias[u.celda] = u.equipo
	for e in EQUIPOS:
		reliquias_vistas[e][u.celda] = true
	mapa.reliquias_vistas = reliquias_vistas["azul"]
	if antes != "":
		turnos_reliquias[antes] = 0
	mapa.reliquias = reliquias
	reliquia_tomada.emit(u.celda, u.equipo)


## Al empezar el turno de un reino se cuentan sus turnos con todas las reliquias o con la Maravilla en pie.
func _contar_objetivos(equipo: String) -> void:
	if modo_reliquias and not reliquias.is_empty() and reliquias_de(equipo) == reliquias.size():
		turnos_reliquias[equipo] += 1
	else:
		turnos_reliquias[equipo] = 0
	if modo_maravilla and maravilla_de(equipo) != null:
		turnos_maravilla[equipo] += 1
	else:
		turnos_maravilla[equipo] = 0


## ¿Ganó este reino por Maravilla o por reliquias?
func gano_por_objetivo(equipo: String) -> String:
	if modo_maravilla and turnos_maravilla.get(equipo, 0) >= Datos.TURNOS_MARAVILLA and maravilla_de(equipo) != null:
		return "maravilla"
	if modo_reliquias and turnos_reliquias.get(equipo, 0) >= Datos.TURNOS_RELIQUIAS:
		return "reliquias"
	return ""


# ---------------- VICTORIA ----------------
## Un equipo pierde si le capturan o destruyen el Centro Urbano, o si se queda sin unidades
## y no puede comprar más (sin base o sin dinero suficiente ni con lo del próximo turno).
func revisar_victoria() -> void:
	if terminada:
		return
	for equipo in EQUIPOS:
		var objetivo := gano_por_objetivo(equipo)
		if objetivo != "":
			terminada = true
			motivo_victoria = objetivo
			partida_terminada.emit(equipo)
			return
	for equipo in EQUIPOS:
		var rival := otro_equipo(equipo)
		if esta_derrotado(rival):
			terminada = true
			motivo_victoria = "conquista"
			partida_terminada.emit(equipo)
			return


func esta_derrotado(equipo: String) -> bool:
	var centro_urbano: Vector2i = _centros_urbanos.get(equipo, Vector2i(-1, -1))
	if mapa.en_mapa(centro_urbano) and _dueno_en(centro_urbano) != equipo:
		return true  # le capturaron el Centro Urbano
	if vida_centro.get(equipo, 1) <= 0:
		return true  # le destruyeron el Centro Urbano
	if not mapa.unidades_de(equipo).is_empty():
		return false
	if not mapa.en_mapa(celda_compra(equipo)):
		return true
	var mas_barata := 999999
	for t in Datos.UNIDADES:
		if not Datos.UNIDADES[t].get("construccion", false):
			mas_barata = mini(mas_barata, Datos.UNIDADES[t]["precio"])
	return creditos[equipo] + ingreso_de(equipo) < mas_barata


# ---------------- UTILIDADES ----------------
## La unidad ya no puede actuar este turno.
func marcar_lista(u: Unidad) -> void:
	if not is_instance_valid(u):
		return
	u.ya_se_movio = true
	u.ya_ataco = true
	u.marcar_usada(true)


# ---------------- atajos al mapa ----------------
## Nombre del terreno de la casilla ("llanura", "ciudad", "bosque"...).
func _terreno_en(celda: Vector2i) -> String:
	return mapa.terreno_en(celda)

## Dueño del edificio de la casilla ("azul", "rojo" o neutral).
func _dueno_en(celda: Vector2i) -> String:
	return mapa.dueno_en(celda)
