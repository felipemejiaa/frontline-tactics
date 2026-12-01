class_name GeneradorMapa
extends RefCounted
## Crea mapas aleatorios de esquina a esquina: el azul empieza abajo a la izquierda y el
## rojo arriba a la derecha. Solo se genera la mitad de abajo (la del azul) y se copia
## girada media vuelta para el rojo, así ningún bando tiene ventaja y hay que cruzar
## todo el mapa para llegar al enemigo.
##
## El giro es exacto en casillas hexagonales: el alto es 4k+1 (la fila del medio es par)
## y el ancho es impar. En las filas impares la última casilla no tiene pareja y queda
## como montaña.
##
## Para que el mapa quede balanceado (sin zonas vacías ni zonas atiborradas), la mitad se
## divide en una cuadrícula de zonas y en cada zona se pone un grupo de obstáculos y,
## casi siempre, una aldea. Al final revisa que haya camino entre los Centros Urbanos,
## los cuarteles y todas las aldeas; si no lo hay, vuelve a intentar.

## Tamaños: [ancho, alto, zonas_x, zonas_y]
const TAMANOS := {
	"pequeno": [29, 21, 4, 2],
	"mediano": [37, 29, 5, 3],
	"grande": [45, 33, 6, 3],
}
const NOMBRES_TAMANO := {"pequeno": "Pequeño", "mediano": "Mediano", "grande": "Grande"}
## Tamaño por defecto (también el de las pruebas).
const ANCHO := 37
const ALTO := 29

## Unidades con las que arranca cada bando (se ubican cerca de su base).
const EJERCITO_INICIAL := ["infanteria", "caballeria", "catapulta"]

var rng := RandomNumberGenerator.new()
var g: Array = []  # g[y][x] = letra (ver leyenda en game_map.gd)
var ancho := ANCHO
var alto := ALTO
var zonas_x := 5
var zonas_y := 3
var cx := 18   # casilla central (cx, cy)
var cy := 14


## Devuelve {"lineas": Array[String], "unidades": [{tipo, equipo, celda}, ...]}
func generar(semilla: int, tamano := "mediano") -> Dictionary:
	var t: Array = TAMANOS.get(tamano, TAMANOS["mediano"])
	ancho = t[0]
	alto = t[1]
	zonas_x = t[2]
	zonas_y = t[3]
	cx = (ancho - 1) / 2
	cy = (alto - 1) / 2
	rng.seed = semilla
	for intento in 200:
		var resultado := _intentar()
		if not resultado.is_empty():
			return resultado
	# Casi imposible llegar aquí; por si acaso se usa el mapa fijo.
	push_warning("No se pudo generar un mapa, se usa el mapa fijo")
	return {}


## Casilla girada media vuelta alrededor del centro (Vector2i(-1, -1) si no tiene pareja).
static func espejo_de(c: Vector2i, w: int, h: int) -> Vector2i:
	var x := (w - 1 - c.x) if c.y % 2 == 0 else (w - 2 - c.x)
	if x < 0:
		return Vector2i(-1, -1)
	return Vector2i(x, h - 1 - c.y)


func _espejo(c: Vector2i) -> Vector2i:
	return espejo_de(c, ancho, alto)


## ¿La casilla es de la mitad del azul (la de abajo)?
func _en_mitad(c: Vector2i) -> bool:
	if c.x < 0 or c.x >= ancho or c.y < 0 or c.y >= alto:
		return false
	if c.y % 2 == 1 and c.x == ancho - 1:
		return false  # sin pareja: queda como montaña de borde
	return c.y > cy or (c.y == cy and c.x < cx)


func _intentar() -> Dictionary:
	_llenar(".")

	# Agua: un río a lo ancho del medio con vados, o unos lagos.
	var con_rio := rng.randf() < 0.5
	if con_rio:
		_rio()

	# Centro Urbano y cuartel del azul, en la esquina de abajo a la izquierda.
	var hq := Vector2i(rng.randi_range(1, 3), rng.randi_range(alto - 4, alto - 2))
	var base := Vector2i(clampi(hq.x + rng.randi_range(2, 4), 1, cx - 2), clampi(hq.y - rng.randi_range(2, 3), cy + 2, alto - 2))

	# Por zonas: un grupo de obstáculos y casi siempre una aldea.
	var edificios: Array[Vector2i] = [hq, base]
	var ancho_zona := float(ancho) / zonas_x
	var alto_zona := float(alto - 1 - cy) / zonas_y
	var zonas := []
	for zx in zonas_x:
		for zy in zonas_y:
			zonas.append(Rect2i(int(zx * ancho_zona), cy + 1 + int(zy * alto_zona),
				maxi(2, int(ancho_zona)), maxi(2, int(alto_zona))))
	# Barajar con nuestra semilla (shuffle() usaría el azar global y el mapa no se podría repetir).
	for i in range(zonas.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = zonas[i]
		zonas[i] = zonas[j]
		zonas[j] = tmp
	var lagos := 0 if con_rio else rng.randi_range(1, 2)
	for z in zonas:
		var tipo := "~" if lagos > 0 else ("b" if rng.randf() < 0.6 else "m")
		if tipo == "~":
			lagos -= 1
		_manchon(tipo, rng.randi_range(3, 6), z)
		if rng.randf() < 0.35:
			_manchon("b" if tipo == "m" else "m", rng.randi_range(1, 3), z)
	for z in zonas:
		if rng.randf() < 0.75:
			_poner_ciudad(z, edificios)

	_despejar(hq)
	_despejar(base)
	_poner(hq, "H")
	_poner(base, "F")

	# Unidades iniciales del azul: las casillas libres de llanura más cercanas a la base.
	var celdas_azul := _casillas_libres_cerca(base, EJERCITO_INICIAL.size())
	if celdas_azul.size() < EJERCITO_INICIAL.size():
		return {}
	if edificios.size() < 2 + int(zonas.size() * 0.5):  # suficientes aldeas por lado
		return {}

	_espejar()

	if not _todo_conectado(base, celdas_azul):
		return {}

	var unidades := []
	for i in EJERCITO_INICIAL.size():
		var celda: Vector2i = celdas_azul[i]
		unidades.append({"tipo": EJERCITO_INICIAL[i], "equipo": "azul", "celda": celda})
		unidades.append({"tipo": EJERCITO_INICIAL[i], "equipo": "rojo", "celda": _espejo(celda)})

	var lineas: Array[String] = []
	for fila in g:
		lineas.append("".join(fila))
	return {"lineas": lineas, "unidades": unidades}


# ---------------------------------------------------------------- piezas del mapa

func _llenar(letra: String) -> void:
	g = []
	for y in alto:
		var fila := []
		fila.resize(ancho)
		fila.fill(letra)
		g.append(fila)


func _letra(c: Vector2i) -> String:
	return g[c.y][c.x]


func _poner(c: Vector2i, letra: String) -> void:
	g[c.y][c.x] = letra


## Río a lo ancho de la fila del medio (al girar el mapa queda entero), con vados.
func _rio() -> void:
	for x in cx + 1:
		_poner(Vector2i(x, cy), "~")
	var vados := rng.randi_range(2, 3)
	for i in vados:
		var desde := int(float(i) / vados * cx)
		var hasta := int(float(i + 1) / vados * cx) - 1
		_poner(Vector2i(rng.randi_range(desde + 1, maxi(desde + 1, hasta)), cy), ".")
	if rng.randf() < 0.5:
		_poner(Vector2i(cx, cy), ".")   # vado en el centro


## Mancha de terreno dentro de una zona: un "caminante" aleatorio que pinta casillas de llanura.
func _manchon(letra: String, tamano: int, zona: Rect2i) -> void:
	var c := Vector2i(rng.randi_range(zona.position.x, zona.end.x - 1), rng.randi_range(zona.position.y, zona.end.y - 1))
	for i in tamano * 3:
		if _en_mitad(c) and _letra(c) == ".":
			_poner(c, letra)
			tamano -= 1
			if tamano == 0:
				return
		var siguiente: Vector2i = Hex.vecinos(c)[rng.randi_range(0, 5)]
		if zona.has_point(siguiente) and _en_mitad(siguiente):
			c = siguiente


func _poner_ciudad(zona: Rect2i, edificios: Array[Vector2i]) -> void:
	for i in 30:
		var c := Vector2i(rng.randi_range(zona.position.x, zona.end.x - 1), rng.randi_range(zona.position.y, zona.end.y - 1))
		if _en_mitad(c) and c.y > cy and _letra(c) == "." and _lejos_de(c, edificios, 3):
			_poner(c, "c")
			edificios.append(c)
			return


## Deja en llanura la casilla y sus vecinas (para que los edificios no queden encerrados).
func _despejar(centro: Vector2i) -> void:
	for c in Hex.en_radio(centro, 1):
		if _en_mitad(c) and _letra(c) != "c":
			_poner(c, ".")


func _lejos_de(c: Vector2i, otros: Array[Vector2i], minimo: int) -> bool:
	for o in otros:
		if Hex.distancia(o, c) < minimo:
			return false
	return true


func _espejar() -> void:
	var cambio := {"H": "h", "F": "f"}
	for y in alto:
		for x in ancho:
			var c := Vector2i(x, y)
			if y % 2 == 1 and x == ancho - 1:
				g[y][x] = "m"   # sin pareja: montaña de borde
			elif _en_mitad(c):
				var e := _espejo(c)
				g[e.y][e.x] = cambio.get(g[y][x], g[y][x])
	# la casilla central es su propio espejo: si quedó con algo raro, llanura
	if g[cy][cx] in ["H", "F", "h", "f", "c"]:
		g[cy][cx] = "."


func _casillas_libres_cerca(origen: Vector2i, cuantas: int) -> Array[Vector2i]:
	var candidatas: Array[Vector2i] = []
	for y in range(cy + 2, alto):  # en la mitad propia, no pegadas al medio
		for x in ancho:
			var c := Vector2i(x, y)
			if _en_mitad(c) and _letra(c) == "." and c != origen:
				candidatas.append(c)
	candidatas.sort_custom(func(a, b):
		return Hex.distancia(a, origen) < Hex.distancia(b, origen))
	return candidatas.slice(0, cuantas)


# ---------------------------------------------------------------- validación

## Revisa que un caballería (la unidad más limitada) pueda llegar desde la base azul
## a todos los edificios y a todas las casillas de arranque.
func _todo_conectado(base_azul: Vector2i, arranque: Array[Vector2i]) -> bool:
	var costos: Dictionary = Datos.UNIDADES["caballeria"]["costo_terreno"]
	var visitadas := {base_azul: true}
	var cola: Array[Vector2i] = [base_azul]
	while not cola.is_empty():
		var actual: Vector2i = cola.pop_front()
		for v in Hex.vecinos(actual):
			if v.x < 0 or v.y < 0 or v.x >= ancho or v.y >= alto or visitadas.has(v):
				continue
			if costos[GameMap.letra_a_terreno(g[v.y][v.x])] < 0:
				continue
			visitadas[v] = true
			cola.append(v)
	for y in alto:
		for x in ancho:
			var c := Vector2i(x, y)
			if GameMap.letra_a_dueno(g[y][x]) != "" and not visitadas.has(c):
				return false
	for c in arranque:
		if not visitadas.has(c) or not visitadas.has(_espejo(c)):
			return false
	return true
