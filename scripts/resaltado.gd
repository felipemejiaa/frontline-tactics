class_name Resaltado
extends Node2D
## Dibuja las casillas resaltadas (a dónde se puede mover) y el cursor de selección.

const COLOR_MOVER := Color(0.3, 0.6, 1.0, 0.13)
const COLOR_ENEMIGO := Color(1.0, 0.25, 0.25, 0.16)
## Unidades enemigas: naranja = a dónde se mueve, rojo = hasta dónde puede atacar.
const COLOR_MOV_ENEMIGO := Color(1.0, 0.65, 0.2, 0.14)
const COLOR_ZONA_ATAQUE := Color(1.0, 0.15, 0.15, 0.12)
const TILE_CURSOR := Vector2i(7, 3)

var celdas: Array[Vector2i] = []
var color := COLOR_MOVER
var cursor := Vector2i(-1, -1)
## Casillas de enemigos que se pueden atacar (se marcan con un borde rojo).
var ataque: Array[Vector2i] = []
## Numerito sobre cada enemigo atacable con el daño que le harías: celda -> texto.
var etiquetas := {}
## Casillas que una unidad enemiga puede atacar pero a las que no se puede mover.
var zona_ataque: Array[Vector2i] = []


func mostrar(lista: Array[Vector2i], nuevo_color: Color, celda_cursor: Vector2i,
		lista_ataque: Array[Vector2i] = []) -> void:
	celdas = lista
	color = nuevo_color
	cursor = celda_cursor
	ataque = lista_ataque
	queue_redraw()


func limpiar() -> void:
	celdas = []
	ataque = []
	etiquetas = {}
	zona_ataque = []
	cursor = Vector2i(-1, -1)
	queue_redraw()


func _draw() -> void:
	for c in celdas:
		draw_colored_polygon(Hex.poligono(c, 0.95), color)
		_borde(c, 0.95, Color(color.r, color.g, color.b, 0.95), 2.0)
		_borde(c, 0.82, Color(color.r, color.g, color.b, 0.35), 1.0)
	for c in zona_ataque:
		draw_colored_polygon(Hex.poligono(c, 0.95), COLOR_ZONA_ATAQUE)
		_borde(c, 0.9, Color(1, 0.2, 0.2, 0.6), 1.5)
	for c in ataque:
		draw_colored_polygon(Hex.poligono(c, 0.95), Color(1, 0.2, 0.2, 0.16))
		_borde(c, 0.92, Color(1, 0.25, 0.25), 2.5)
	var fuente := ThemeDB.fallback_font
	for c in etiquetas:
		var texto: String = etiquetas[c]
		var ancho := fuente.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		var pos := Hex.centro(c) + Vector2(-ancho / 2.0, -16)
		draw_string_outline(fuente, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 4, Color.BLACK)
		draw_string(fuente, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 0.85, 0.3))
	if cursor.x >= 0:
		var latido := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 180.0)
		_borde(cursor, 1.0 + 0.04 * latido, Color(1, 0.95, 0.4), 2.5)
		queue_redraw()


func _borde(c: Vector2i, escala: float, col: Color, ancho: float) -> void:
	var p := Hex.poligono(c, escala)
	p.append(p[0])
	draw_polyline(p, col, ancho)


func _ready() -> void:
	z_index = 2
