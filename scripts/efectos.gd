class_name Efectos
extends RefCounted
## Efectos visuales reutilizables: chispas y explosiones hechas con partículas.
## Se usan en el mapa.


## Chispas pequeñas (impacto de un disparo).
static func chispas(padre: Node, pos: Vector2, cantidad := 10, tamano := 1.0,
		color := Color(1, 0.85, 0.3), subir := false) -> void:
	var p := _particulas(cantidad, 0.6 if subir else 0.35, tamano, color, "star4")
	p.position = pos
	if subir:  # brillitos que suben (curación)
		p.gravity = Vector2(0, -40 * tamano)
		p.spread = 50.0
	p.initial_velocity_min = 30 * tamano
	p.initial_velocity_max = 70 * tamano
	_lanzar(padre, p)


## Explosión: fuego naranja y humo gris.
static func explosion(padre: Node, pos: Vector2, tamano := 1.0) -> void:
	var fuego := _particulas(int(22 * tamano) + 6, 0.55, tamano * 1.6, Color(1, 0.55, 0.15), "flame5")
	fuego.position = pos
	fuego.initial_velocity_min = 15 * tamano
	fuego.initial_velocity_max = 55 * tamano
	fuego.gravity = Vector2(0, -20 * tamano)
	_lanzar(padre, fuego)
	var humo := _particulas(int(12 * tamano) + 4, 0.9, tamano * 2.2, Color(0.45, 0.42, 0.4), "smoke4")
	humo.position = pos
	humo.initial_velocity_min = 5 * tamano
	humo.initial_velocity_max = 25 * tamano
	humo.gravity = Vector2(0, -35 * tamano)
	_lanzar(padre, humo)


## Hongo de humo que sube despacio (bomba nuclear).
static func hongo(padre: Node, pos: Vector2, tamano := 4.0) -> void:
	var humo := _particulas(60, 2.2, tamano * 1.5, Color(0.42, 0.38, 0.36), "smoke4")
	humo.position = pos
	humo.direction = Vector2.UP
	humo.spread = 25.0
	humo.initial_velocity_min = 20.0
	humo.initial_velocity_max = 45.0
	humo.gravity = Vector2(0, -15)
	humo.explosiveness = 0.7
	_lanzar(padre, humo)
	var fuego := _particulas(50, 1.0, tamano, Color(1, 0.6, 0.15), "flame5")
	fuego.position = pos
	fuego.initial_velocity_min = 30.0
	fuego.initial_velocity_max = 90.0
	fuego.gravity = Vector2(0, -30)
	_lanzar(padre, fuego)


## Onda que crece desde un punto (radar).
static func onda(padre: Node, pos: Vector2, radio: float, color: Color, duracion := 1.0) -> void:
	var o := Onda.new()
	o.position = pos
	o.color = color
	o.z_index = 22
	padre.add_child(o)
	var tw := o.create_tween()
	tw.tween_property(o, "radio", radio, duracion)
	tw.parallel().tween_property(o, "modulate:a", 0.0, duracion).set_ease(Tween.EASE_IN)
	tw.tween_callback(o.queue_free)


class Onda extends Node2D:
	var color := Color.GREEN
	var radio := 1.0:
		set(valor):
			radio = valor
			queue_redraw()

	func _draw() -> void:
		draw_arc(Vector2.ZERO, radio, 0, TAU, 48, color, 2.0)
		draw_arc(Vector2.ZERO, radio * 0.92, 0, TAU, 48, Color(color, 0.35), 1.0)


## "textura" es una imagen de arte/efectos/ (Kenney Particle Pack). Las partículas miden
## más o menos lo mismo que antes (cuando eran cuadraditos de "tamano" píxeles).
static func _particulas(cantidad: int, vida: float, tamano: float, color: Color, textura := "") -> CPUParticles2D:
	var p := CPUParticles2D.new()
	var escala := tamano
	if textura != "":
		p.texture = Espectaculo.textura(textura)
		escala *= {"star4": 3.0, "flame5": 3.5, "smoke4": 5.0}.get(textura, 3.0) / p.texture.get_width()
	p.emitting = false
	p.one_shot = true
	p.amount = cantidad
	p.lifetime = vida
	p.explosiveness = 1.0
	p.direction = Vector2.UP
	p.spread = 180.0
	p.gravity = Vector2(0, 120 * tamano)
	p.scale_amount_min = escala
	p.scale_amount_max = escala * 2.0
	var rampa := Gradient.new()
	rampa.set_color(0, color)
	rampa.set_color(1, Color(color, 0.0))
	p.color_ramp = rampa
	p.z_index = 20
	return p


static func _lanzar(padre: Node, p: CPUParticles2D) -> void:
	padre.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
