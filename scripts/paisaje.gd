class_name Paisaje
extends Node2D
## El mapa "limpio": un suelo continuo (pasto, tierra, roca y agua que se mezclan sin bordes
## de hexágono) y la vegetación de Stylized Nature MegaKit (Quaternius, CC0) esparcida encima.
## Las reglas siguen siendo de casillas hexagonales; esto es solo el dibujo.
##
## - El suelo es un shader que lee una textura chica de "pesos" (cuánto bosque, roca, agua
##   o tierra hay en cada punto) y la mezcla con ruido para que los bordes sean orgánicos.
## - Los detalles del suelo (pasto, tréboles, flores, piedritas) van en una capa plana por
##   debajo de las unidades, partida en trozos para que solo se dibuje lo que se ve.
## - Lo alto (árboles, arbustos, rocas) se ordena por altura junto con las unidades. Si un
##   árbol tapa una unidad, se vuelve transparente.

const PX_POR_TEXEL := 8.0        ## resolución de la textura de pesos
const MARGEN := 96.0             ## margen calculado alrededor del mapa
const BORDE := 60                ## texeles extra que repiten el borde (para cuando se aleja la cámara)
const TROZO := 4                 ## casillas por lado de cada trozo de la capa de detalles
const TRANSPARENCIA := 0.35      ## opacidad de los árboles que tapan una unidad

static var _indice := {}
static var _atlas_alto: Texture2D
static var _atlas_suelo: Texture2D

var mapa: GameMap
var _suelo := Sprite2D.new()
var _material := ShaderMaterial.new()
var _trozos: Array[Node2D] = []
## celda -> [nodo de atrás, nodo de delante] (cualquiera puede ser null)
var _altos := {}
var _tapados := {}


static func _cargar_indice() -> void:
	if not _indice.is_empty():
		return
	var f := FileAccess.open("res://arte/naturaleza/indice.json", FileAccess.READ)
	_indice = JSON.parse_string(f.get_as_text())
	f.close()
	_atlas_alto = load("res://arte/naturaleza/alto.png")
	_atlas_suelo = load("res://arte/naturaleza/suelo.png")


func _ready() -> void:
	_cargar_indice()
	_suelo.centered = false
	_suelo.z_index = -20
	_suelo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_material.shader = load("res://scripts/suelo.gdshader")
	_material.set_shader_parameter("ruido", load("res://arte/naturaleza/ruido.png"))
	_suelo.material = _material
	add_child(_suelo)


## Arma todo a partir del mapa actual. Se llama cada vez que se carga un mapa.
func construir() -> void:
	for t in _trozos:
		t.queue_free()
	_trozos.clear()
	for par in _altos.values():
		for n in par:
			if n != null:
				n.queue_free()
	_altos.clear()
	_tapados.clear()
	if mapa == null or mapa.ancho == 0 or not is_inside_tree():
		return  # sin dibujo (por ejemplo, un mapa de las pruebas que no está en pantalla)
	var caminos := _calcular_caminos()
	_construir_suelo(caminos)
	_construir_vegetacion(caminos)


# ---------------------------------------------------------------- suelo

func _construir_suelo(caminos: Array) -> void:
	var tam := Hex.tamano_mapa(mapa.ancho, mapa.alto) + Vector2.ONE * MARGEN * 2.0
	var w := int(ceil(tam.x / PX_POR_TEXEL))
	var h := int(ceil(tam.y / PX_POR_TEXEL))
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var origen := Vector2(-MARGEN, -MARGEN)
	for ty in h:
		for tx in w:
			var p := origen + Vector2(tx + 0.5, ty + 0.5) * PX_POR_TEXEL
			var c := Hex.celda_en(p)
			c.x = clampi(c.x, 0, mapa.ancho - 1)
			c.y = clampi(c.y, 0, mapa.alto - 1)
			match mapa.terreno_en(c):
				"bosque": img.set_pixel(tx, ty, Color(1, 0, 0, 0))
				"montana": img.set_pixel(tx, ty, Color(0, 1, 0, 0))
				"agua": img.set_pixel(tx, ty, Color(0, 0, 1, 0))
				_: img.set_pixel(tx, ty, Color(0, 0, 0, 0))
	# Tierra: plazas alrededor de los edificios y caminos entre ellos.
	for c in mapa.duenos:
		_pintar_tierra(img, origen, Hex.centro(c), 24.0, 1.0)
	for tramo in caminos:
		var a: Vector2 = tramo[0]
		var b: Vector2 = tramo[1]
		var pasos := int(a.distance_to(b) / 4.0) + 1
		for i in pasos + 1:
			_pintar_tierra(img, origen, a.lerp(b, float(i) / pasos), 7.0, 0.8)
	var tex := ImageTexture.create_from_image(img)
	_suelo.texture = tex
	# Fuera de la textura se repite su borde (la textura no se repite: se estira el último texel).
	_suelo.region_enabled = true
	_suelo.region_rect = Rect2(-BORDE, -BORDE, w + BORDE * 2, h + BORDE * 2)
	_suelo.position = origen - Vector2.ONE * BORDE * PX_POR_TEXEL
	_suelo.scale = Vector2.ONE * PX_POR_TEXEL
	_material.set_shader_parameter("tam_px", Vector2(w, h) * PX_POR_TEXEL)
	var mapa_px := Hex.tamano_mapa(mapa.ancho, mapa.alto)
	_material.set_shader_parameter("zona", Vector4(MARGEN, MARGEN, MARGEN + mapa_px.x, MARGEN + mapa_px.y))


func _pintar_tierra(img: Image, origen: Vector2, centro: Vector2, radio: float, fuerza: float) -> void:
	var r := int(ceil(radio / PX_POR_TEXEL))
	var t := ((centro - origen) / PX_POR_TEXEL).floor()
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := int(t.x) + dx
			var y := int(t.y) + dy
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var d := Vector2(dx, dy / Hex.ESC_Y).length() * PX_POR_TEXEL
			if d > radio:
				continue
			var col := img.get_pixel(x, y)
			if col.b > 0.5 or col.g > 0.5:
				continue  # no hay tierra sobre el agua ni sobre la roca
			col.a = maxf(col.a, fuerza * (1.0 - 0.3 * d / radio))
			img.set_pixel(x, y, col)


## Caminos de tierra: cada edificio se une con el edificio más cercano, por casillas que se
## pueden pisar. Devuelve tramos [desde, hasta] en píxeles.
func _calcular_caminos() -> Array:
	var edificios: Array[Vector2i] = []
	for c in mapa.duenos:
		edificios.append(c)
	edificios.sort()
	var tramos := []
	var unidos := {}
	for a in edificios:
		var mejor := Vector2i(-1, -1)
		var dist := 999
		for b in edificios:
			if b == a or unidos.has([b, a]):
				continue
			var d := Hex.distancia(a, b)
			if d < dist:
				dist = d
				mejor = b
		if mejor.x < 0 or dist > 9:
			continue
		unidos[[a, mejor]] = true
		var ruta := _ruta(a, mejor)
		for i in ruta.size() - 1:
			tramos.append([Hex.centro(ruta[i]), Hex.centro(ruta[i + 1])])
	return tramos


## Camino más corto entre dos casillas sin pasar por agua ni montaña (o vacío si no hay).
func _ruta(desde: Vector2i, hasta: Vector2i) -> Array[Vector2i]:
	var previo := {desde: desde}
	var cola: Array[Vector2i] = [desde]
	while not cola.is_empty():
		var c: Vector2i = cola.pop_front()
		if c == hasta:
			break
		for v in Hex.vecinos(c):
			if not mapa.en_mapa(v) or previo.has(v) or mapa.terreno_en(v) in ["agua", "montana"]:
				continue
			previo[v] = c
			cola.append(v)
	var ruta: Array[Vector2i] = []
	if not previo.has(hasta):
		return ruta
	var c := hasta
	while c != desde:
		ruta.push_front(c)
		c = previo[c]
	ruta.push_front(desde)
	return ruta


# ---------------------------------------------------------------- vegetación

const ARBOLES := ["arbol1", "arbol2", "arbol3", "arbol4", "arbol5", "pino1", "pino2", "pino3", "pino4", "arbol1", "pino2"]
const SOTOBOSQUE := ["helecho", "planta_g", "arbusto1", "helecho"]
const SUELO_PASTO := ["pasto1", "pasto2", "pasto1", "pasto2", "trebol1", "trebol2", "flor1", "flor2", "planta2", "guijarro1", "guijarro3", "pasto4"]
const MATAS := ["arbusto1", "planta_g", "flores1", "flores2", "pasto3", "arbusto1"]
const CAMINO := ["camino1", "camino2", "camino3", "guijarro2", "guijarro1"]


func _construir_vegetacion(caminos: Array) -> void:
	var en_camino := {}
	for tramo in caminos:
		en_camino[Hex.celda_en(tramo[0])] = true
		en_camino[Hex.celda_en(tramo[1])] = true
	# Capa plana: un nodo por trozo de TROZO x TROZO casillas.
	var piezas_por_trozo := {}
	for y in mapa.alto:
		for x in mapa.ancho:
			var c := Vector2i(x, y)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(Vector3i(x, y, mapa.ancho * 31 + mapa.alto))
			var clave := Vector2i(x / TROZO, y / TROZO)
			if not piezas_por_trozo.has(clave):
				piezas_por_trozo[clave] = []
			var planas: Array = piezas_por_trozo[clave]
			var atras := []
			var delante := []
			_llenar_casilla(c, rng, en_camino.has(c), planas, atras, delante)
			var nodos := [null, null]
			if not atras.is_empty():
				nodos[0] = _nodo_alto(c, atras, -1.0)
			if not delante.is_empty():
				nodos[1] = _nodo_alto(c, delante, 1.0)
			if nodos[0] != null or nodos[1] != null:
				_altos[c] = nodos
	for clave in piezas_por_trozo:
		var t := CapaPlana.new()
		t.piezas = piezas_por_trozo[clave]
		t.atlas = _atlas_suelo
		t.z_index = -19
		add_child(t)
		_trozos.append(t)


## Decide qué va en una casilla. planas: detalles del suelo; atras/delante: cosas altas
## detrás o delante del centro (donde se para la unidad).
func _llenar_casilla(c: Vector2i, rng: RandomNumberGenerator, camino: bool, planas: Array, atras: Array, delante: Array) -> void:
	var centro := Hex.centro(c)
	var t := mapa.terreno_en(c)
	var edificio := mapa.duenos.has(c)
	var poner_alto := func(nombre: String, dx: float, dy: float, esc := 1.0) -> void:
		var pieza := [nombre, Vector2(dx, dy), esc * rng.randf_range(0.85, 1.15), rng.randf() < 0.5]
		(atras if dy < 0.0 else delante).append(pieza)
	var poner_plano := func(nombre: String, radio_x: float, radio_y: float) -> void:
		var p := centro + Vector2(rng.randf_range(-radio_x, radio_x), rng.randf_range(-radio_y, radio_y))
		planas.append([nombre, p, rng.randf_range(0.8, 1.2), rng.randf() < 0.5])
	match t:
		"bosque":
			var n := rng.randi_range(4, 6)
			for i in n:
				var ang := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / n
				poner_alto.call(ARBOLES[rng.randi() % ARBOLES.size()], cos(ang) * rng.randf_range(10, 22), sin(ang) * rng.randf_range(5, 12))
			for i in rng.randi_range(2, 4):
				poner_alto.call(SOTOBOSQUE[rng.randi() % SOTOBOSQUE.size()], rng.randf_range(-24, 24), rng.randf_range(-13, 13))
			for i in rng.randi_range(4, 7):
				poner_plano.call(["hongo1", "hongo2", "trebol1", "pasto2", "pasto1"][rng.randi() % 5], 26, 15)
		"montana":
			poner_alto.call(["pena1", "pena2", "pena3"][rng.randi() % 3], rng.randf_range(-4, 4), rng.randf_range(-3, 0), 0.8)
			for i in rng.randi_range(1, 2):
				poner_alto.call(["roca1", "roca2", "roca3"][rng.randi() % 3], rng.randf_range(-22, 22), rng.randf_range(2, 12))
			for i in rng.randi_range(1, 2):
				poner_alto.call(["pino1", "pino3", "seco1", "seco2", "pino2"][rng.randi() % 5], rng.randf_range(-22, 22), rng.randf_range(-14, -4))
			for i in rng.randi_range(3, 5):
				poner_plano.call(["guijarro1", "guijarro2", "guijarro3", "pasto2"][rng.randi() % 4], 26, 15)
		"agua":
			pass
		_:
			if edificio:
				# Solo detalles en el borde de la plaza.
				for i in rng.randi_range(3, 5):
					var ang := rng.randf() * TAU
					planas.append([SUELO_PASTO[rng.randi() % SUELO_PASTO.size()],
						centro + Vector2(cos(ang) * 26, sin(ang) * 17), rng.randf_range(0.8, 1.2), rng.randf() < 0.5])
				return
			var orilla := false
			for v in Hex.vecinos(c):
				if mapa.en_mapa(v) and mapa.terreno_en(v) == "agua":
					orilla = true
					# juncos hacia el lado del agua
					var hacia := (Hex.centro(v) - centro) * 0.42
					for i in 2:
						planas.append([["pasto3", "pasto4", "planta1"][rng.randi() % 3],
							centro + hacia + Vector2(rng.randf_range(-8, 8), rng.randf_range(-4, 4)), rng.randf_range(0.9, 1.3), rng.randf() < 0.5])
			for i in rng.randi_range(7, 11):
				poner_plano.call(SUELO_PASTO[rng.randi() % SUELO_PASTO.size()], 28, 17)
			if camino:
				for i in rng.randi_range(2, 4):
					poner_plano.call(CAMINO[rng.randi() % CAMINO.size()], 14, 8)
			if not camino and rng.randf() < 0.45:
				poner_alto.call(MATAS[rng.randi() % MATAS.size()], rng.randf_range(-24, 24), rng.randf_range(-14, 14))
			if not camino and not orilla and rng.randf() < 0.14:
				poner_alto.call(ARBOLES[rng.randi() % ARBOLES.size()], rng.randf_range(-20, 20), rng.randf_range(-12, -4))


func _nodo_alto(c: Vector2i, piezas: Array, lado: float) -> Node2D:
	var n := CapaAlta.new()
	n.piezas = piezas
	n.atlas = _atlas_alto
	# Se ordena por altura junto con las unidades: un poco antes o después del centro.
	n.position = Hex.centro(c) + Vector2(0, lado)
	n.desfase = Vector2(0, lado)
	mapa.add_child(n)
	return n


## Vuelve transparentes los árboles que tapan a una unidad: los de su misma casilla que
## están delante y todos los de las casillas de abajo (que crecen hacia arriba).
func actualizar_transparencias() -> void:
	if _altos.is_empty():
		return
	var tapados := {}
	for c in mapa.unidades:
		tapados[[c, 1]] = true
		for v in Hex.vecinos(c):
			if v.y > c.y:
				tapados[[v, 0]] = true
				tapados[[v, 1]] = true
	for c in mapa.duenos:
		tapados[[c, 1]] = true
	for clave in _tapados:
		if not tapados.has(clave):
			_poner_opacidad(clave, 1.0)
	for clave in tapados:
		if not _tapados.has(clave):
			_poner_opacidad(clave, TRANSPARENCIA)
	_tapados = tapados


func _poner_opacidad(clave: Array, a: float) -> void:
	var par = _altos.get(clave[0])
	if par == null or par[clave[1]] == null:
		return
	var n: Node2D = par[clave[1]]
	var tw := n.create_tween()
	tw.tween_property(n, "modulate:a", a, 0.25)


## Pieza del atlas: [nombre, posición, escala, espejo]
static func dibujar_pieza(lienzo: CanvasItem, atlas: Texture2D, nombre: String, pos: Vector2, esc: float, espejo: bool) -> void:
	var info = _indice.get(nombre)
	if info == null:
		return
	var reg: Array = info["region"]
	var ancla := Vector2(info["ancla"][0], info["ancla"][1])
	var tam := Vector2(reg[2], reg[3])
	var e := Arte.ESC * esc
	var dest := Rect2(pos - ancla * e, tam * e)
	if espejo:
		dest = Rect2(Vector2(pos.x + ancla.x * e, dest.position.y), Vector2(-tam.x * e, tam.y * e))
	lienzo.draw_texture_rect_region(atlas, dest, Rect2(reg[0], reg[1], reg[2], reg[3]))


## Detalles planos de un trozo del mapa (siempre debajo de las unidades).
class CapaPlana extends Node2D:
	var piezas: Array = []
	var atlas: Texture2D

	func _draw() -> void:
		for p in piezas:
			Paisaje.dibujar_pieza(self, atlas, p[0], p[1], p[2], p[3])


## Cosas altas de una casilla, dibujadas respecto al centro del nodo.
class CapaAlta extends Node2D:
	var piezas: Array = []
	var atlas: Texture2D
	var desfase := Vector2.ZERO

	func _draw() -> void:
		var orden := piezas.duplicate()
		orden.sort_custom(func(a, b): return a[1].y < b[1].y)
		for p in orden:
			Paisaje.dibujar_pieza(self, atlas, p[0], p[1] - desfase, p[2], p[3])
