class_name Unidad
extends Sprite2D
## Una unidad del juego. Guarda su estado y sabe animarse al moverse.

const MAX_RANGO := 3

var tipo := "infanteria"   # ver Datos.UNIDADES
var equipo := "azul"       # "azul" (jugador) o "rojo" (máquina)
var celda := Vector2i.ZERO
var vida := 10:
	set(valor):
		vida = valor
		queue_redraw()  # para actualizar el número de vida
var ya_se_movio := false
var ya_ataco := false
## Veteranía: sube 1 cada vez que destruye una unidad enemiga (máximo 3). Cada rango pega +10 %.
var rango := 0:
	set(valor):
		rango = clampi(valor, 0, MAX_RANGO)
		queue_redraw()
## Movimiento extra de este turno (habilidad Marcha forzada).
var bono_mov := 0
## Edad en la que se compró (1 a 3): decide su aspecto, su fuerza y su resistencia.
var edad := 1:
	set(valor):
		var llena: bool = vida >= datos()["vida_max"]
		edad = clampi(valor, 1, Datos.EDAD_MAX)
		if llena:
			vida = datos()["vida_max"]   # cada edad tiene su propia vida máxima
		if is_node_ready():
			_poner_cuadro()
## Dónde empezó su turno (para la Carga: cuántas casillas avanzó antes de atacar).
var celda_inicio := Vector2i(-1, -1)
## Turnos que le quedan ardiendo (habilidad Fuego): pierde 1 de vida al empezar cada uno.
var ardiendo := 0:
	set(valor):
		ardiendo = maxi(0, valor)
		queue_redraw()
## Turnos que le quedan envenenada: pierde 1 de vida al empezar cada uno (puede morir).
var envenenado := 0:
	set(valor):
		envenenado = maxi(0, valor)
		queue_redraw()
## Electrocutada (Rayo celestial): no contraataca hasta su próximo turno, y en ese turno se mueve menos.
var electrocutado := false:
	set(valor):
		electrocutado = valor
		queue_redraw()
## Defensa extra temporal (Muralla, Blindaje) y parálisis (Parálisis).
var bono_def := 0
var paralizada := false
## Halo que late: "con esta unidad todavía puedes hacer algo".
var halo := false:
	set(valor):
		if halo != valor:
			halo = valor
			queue_redraw()


var _esc := Arte.ESC
var _sobre: Node2D
var _con_estados := false
var _destellando := false
var _furia_dibujada := false
## Variante de dibujo (por si alguna unidad tiene dibujos alternativos).
var variante := ""
## Muro: direcciones (0 a 5, de a 60 grados) hacia donde sale un tramo de muro.
## Las calcula GameMap según los muros vecinos del mismo reino, para que se unan.
var conexiones: Array[int] = []:
	set(v):
		conexiones = v
		queue_redraw()


func _ready() -> void:
	vida = datos()["vida_max"]
	if celda_inicio == Vector2i(-1, -1):
		celda_inicio = celda
	centered = false
	offset = -Arte.ANCLA_UNIDAD
	_esc = Arte.escala_de(tipo)
	scale = Vector2.ONE * _esc
	var sombra := Ambiente.sombra_unidad(0.18 if es_aerea() else 0.38)
	# La sombra va en el suelo, justo bajo los pies: el origen del sprite ya es el punto de apoyo
	# (el "offset" solo mueve el dibujo, no a los hijos). Se compensa la escala del sprite.
	sombra.scale = sombra.scale / _esc
	# capa por encima del dibujo de la unidad para los estados (llamas, burbujas, chispazos)
	_sobre = Node2D.new()
	_sobre.draw.connect(_dibujar_estados)
	add_child(_sobre)
	sombra.position = Vector2(0, 2.0 / _esc)
	add_child(sombra)
	mirar_hacia(Vector2(1, 1) if equipo == "azul" else Vector2(-1, 1))
	_poner_cuadro()


## Animación actual (idle, walk, attack, hit, death) y su avance.
var anim := "idle"
## Hacia dónde mira: de espaldas (hacia arriba en pantalla) o de frente, y si va a la derecha.
var de_espaldas := false
var _tiempo := 0.0
var _terminada := false
signal anim_terminada

const FPS := 11.0


func _poner_cuadro() -> void:
	if tipo == "muro":
		texture = null   # el muro se arma con piezas en _draw (poste + tramos)
		queue_redraw()
		return
	var lista := Arte.cuadros(tipo, equipo, anim, de_espaldas, edad, variante)
	var i := int(_tiempo * FPS)
	if Arte.ANIMACIONES[anim][1]:
		i = i % lista.size()
	else:
		i = mini(i, lista.size() - 1)
	texture = lista[i]


## Gira la unidad hacia una dirección (en píxeles del mapa).
## Los dibujos sin espejo miran a la izquierda (de frente) o a la derecha (de espaldas).
func mirar_hacia(dir: Vector2) -> void:
	if dir.length() < 1.0 or tipo == "muro":
		return  # el muro no se voltea: su orientación ya está pensada para unirse con los otros
	if dir.y < -5.0:
		de_espaldas = true
	elif dir.y > 5.0 or absf(dir.y) <= 5.0:
		de_espaldas = false
	if absf(dir.x) > 1.0:
		flip_h = dir.x > 0.0 if not de_espaldas else dir.x < 0.0
	if is_inside_tree():
		_poner_cuadro()


## Cambia de animación. Las que no se repiten vuelven solas a "idle" (menos "death").
func reproducir(nombre: String) -> void:
	anim = nombre
	_tiempo = 0.0
	_terminada = false
	_poner_cuadro()


## Reproduce una animación y espera a que acabe. Usar con: await unidad.animar("attack")
func animar(nombre: String) -> void:
	reproducir(nombre)
	await anim_terminada


func datos() -> Dictionary:
	return Datos.ficha(tipo, edad)


## ¿Tiene esta habilidad (volar, carga, escudo...)? Ver Datos.HABILIDADES_UNIDAD.
func tiene(habilidad: String) -> bool:
	return habilidad in datos()["habilidades"]


func movimiento() -> int:
	return datos()["movimiento"] + bono_mov if datos()["movimiento"] > 0 else 0


func es_aerea() -> bool:
	return datos().get("aerea", false)


func nombre_con_rango() -> String:
	return Datos.nombre_unidad(tipo, edad) + (" " + "★".repeat(rango) if rango > 0 else "")


## Segundos que tarda cada tipo en cruzar una casilla (a pie más lento, a caballo más rápido).
const SEGUNDOS_POR_CASILLA := {"infanteria": 0.42, "arquero": 0.4, "caballeria": 0.3, "catapulta": 0.46,
	"dragon": 0.34}
## Cuánto rebota al dar cada paso (en píxeles): los que vuelan planean sin rebotar.
const REBOTE := {"infanteria": 2.5, "arquero": 2.5, "caballeria": 3.5, "catapulta": 1.5, "dragon": 0.0}
## La prueba automática pone esto en false para no esperar.
static var animar_pasos := true


## Anima la unidad pasando por cada punto, paso a paso, con un pequeño rebote y polvo
## en cada casilla (para que no parezca que flota). Usar con: await unidad.recorrer(puntos)
func recorrer(puntos: Array[Vector2]) -> void:
	if puntos.is_empty():
		return
	reproducir("walk")
	var dur: float = SEGUNDOS_POR_CASILLA.get(tipo, 0.4) if animar_pasos else 0.02
	var rebote: float = REBOTE.get(tipo, 2.0)
	var tween := create_tween()
	var anterior := position
	for p in puntos:
		var desde := anterior
		var hasta := p
		tween.tween_callback(mirar_hacia.bind(hasta - desde))
		tween.tween_callback(Sonido.reproducir.bind("paso", -6.0))
		# dos saltitos por casilla (dos pasos), el último aterriza justo en el centro
		tween.tween_method(func(k: float):
			position = desde.lerp(hasta, k) + Vector2(0, -absf(sin(k * TAU)) * rebote), 0.0, 1.0, dur)
		if rebote > 0.0:
			tween.tween_callback(func():
				if is_inside_tree() and animar_pasos:
					Efectos.chispas(get_parent(), position + Vector2(0, 4), 4, 0.7, Color(0.75, 0.68, 0.52)))
		anterior = hasta
	await tween.finished
	position = anterior
	if anim == "walk":
		reproducir("idle")


## Dibuja la vida (como en Advanced Wars) solo cuando la unidad está herida,
## y unas rayitas doradas arriba según su veteranía.
func _process(delta: float) -> void:
	_tiempo += delta
	_poner_cuadro()
	if not Arte.ANIMACIONES[anim][1] and not _terminada:
		if int(_tiempo * FPS) >= Arte.ANIMACIONES[anim][0]:
			_terminada = true
			anim_terminada.emit()
			if anim != "death":
				reproducir("idle")
	if tipo == "muro" and anim in ["hit", "death"]:
		queue_redraw()
	var con_furia := _con_furia()
	if ardiendo > 0 or envenenado > 0 or electrocutado:
		queue_redraw()
		if _sobre != null:
			_sobre.queue_redraw()
			_con_estados = true
	elif _con_estados:
		_con_estados = false   # se le pasó: borrar lo que quedó dibujado
		_sobre.queue_redraw()
	if envenenado > 0 and not halo and not _destellando:
		self_modulate = Color(0.8, 1.0, 0.7)   # tinte verde mientras esté envenenada
	if con_furia or _furia_dibujada:
		_furia_dibujada = con_furia
		queue_redraw()
	if halo and not _destellando:
		queue_redraw()
		# la unidad misma brilla un poco (late con el halo)
		var l := 1.12 + 0.13 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0))
		self_modulate = Color(l, l, l * 0.92)
	elif not _destellando and self_modulate != Color.WHITE:
		self_modulate = Color.WHITE


## Orden de dibujo de los tramos: primero los que van hacia atrás (arriba en pantalla) y
## los de los lados, luego el poste y al final los que van hacia adelante.
const TRAMOS_ATRAS := [3, 4, 5, 0]
const TRAMOS_ADELANTE := [1, 2]


func _dibujar_muro() -> void:
	var e := clampi(edad, 1, 3)
	var desplazar := Vector2.ZERO
	if anim == "hit" and _tiempo < 0.35:
		desplazar.x = sin(_tiempo * 60.0) * 6.0
	elif anim == "death":
		desplazar.y = minf(_tiempo, 0.7) * 60.0   # se hunde mientras se desvanece
	draw_set_transform(desplazar, 0.0, Vector2.ONE)
	for k in TRAMOS_ATRAS:
		if k in conexiones:
			draw_texture(Arte.pieza_muro("seg%d_%d" % [e, k]), -Arte.ANCLA_UNIDAD)
	draw_texture(Arte.pieza_muro("poste%d_%s" % [e, equipo]), -Arte.ANCLA_UNIDAD)
	for k in TRAMOS_ADELANTE:
		if k in conexiones:
			draw_texture(Arte.pieza_muro("seg%d_%d" % [e, k]), -Arte.ANCLA_UNIDAD)


## ¿Su reino usó el Grito de guerra este turno?
func _con_furia() -> bool:
	var m := get_parent() as GameMap
	return m != null and m.furia.get(equipo, false) and vida > 0 and tipo not in ["muro", "maravilla", "torre"]


## Aura roja del Grito de guerra: un resplandor que late en los pies y llamitas que suben.
func _dibujar_furia() -> void:
	# resplandor rojo en el suelo y llamas rojas (Kenney Particle Pack) que suben alrededor
	var t := Time.get_ticks_msec() / 1000.0
	var latido := 0.5 + 0.5 * sin(t * 6.0)
	var brillo := Espectaculo.textura("circle5")
	var llama := Espectaculo.textura("flame6")
	draw_set_transform(Vector2(0, 2) / _esc, 0.0, Vector2(1.0, 0.45) / _esc)
	var r := 26.0 + latido * 3.0
	draw_texture_rect(brillo, Rect2(-r, -r, r * 2, r * 2), false, Color(1, 0.15, 0.05, 0.55))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / _esc)
	for k in 6:
		var fase := fmod(t * 0.9 + k * 0.167, 1.0)
		var ang := k * TAU / 6.0 + t * 0.8
		var pos := Vector2(cos(ang) * 13.0, sin(ang) * 5.0 + 2.0 - fase * 26.0)
		var tam := 14.0 * (1.0 - fase * 0.6)
		draw_texture_rect(llama, Rect2(pos.x - tam * 0.5, pos.y - tam, tam, tam * 1.3), false,
			Color(1, 0.3 + 0.3 * (1.0 - fase), 0.1, (1.0 - fase) * 0.8))


## Dibuja los estados encima de la unidad (en la capa _sobre).
func _dibujar_estados() -> void:
	_sobre.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / _esc)
	if ardiendo > 0:
		_dibujar_llamas(_sobre)
	if envenenado > 0:
		_dibujar_veneno(_sobre)
	if electrocutado:
		_dibujar_chispazos(_sobre)


## Quemado: rodeado de llamas que bailan (dibujadas a mano: tres capas, rojo, naranja y amarillo).
func _dibujar_llamas(c: CanvasItem) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for k in 7:
		var ang := k * TAU / 7.0 + t * 0.6
		var delante := sin(ang) > -0.2
		if not delante:
			continue   # las de atrás las tapa el cuerpo
		var base := Vector2(cos(ang) * 15.0, sin(ang) * 6.0 + 3.0)
		var alto := 13.0 + 5.0 * sin(t * 7.0 + k * 1.7) + (5.0 if abs(cos(ang)) > 0.7 else 0.0)
		var ancho := 4.5 + 1.0 * sin(t * 9.0 + k)
		var meneo := sin(t * 8.0 + k * 2.1) * 2.0
		_llama(c, base, alto, ancho, meneo, Color(0.9, 0.2, 0.05, 0.55))
		_llama(c, base + Vector2(0, -1), alto * 0.72, ancho * 0.7, meneo * 0.8, Color(1.0, 0.55, 0.1, 0.7))
		_llama(c, base + Vector2(0, -2), alto * 0.42, ancho * 0.42, meneo * 0.6, Color(1.0, 0.92, 0.45, 0.85))
	# chispitas que suben
	for k in 4:
		var fase := fmod(t * 0.9 + k * 0.25, 1.0)
		var x := sin(k * 3.1 + t) * 12.0
		c.draw_circle(Vector2(x, -6.0 - fase * 48.0), 1.3, Color(1, 0.8, 0.3, 1.0 - fase))


## Una llama: gota con la punta arriba que se mece.
func _llama(c: CanvasItem, base: Vector2, alto: float, ancho: float, meneo: float, color: Color) -> void:
	var p := PackedVector2Array()
	var n := 10
	for i in n + 1:   # media vuelta abajo (la base redonda)
		var a := PI * i / n
		p.append(base + Vector2(cos(a) * ancho, sin(a) * ancho * 0.5))
	# lado izquierdo subiendo a la punta y bajando por el derecho
	p.append(base + Vector2(-ancho * 0.9 + meneo * 0.3, -alto * 0.35))
	p.append(base + Vector2(-ancho * 0.45 + meneo * 0.7, -alto * 0.7))
	p.append(base + Vector2(meneo, -alto))
	p.append(base + Vector2(ancho * 0.45 + meneo * 0.7, -alto * 0.65))
	p.append(base + Vector2(ancho * 0.9 + meneo * 0.3, -alto * 0.3))
	c.draw_colored_polygon(p, color)


## Envenenado: brillo verde en el suelo y burbujas moradas que suben y revientan.
func _dibujar_veneno(c: CanvasItem) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for k in 6:
		var fase := fmod(t * 0.7 + k * 0.167, 1.0)
		var x := sin(k * 2.3 + t * 2.0) * 10.0
		var pos := Vector2(x, -4.0 - fase * 40.0)
		var radio := 1.5 + 2.5 * fase
		var a := 0.85 if fase < 0.85 else (1.0 - fase) / 0.15 * 0.85   # revienta arriba
		c.draw_circle(pos, radio, Color(0.65, 0.3, 0.9, a * 0.5))
		c.draw_arc(pos, radio, 0.0, TAU, 12, Color(0.8, 0.5, 1.0, a), 1.0)
		c.draw_circle(pos + Vector2(-radio * 0.35, -radio * 0.35), radio * 0.25, Color(1, 1, 1, a * 0.7))


## Electrocutado: chispazos azules que saltan alrededor del cuerpo.
func _dibujar_chispazos(c: CanvasItem) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var paso := int(t * 12.0)
	for k in 3:
		var semilla := (paso * 7 + k * 13) % 23
		if (paso + k) % 3 == 0:
			continue   # parpadea
		var centro := Vector2(-12.0 + semilla * 1.1, -40.0 + float((semilla * 5) % 34))
		var p := PackedVector2Array([centro])
		for i in 3:
			p.append(p[-1] + Vector2(randf_range(-5, 5), randf_range(3, 7)))
		c.draw_polyline(p, Color(0.75, 0.9, 1.0, 0.95), 1.6)
		c.draw_polyline(p, Color(0.4, 0.7, 1.0, 0.35), 4.0)


func _draw() -> void:
	if tipo == "muro":
		_dibujar_muro()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / _esc)   # dibujar en píxeles del mapa
	if _con_furia():
		_dibujar_furia()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / _esc)
	# brillo en el suelo de los estados (las llamas, burbujas y chispas van encima, en _sobre)
	if ardiendo > 0 or envenenado > 0:
		var t := Time.get_ticks_msec() / 1000.0
		draw_set_transform(Vector2(0, 2) / _esc, 0.0, Vector2(1.0, 0.45) / _esc)
		var r := 24.0 + 2.0 * sin(t * 6.0)
		var c := Color(1, 0.45, 0.05, 0.6) if ardiendo > 0 else Color(0.4, 1.0, 0.25, 0.45)
		draw_texture_rect(Espectaculo.textura("circle5"), Rect2(-r, -r, r * 2, r * 2), false, c)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / _esc)
	if halo:
		var latido := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0)
		var p := Hex.poligono(Vector2i.ZERO, 0.8 + 0.1 * latido)
		var o := Hex.centro(Vector2i.ZERO)
		for i in p.size():
			p[i] -= o
		p.append(p[0])
		# relleno dorado suave + varios bordes (resplandor) + el borde brillante
		var relleno := Hex.poligono(Vector2i.ZERO, 0.78)
		for i in relleno.size():
			relleno[i] -= o
		draw_colored_polygon(relleno, Color(1, 0.9, 0.4, 0.12 + 0.14 * latido))
		for k in 3:
			var g := Hex.poligono(Vector2i.ZERO, 0.84 + 0.1 * latido + 0.05 * (k + 1))
			for i in g.size():
				g[i] -= o
			g.append(g[0])
			draw_polyline(g, Color(1, 0.85, 0.3, (0.3 - 0.09 * k) * (0.5 + 0.5 * latido)), 4.0 - k)
		draw_polyline(p, Color(1, 1, 0.8, 0.6 + 0.4 * latido), 2.5)
		# chispitas que suben alrededor
		var tms := Time.get_ticks_msec() / 1000.0
		for k in 4:
			var fase := fmod(tms * 0.6 + k * 0.25, 1.0)
			var ang := k * TAU / 4.0 + tms * 0.5
			var pos := Vector2(cos(ang) * 14.0, sin(ang) * 6.0 - fase * 36.0)
			draw_circle(pos, 1.6, Color(1, 0.95, 0.6, (1.0 - fase) * 0.9))
	if vida > 0 and vida < datos()["vida_max"]:
		var fuente := ThemeDB.fallback_font
		var texto := str(vida)
		draw_circle(Vector2(15, 4), 7.0, Color(0, 0, 0, 0.75))
		draw_string(fuente, Vector2(15, 4) + Vector2(-3.2 * texto.length(), 4), texto, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	for i in rango:
		var x := -9.0 + i * 8.0
		draw_rect(Rect2(x - 1, -39, 7, 7), Color.BLACK)
		draw_rect(Rect2(x, -38, 5, 5), Color(1, 0.85, 0.2))


## Cae (animación de muerte) y desaparece.
func morir() -> void:
	if not is_inside_tree():
		queue_free()
		return
	halo = false
	reproducir("death")
	await anim_terminada
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	await tw.finished
	queue_free()


## Parpadeo de un color (rojo al recibir un golpe, verde al curarse).
func destello(color := Color(1, 0.3, 0.3)) -> void:
	_destellando = true
	var tween := create_tween()
	for i in 2:
		tween.tween_property(self, "self_modulate", color, 0.08)
		tween.tween_property(self, "self_modulate", Color.WHITE, 0.08)
	tween.tween_callback(func(): _destellando = false)


## Gris = ya actuó este turno.
func marcar_usada(usada: bool) -> void:
	# el muro nunca hace nada: no se oscurece para que no parezca "gastado"
	modulate = Color(0.5, 0.5, 0.5) if usada and tipo != "muro" else Color.WHITE


func reiniciar_turno() -> void:
	ya_se_movio = false
	ya_ataco = false
	bono_mov = 0
	marcar_usada(false)
