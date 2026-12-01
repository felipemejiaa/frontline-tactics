class_name GameMap
extends Node2D
## El mapa de cuadrícula: dibuja el terreno, guarda dónde está cada unidad
## y calcula a qué casillas se puede mover una unidad.

## Leyenda de los mapas en texto:
##   .  llanura      b  bosque       m  montaña      ~  agua
##   H  cuartel azul h  cuartel rojo F  base azul    f  base roja
##   c  ciudad neutral (se puede capturar)
## El juego normal usa mapas aleatorios (ver generador_mapa.gd).
## Este mapa fijo se usa en las pruebas automáticas.
const MAPA_PRUEBA := [
	"..b....~~....m..",
	".....b.~~..b....",
	".F.....~...m..f.",
	"...m.........b..",
	"H...b..mm..b...h",
	"..b....mm..b....",
	"...........m....",
	"....m...~.......",
	"....b..~~.b.....",
	"..m....~~....b..",
]

const EDIFICIOS := ["centro", "cuartel", "aldea"]

var ancho: int = 0
var alto: int = 0
## terrenos[y][x] = nombre del terreno ("llanura", "bosque", ...)
var terrenos: Array = []
## Diccionario celda -> dueño ("azul", "rojo" o "neutral"). Solo para edificios.
var duenos := {}
## Diccionario celda (Vector2i) -> Unidad
var unidades := {}
## Captura a medias: celda -> [fracción 0..1, equipo que captura]
var progreso_captura := {}
## Vida de los Centros Urbanos: celda -> fracción 0..1
var vida_centros := {}
## Casillas donde el jugador puede comprar ahora (base o base temporal): se marcan con un halo.
var puntos_compra := {}
## Capa que se dibuja encima de las unidades: banderas de dueño y barras de captura.
var _marcas := Marcas.new()
## Reliquias (forma de ganar opcional): celda -> dueño ("" = de nadie). Las pone Reglas.
var reliquias := {}:
	set(v):
		reliquias = v
		if is_instance_valid(_capa_reliquias):
			_capa_reliquias.queue_redraw()
var _capa_reliquias := CapaReliquias.new()
## Reliquias que ya encontró el jugador (las demás no se dibujan: están escondidas).
var reliquias_vistas := {}:
	set(v):
		reliquias_vistas = v
		if is_instance_valid(_capa_reliquias):
			_capa_reliquias.queue_redraw()
## Zona de peligro: casillas que el enemigo puede atacar el próximo turno.
var zona_peligro := {}
var _capa_peligro := CapaPeligro.new()
## Niebla (estilo Age of Empires): lo explorado y lo que se ve ahora.
var niebla_activa := false
var explorado := {}
var visible_ahora := {}
var _capa_niebla := CapaNiebla.new()
## Decoraciones ordenadas por altura (celda -> Sprite2D).
var _decos := {}
var _nubes: Ambiente.Nubes = null
## Reinos con el Grito de guerra activo (sus unidades llevan un aura roja).
var furia := {}
## Suelo continuo y vegetación (el mapa "limpio", sin cuadrícula).
var paisaje := Paisaje.new()


func _ready() -> void:
	y_sort_enabled = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_marcas.mapa = self
	_marcas.z_index = 5
	add_child(_marcas)
	_capa_reliquias.mapa = self
	_capa_reliquias.z_index = 1
	add_child(_capa_reliquias)
	_capa_peligro.mapa = self
	add_child(_capa_peligro)
	_capa_niebla.mapa = self
	_capa_niebla.z_index = 6
	add_child(_capa_niebla)
	paisaje.mapa = self
	add_child(paisaje)


static func letra_a_terreno(letra: String) -> String:
	match letra:
		"b": return "bosque"
		"m": return "montana"
		"~": return "agua"
		"H", "h": return "centro"
		"F", "f": return "cuartel"
		"c": return "aldea"
		_: return "llanura"


static func letra_a_dueno(letra: String) -> String:
	match letra:
		"H", "F": return "azul"
		"h", "f": return "rojo"
		"c": return "neutral"
		_: return ""


## Carga un mapa escrito como lista de filas de texto (todas del mismo largo).
## Borra las unidades que hubiera.
func cargar_desde_texto(lineas: Array) -> void:
	for u in unidades.values():
		u.queue_free()
	unidades.clear()
	duenos.clear()
	terrenos.clear()
	progreso_captura.clear()
	vida_centros.clear()
	puntos_compra.clear()
	zona_peligro.clear()
	explorado.clear()
	visible_ahora.clear()
	alto = lineas.size()
	ancho = lineas[0].length()
	for y in alto:
		var fila: Array[String] = []
		for x in ancho:
			var letra: String = lineas[y][x]
			fila.append(letra_a_terreno(letra))
			var dueno := letra_a_dueno(letra)
			if dueno != "":
				duenos[Vector2i(x, y)] = dueno
		terrenos.append(fila)
	_refrescar_decoraciones()
	paisaje.construir()
	paisaje.actualizar_transparencias()
	if _nubes == null:
		_nubes = Ambiente.Nubes.new()
		_nubes.z_index = 4
		add_child(_nubes)
	for s in _nubes._lista:
		s.queue_free()
	_nubes._lista.clear()
	_nubes.iniciar(Hex.tamano_mapa(ancho, alto))
	queue_redraw()
	_marcas.queue_redraw()
	_capa_peligro.queue_redraw()
	_capa_niebla.queue_redraw()


# ---------------------------------------------------------------- consultas

func en_mapa(celda: Vector2i) -> bool:
	return celda.x >= 0 and celda.y >= 0 and celda.x < ancho and celda.y < alto


func terreno_en(celda: Vector2i) -> String:
	return terrenos[celda.y][celda.x]


## Dueño de un edificio ("azul", "rojo", "neutral") o "" si no es edificio.
func dueno_en(celda: Vector2i) -> String:
	return duenos.get(celda, "")


## Para capturar edificios (persona 1): cambia el dueño y redibuja.
func cambiar_dueno(celda: Vector2i, equipo: String) -> void:
	if duenos.has(celda):
		duenos[celda] = equipo
		_actualizar_decoracion(celda)
		queue_redraw()
		_marcas.queue_redraw()


func mostrar_vida_centro(celda: Vector2i, fraccion: float) -> void:
	vida_centros[celda] = fraccion
	_marcas.queue_redraw()


## Barra de captura sobre un edificio (fracción 0 = sin barra).
func mostrar_progreso(celda: Vector2i, fraccion: float, equipo: String) -> void:
	if fraccion <= 0.0:
		progreso_captura.erase(celda)
	else:
		progreso_captura[celda] = [fraccion, equipo]
	_marcas.queue_redraw()


## Edificios (cuarteles, bases y ciudades) que pertenecen a un equipo.
func edificios_de(equipo: String) -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	for c in duenos:
		if duenos[c] == equipo:
			lista.append(c)
	return lista


## Créditos que gana un equipo al empezar su turno.
func ingreso_de(equipo: String) -> int:
	return edificios_de(equipo).size() * Datos.INGRESO_POR_EDIFICIO


## Busca la celda del cuartel o la base de un equipo. tipo: "cuartel" o "base".
func buscar_edificio(tipo: String, equipo: String) -> Vector2i:
	for c in duenos:
		if duenos[c] == equipo and terreno_en(c) == tipo:
			return c
	return Vector2i(-1, -1)


## Centro de la casilla en coordenadas locales del mapa.
func celda_a_pos(celda: Vector2i) -> Vector2:
	return Hex.centro(celda)


func pos_a_celda(pos_local: Vector2) -> Vector2i:
	return Hex.celda_en(pos_local)


func distancia(a: Vector2i, b: Vector2i) -> int:
	return Hex.distancia(a, b)


## La casilla "gemela" del otro bando. Los mapas generados son de esquina a esquina (giro de
## media vuelta); los mapas viejos o de prueba, de izquierda a derecha (espejo horizontal).
## Devuelve Vector2i(-1, -1) si no tiene pareja.
func espejo(c: Vector2i) -> Vector2i:
	if ancho % 2 == 1 and alto % 4 == 1:
		return GeneradorMapa.espejo_de(c, ancho, alto)
	return Vector2i(ancho - 1 - c.x, c.y)


# ---------------------------------------------------------------- unidades

func unidad_en(celda: Vector2i) -> Unidad:
	return unidades.get(celda, null)


func unidades_de(equipo: String) -> Array[Unidad]:
	var lista: Array[Unidad] = []
	for u in unidades.values():
		if u.equipo == equipo:
			lista.append(u)
	return lista


func crear_unidad(tipo: String, equipo: String, celda: Vector2i) -> Unidad:
	var u := Unidad.new()
	u.tipo = tipo
	u.equipo = equipo
	u.celda = celda
	u.position = celda_a_pos(celda)
	add_child(u)
	unidades[celda] = u
	if tipo == "muro":
		actualizar_muros(celda)
	paisaje.actualizar_transparencias()
	return u


## Dirección (0 a 5, de a 60 grados, 0 = derecha, en sentido horario en pantalla) de una casilla a otra vecina.
func direccion_hex(desde: Vector2i, hacia: Vector2i) -> int:
	var d := celda_a_pos(hacia) - celda_a_pos(desde)
	var ang := rad_to_deg(atan2(d.y / Hex.ESC_Y, d.x))   # en el suelo (la cámara aplasta el eje vertical)
	return posmod(int(round(ang / 60.0)), 6)


## Recalcula hacia dónde sale cada tramo de los muros en "celda" y alrededor:
## un muro se une con los muros vecinos de su mismo reino. Si está solo, queda de lado
## frente a su Centro Urbano; si tiene un solo vecino, sigue derecho hacia el otro lado.
func actualizar_muros(celda: Vector2i) -> void:
	for c in [celda] + Hex.vecinos(celda):
		var u: Unidad = unidades.get(c)
		if u == null or u.tipo != "muro":
			continue
		var con: Array[int] = []
		for v in Hex.vecinos(c):
			var otro: Unidad = unidades.get(v)
			if otro != null and otro.tipo == "muro" and otro.equipo == u.equipo:
				con.append(direccion_hex(c, v))
		if con.is_empty():
			var centro := buscar_edificio("centro", u.equipo)
			var k := 0
			if en_mapa(centro) and centro != c:
				var d := celda_a_pos(c) - celda_a_pos(centro)
				k = posmod(int(round((rad_to_deg(atan2(d.y / Hex.ESC_Y, d.x)) + 90.0) / 60.0)), 6)
			con = [k, (k + 3) % 6]
		elif con.size() == 1:
			con.append((con[0] + 3) % 6)
		u.conexiones = con


## Actualiza el registro de posiciones (no anima; la animación la hace Unidad.recorrer).
func mover_registro(u: Unidad, destino: Vector2i) -> void:
	unidades.erase(u.celda)
	u.celda = destino
	unidades[destino] = u
	paisaje.actualizar_transparencias()


func eliminar_unidad(u: Unidad) -> void:
	unidades.erase(u.celda)
	u.morir()
	if u.tipo == "muro":
		actualizar_muros(u.celda)
	paisaje.actualizar_transparencias()


# ---------------------------------------------------------------- movimiento

## Calcula todas las casillas a las que la unidad puede llegar este turno.
## Usa Dijkstra (un BFS que tiene en cuenta que cada terreno cuesta distinto).
## Devuelve {"destinos": Array[Vector2i], "anterior": Dictionary}
## "anterior" sirve para reconstruir el camino con camino_hasta().
## "ignorar": casillas con enemigos escondidos en la niebla, que se tratan como vacías
## (si la unidad intenta pasar por ahí, cae en una emboscada).
func calcular_alcance(u: Unidad, ignorar := {}) -> Dictionary:
	var datos: Dictionary = u.datos()
	var movimiento := u.movimiento()
	var costos := {u.celda: 0}
	var anterior := {u.celda: u.celda}
	var pendientes: Array[Vector2i] = [u.celda]
	# La Milicia no se aleja de su Centro Urbano; las demás no pueden quedarse encima del propio.
	var es_milicia: bool = datos.get("milicia", false)
	var centro_propio := buscar_edificio("centro", u.equipo)

	while not pendientes.is_empty():
		# Sacar la casilla pendiente más barata (el mapa es pequeño, basta buscar).
		var idx := 0
		for i in range(1, pendientes.size()):
			if costos[pendientes[i]] < costos[pendientes[idx]]:
				idx = i
		var actual: Vector2i = pendientes.pop_at(idx)

		for vecino in Hex.vecinos(actual):
			if not en_mapa(vecino):
				continue
			var paso: int = datos["costo_terreno"][terreno_en(vecino)]
			if paso < 0:
				continue  # terreno prohibido para esta unidad
			var otra := unidad_en(vecino)
			if otra != null and otra.equipo != u.equipo and not ignorar.has(vecino):
				continue  # los enemigos bloquean el paso
			if terreno_en(vecino) == "centro" and dueno_en(vecino) not in ["", u.equipo]:
				continue  # al Centro Urbano enemigo no se entra: se le pega desde afuera
			if es_milicia and en_mapa(centro_propio) and distancia(vecino, centro_propio) > Datos.RADIO_MILICIA:
				continue
			var nuevo: int = costos[actual] + paso
			if nuevo > movimiento:
				continue
			if not costos.has(vecino) or nuevo < costos[vecino]:
				costos[vecino] = nuevo
				anterior[vecino] = actual
				if not pendientes.has(vecino):
					pendientes.append(vecino)

	# Se puede pasar por encima de aliados, pero no terminar encima de ellos.
	var destinos: Array[Vector2i] = []
	for celda in anterior:
		var ocupante := unidad_en(celda)
		if celda == centro_propio and not es_milicia and celda != u.celda:
			continue   # en el Centro Urbano propio solo se para la Milicia
		if ocupante == null or ocupante == u or ignorar.has(celda):
			destinos.append(celda)
	return {"destinos": destinos, "anterior": anterior}


## Camino casilla por casilla desde la unidad hasta destino (sin incluir la casilla inicial).
func camino_hasta(alcance: Dictionary, destino: Vector2i) -> Array[Vector2i]:
	var anterior: Dictionary = alcance["anterior"]
	var camino: Array[Vector2i] = []
	if not anterior.has(destino):
		return camino
	var actual := destino
	while anterior[actual] != actual:
		camino.push_front(actual)
		actual = anterior[actual]
	return camino


# ---------------------------------------------------------------- dibujo

## Crea (o actualiza) los edificios, que se ordenan por altura con las unidades.
## (El suelo, los árboles y las rocas los dibuja el Paisaje.)
func _refrescar_decoraciones() -> void:
	for c in _decos:
		_decos[c].queue_free()
	_decos.clear()
	for y in alto:
		for x in ancho:
			var celda := Vector2i(x, y)
			var tex := Arte.deco_de(terreno_en(celda), celda, dueno_en(celda), edad_de(dueno_en(celda)))
			if tex == null:
				continue
			var s := Sprite2D.new()
			s.texture = tex
			s.centered = false
			s.offset = -Arte.ANCLA_TILE
			s.scale = Vector2.ONE * Arte.ESC
			s.position = Hex.centro(celda)
			add_child(s)
			_decos[celda] = s


## Edad del Centro Urbano de cada equipo (cambia el dibujo del castillo).
var edades := {"azul": 1, "rojo": 1}


func edad_de(equipo: String) -> int:
	return edades.get(equipo, 1)


## Cambia la edad de un equipo y redibuja su Centro Urbano.
func poner_edad(equipo: String, edad: int) -> void:
	edades[equipo] = edad
	for c in _decos.keys():
		if dueno_en(c) == equipo:
			_actualizar_decoracion(c)


func _actualizar_decoracion(celda: Vector2i) -> void:
	if _decos.has(celda):
		_decos[celda].texture = Arte.deco_de(terreno_en(celda), celda, dueno_en(celda), edad_de(dueno_en(celda)))


## Dibuja, encima de las unidades, una banderita del color del dueño en cada edificio
## (así se ve de quién es aunque haya una unidad encima) y la barra de captura.
class Marcas extends Node2D:
	const COLORES := {"azul": Color(0.35, 0.65, 1.0), "rojo": Color(1.0, 0.35, 0.3)}
	var mapa: GameMap

	func _draw() -> void:
		# Barra de captura sobre el edificio.
		for c in mapa.progreso_captura:
			var fraccion: float = mapa.progreso_captura[c][0]
			var color: Color = COLORES.get(mapa.progreso_captura[c][1], Color.WHITE)
			var base := Hex.centro(c) + Vector2(-14, 8)
			draw_rect(Rect2(base, Vector2(28, 4)), Color(0, 0, 0, 0.75))
			draw_rect(Rect2(base + Vector2(1, 1), Vector2(26 * fraccion, 2)), color)
		# Vida del Centro Urbano si lo han golpeado.
		for c in mapa.duenos:
			if mapa.terreno_en(c) != "centro":
				continue
			var vida: float = mapa.vida_centros.get(c, 1.0)
			if vida < 1.0:
				var arriba := Hex.centro(c) + Vector2(-14, -52)
				draw_rect(Rect2(arriba, Vector2(28, 4)), Color(0, 0, 0, 0.8))
				draw_rect(Rect2(arriba + Vector2(1, 1), Vector2(26 * vida, 2)),
					Color(0.35, 0.9, 0.4) if vida > 0.5 else (Color(1, 0.8, 0.25) if vida > 0.25 else Color(1, 0.3, 0.25)))
		# Halo que late donde el jugador puede comprar.
		var latido := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 250.0)
		for c in mapa.puntos_compra:
			var poli := Hex.poligono(c, 0.9 + 0.08 * latido)
			poli.append(poli[0])
			draw_polyline(poli, Color(1, 0.9, 0.35, 0.5 + 0.5 * latido), 2.0)

	func _process(_delta: float) -> void:
		if not mapa.puntos_compra.is_empty():
			queue_redraw()


# ---------------------------------------------------------------- niebla y peligro

func mostrar_peligro(celdas: Dictionary) -> void:
	zona_peligro = celdas
	_capa_peligro.queue_redraw()


## Calcula qué ve un equipo: alrededor de sus unidades (según su visión) y de sus edificios.
## Devuelve true si cambió algo.
## Mientras vuela el águila del Ojo del halcón, la niebla se borra solo detrás de ella:
## [x en el mundo hasta donde llegó, lado (1 = va hacia la derecha, -1 = hacia la izquierda)].
var barrido_halcon := []


func actualizar_vision(equipo: String, revelar_todo := false) -> bool:
	var nuevo := {}
	if not niebla_activa or (revelar_todo and barrido_halcon.is_empty()):
		for y in alto:
			for x in ancho:
				nuevo[Vector2i(x, y)] = true
	else:
		if revelar_todo:
			var hasta: float = barrido_halcon[0]
			var lado: float = barrido_halcon[1]
			for y in alto:
				for x in ancho:
					var c := Vector2i(x, y)
					if (celda_a_pos(c).x - hasta) * lado <= 0.0:
						nuevo[c] = true
		for u in unidades_de(equipo):
			_marcar_radio(nuevo, u.celda, u.datos()["vision"])
		for c in edificios_de(equipo):
			_marcar_radio(nuevo, c, 2 if terreno_en(c) == "centro" else 1)
	for c in nuevo:
		explorado[c] = true
	var cambio := nuevo.size() != visible_ahora.size() or nuevo.keys() != visible_ahora.keys()
	visible_ahora = nuevo
	# Esconder las unidades enemigas que no se ven.
	for u in unidades.values():
		u.visible = u.equipo == equipo or visible_ahora.has(u.celda)
	if cambio:
		_capa_niebla.queue_redraw()
	return cambio


func se_ve(celda: Vector2i) -> bool:
	return not niebla_activa or visible_ahora.has(celda)


## Enemigos escondidos en la niebla (para tratarlos como vacíos al calcular movimiento).
func ocultos_para(equipo: String) -> Dictionary:
	var ocultos := {}
	if niebla_activa:
		for u in unidades.values():
			if u.equipo != equipo and not visible_ahora.has(u.celda):
				ocultos[u.celda] = true
	return ocultos


func _marcar_radio(conjunto: Dictionary, centro: Vector2i, radio: int) -> void:
	for c in Hex.en_radio(centro, radio):
		if en_mapa(c):
			conjunto[c] = true


## Rojo suave con borde en las casillas que el enemigo puede atacar.
class CapaPeligro extends Node2D:
	var mapa: GameMap

	func _draw() -> void:
		for c in mapa.zona_peligro:
			draw_colored_polygon(Hex.poligono(c, 0.95), Color(1, 0.15, 0.1, 0.25))


## Negro donde nunca has explorado, gris donde exploraste pero ahora no ves.
class CapaNiebla extends Node2D:
	var mapa: GameMap

	func _draw() -> void:
		if not mapa.niebla_activa:
			return
		for y in mapa.alto:
			for x in mapa.ancho:
				var c := Vector2i(x, y)
				if mapa.visible_ahora.has(c):
					continue
				var color := Color(0.05, 0.05, 0.08, 0.5) if mapa.explorado.has(c) else Color(0.02, 0.02, 0.04, 1.0)
				draw_colored_polygon(Hex.poligono(c, 1.04), color)



## Dibuja las reliquias que el jugador ya encontró: altar de piedra con un cáliz dorado
## (modelos KayKit) que flota y brilla, y un anillo del color del reino que la controla.
class CapaReliquias extends Node2D:
	const COLORES := {"azul": Color(0.35, 0.65, 1.0), "rojo": Color(1.0, 0.35, 0.3), "": Color(1, 0.85, 0.35)}
	## Punto de apoyo en el dibujo (píxeles de la imagen de 192 x 400) y alto del altar.
	const ANCLA := Vector2(96, 248)
	const ALTO_ALTAR := 30.0
	var mapa: GameMap
	var _base: Texture2D = load("res://arte/tiles/reliquia_base.png")
	var _caliz: Texture2D = load("res://arte/tiles/reliquia_caliz.png")

	func _process(_delta: float) -> void:
		if not mapa.reliquias_vistas.is_empty():
			queue_redraw()

	func _draw() -> void:
		var t := Time.get_ticks_msec() / 1000.0
		for c in mapa.reliquias:
			if not mapa.reliquias_vistas.has(c):
				continue
			var p := Hex.centro(c)
			var dueno: String = mapa.reliquias[c]
			var col: Color = COLORES.get(dueno, Color.WHITE)
			# anillo en el suelo
			draw_set_transform(p + Vector2(0, 4), 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, 22.0, 0, TAU, 32, Color(col, 0.85), 3.0)
			draw_circle(Vector2.ZERO, 20.0, Color(col, 0.15 + 0.08 * sin(t * 3.0)))
			# altar y cáliz (el cáliz flota y tiene un brillo detrás)
			var esc := Arte.ESC
			var flota := -2.0 - sin(t * 2.0 + c.x) * 2.0
			draw_set_transform(p, 0.0, Vector2(esc, esc))
			draw_texture(_base, -ANCLA)
			draw_set_transform(p + Vector2(0, flota - ALTO_ALTAR * esc), 0.0, Vector2.ONE)
			draw_circle(Vector2(0, -6), 9.0 + sin(t * 3.0), Color(1, 0.9, 0.5, 0.22))
			draw_set_transform(p + Vector2(0, flota - ALTO_ALTAR * esc), 0.0, Vector2(esc, esc))
			draw_texture(_caliz, -ANCLA)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
