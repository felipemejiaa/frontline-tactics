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


static func _aditivo() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


## Sprite de arte/efectos/ que aparece, crece (o se achica), gira y se desvanece solo.
## "achatar" aplasta en vertical para que quede acostado en el suelo.
static func efimero(padre: Node, nombre: String, pos: Vector2, escala0: float, escala1: float, color: Color,
		dura := 0.6, z := 22, giro := 0.0, aditivo := true, achatar := 1.0) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = textura(nombre)
	sp.position = pos
	sp.modulate = color
	sp.z_index = z
	sp.scale = Vector2(escala0, escala0 * achatar)
	sp.rotation = randf() * TAU if giro != 0.0 else 0.0
	if aditivo:
		sp.material = _aditivo()
	padre.add_child(sp)
	var tw := sp.create_tween().set_parallel()
	tw.tween_property(sp, "scale", Vector2(escala1, escala1 * achatar), dura).set_ease(Tween.EASE_OUT)
	tw.tween_property(sp, "modulate:a", 0.0, dura).set_ease(Tween.EASE_IN)
	if giro != 0.0:
		tw.tween_property(sp, "rotation", sp.rotation + giro, dura)
	tw.chain().tween_callback(sp.queue_free)
	return sp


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
		var brillo := Espectaculo.textura("circle5")
		var estrella := Espectaculo.textura("magic5")
		for capa in [[4.6, 0.35], [2.8, 0.7]]:
			var r: float = radio * capa[0] * l
			draw_texture_rect(brillo, Rect2(-r, -r, r * 2, r * 2), false, Color(color, capa[1]))
		var e := radio * 2.6 * l
		draw_set_transform(Vector2.ZERO, Time.get_ticks_msec() / 300.0, Vector2.ONE)
		draw_texture_rect(estrella, Rect2(-e, -e, e * 2, e * 2), false, nucleo)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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
	p.texture = textura("circle5")
	p.amount = cantidad
	p.lifetime = vida
	p.local_coords = false
	p.spread = 180.0
	p.gravity = Vector2(0, -25)
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 18.0
	p.scale_amount_min = 2.0 * tamano * 3.0 / 32.0
	p.scale_amount_max = 4.5 * tamano * 3.0 / 32.0
	var rampa := Gradient.new()
	rampa.set_color(0, Color(1, 0.95, 0.6))
	rampa.add_point(0.25, color)
	rampa.set_color(1, Color(0.3, 0.28, 0.28, 0.0))
	p.color_ramp = rampa
	return p


## Roca de verdad (Rock_Medium del Nature MegaKit renderizada girando).
static func roca(radio := 6.0, color := Color(0.8, 0.72, 0.62)) -> Animado:
	var r := animado("roca", 14.0)
	r.scale = Vector2.ONE * radio * 2.4 / 64.0
	r.modulate = color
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


## Columna de luz que sube del suelo (Curación): rayos de luz (Kenney) que laten.
class Haz extends Node2D:
	var ancho := 46.0
	var alto := 170.0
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
		var t := Time.get_ticks_msec() / 1000.0
		var rayo := Espectaculo.textura("trace6")
		var brillo := Espectaculo.textura("circle5")
		# un cuerpo de luz suave que envuelve a la unidad y rayos que suben por dentro
		draw_texture_rect(brillo, Rect2(-w, -alto * 0.75, w * 2.0, alto * 0.85), false, Color(color, 0.45))
		for k in 5:
			var dx := sin(t * 3.0 + k * 1.7) * w * 0.35
			var a := 0.45 + 0.3 * sin(t * 7.0 + k)
			draw_texture_rect(rayo, Rect2(dx - w * 0.6, -alto, w * 1.2, alto * 1.1), false, Color(color.lightened(0.3), a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.4))
		var r := w * 1.6
		draw_texture_rect(brillo, Rect2(-r, -r, r * 2, r * 2), false, Color(color, 0.8))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func haz(ancho := 46.0, color := Color(1, 0.92, 0.55)) -> Haz:
	var h := Haz.new()
	h.ancho = ancho
	h.color = color
	h.material = _aditivo()
	return h


## Círculo mágico que gira acostado en el suelo (Curación): runas y anillo de luz de Kenney.
class Circulo extends Node2D:
	var color := Color(0.45, 1, 0.55)

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var t := Time.get_ticks_msec() / 1000.0
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.42))
		var r := 46.0
		draw_texture_rect(Espectaculo.textura("light3"), Rect2(-r, -r, r * 2, r * 2), false, Color(color, 0.8))
		draw_set_transform_matrix(Transform2D(0.0, Vector2(1.0, 0.42), 0.0, Vector2.ZERO) * Transform2D(t * 1.2, Vector2.ZERO))
		var r2 := 40.0
		draw_texture_rect(Espectaculo.textura("magic2"), Rect2(-r2, -r2, r2 * 2, r2 * 2), false, Color(1, 1, 0.85, 0.95))
		draw_set_transform_matrix(Transform2D(0.0, Vector2(1.0, 0.42), 0.0, Vector2.ZERO) * Transform2D(-t * 0.7, Vector2.ZERO))
		draw_texture_rect(Espectaculo.textura("magic2"), Rect2(-r2 * 0.6, -r2 * 0.6, r2 * 1.2, r2 * 1.2), false, Color(color, 0.9))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func circulo_magico(color := Color(0.45, 1, 0.55)) -> Circulo:
	var c := Circulo.new()
	c.color = color
	c.material = _aditivo()
	return c


## Águila de verdad (modelo 3D renderizado) batiendo las alas; mira a la derecha.
## Si "sombra" es true sale negra y transparente, para dibujar su sombra en el suelo.
static func aguila(sombra := false) -> Animado:
	var a := animado("aguila", 14.0)
	if sombra:
		a.modulate = Color(0, 0, 0, 0.3)
	return a


## Corte de espada: el "slash" de Kenney que pasa barriendo y se desvanece.
class Corte extends Sprite2D:
	var avance := 0.0:
		set(v):
			avance = v
			scale = Vector2.ONE * lerpf(0.25, 0.5, minf(1.0, avance * 1.5))
			rotation = rotacion_base + lerpf(-0.9, 0.5, avance)
			modulate.a = clampf(1.6 - avance * 1.6, 0.0, 1.0)
	var rotacion_base := 0.0


static func corte(color := Color(1, 1, 1)) -> Corte:
	var c := Corte.new()
	c.texture = textura(["slash3", "slash4"].pick_random())
	c.modulate = color
	c.material = _aditivo()
	c.avance = 0.0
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


## Polvo y rastros de velocidad detrás de una unidad (Marcha forzada).
static func rayas(padre: Node, pos: Vector2, color := Color(1, 1, 1, 0.8)) -> void:
	efimero(padre, "dirt2", pos + Vector2(-6, 4), 0.25, 0.55, Color(0.75, 0.65, 0.5, 0.8), 0.6, 9, 0.0, false, 0.5)
	for k in 3:
		var r := efimero(padre, "trace6", pos + Vector2(-18 - k * 6, randf_range(-26, -4)), 0.35, 0.2, color, 0.35, 21)
		r.rotation = PI / 2
		var tw := r.create_tween()
		tw.tween_property(r, "position:x", r.position.x - 25, 0.35)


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


## Cúpula mágica del mago: media burbuja translúcida que lo cubre, brilla con el golpe y se apaga.
class Cupula extends Node2D:
	var radio := 26.0
	var color := Color(0.55, 0.8, 1.0)
	var brillo := 1.0

	func _draw() -> void:
		var puntos := PackedVector2Array()
		var n := 28
		for i in n + 1:
			var a := PI + PI * i / n   # de izquierda a derecha por arriba
			puntos.append(Vector2(cos(a) * radio, sin(a) * radio * 1.25))
		var relleno := puntos.duplicate()
		for i in range(n, -1, -1):   # base achatada (el suelo en perspectiva)
			var a := PI * i / n
			relleno.append(Vector2(cos(a) * radio, sin(a) * radio * 0.35))
		draw_colored_polygon(relleno, Color(color, 0.28 * minf(brillo, 1.3)))
		draw_polyline(puntos, Color(color.lightened(0.4), 0.9 * brillo), 2.0, true)
		# reflejo
		draw_arc(Vector2(-radio * 0.25, -radio * 0.75), radio * 0.35, PI * 1.1, PI * 1.5, 10, Color(1, 1, 1, 0.6 * brillo), 2.0, true)


static func cupula(padre: Node, pos: Vector2, radio := 26.0, color := Color(0.55, 0.8, 1.0), dura := 0.9) -> Cupula:
	var c := Cupula.new()
	c.radio = radio
	c.color = color
	c.position = pos
	c.z_index = 21
	c.scale = Vector2(0.2, 0.2)
	padre.add_child(c)
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(k: float):
		c.brillo = 1.0 + 0.8 * sin(k * PI)
		c.queue_redraw(), 0.0, 1.0, 0.25)
	tw.tween_interval(maxf(0.0, dura - 0.6))
	tw.tween_method(func(k: float):
		c.brillo = 1.0 - k
		c.queue_redraw(), 0.0, 1.0, 0.2)
	tw.tween_callback(c.queue_free)
	return c


## ---------------- Estados alterados (quemado, envenenado, electrocutado...) ----------------
## Al quedar con un efecto, encima de la unidad salta su ícono con un destello, el nombre del
## estado sube y se desvanece y salen partículas del color del efecto (como en Dark Souls).
const ESTADOS := {
	"quemado": {"texto": "¡QUEMADO!", "color": Color(1.0, 0.55, 0.15), "icono": "flame6", "particula": "flame5",
		"subir": true},
	"envenenado": {"texto": "¡ENVENENADO!", "color": Color(0.55, 0.95, 0.3), "icono": "twirl2", "particula": "circle5",
		"subir": true},
	"electrocutado": {"texto": "¡ELECTROCUTADO!", "color": Color(0.6, 0.85, 1.0), "icono": "spark2", "particula": "star4",
		"subir": false},
}


## Tamaño en píxeles de pantalla → escala para un sprite de arte/efectos/.
static func _escala_para(nombre: String, pixeles: float) -> float:
	return pixeles / float(textura(nombre).get_width())


static func estado(padre: Node, pos: Vector2, tipo: String) -> void:
	if not ESTADOS.has(tipo):
		return
	var e: Dictionary = ESTADOS[tipo]
	var color: Color = e["color"]
	var cabeza := pos + Vector2(0, -34)
	# 1. destello redondo detrás del ícono
	efimero(padre, "light3", cabeza, _escala_para("light3", 10.0), _escala_para("light3", 40.0), color, 0.5, 30)
	# 2. el ícono salta (crece de más y vuelve), late y se va
	var icono := Sprite2D.new()
	icono.texture = textura(e["icono"])
	icono.modulate = color.lightened(0.35)
	icono.material = _aditivo()
	# copia sin brillo detrás, para que el ícono se lea también sobre el pasto claro
	var sombra := Sprite2D.new()
	sombra.texture = icono.texture
	sombra.modulate = Color(color.darkened(0.5), 0.9)
	sombra.scale = Vector2.ONE * 1.12
	sombra.show_behind_parent = true
	icono.add_child(sombra)
	icono.position = cabeza
	icono.z_index = 31
	var base := _escala_para(e["icono"], 30.0)
	icono.scale = Vector2.ZERO
	padre.add_child(icono)
	var tw := icono.create_tween()
	tw.tween_property(icono, "scale", Vector2.ONE * base * 1.4, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(icono, "scale", Vector2.ONE * base, 0.12)
	tw.tween_property(icono, "scale", Vector2.ONE * base * 1.12, 0.18)
	tw.tween_property(icono, "scale", Vector2.ONE * base, 0.18)
	tw.tween_interval(0.35)
	tw.tween_property(icono, "modulate:a", 0.0, 0.3)
	tw.tween_callback(icono.queue_free)
	# 3. el nombre del estado sube y se desvanece
	var letrero := Label.new()
	letrero.text = e["texto"]
	letrero.add_theme_font_size_override("font_size", 9)
	letrero.add_theme_color_override("font_color", color.lightened(0.25))
	letrero.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.02))
	letrero.add_theme_constant_override("outline_size", 4)
	letrero.z_index = 32
	padre.add_child(letrero)
	letrero.reset_size()
	letrero.position = cabeza + Vector2(-letrero.size.x / 2.0, -30)
	letrero.modulate.a = 0.0
	var tl := letrero.create_tween()
	tl.tween_property(letrero, "modulate:a", 1.0, 0.12)
	tl.parallel().tween_property(letrero, "position:y", letrero.position.y - 8, 0.9).set_ease(Tween.EASE_OUT)
	tl.tween_property(letrero, "modulate:a", 0.0, 0.3)
	tl.tween_callback(letrero.queue_free)
	# 4. partículas del color del efecto alrededor del cuerpo
	if e["subir"]:
		Efectos.chispas(padre, pos + Vector2(0, -12), 14, 1.6, color, true)
	else:
		for i in 3:   # chispazos que saltan alrededor
			var p := pos + Vector2(randf_range(-12, 12), randf_range(-30, -6))
			efimero(padre, "trace6", p, _escala_para("trace6", 8.0), _escala_para("trace6", 26.0), color, 0.25 + i * 0.08, 30, PI)
