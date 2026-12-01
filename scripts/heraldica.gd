class_name Heraldica
extends RefCounted
## Adornos medievales dibujados con código para los menús: estandartes de los reinos,
## la corona de la victoria y las espadas rotas de la derrota.


## Estandarte colgante con el color del reino y un escudo dorado. Se mece suave.
class Estandarte extends Control:
	var color := Color(0.18, 0.36, 0.85)

	func _init(c: Color = Color(0.18, 0.36, 0.85)) -> void:
		color = c
		custom_minimum_size = Vector2(30, 52)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var vaiven := sin(Time.get_ticks_msec() / 600.0 + color.r * 3.0) * 2.0
		var oro := Color(0.95, 0.78, 0.3)
		# barra de la que cuelga
		draw_line(Vector2(0, 2), Vector2(w, 2), Color(0.35, 0.22, 0.1), 3.0)
		draw_circle(Vector2(0, 2), 2.5, oro)
		draw_circle(Vector2(w, 2), 2.5, oro)
		# tela con punta en V
		var tela := PackedVector2Array([Vector2(3, 4), Vector2(w - 3, 4), Vector2(w - 3 + vaiven, h - 10),
			Vector2(w / 2 + vaiven, h), Vector2(3 + vaiven, h - 10)])
		draw_colored_polygon(tela, color)
		tela.append(tela[0])
		draw_polyline(tela, color.darkened(0.45), 1.5)
		# franja y escudito dorado
		draw_line(Vector2(3, 9), Vector2(w - 3, 9), oro, 1.5)
		var c := Vector2(w / 2 + vaiven * 0.5, h * 0.48)
		var escudo := PackedVector2Array([c + Vector2(-6, -7), c + Vector2(6, -7), c + Vector2(6, 1), c + Vector2(0, 8), c + Vector2(-6, 1)])
		draw_colored_polygon(escudo, oro)
		draw_line(c + Vector2(0, -5), c + Vector2(0, 5), color.darkened(0.3), 1.5)
		draw_line(c + Vector2(-4, -1), c + Vector2(4, -1), color.darkened(0.3), 1.5)


## Emblema de la pantalla final: corona dorada (victoria) o espadas rotas (derrota).
class Emblema extends Control:
	var victoria := true

	func _init(gano: bool = true) -> void:
		victoria = gano
		custom_minimum_size = Vector2(0, 40)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var c := Vector2(size.x / 2, size.y / 2 + 2)
		var t := Time.get_ticks_msec() / 1000.0
		if victoria:
			var oro := Color(1, 0.8, 0.25)
			var brillo := 0.5 + 0.5 * sin(t * 3.0)
			# rayos de luz detrás
			for k in 10:
				var a := k * TAU / 10.0 + t * 0.3
				draw_line(c, c + Vector2.from_angle(a) * 24.0, Color(1, 0.9, 0.5, 0.25 + 0.15 * brillo), 2.0)
			var corona := PackedVector2Array([c + Vector2(-16, 9), c + Vector2(-18, -7), c + Vector2(-9, 0),
				c + Vector2(0, -12), c + Vector2(9, 0), c + Vector2(18, -7), c + Vector2(16, 9)])
			draw_colored_polygon(corona, oro)
			corona.append(corona[0])
			draw_polyline(corona, Color(0.55, 0.35, 0.05), 1.5)
			draw_rect(Rect2(c + Vector2(-16, 6), Vector2(32, 4)), oro.darkened(0.2))
			for p in [Vector2(-18, -8), Vector2(0, -13), Vector2(18, -8)]:
				draw_circle(c + p, 2.5, Color(0.9, 0.15, 0.2))
			draw_circle(c + Vector2(0, 2), 2.5, Color(0.2, 0.45, 1.0))
		else:
			var acero := Color(0.72, 0.74, 0.8)
			var mango := Color(0.4, 0.25, 0.12)
			for lado in [-1.0, 1.0]:
				var r := Transform2D(lado * 0.7, c)
				# hoja partida: un trozo pegado al mango y la punta caída aparte
				draw_set_transform_matrix(r)
				draw_rect(Rect2(Vector2(-2, -2), Vector2(4, 12)), acero)
				draw_rect(Rect2(Vector2(-6, 10), Vector2(12, 3)), mango)
				draw_rect(Rect2(Vector2(-1.5, 13), Vector2(3, 7)), mango)
				draw_colored_polygon(PackedVector2Array([Vector2(-2, -6), Vector2(2, -7), Vector2(2, -15), Vector2(0, -19), Vector2(-2, -15)]), acero.darkened(0.15))
			draw_set_transform_matrix(Transform2D())
			# humo que sube
			for k in 3:
				var f := fmod(t * 0.4 + k / 3.0, 1.0)
				draw_circle(c + Vector2(sin(f * 6.0 + k) * 4.0, -f * 18.0), 2.5 + f * 3.0, Color(0.5, 0.5, 0.5, 0.35 * (1.0 - f)))
