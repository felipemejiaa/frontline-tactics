class_name Hex
extends RefCounted
## Matemática de la cuadrícula hexagonal (hexágonos con punta hacia arriba, filas impares
## corridas a la derecha). Las casillas se ven en perspectiva 3/4: el eje vertical va
## aplastado por ESC_Y, igual que en las imágenes prerrenderizadas.

const PX := 32.0                 ## píxeles del juego por unidad 3D
const ANCHO := 2.0 * PX          ## ancho de un hexágono (64 px)
const ESC_Y := 0.70710678        ## aplastado vertical de la cámara (45 grados)
const FILA := 1.7320508 * PX * ESC_Y   ## distancia vertical entre filas (~39 px)
const MARGEN_Y := 30.0
const RADIO := 2.0 / 1.7320508   ## del centro a una esquina, en unidades 3D

const PARES := [Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
const IMPARES := [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 1)]


static func vecinos(c: Vector2i) -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	for d in (IMPARES if (c.y & 1) == 1 else PARES):
		lista.append(c + d)
	return lista


static func _a_cubo(c: Vector2i) -> Vector3i:
	var q := c.x - (c.y - (c.y & 1)) / 2
	return Vector3i(q, -q - c.y, c.y)


static func _de_cubo(c: Vector3i) -> Vector2i:
	return Vector2i(c.x + (c.z - (c.z & 1)) / 2, c.z)


## Casillas de una línea recta entre a y b (incluidas las dos), como el trazo de un muro.
static func linea(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	var n := distancia(a, b)
	var ca := _a_cubo(a)
	var cb := _a_cubo(b)
	for i in n + 1:
		var t := 0.0 if n == 0 else float(i) / n
		# se corre un pelito para que los empates no salten de un lado a otro
		var x := lerpf(ca.x + 1e-6, cb.x + 1e-6, t)
		var y := lerpf(ca.y + 2e-6, cb.y + 2e-6, t)
		var z := lerpf(ca.z - 3e-6, cb.z - 3e-6, t)
		var rx := roundf(x)
		var ry := roundf(y)
		var rz := roundf(z)
		var dx := absf(rx - x)
		var dy := absf(ry - y)
		var dz := absf(rz - z)
		if dx > dy and dx > dz:
			rx = -ry - rz
		elif dy > dz:
			ry = -rx - rz
		else:
			rz = -rx - ry
		var c := _de_cubo(Vector3i(int(rx), int(ry), int(rz)))
		if lista.is_empty() or lista[-1] != c:
			lista.append(c)
	return lista


static func distancia(a: Vector2i, b: Vector2i) -> int:
	var ca := _a_cubo(a)
	var cb := _a_cubo(b)
	return maxi(absi(ca.x - cb.x), maxi(absi(ca.y - cb.y), absi(ca.z - cb.z)))


## Todas las casillas a distancia <= radio (sin recortar al tamaño del mapa).
static func en_radio(centro: Vector2i, radio: int) -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	for dy in range(-radio, radio + 1):
		for dx in range(-radio - 1, radio + 2):
			var c := centro + Vector2i(dx, dy)
			if distancia(centro, c) <= radio:
				lista.append(c)
	return lista


## Centro de la casilla en píxeles.
static func centro(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5 * (c.y & 1)) * ANCHO + ANCHO / 2.0, c.y * FILA + MARGEN_Y)


## Casilla que contiene un punto (en píxeles).
static func celda_en(p: Vector2) -> Vector2i:
	var wx := p.x / PX - 1.0
	var wz := (p.y - MARGEN_Y) / (PX * ESC_Y)
	var q := (0.57735027 * wx - wz / 3.0) / RADIO
	var r := (2.0 / 3.0 * wz) / RADIO
	# redondeo cúbico
	var x := q
	var z := r
	var y := -x - z
	var rx := roundf(x)
	var ry := roundf(y)
	var rz := roundf(z)
	var dx := absf(rx - x)
	var dy := absf(ry - y)
	var dz := absf(rz - z)
	if dx > dy and dx > dz:
		rx = -ry - rz
	elif dy > dz:
		ry = -rx - rz
	else:
		rz = -rx - ry
	var fila := int(rz)
	return Vector2i(int(rx) + (fila - (fila & 1)) / 2, fila)


## Esquinas del hexágono (aplastado) de una casilla, escalado respecto a su centro.
static func poligono(c: Vector2i, escala := 1.0) -> PackedVector2Array:
	var puntos := PackedVector2Array()
	var o := centro(c)
	for k in 6:
		var ang := deg_to_rad(30.0 + 60.0 * k)
		puntos.append(o + Vector2(cos(ang) * PX, sin(ang) * PX * ESC_Y) * RADIO * escala)
	return puntos


## Tamaño del mapa en píxeles.
static func tamano_mapa(ancho: int, alto: int) -> Vector2:
	return Vector2((ancho + 0.5) * ANCHO, (alto - 1) * FILA + MARGEN_Y * 2.0)
