class_name Espectaculo
extends RefCounted
## Piezas visuales de los ataques y las habilidades: flechas, bolas de fuego, rocas,
## meteoros, haces de luz, carteles en pantalla y el general de la Marcha forzada.
## Las animaciones completas (cuándo aparece cada cosa) están en main.gd.


static var _texturas := {}


## Imagen de arte/efectos/ (flechas, águila, bola de fuego, explosión, humo...).
static func textura(nombre: String) -> Texture2D:
	if not _texturas.has(nombre):
		_texturas[nombre] = load("res://arte/efectos/%s.png" % nombre)
	return _texturas[nombre]


## Cuadros numerados de una animación: <prefijo>_0.png, <prefijo>_1.png...
static func cuadros(prefijo: String) -> Array[Texture2D]:
	var lista: Array[Texture2D] = []
	var i := 0
	while ResourceLoader.exists("res://arte/efectos/%s_%d.png" % [prefijo, i]):
		lista.append(textura("%s_%d" % [prefijo, i]))
		i += 1
	return lista


## Sprite que pasa sus cuadros solo. Si no se repite, se borra al terminar.
class Animado extends Sprite2D:
	var lista: Array[Texture2D] = []
	var fps := 20.0
	var repetir := true
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		var i := int(_t * fps)
		if i >= lista.size():
			if not repetir:
				queue_free()
				return
			i = i % lista.size()
		texture = lista[i]


static func animado(prefijo: String, fps := 20.0, repetir := true) -> Animado:
	var a := Animado.new()
	a.lista = cuadros(prefijo)
	a.fps = fps
	a.repetir = repetir
	if not a.lista.is_empty():
		a.texture = a.lista[0]
	return a


## Flecha (o virote) que apunta hacia la derecha; se gira con "rotation".
## Es el modelo 3D de la flecha del KayKit visto de lado. Con fuego lleva la punta encendida.
static func flecha(largo := 20.0, clase := "flecha", fuego := false) -> Node2D:
	var n := Node2D.new()
	var s := Sprite2D.new()
	s.texture = textura("virote" if clase == "virote" else "flecha")
	s.scale = Vector2.ONE * (largo + 6.0) / s.texture.get_width()
	n.add_child(s)
	if fuego:
		var llama := animado("bola_fuego", 24.0)
		llama.scale = Vector2.ONE * largo / 95.0
		llama.position = Vector2(largo * 0.38, 0)
		llama.offset = Vector2(-44, 0)
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		llama.material = m
		n.add_child(llama)
	return n


## Llamita que arde un rato donde cayó una flecha de fuego y se apaga.
static func llamita(padre: Node, pos: Vector2, dura := 1.4) -> void:
	var f := Sprite2D.new()
	f.texture = textura("fire1")
	f.modulate = Color(1, 0.55, 0.15, 0.9)
	f.position = pos + Vector2(0, -12)
	f.scale = Vector2(0.2, 0.3)
	f.z_index = 9
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	f.material = m
	padre.add_child(f)
	var tw := f.create_tween()
	tw.tween_property(f, "scale", Vector2(0.26, 0.4), 0.25)
	tw.tween_property(f, "scale", Vector2(0.14, 0.2), dura).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(f, "modulate:a", 0.0, dura)
	tw.tween_callback(f.queue_free)


## Explosión dibujada (Kenney Smoke Particles) con una bocanada de humo que sube.
static func estallido(padre: Node, pos: Vector2, tamano := 1.0, z := 22) -> void:
	var e := animado("explosion", 18.0, false)
	e.position = pos + Vector2(0, -10 * tamano)
	e.scale = Vector2.ONE * 0.45 * tamano
	e.rotation = randf() * TAU
	e.z_index = z
	padre.add_child(e)
	var h := Sprite2D.new()
	h.texture = textura("humo_%d" % (randi() % 4))
	h.modulate = Color(0.35, 0.3, 0.28, 0.0)
	h.position = pos + Vector2(0, -14 * tamano)
	h.scale = Vector2.ONE * 0.5 * tamano
	h.z_index = z - 1
	padre.add_child(h)
	var tw := h.create_tween()
	tw.tween_property(h, "modulate:a", 0.75, 0.25)
	tw.parallel().tween_property(h, "scale", Vector2.ONE * 0.9 * tamano, 1.4)
	tw.parallel().tween_property(h, "position:y", h.position.y - 40 * tamano, 1.4)
	tw.tween_property(h, "modulate:a", 0.0, 0.6)
	tw.tween_callback(h.queue_free)


## Bola brillante que late (bola de fuego del mago, rayo arcano, meteoro encendido).
class Orbe extends Node2D:
	var color := Color(1, 0.5, 0.1)
	var nucleo := Color(1, 1, 0.8)
	var radio := 7.0

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var l := 0.85 + 0.15 * sin(Time.get_ticks_msec() / 35.0)
		draw_circle(Vector2.ZERO, radio * 2.2 * l, Color(color, 0.14))
		draw_circle(Vector2.ZERO, radio * 1.5 * l, Color(color, 0.38))
		draw_circle(Vector2.ZERO, radio, color)
		draw_circle(Vector2(-radio * 0.2, -radio * 0.2), radio * 0.55, nucleo)


static func orbe(color: Color, radio := 7.0, nucleo := Color(1, 1, 0.8)) -> Orbe:
	var o := Orbe.new()
	o.color = color
	o.radio = radio
	o.nucleo = nucleo
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	o.material = m
	return o


## Estela de partículas que queda en el mundo (no se mueve con el proyectil).
static func estela(color: Color, tamano := 1.0, cantidad := 40, vida := 0.4) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = cantidad
	p.lifetime = vida
	p.local_coords = false
	p.spread = 180.0
	p.gravity = Vector2(0, -25)
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 18.0
	p.scale_amount_min = 2.0 * tamano
	p.scale_amount_max = 4.5 * tamano
	var rampa := Gradient.new()
	rampa.set_color(0, Color(1, 0.95, 0.6))
	rampa.add_point(0.25, color)
	rampa.set_color(1, Color(0.3, 0.28, 0.28, 0.0))
	p.color_ramp = rampa
	return p


## Roca irregular (catapulta y meteoros).
static func roca(radio := 6.0, color := Color(0.45, 0.4, 0.36)) -> Polygon2D:
	var r := Polygon2D.new()
	var pts := PackedVector2Array()
	for k in 9:
		pts.append(Vector2.from_angle(TAU * k / 9.0) * radio * randf_range(0.75, 1.1))
	r.polygon = pts
	r.color = color
	var borde := Line2D.new()
	pts.append(pts[0])
	borde.points = pts
	borde.width = maxf(1.0, radio * 0.15)
	borde.default_color = color.darkened(0.45)
	r.add_child(borde)
	return r


## Meteoro: bola de fuego animada (Fireball Effect de Cethiel) que apunta a la derecha;
## quien lo lanza lo gira hacia donde cae. Deja estela de fuego y humo.
static func meteoro(radio := 12.0) -> Node2D:
	var n := Node2D.new()
	var brillo := orbe(Color(1, 0.45, 0.1), radio * 0.9, Color(1, 0.85, 0.4))
	n.add_child(brillo)
	var bola := animado("bola_fuego", 24.0)
	bola.offset = Vector2(-44, 0)
	bola.scale = Vector2.ONE * radio / 22.0
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	bola.material = m
	n.add_child(bola)
	var e := estela(Color(1, 0.4, 0.05), radio / 6.0, 70, 0.6)
	n.add_child(e)
	return n


## Haz de luz que baja del cielo (Bendición). "alto" hacia arriba desde el suelo.
class Haz extends Node2D:
	var ancho := 46.0
	var alto := 700.0
	var color := Color(1, 0.92, 0.55)
	var abierto := 0.0:   # 0 = cerrado, 1 = ancho completo
		set(v):
			abierto = v
			queue_redraw()

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var w := ancho * abierto
		if w <= 0.5:
			return
		var latido := 0.9 + 0.1 * sin(Time.get_ticks_msec() / 90.0)
		for capa in [[1.6, 0.18], [1.0, 0.35], [0.45, 0.7]]:
			var a: float = w * capa[0] / 2.0
			var col: Color = Color(color, capa[1] * latido)
			var arriba := Color(col, 0.0)
			draw_polygon(PackedVector2Array([Vector2(-a * 0.6, -alto), Vector2(a * 0.6, -alto), Vector2(a, 0), Vector2(-a, 0)]),
				PackedColorArray([arriba, arriba, col, col]))
		# resplandor en el suelo
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.4))
		draw_circle(Vector2.ZERO, w * 0.9, Color(color, 0.35 * latido))
		draw_circle(Vector2.ZERO, w * 0.5, Color(1, 1, 0.9, 0.5 * latido))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func haz(ancho := 46.0, color := Color(1, 0.92, 0.55)) -> Haz:
	var h := Haz.new()
	h.ancho = ancho
	h.color = color
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	h.material = m
	return h


## Círculo mágico que gira en el suelo (Curación): dos anillos, una estrella y runas.
class Circulo extends Node2D:
	var color := Color(0.45, 1, 0.55)
	var giro := 0.0

	func _process(delta: float) -> void:
		giro += delta * 1.4
		queue_redraw()

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
		var r := 34.0
		var brillo := 0.8 + 0.2 * sin(giro * 4.0)
		draw_circle(Vector2.ZERO, r, Color(color, 0.18 * brillo))
		draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color(color, 0.95 * brillo), 2.5)
		draw_arc(Vector2.ZERO, r * 0.78, 0, TAU, 48, Color(color, 0.8 * brillo), 1.5)
		draw_arc(Vector2.ZERO, r * 1.12, 0, TAU, 48, Color(color, 0.35 * brillo), 1.0)
		# estrella de seis puntas (dos triángulos) que gira
		for t in 2:
			var pts := PackedVector2Array()
			for k in 4:
				pts.append(Vector2.from_angle(giro + t * PI / 3.0 + k * TAU / 3.0) * r * 0.76)
			draw_polyline(pts, Color(1, 1, 0.8, 0.9 * brillo), 1.5)
		# runas entre los anillos, girando al revés
		for k in 12:
			var a := -giro * 0.7 + k * TAU / 12.0
			var p := Vector2.from_angle(a) * r * 0.89
			var t2 := Vector2.from_angle(a + PI / 2.0) * 3.0
			draw_line(p - t2, p + t2, Color(1, 1, 0.85, 0.9), 1.5)
			draw_circle(p + Vector2.from_angle(a) * 2.0, 1.0, Color(1, 1, 0.85, 0.9))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func circulo_magico(color := Color(0.45, 1, 0.55)) -> Circulo:
	var c := Circulo.new()
	c.color = color
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	c.material = m
	return c


## Águila de verdad (modelo 3D renderizado) batiendo las alas; mira a la derecha.
## Si "sombra" es true sale negra y transparente, para dibujar su sombra en el suelo.
static func aguila(sombra := false) -> Animado:
	var a := animado("aguila", 14.0)
	if sombra:
		a.modulate = Color(0, 0, 0, 0.3)
	return a


## Corte de espada: media luna blanca que se dibuja y se desvanece.
class Corte extends Node2D:
	var avance := 0.0:
		set(v):
			avance = v
			queue_redraw()
	var color := Color(1, 1, 1)

	func _draw() -> void:
		var ini := -2.2
		var fin := lerpf(ini, 0.6, minf(1.0, avance * 1.6))
		var alfa := clampf(1.6 - avance * 1.6, 0.0, 1.0)
		var pasos := 14
		for k in pasos:
			var a0 := lerpf(ini, fin, float(k) / pasos)
			var a1 := lerpf(ini, fin, float(k + 1) / pasos)
			var grosor := 1.0 + 5.0 * float(k) / pasos
			draw_line(Vector2.from_angle(a0) * 18.0, Vector2.from_angle(a1) * 18.0, Color(color, alfa), grosor)


static func corte(color := Color(1, 1, 1)) -> Corte:
	var c := Corte.new()
	c.color = color
	return c


## Cráter oscuro que queda unos segundos en el suelo.
## Cráter de verdad: hueco quemado con tierra levantada alrededor (imagen hecha con
## herramientas, en arte/naturaleza/crater*.png). Queda en el suelo, debajo de las unidades,
## brilla como brasa al principio y se va borrando despacio.
const _CRATERES := ["res://arte/naturaleza/crater1.png", "res://arte/naturaleza/crater2.png", "res://arte/naturaleza/crater3.png"]


static func crater(padre: Node, pos: Vector2, radio := 16.0, dura := 2.5) -> void:
	var c := Sprite2D.new()
	c.texture = load(_CRATERES[randi() % _CRATERES.size()])
	var esc := radio * 2.6 / c.texture.get_width()
	c.scale = Vector2(esc, esc * Hex.ESC_Y)
	c.rotation = 0.0
	c.flip_h = randf() < 0.5
	c.position = pos
	c.z_index = -18   # en el suelo: encima del pasto, debajo de unidades y árboles
	c.modulate = Color(1.9, 1.15, 0.6)   # brasa
	padre.add_child(c)
	var tw := c.create_tween()
	tw.tween_property(c, "modulate", Color.WHITE, 1.2)
	tw.tween_interval(dura * 3.0)
	tw.tween_property(c, "modulate:a", 0.0, 2.5)
	tw.tween_callback(c.queue_free)


## Cartel grande en el centro de la pantalla con el nombre de la habilidad.
static func cartel(padre: Node, texto: String, color: Color, subtitulo := "") -> void:
	var capa := CanvasLayer.new()
	capa.layer = 8
	padre.add_child(capa)
	var vista: Vector2 = padre.get_viewport().get_visible_rect().size
	var banda := ColorRect.new()
	banda.color = Color(0.05, 0.03, 0.02, 0.7)
	banda.size = Vector2(vista.x, 110 if subtitulo != "" else 86)
	banda.position = Vector2(0, vista.y * 0.36)
	banda.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa.add_child(banda)
	for y in [0.0, banda.size.y - 3]:
		var linea := ColorRect.new()
		linea.color = Color(color, 0.9)
		linea.size = Vector2(vista.x, 3)
		linea.position = Vector2(0, y)
		banda.add_child(linea)
	var etiqueta := Label.new()
	etiqueta.text = texto
	etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta.add_theme_font_size_override("font_size", 46)
	etiqueta.add_theme_color_override("font_color", color)
	etiqueta.add_theme_color_override("font_outline_color", Color.BLACK)
	etiqueta.add_theme_constant_override("outline_size", 12)
	etiqueta.size = Vector2(vista.x, 60)
	etiqueta.position = Vector2(0, 12)
	etiqueta.pivot_offset = Vector2(vista.x / 2, 30)
	banda.add_child(etiqueta)
	if subtitulo != "":
		var sub := Label.new()
		sub.text = subtitulo
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.add_theme_font_size_override("font_size", 18)
		sub.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
		sub.add_theme_color_override("font_outline_color", Color.BLACK)
		sub.add_theme_constant_override("outline_size", 6)
		sub.size = Vector2(vista.x, 26)
		sub.position = Vector2(0, 74)
		banda.add_child(sub)
	# entra desde la izquierda, el texto "golpea" y se va desvaneciendo
	banda.position.x = -vista.x
	etiqueta.scale = Vector2(1.6, 1.6)
	var tw := banda.create_tween()
	tw.tween_property(banda, "position:x", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(etiqueta, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.85)
	tw.tween_property(banda, "modulate:a", 0.0, 0.3)
	tw.tween_callback(capa.queue_free)


## Destello de color en toda la pantalla.
static func destello(padre: Node, color: Color, duracion := 0.5) -> void:
	var capa := CanvasLayer.new()
	capa.layer = 7
	padre.add_child(capa)
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = padre.get_viewport().get_visible_rect().size
	capa.add_child(r)
	var tw := r.create_tween()
	tw.tween_property(r, "modulate:a", 0.0, duracion)
	tw.tween_callback(capa.queue_free)


## Rayitas de velocidad detrás de una unidad (Marcha forzada).
static func rayas(padre: Node, pos: Vector2, color := Color(1, 1, 1, 0.8)) -> void:
	for k in 4:
		var l := Line2D.new()
		var y := randf_range(-30, 0)
		l.points = PackedVector2Array([Vector2(-8, y), Vector2(-30 - randf() * 20, y)])
		l.width = 2.0
		l.default_color = color
		l.position = pos
		l.z_index = 21
		padre.add_child(l)
		var tw := l.create_tween()
		tw.tween_property(l, "position:x", pos.x - 25, 0.35)
		tw.parallel().tween_property(l, "modulate:a", 0.0, 0.35)
		tw.tween_callback(l.queue_free)


## El general de la Marcha forzada: aparece en grande con su globo de texto.
## Devuelve la capa para poder sacarlo después con "salir_general".
static func general(padre: Node, cuadros: Array, texto: String) -> CanvasLayer:
	var capa := CanvasLayer.new()
	capa.layer = 8
	padre.add_child(capa)
	var vista: Vector2 = padre.get_viewport().get_visible_rect().size
	var lado := minf(vista.y * 0.85, 560.0)
	var figura := TextureRect.new()
	figura.texture = cuadros[0]
	figura.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	figura.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	figura.size = Vector2(lado, lado)
	figura.position = Vector2(-lado, vista.y - lado * 0.92)
	figura.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa.add_child(figura)
	var anim := figura.create_tween().set_loops()
	for i in cuadros.size():
		anim.tween_callback(func(): figura.texture = cuadros[i])
		anim.tween_interval(0.08)
	# globo de texto
	var globo := PanelContainer.new()
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.98, 0.94, 0.82)
	estilo.border_color = Color(0.25, 0.14, 0.06)
	estilo.set_border_width_all(4)
	estilo.set_corner_radius_all(18)
	estilo.content_margin_left = 22
	estilo.content_margin_right = 22
	estilo.content_margin_top = 12
	estilo.content_margin_bottom = 12
	globo.add_theme_stylebox_override("panel", estilo)
	var etiqueta := Label.new()
	etiqueta.text = texto
	etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta.add_theme_font_size_override("font_size", 28)
	etiqueta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	etiqueta.custom_minimum_size = Vector2(minf(vista.x - lado * 0.62 - 60, 420), 0)
	etiqueta.add_theme_color_override("font_color", Color(0.55, 0.08, 0.04))
	globo.add_child(etiqueta)
	globo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa.add_child(globo)
	globo.position = Vector2(lado * 0.62, vista.y - lado * 0.95)
	globo.scale = Vector2.ZERO
	var colita := Polygon2D.new()
	colita.polygon = PackedVector2Array([Vector2(30, 60), Vector2(-30, 95), Vector2(60, 62)])
	colita.color = Color(0.98, 0.94, 0.82)
	globo.add_child(colita)
	globo.move_child(colita, 0)
	capa.set_meta("figura", figura)
	capa.set_meta("globo", globo)
	var tw := figura.create_tween()
	tw.tween_property(figura, "position:x", -lado * 0.18, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): globo.pivot_offset = Vector2(0, globo.size.y))
	tw.tween_property(globo, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# el globo tiembla de lo fuerte que grita
	tw.tween_method(func(k: float): globo.rotation = sin(k * 40.0) * 0.04 * (1.0 - k), 0.0, 1.0, 0.8)
	return capa


static func salir_general(capa: CanvasLayer) -> void:
	if not is_instance_valid(capa):
		return
	var figura: Control = capa.get_meta("figura")
	var globo: Control = capa.get_meta("globo")
	var tw := figura.create_tween()
	tw.tween_property(globo, "modulate:a", 0.0, 0.15)
	tw.tween_property(figura, "position:x", -figura.size.x, 0.25).set_ease(Tween.EASE_IN)
	tw.tween_callback(capa.queue_free)
