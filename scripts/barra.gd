class_name Barra
extends Control
## Barra de estadística para las fichas (vida, ataque, defensa...): se llena con una animación
## y muestra el número encima. "maximo" es el tope de la escala.

var valor := 0.0
var maximo := 1.0
var color := Color(0.4, 0.8, 0.4)
var texto := ""
var _lleno := 0.0
var fuente_tamano := 8


func configurar(v: float, m: float, c: Color, t := "", alto := 10.0, ancho := 130.0) -> void:
	valor = v
	maximo = maxf(m, 0.001)
	color = c
	texto = t if t != "" else "%d / %d" % [int(v), int(m)]
	custom_minimum_size = Vector2(ancho, alto)
	fuente_tamano = int(alto * 0.8)
	_lleno = 0.0
	var tw := create_tween()
	tw.tween_method(func(k: float):
		_lleno = k
		queue_redraw(), 0.0, clampf(valor / maximo, 0.0, 1.0), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.12, 0.08, 0.05, 0.85))
	if _lleno > 0.0:
		var f := Rect2(Vector2(1, 1), Vector2((size.x - 2) * _lleno, size.y - 2))
		draw_rect(f, color)
		# brillo arriba para que se vea con volumen
		draw_rect(Rect2(f.position, Vector2(f.size.x, f.size.y * 0.35)), Color(1, 1, 1, 0.18))
	draw_rect(r, Color(0.95, 0.85, 0.6, 0.9), false, 1.0)
	var fuente := get_theme_default_font()
	var medida := fuente.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, fuente_tamano)
	var pos := Vector2((size.x - medida.x) / 2.0, (size.y + fuente_tamano * 0.75) / 2.0)
	draw_string_outline(fuente, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, fuente_tamano, 2, Color(0, 0, 0, 0.8))
	draw_string(fuente, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, fuente_tamano, Color(1, 1, 0.95))
