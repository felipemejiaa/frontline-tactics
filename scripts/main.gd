extends Node2D
## Escena principal: recibe los toques en pantalla y controla la selección, el movimiento,
## los menús de acciones y de tienda, la cámara y la niebla.

## Se emite cuando una unidad termina de moverse.
signal unidad_movida(unidad: Unidad)
## Aviso general de lo que hace el jugador (lo escucha el tutorial):
## "seleccion", "movida", "ataque", "usada", "captura", "capturada", "tienda", "compra", "turno_azul".
signal evento(nombre: String, dato)

enum Estado { LIBRE, SELECCIONADA, MOVIENDO, MENU, OBJETIVO, APUNTAR }

const POS_MENU := Vector2(8, 40)   # dónde aparece el menú (el juego se dibuja a 480x270)
const FUENTE_MENU := 10
const ALTO_BARRA := 30.0           # franja del HUD arriba
const UMBRAL_ARRASTRE := 6.0       # píxeles que hay que mover el dedo para que sea arrastre y no toque
const TIEMPO_PRESION_LARGA := 0.45 # segundos manteniendo el dedo para ver detalles

@onready var mapa: GameMap = $GameMap
@onready var resaltado: Resaltado = $GameMap/Resaltado
@onready var ia: IA = $IA
@onready var hud: HUD = $HUD

## Las pruebas automáticas lo ponen en true para usar siempre el mismo mapa.
var modo_prueba := false
## Partida guiada de "Cómo jugar" (null si es una partida normal).
var tutorial: Tutorial = null
## Semilla del mapa actual (sirve para repetir un mapa que salió bueno).
var semilla := 0
## Solo las partidas normales (mapa con semilla) se guardan para "Continuar".
var _guardable := false

var estado := Estado.LIBRE
var turno_ia := false  # mientras juega la máquina se ignoran los toques
## true si en esta partida se usó el truco del dinero infinito (la partida no da logros).
var uso_truco := false
var equipo_actual := "azul"
var numero_turno := 1
var seleccionada: Unidad = null
var alcance := {}

# --- reglas (Persona 1) ---
var reglas: Reglas
var juego_terminado := false
var unidad_menu: Unidad = null
var objetivos_actuales: Array[Unidad] = []
## Enemigos que la unidad seleccionada puede atacar este turno: celda del enemigo -> casilla desde donde atacar.
var ataques_posibles := {}
## Enemigo del que se está mostrando la vista previa (mantener presionado).
var objetivo_previsto := Vector2i(-1, -1)
## true mientras una unidad se mueve para atacar (así no se abre el menú de acciones).
var atacando_directo := false
var menu: PanelContainer
var caja_menu: VBoxContainer
## Al apuntar una habilidad o una torreta: casillas válidas y qué hacer al tocar una.
var _celdas_apuntar: Array[Vector2i] = []
var _al_apuntar: Callable
## Habilidades de área: función que da el área (celda -> daño) y la casilla en vista previa.
var _area_apuntar: Callable
var _celda_prevista := Vector2i(-1, -1)
var _instruccion_apuntar := ""
# --- cámara ---
var camara := Camera2D.new()
## Espacio de arriba que no debe tapar el mapa (la barra del HUD).
var alto_barra := ALTO_BARRA
## Espacio de abajo reservado (en el tutorial, para su letrero).
var margen_inferior := 0.0
var _presionado := false
var _arrastrando := false
var _inicio_toque := Vector2.ZERO
var _tiempo_presion := 0.0
var _presion_larga_hecha := false


func _ready() -> void:
	Sonido.iniciar()
	add_child(camara)
	camara.make_current()
	Ambiente.capa_de_color(self)
	reglas = Reglas.new()
	add_child(reglas)
	reglas.partida_terminada.connect(_on_partida_terminada)
	reglas.creditos_cambiados.connect(func(_e, _c): _actualizar_hud())
	reglas.unidad_atacada.connect(_mostrar_dano)
	reglas.unidad_danada.connect(_mostrar_dano_bombardeo)
	reglas.unidad_curada.connect(_mostrar_curacion)
	reglas.ciudad_capturada.connect(_celebrar_captura)
	reglas.centro_danado.connect(_mostrar_dano_centro)
	reglas.base_temporal_asignada.connect(_avisar_base_temporal)
	hud.tienda_pedida.connect(_on_tienda)
	hud.truco_dinero.connect(_alternar_dinero_infinito)
	hud.guardar_y_salir_pedido.connect(_guardar_y_salir)
	unidad_movida.connect(_on_unidad_movida)
	_construir_interfaz()
	hud.terminar_turno_pedido.connect(_pedir_terminar_turno)
	hud.nuevo_mapa_pedido.connect(nuevo_mapa)
	reglas.unidad_atacada.connect(func(a, _o, _d, _c): if a.equipo == "azul": evento.emit("ataque", a))
	reglas.unidad_atacada.connect(func(a, _o, _d, critico): if a.equipo == "azul" and critico: _logro("golpe_critico"))
	reglas.habilidad_usada.connect(func(nombre, equipo): if equipo == "azul" and nombre == "nuclear": _logro("nuclear"))
	reglas.ciudad_capturada.connect(func(_c, e): evento.emit("capturada", e))
	if modo_prueba:
		_cargar_mapa_de_prueba()
	elif Config.tutorial:
		tutorial = Tutorial.new()
		add_child(tutorial)
		tutorial.preparar(self)
	elif Config.continuar and continuar_partida():
		Config.continuar = false
	else:
		Config.continuar = false
		nuevo_mapa()


func _process(delta: float) -> void:
	# Mantener presionado (sin arrastrar) = ver detalles, sin actuar.
	if _presionado and not _arrastrando and not _presion_larga_hecha:
		_tiempo_presion += delta
		if _tiempo_presion >= TIEMPO_PRESION_LARGA:
			_presion_larga_hecha = true
			_toque_largo(_inicio_toque)
	_revisar_fin_de_turno(delta)
	if mapa.niebla_activa:
		mapa.actualizar_vision("azul", reglas.radar_activo.has("azul"))


## Genera un mapa aleatorio. Con semilla_fija >= 0 repite siempre el mismo mapa.
func nuevo_mapa(semilla_fija: int = -1) -> void:
	if estado == Estado.MOVIENDO or turno_ia:
		return
	deseleccionar()
	semilla = semilla_fija if semilla_fija >= 0 else randi()
	var generado := GeneradorMapa.new().generar(semilla)
	if generado.is_empty():
		_cargar_mapa_de_prueba()
		return
	mapa.cargar_desde_texto(generado["lineas"])
	for u in generado["unidades"]:
		mapa.crear_unidad(u["tipo"], u["equipo"], u["celda"])
	print("Mapa generado con semilla ", semilla)
	_guardable = true
	_empezar_partida()
	_autoguardar()
	hud.set_guarda_al_salir(_guardable and not modo_prueba and tutorial == null)


func _cargar_mapa_de_prueba() -> void:
	_guardable = false
	mapa.cargar_desde_texto(GameMap.MAPA_PRUEBA)
	mapa.crear_unidad("infanteria", "azul", Vector2i(2, 4))
	mapa.crear_unidad("tanque", "azul", Vector2i(3, 2))
	mapa.crear_unidad("artilleria", "azul", Vector2i(1, 6))
	mapa.crear_unidad("infanteria", "rojo", Vector2i(13, 4))
	mapa.crear_unidad("tanque", "rojo", Vector2i(12, 2))
	mapa.crear_unidad("artilleria", "rojo", Vector2i(14, 6))
	_empezar_partida()


func _empezar_partida() -> void:
	equipo_actual = "azul"
	numero_turno = 1
	juego_terminado = false
	_reiniciar_truco()  # el truco solo vale para la partida donde se activa
	_cerrar_menu()
	hud.cerrar_todo()
	hud.bloquear_botones(false)
	ia.dificultad = Config.dificultad
	reglas.multiplicador_ingreso = {"azul": 1.0, "rojo": Datos.DIFICULTADES[Config.dificultad]["ingreso"]}
	reglas.iniciar(mapa)
	reglas.al_empezar_turno(equipo_actual)  # el azul cobra al empezar
	mapa.niebla_activa = Config.niebla and not modo_prueba and tutorial == null
	mapa.actualizar_vision("azul")
	mapa.position = Vector2.ZERO
	var cuartel := mapa.buscar_edificio("cuartel", "azul")
	camara.position = _limitar_camara(mapa.celda_a_pos(cuartel) if mapa.en_mapa(cuartel) else Vector2.ZERO)
	camara.reset_smoothing()
	_actualizar_hud()
	if not modo_prueba:
		hud.mostrar_cartel("TU TURNO", Color(0.2, 0.45, 0.9))


func _reiniciar_truco() -> void:
	uso_truco = false
	Reglas.dinero_infinito = false


## Retoma la partida guardada (botón "Continuar"). Devuelve false si no se pudo.
func continuar_partida() -> bool:
	var datos := Guardado.leer()
	if datos.is_empty():
		return false
	var generado := GeneradorMapa.new().generar(int(datos["semilla"]))
	if generado.is_empty():
		return false
	semilla = int(datos["semilla"])
	Config.dificultad = str(datos["dificultad"])
	Config.niebla = bool(datos.get("niebla", false))
	mapa.cargar_desde_texto(generado["lineas"])  # sin las unidades iniciales: vienen del guardado
	equipo_actual = "azul"
	numero_turno = int(datos["turno"])
	juego_terminado = false
	_reiniciar_truco()
	uso_truco = bool(datos.get("uso_truco", false))  # una partida con truco sigue sin dar logros
	_guardable = true
	_cerrar_menu()
	hud.cerrar_todo()
	hud.bloquear_botones(false)
	ia.dificultad = Config.dificultad
	reglas.iniciar(mapa)
	reglas.multiplicador_ingreso = {"azul": 1.0, "rojo": Datos.DIFICULTADES[Config.dificultad]["ingreso"]}
	Guardado.aplicar(self, datos)
	reglas.aplicar_dinero_infinito()
	mapa.niebla_activa = Config.niebla
	mapa.actualizar_vision("azul")
	mapa.position = Vector2.ZERO
	var cuartel := mapa.buscar_edificio("cuartel", "azul")
	camara.position = _limitar_camara(mapa.celda_a_pos(cuartel) if mapa.en_mapa(cuartel) else Vector2.ZERO)
	camara.reset_smoothing()
	_actualizar_hud()
	hud.set_guarda_al_salir(not modo_prueba)
	hud.mostrar_cartel("TU TURNO", Color(0.2, 0.45, 0.9))
	return true


## Botón "Guardar y salir" de la pausa: guarda la partida tal como está (aunque estés a mitad
## de turno), avisa que quedó guardada y vuelve al menú principal.
func _guardar_y_salir() -> void:
	if not guardar_ahora():
		hud.ir_al_menu_principal()
		return
	hud.cerrar_todo()
	Sonido.reproducir("compra")
	hud.mostrar_aviso("✔ Partida guardada", 1.4)
	await get_tree().create_timer(1.2).timeout
	hud.ir_al_menu_principal()


## Guarda la partida en este instante. Devuelve false si esta partida no se puede guardar
## (tutorial, pruebas o si ya terminó).
func guardar_ahora() -> bool:
	if not _guardable or modo_prueba or tutorial != null or juego_terminado:
		return false
	Guardado.guardar(self)
	return true


## ¿Esta partida cuenta para el progreso? (no el tutorial, ni las pruebas, ni el truco del dinero)
func _cuenta_progreso() -> bool:
	return _guardable and not modo_prueba and tutorial == null and not uso_truco and not Reglas.dinero_infinito


## Desbloquea un logro y avisa en pantalla.
func _logro(id: String) -> void:
	if _cuenta_progreso() and Progreso.desbloquear(id):
		hud.mostrar_aviso("★ Logro: %s" % Progreso.nombre_de(id), 4.0)


func _revisar_veteranos() -> void:
	for u in mapa.unidades_de("azul"):
		if u.rango >= Unidad.MAX_RANGO:
			_logro("veterano")
			return


## Guarda la partida al empezar el turno del jugador (solo partidas normales).
func _autoguardar() -> void:
	_revisar_veteranos()
	if _guardable and not modo_prueba and tutorial == null and not juego_terminado:
		Guardado.guardar(self)


# ---------------------------------------------------------------- cámara

## Mantiene la cámara dentro del mapa (si el mapa es más pequeño que la pantalla, lo centra).
func _limitar_camara(pos: Vector2) -> Vector2:
	var vista := get_viewport_rect().size / camara.zoom.x
	var tamano := Hex.tamano_mapa(mapa.ancho, mapa.alto)
	var margen := 8.0
	var resultado := pos
	var min_x := vista.x / 2.0 - margen
	var max_x := tamano.x + margen - vista.x / 2.0
	resultado.x = tamano.x / 2.0 if max_x < min_x else clampf(pos.x, min_x, max_x)
	# La barra de arriba mide alto_barra en pantalla, o sea alto_barra / zoom en el mapa;
	# se deja además un colchón para los árboles y edificios altos de la primera fila.
	var min_y := vista.y / 2.0 - alto_barra / camara.zoom.x - 30.0
	var max_y := tamano.y + margen + margen_inferior / camara.zoom.x - vista.y / 2.0
	# Si el mapa cabe, se centra en el espacio libre entre la barra de arriba y el margen de abajo.
	var centro_libre := (alto_barra / camara.zoom.x + vista.y - margen_inferior / camara.zoom.x) / 2.0
	resultado.y = tamano.y / 2.0 + vista.y / 2.0 - centro_libre if max_y < min_y else clampf(pos.y, min_y, max_y)
	return resultado


## Mueve la cámara para que se vea una unidad (la usa la IA para que sigas sus jugadas).
func enfocar(u: Unidad) -> void:
	if is_instance_valid(u) and mapa.se_ve(u.celda):
		await enfocar_celda(u.celda)


func enfocar_celda(celda: Vector2i) -> void:
	var en_pantalla := get_canvas_transform() * mapa.celda_a_pos(celda)
	var vista := get_viewport_rect().size
	if Rect2(48, ALTO_BARRA + 30, vista.x - 96, vista.y - ALTO_BARRA - 60).has_point(en_pantalla):
		return
	var tw := create_tween()
	tw.tween_property(camara, "position", _limitar_camara(mapa.celda_a_pos(celda)), 0.3)
	await tw.finished


func _en_pantalla(celda: Vector2i) -> Vector2:
	return get_canvas_transform() * mapa.celda_a_pos(celda)


# ---------------------------------------------------------------- entrada táctil

## En Android los toques llegan como clic de mouse (Godot los convierte solo),
## así que esto funciona igual en el PC y en el celular.
## Arrastrar el dedo mueve la cámara; un toque corto selecciona.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture:
		cambiar_zoom(event.factor)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		cambiar_zoom(1.12)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		cambiar_zoom(1.0 / 1.12)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_presionado = true
			_arrastrando = false
			_presion_larga_hecha = false
			_tiempo_presion = 0.0
			_inicio_toque = event.position
		else:
			if _presionado and not _arrastrando and not _presion_larga_hecha:
				_toque_en_pantalla(event.position)
			_presionado = false
	elif event is InputEventMouseMotion and _presionado:
		if not _arrastrando and event.position.distance_to(_inicio_toque) > UMBRAL_ARRASTRE:
			_arrastrando = true
		if _arrastrando:
			camara.position = _limitar_camara(camara.position - event.relative / camara.zoom.x)


const ZOOM_MIN := 0.25
const ZOOM_MAX := 2.0


## Acerca o aleja la cámara (rueda del ratón o pellizco en el celular).
func cambiar_zoom(factor: float) -> void:
	var z := clampf(camara.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	camara.zoom = Vector2(z, z)
	camara.position = _limitar_camara(camara.position)


func _toque_en_pantalla(pos: Vector2) -> void:
	# Pasar la posición del toque (en pantalla) a coordenadas del mapa.
	var celda := mapa.pos_a_celda(mapa.to_local(get_canvas_transform().affine_inverse() * pos))
	if mapa.en_mapa(celda):
		tocar_celda(celda)
	elif estado == Estado.SELECCIONADA:
		deseleccionar()


## Mantener presionado: vista previa del daño sobre un enemigo atacable, o la ficha de una unidad.
func _toque_largo(pos: Vector2) -> void:
	if turno_ia or juego_terminado:
		return
	var celda := mapa.pos_a_celda(mapa.to_local(get_canvas_transform().affine_inverse() * pos))
	if not mapa.en_mapa(celda):
		return
	if estado == Estado.SELECCIONADA and ataques_posibles.has(celda):
		_mostrar_prevision(seleccionada, mapa.unidad_en(celda), ataques_posibles[celda])
	elif estado == Estado.OBJETIVO and _unidad_visible(celda) in objetivos_actuales:
		_mostrar_prevision(unidad_menu, mapa.unidad_en(celda), unidad_menu.celda)
	else:
		var u := _unidad_visible(celda)
		if u != null:
			hud.mostrar_info(_texto_info(u, true), _en_pantalla(celda).x < get_viewport_rect().size.x / 2.0)
	Sonido.reproducir("seleccion", -8.0)


## Unidad que el jugador puede ver en esa casilla (con niebla, las enemigas escondidas no cuentan).
func _unidad_visible(celda: Vector2i) -> Unidad:
	var u := mapa.unidad_en(celda)
	if u != null and u.equipo != equipo_actual and not mapa.se_ve(celda):
		return null
	return u


func tocar_celda(celda: Vector2i) -> void:
	if turno_ia or juego_terminado:
		return
	match estado:
		Estado.MOVIENDO, Estado.MENU:
			return
		Estado.APUNTAR:
			var accion := _al_apuntar
			var valida := celda in _celdas_apuntar
			if _area_apuntar.is_valid():
				# Habilidad de área: primer toque = ver el área; segundo toque en la misma casilla = lanzar.
				if not valida:
					return
				if celda != _celda_prevista:
					_previsualizar_area(celda)
					return
			_cerrar_menu()
			if valida:
				accion.call(celda)
		Estado.OBJETIVO:
			# Después de moverse: tocar un enemigo marcado lo ataca; tocar la propia unidad = esperar.
			var o := _unidad_visible(celda)
			if o != null and o in objetivos_actuales:
				var atacante := unidad_menu
				_cerrar_menu()
				estado = Estado.MOVIENDO
				await ejecutar_ataque(atacante, o)
				estado = Estado.LIBRE
			elif unidad_menu != null and celda == unidad_menu.celda:
				_accion_esperar()
		Estado.LIBRE:
			var u := _unidad_visible(celda)
			if u != null:
				seleccionar(u)
			elif celda == reglas.celda_compra(equipo_actual):
				_abrir_compra()
		Estado.SELECCIONADA:
			if _puede_mover(seleccionada) and ataques_posibles.has(celda):
				# Tocar un enemigo marcado en rojo: la unidad va y lo ataca (el daño ya se ve encima).
				# Si la casilla es el Centro Urbano vacío, lo golpea.
				var blanco = mapa.unidad_en(celda)
				if blanco == null and _puede_ocupar_centro(seleccionada, celda):
					# La infantería puede entrar al Centro Urbano vacío (para capturarlo) o golpearlo.
					_preguntar_ocupar_o_golpear(seleccionada, ataques_posibles[celda], celda)
					return
				_mover_y_atacar(seleccionada, ataques_posibles[celda], blanco if blanco != null else celda)
			elif _puede_mover(seleccionada) and celda == seleccionada.celda:
				# Tocar otra vez la unidad: se queda quieta y abre el menú de acciones.
				var u := seleccionada
				deseleccionar()
				_abrir_menu_unidad(u)
			elif _puede_mover(seleccionada) and celda in alcance["destinos"]:
				mover(seleccionada, celda)
			else:
				var anterior := seleccionada
				deseleccionar()
				var otra := _unidad_visible(celda)
				if otra != null and otra != anterior:
					seleccionar(otra)


# ---------------------------------------------------------------- selección y movimiento

func _puede_mover(u: Unidad) -> bool:
	return u.equipo == equipo_actual and not u.ya_se_movio


## Selecciona una unidad. Si es propia muestra en azul a dónde se puede mover;
## si es enemiga (o ya se movió) muestra su alcance en rojo, solo como información.
func seleccionar(u: Unidad) -> void:
	seleccionada = u
	objetivo_previsto = Vector2i(-1, -1)
	var ignorar := mapa.ocultos_para(u.equipo) if u.equipo == equipo_actual else {}
	alcance = mapa.calcular_alcance(u, ignorar)
	ataques_posibles = _calcular_ataques(u) if _puede_mover(u) else {}
	var color := Resaltado.COLOR_MOVER if _puede_mover(u) else Resaltado.COLOR_MOV_ENEMIGO
	var marcados: Array[Vector2i] = []
	marcados.assign(ataques_posibles.keys())
	resaltado.mostrar(alcance["destinos"], color, u.celda, marcados)
	if u.equipo != equipo_actual:
		resaltado.zona_ataque = _zona_ataque(u, alcance["destinos"])
	for c in ataques_posibles:
		if mapa.unidad_en(c) == null:  # el Centro Urbano
			resaltado.etiquetas[c] = "-%d" % reglas.dano_estructura(u)
			continue
		var est := reglas.estimar(u, mapa.unidad_en(c), ataques_posibles[c])
		resaltado.etiquetas[c] = "✖" if est["destruye"] else "-%d" % est["dano"]
	resaltado.queue_redraw()
	hud.mostrar_info(_texto_info(u), _en_pantalla(u.celda).x < get_viewport_rect().size.x / 2.0)
	estado = Estado.SELECCIONADA
	Sonido.reproducir("seleccion", -4.0)
	evento.emit("seleccion", u)


func deseleccionar() -> void:
	seleccionada = null
	alcance = {}
	ataques_posibles = {}
	objetivo_previsto = Vector2i(-1, -1)
	resaltado.limpiar()
	hud.ocultar_info()
	estado = Estado.LIBRE


## Casillas que una unidad puede atacar el próximo turno y que no están en su área de movimiento.
func _zona_ataque(u: Unidad, destinos: Array[Vector2i]) -> Array[Vector2i]:
	var d := u.datos()
	var origenes: Array[Vector2i] = destinos
	if d["rango_min"] > 1 or d["movimiento"] == 0:
		origenes = [u.celda]  # la artillería y la torreta atacan sin moverse
	var en_movimiento := {}
	for c in destinos:
		en_movimiento[c] = true
	var zona := {}
	for o in origenes:
		for c in Hex.en_radio(o, d["rango_max"]):
			var dist := Hex.distancia(o, c)
			# Si ataca sin moverse (artillería), se muestra toda su zona aunque se cruce con el movimiento.
			var tapada := en_movimiento.has(c) and origenes.size() > 1
			if dist >= d["rango_min"] and mapa.en_mapa(c) and not tapada:
				zona[c] = true
	var lista: Array[Vector2i] = []
	lista.assign(zona.keys())
	return lista


## Para cada enemigo visible que la unidad puede atacar este turno, elige desde qué casilla:
## primero quedarse quieta; si no, la que deja mejor resultado (más daño, menos contraataque).
func _calcular_ataques(u: Unidad) -> Dictionary:
	var resultado := {}
	if u.ya_ataco:
		return resultado
	var desde_posibles: Array[Vector2i] = []
	if u.datos()["rango_min"] > 1 or u.datos()["movimiento"] == 0:
		desde_posibles = [u.celda]  # la artillería no ataca después de moverse; la torreta no se mueve
	else:
		for d in alcance["destinos"]:
			if mapa.unidad_en(d) == null or d == u.celda:  # no contar casillas con enemigos escondidos
				desde_posibles.append(d)
	for e in mapa.unidades_de(reglas.otro_equipo(u.equipo)):
		if not mapa.se_ve(e.celda):
			continue
		var mejor := Vector2i(-1, -1)
		var mejor_puntos := -INF
		for d in desde_posibles:
			if not reglas.puede_atacar_desde(u, d, e):
				continue
			var est := reglas.estimar(u, e, d)
			var puntos: float = est["dano"] * 3 - est["contra"] * 2 - mapa.camino_hasta(alcance, d).size() * 0.1
			if d == u.celda:
				puntos += 1.0
			if puntos > mejor_puntos:
				mejor_puntos = puntos
				mejor = d
		if mejor.x >= 0:
			resultado[e.celda] = mejor
	# El Centro Urbano enemigo también se puede atacar (si no hay nadie encima).
	var centro := reglas.centro_rival(u.equipo)
	if mapa.en_mapa(centro) and mapa.se_ve(centro):
		for d in desde_posibles:
			if reglas.puede_atacar_centro_desde(u, d):
				resultado[centro] = d
				if d == u.celda:
					break
	return resultado


## Vista previa del daño en el panel de información (al mantener presionado un enemigo).
func _mostrar_prevision(atacante: Unidad, objetivo: Unidad, desde: Vector2i) -> void:
	objetivo_previsto = objetivo.celda
	var est := reglas.estimar(atacante, objetivo, desde)
	var texto := "%s ♥%d: " % [objetivo.nombre_con_rango(), objetivo.vida]
	texto += "¡lo destruyes! (-%d)" % est["dano"] if est["destruye"] else "-%d, le quedan %d" % [est["dano"], objetivo.vida - est["dano"]]
	var extras := []
	if not est["destruye"]:
		extras.append("te devuelve -%d%s" % [est["contra"], " ¡y te destruye!" if est["muere"] else ""] if est["contra"] > 0 else "sin contraataque")
	extras.append("crítico %d%%" % int(est["critico"] * 100))
	if est["flanqueo"] > 0:
		extras.append("flanqueo +%d%%" % int(est["flanqueo"] * Reglas.BONO_FLANQUEO * 100))
	var defensa: int = reglas.nivel_defensa(objetivo, objetivo.celda)
	if defensa > 0:
		extras.append("su defensa -%d%%" % (defensa * 10))
	texto += "\n" + " · ".join(extras)
	hud.mostrar_info(texto, _en_pantalla(atacante.celda).x < get_viewport_rect().size.x / 2.0)


func _mover_y_atacar(u: Unidad, desde: Vector2i, objetivo) -> void:
	atacando_directo = true
	if desde != u.celda:
		await mover(u, desde)
	else:
		deseleccionar()
	atacando_directo = false
	if not is_instance_valid(u) or u.ya_ataco:
		return  # cayó en una emboscada en el camino
	u.ya_se_movio = true
	estado = Estado.MOVIENDO
	if objetivo is Unidad:
		await ejecutar_ataque(u, objetivo)
	else:
		await atacar_centro_animado(u)
	estado = Estado.LIBRE


## La infantería puede ocupar el Centro Urbano enemigo si está vacío y llega hasta él.
func _puede_ocupar_centro(u: Unidad, celda: Vector2i) -> bool:
	return u.tipo == "infanteria" and celda == reglas.centro_rival(u.equipo) \
		and mapa.unidad_en(celda) == null and alcance.has("destinos") and celda in alcance["destinos"]


## Menú al tocar el Centro Urbano enemigo con infantería: entrar a capturarlo o golpearlo.
func _preguntar_ocupar_o_golpear(u: Unidad, desde: Vector2i, centro: Vector2i) -> void:
	deseleccionar()
	estado = Estado.MENU
	unidad_menu = u
	_mostrar_menu([
		["Centro Urbano enemigo", null],
		["Ocupar y capturar", _accion_ocupar_centro.bind(u, centro)],
		["Golpear (-%d)" % reglas.dano_estructura(u), _accion_golpear_desde.bind(u, desde, centro)],
		["Cancelar", _cerrar_menu]], centro)


func _accion_ocupar_centro(u: Unidad, centro: Vector2i) -> void:
	_cerrar_menu()
	await mover(u, centro)  # al llegar se abre el menú con "Capturar"


func _accion_golpear_desde(u: Unidad, desde: Vector2i, centro: Vector2i) -> void:
	_cerrar_menu()
	await _mover_y_atacar(u, desde, centro)


## Golpear el Centro Urbano enemigo: animación rápida en el mapa y su barra de vida baja.
func atacar_centro_animado(u: Unidad) -> void:
	var centro := reglas.centro_rival(u.equipo)
	if not mapa.en_mapa(centro) or not reglas.puede_atacar_centro_desde(u, u.celda):
		return
	var falso := Unidad.new()  # solo para reutilizar la animación (no se agrega al mapa)
	falso.position = mapa.celda_a_pos(centro)
	falso.celda = centro
	await _embestida(u, falso)
	falso.free()
	reglas.atacar_centro(u)


## Ficha de una unidad. Corta al tocarla (2 líneas); completa al mantenerla presionada.
func _texto_info(u: Unidad, completo := false) -> String:
	var d := u.datos()
	var rango := str(d["rango_min"]) if d["rango_min"] == d["rango_max"] else "%d-%d" % [d["rango_min"], d["rango_max"]]
	var defensa: int = reglas.nivel_defensa(u, u.celda)
	var texto := "%s  ♥%d/%d\n" % [u.nombre_con_rango(), u.vida, d["vida_max"]]
	texto += "Mov %d · Alcance %s · Defensa %s" % [u.movimiento(), rango, "★".repeat(defensa) if defensa > 0 else "—"]
	if u.equipo == equipo_actual:
		var peligro: int = calcular_peligro(u.equipo).get(u.celda, 0)
		if peligro > 0:
			texto += " · ⚠%d" % peligro
	if completo:
		var fuerza := int(100.0 * u.vida / d["vida_max"] * (1.0 + Reglas.BONO_RANGO * u.rango))
		texto += "\nFuerza %d%% · Crítico %d%%" % [fuerza, int(reglas.prob_critico(u) * 100)]
		texto += "\nFuerte contra: %s\nDébil contra: %s" % [Datos.nombres(Datos.gana_a(u.tipo)), Datos.nombres(Datos.pierde_contra(u.tipo))]
		if u.equipo != equipo_actual:
			texto += "\nNaranja: se mueve · Rojo: ataca"
	return texto


## Mueve la unidad con animación. También la usa la IA.
## Con niebla, si en el camino hay un enemigo escondido, la unidad se detiene (emboscada).
func mover(u: Unidad, destino: Vector2i) -> void:
	estado = Estado.MOVIENDO
	resaltado.limpiar()
	hud.ocultar_info()
	if destino != u.celda:
		reglas.reiniciar_captura(u.celda)  # si se va de una ciudad a medias, pierde el avance
	var alcance_u := alcance if seleccionada == u else mapa.calcular_alcance(u)
	var camino := mapa.camino_hasta(alcance_u, destino)
	var emboscada := false
	for i in camino.size():
		var otra := mapa.unidad_en(camino[i])
		if otra != null and otra.equipo != u.equipo:
			camino = camino.slice(0, i)
			emboscada = true
			break
	# No terminar encima de un aliado (pasa si el camino se cortó).
	while not camino.is_empty() and mapa.unidad_en(camino[-1]) != null:
		camino.pop_back()
	var final_ := camino[-1] if not camino.is_empty() else u.celda
	var puntos: Array[Vector2] = []
	for c in camino:
		puntos.append(mapa.celda_a_pos(c))
	mapa.mover_registro(u, final_)
	await u.recorrer(puntos)
	u.ya_se_movio = true
	if turno_ia:
		u.marcar_usada(true)  # la IA no usa el menú
	seleccionada = null
	alcance = {}
	estado = Estado.LIBRE
	if emboscada:
		_numero_flotante(u.position, "¡Emboscada!", Color(1, 0.75, 0.2))
		Sonido.reproducir("golpe")
		reglas.marcar_lista(u)
		return
	if u.equipo == "azul":
		evento.emit("movida", u)
	unidad_movida.emit(u)


func _on_unidad_movida(u: Unidad) -> void:
	if juego_terminado:
		return
	if turno_ia or u.equipo != "azul" or atacando_directo:
		return  # la IA no usa el menú; ella decide si ataca o captura
	_abrir_menu_unidad(u)


# ---------------------------------------------------------------- peligro (para el aviso ⚠ de la ficha)

## Casillas que el enemigo de "equipo" puede atacar el próximo turno: celda -> cuántos enemigos.
## Con niebla solo cuenta los enemigos que se ven.
func calcular_peligro(equipo: String) -> Dictionary:
	var zona := {}
	for e in mapa.unidades_de(reglas.otro_equipo(equipo)):
		if not mapa.se_ve(e.celda):
			continue
		var d := e.datos()
		var desde: Array[Vector2i] = [e.celda]
		if d["rango_min"] == 1 and d["movimiento"] > 0:
			desde = mapa.calcular_alcance(e)["destinos"]
		var alcanzadas := {}
		for origen in desde:
			for c in Hex.en_radio(origen, d["rango_max"]):
				if Hex.distancia(origen, c) >= d["rango_min"] and mapa.en_mapa(c):
					alcanzadas[c] = true
		for c in alcanzadas:
			zona[c] = zona.get(c, 0) + 1
	return zona


## Si ya no te queda nada por hacer, el botón "Terminar turno" brilla.
var _reloj_fin := 0.0


func _revisar_fin_de_turno(delta: float) -> void:
	_reloj_fin -= delta
	if _reloj_fin > 0.0:
		return
	_reloj_fin = 0.25
	var mi_turno := equipo_actual == "azul" and not turno_ia and not juego_terminado and reglas.mapa != null
	var pendientes := unidades_pendientes() if mi_turno else []
	# Halo en las unidades con las que todavía se puede hacer algo.
	for u in mapa.unidades_de("azul"):
		u.halo = u in pendientes and estado != Estado.MOVIENDO
	# Halo en el lugar donde se puede comprar (base o base temporal), si alcanza para algo.
	var compra := {}
	if mi_turno and puede_comprar_algo():
		compra[reglas.celda_compra("azul")] = true
	if compra.keys() != mapa.puntos_compra.keys():
		mapa.puntos_compra = compra
		mapa._marcas.queue_redraw()
	hud.resaltar_terminar(mi_turno and estado == Estado.LIBRE and pendientes.is_empty())


## Unidades del jugador que todavía pueden moverse o atacar este turno.
func unidades_pendientes() -> Array:
	var lista := []
	if reglas.mapa == null:
		return lista
	for u in mapa.unidades_de("azul"):
		if u.ya_ataco:
			continue
		var puede_atacar := not reglas.objetivos_de(u).is_empty() or reglas.puede_atacar_centro_desde(u, u.celda)
		if (not u.ya_se_movio and u.datos()["movimiento"] > 0) or puede_atacar:
			lista.append(u)
	return lista


func puede_comprar_algo() -> bool:
	for t in Datos.UNIDADES:
		if not Datos.UNIDADES[t].get("construccion", false) and reglas.motivo_no_compra(t, "azul") == "":
			return true
	return false


## Botón "Terminar turno": si aún hay cosas por hacer, primero avisa.
func _pedir_terminar_turno() -> void:
	if estado == Estado.MOVIENDO or turno_ia or juego_terminado:
		return
	var pendientes := unidades_pendientes()
	var cosas := []
	if not pendientes.is_empty():
		cosas.append("%d unidad%s sin usar" % [pendientes.size(), "es" if pendientes.size() > 1 else ""])
	if puede_comprar_algo():
		cosas.append("dinero para comprar ($%d)" % reglas.creditos["azul"])
	if cosas.is_empty() or modo_prueba or tutorial != null:
		terminar_turno()
		return
	deseleccionar()
	_cerrar_menu()
	estado = Estado.MENU
	_mostrar_menu([["Aún tienes " + " y ".join(cosas) + ".", null],
		["Terminar turno igual", func(): _cerrar_menu(); terminar_turno()],
		["Seguir jugando", _cerrar_menu]])


## Truco secreto para la expo: tocar 5 veces seguidas el texto del dinero (arriba a la izquierda).
func _alternar_dinero_infinito() -> void:
	Reglas.dinero_infinito = not Reglas.dinero_infinito
	reglas.aplicar_dinero_infinito()
	_actualizar_hud()
	Sonido.reproducir("compra" if Reglas.dinero_infinito else "clic")
	if Reglas.dinero_infinito:
		uso_truco = true
	hud.mostrar_aviso("Modo prueba: dinero infinito " + ("ACTIVADO (esta partida no da logros)" if Reglas.dinero_infinito else "desactivado (esta partida ya no da logros)" if uso_truco else "desactivado"), 2.5)


# ---------------------------------------------------------------- efectos en el mapa

func _numero_flotante(pos: Vector2, texto: String, color: Color, tamano := 12) -> void:
	var etiqueta := Label.new()
	etiqueta.text = texto
	etiqueta.add_theme_font_size_override("font_size", tamano)
	etiqueta.add_theme_color_override("font_color", color)
	etiqueta.add_theme_color_override("font_outline_color", Color.BLACK)
	etiqueta.add_theme_constant_override("outline_size", 6)
	etiqueta.position = pos + Vector2(-10 - 4 * maxi(0, texto.length() - 3), -30)
	etiqueta.z_index = 10
	mapa.add_child(etiqueta)
	var tween := etiqueta.create_tween()
	tween.tween_property(etiqueta, "position:y", etiqueta.position.y - 24, 0.9)
	tween.parallel().tween_property(etiqueta, "modulate:a", 0.0, 0.9).set_delay(0.4)
	tween.tween_callback(etiqueta.queue_free)


func _mostrar_dano_bombardeo(u: Unidad, dano: int) -> void:
	_numero_flotante(u.position, "-%d" % dano, Color(1, 0.35, 0.3))
	if u.vida > 0:
		u.destello()
	else:
		Efectos.explosion(mapa, u.position, 1.3)


func _mostrar_curacion(u: Unidad, cantidad: int) -> void:
	if mapa.se_ve(u.celda):
		_numero_flotante(u.position, "+%d" % cantidad, Color(0.4, 1, 0.5))
		u.destello(Color(0.5, 1, 0.5))


func _mostrar_dano_centro(equipo: String, dano: int, vida: int) -> void:
	var centro := mapa.buscar_edificio("cuartel", equipo)
	if not mapa.en_mapa(centro):
		return
	var pos := mapa.celda_a_pos(centro)
	Sonido.reproducir("destruccion" if vida <= 0 else "golpe")
	Efectos.explosion(mapa, pos, 1.6 if vida <= 0 else 0.7)
	_numero_flotante(pos, "-%d" % dano, Color(1, 0.35, 0.3), 12)
	_numero_flotante(pos + Vector2(0, -10), "Centro: %d/%d" % [vida, Datos.VIDA_CENTRO], Color(1, 0.85, 0.3), 9)
	sacudir_camara(2.5)


func _avisar_base_temporal(equipo: String, celda: Vector2i) -> void:
	if equipo != "azul":
		return
	hud.mostrar_aviso("Tu base no está disponible: ahora compras en este edificio (base temporal)", 3.0)
	Efectos.chispas(mapa, mapa.celda_a_pos(celda), 16, 1.2, Color(1, 0.9, 0.35))


## Al terminar una captura: sonido, chispas del color del equipo y un letrerito.
func _celebrar_captura(celda: Vector2i, equipo: String) -> void:
	Sonido.reproducir("captura")
	var color := Color(0.4, 0.7, 1.0) if equipo == "azul" else Color(1.0, 0.4, 0.35)
	var pos := mapa.celda_a_pos(celda)
	Efectos.chispas(mapa, pos, 16, 1.2, color)
	_numero_flotante(pos, "¡Capturada!", color, 10)


# ---------------------------------------------------------------- animaciones de habilidades

## Bombardeo: un avión cruza la pantalla y suelta bombas sobre las 3 columnas del área.
func animar_bombardeo(centro: Vector2i, equipo := "azul") -> void:
	await enfocar_celda(centro)
	var objetivo := mapa.celda_a_pos(centro)
	var hacia := 1.0 if equipo == "azul" else -1.0
	var mitad := get_viewport_rect().size.x / 2.0 + 30.0
	# El dragón del equipo cruza volando (aleteando) y suelta las bombas.
	var avion := Sprite2D.new()
	var t := Hex.ANCHO
	var cuadros := Arte.cuadros("helicoptero", equipo, "idle", false)
	avion.texture = cuadros[0]
	avion.centered = false
	avion.offset = -Arte.ANCLA_UNIDAD
	avion.flip_h = hacia > 0
	avion.scale = Vector2(2.2, 2.2)
	var aleteo := avion.create_tween().set_loops()
	for i in cuadros.size():
		aleteo.tween_callback(func(): avion.texture = cuadros[i])
		aleteo.tween_interval(0.07)
	avion.z_index = 25
	var altura := objetivo.y - 130.0
	var inicio_x := camara.position.x - mitad * hacia
	var fin_x := camara.position.x + mitad * hacia
	avion.position = Vector2(inicio_x, altura)
	mapa.add_child(avion)
	# Sombra del avión en el suelo.
	var sombra := ColorRect.new()
	sombra.color = Color(0, 0, 0, 0.3)
	sombra.size = Vector2(70, 14)
	sombra.z_index = 4
	mapa.add_child(sombra)
	var duracion := 1.3
	var tw := create_tween()
	tw.tween_method(func(x: float):
		avion.position.x = x
		sombra.position = Vector2(x - 35, objetivo.y + 6), inicio_x, fin_x, duracion)
	Sonido.reproducir("paso", 4.0)
	# Soltar una tanda de bombas cuando el avión pasa por cada columna.
	for dx in [-1, 0, 1]:
		var col_x: float = objetivo.x + dx * t * hacia
		var momento: float = (col_x - inicio_x) / (fin_x - inicio_x) * duracion
		get_tree().create_timer(maxf(0.0, momento)).timeout.connect(
			_soltar_bombas.bind(centro + Vector2i(int(dx * hacia), 0), altura))
	await tw.finished
	avion.queue_free()
	sombra.queue_free()
	await get_tree().create_timer(0.3).timeout


func _soltar_bombas(columna: Vector2i, altura: float) -> void:
	Sonido.reproducir("disparo", -6.0)
	for dy in [-1, 0, 1]:
		var c := columna + Vector2i(0, dy)
		if not mapa.en_mapa(c):
			continue
		var destino := mapa.celda_a_pos(c)
		var bomba := ColorRect.new()
		bomba.color = Color(0.15, 0.15, 0.15)
		bomba.size = Vector2(8, 13)
		bomba.position = Vector2(destino.x - 4, altura)
		bomba.z_index = 24
		mapa.add_child(bomba)
		var tw := bomba.create_tween()
		tw.tween_property(bomba, "position:y", destino.y - 6, 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(func():
			Efectos.explosion(mapa, destino, 0.8)
			bomba.queue_free())
	get_tree().create_timer(0.28).timeout.connect(Sonido.reproducir.bind("explosion", -2.0))


## Bomba nuclear: sirena y zona en rojo, cae el misil, destello blanco, onda expansiva y hongo.
func animar_nuclear(centro: Vector2i) -> void:
	await enfocar_celda(centro)
	var pos := mapa.celda_a_pos(centro)
	# 1. Alarma: la zona afectada parpadea en rojo.
	Sonido.reproducir("sirena")
	var zona := Node2D.new()
	zona.z_index = 7
	mapa.add_child(zona)
	for c in reglas.area_nuclear(centro):
		var r := Polygon2D.new()
		r.color = Color(1, 0.0, 0.0, 0.55)
		r.polygon = Hex.poligono(c, 0.95)
		zona.add_child(r)
	var tw := zona.create_tween().set_loops(3)
	tw.tween_property(zona, "modulate:a", 0.2, 0.3)
	tw.tween_property(zona, "modulate:a", 1.0, 0.3)
	await get_tree().create_timer(1.8).timeout
	zona.queue_free()
	# 2. Cae el misil con su estela de fuego.
	var misil := Node2D.new()
	misil.z_index = 26
	var cuerpo := ColorRect.new()
	cuerpo.color = Color(0.85, 0.87, 0.9)
	cuerpo.size = Vector2(12, 40)
	cuerpo.position = Vector2(-6, -40)
	misil.add_child(cuerpo)
	var punta := ColorRect.new()
	punta.color = Color(0.9, 0.15, 0.1)
	punta.size = Vector2(12, 9)
	punta.position = Vector2(-6, 0)
	misil.add_child(punta)
	var estela := CPUParticles2D.new()
	estela.amount = 30
	estela.lifetime = 0.4
	estela.direction = Vector2.UP
	estela.spread = 15.0
	estela.initial_velocity_min = 20.0
	estela.initial_velocity_max = 40.0
	estela.scale_amount_min = 4.0
	estela.scale_amount_max = 8.0
	estela.color = Color(1, 0.6, 0.2)
	estela.position = Vector2(0, -40)
	misil.add_child(estela)
	misil.position = pos + Vector2(0, -get_viewport_rect().size.y)
	mapa.add_child(misil)
	Sonido.reproducir("canon", -4.0)
	var caida := misil.create_tween()
	caida.tween_property(misil, "position", pos, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	await caida.finished
	misil.queue_free()
	# 3. ¡Boom! Destello blanco, temblor, ondas, explosiones y hongo de humo.
	Sonido.reproducir("nuclear")
	var capa := CanvasLayer.new()
	capa.layer = 9
	var destello := ColorRect.new()
	destello.color = Color(1, 1, 0.92)
	destello.size = get_viewport_rect().size
	destello.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa.add_child(destello)
	add_child(capa)
	var tw_d := destello.create_tween()
	tw_d.tween_property(destello, "modulate:a", 0.0, 1.0).set_delay(0.1)
	tw_d.tween_callback(capa.queue_free)
	sacudir_camara(7.0, 16)
	for k in 3:
		Efectos.onda(mapa, pos, 210.0 + k * 45, Color(1, 0.65 - k * 0.15, 0.2), 0.9 + k * 0.2)
	Efectos.explosion(mapa, pos, 9.0)
	Efectos.hongo(mapa, pos)
	var celdas: Array = reglas.area_nuclear(centro).keys()
	celdas.shuffle()
	for i in mini(14, celdas.size()):
		get_tree().create_timer(0.05 * i).timeout.connect(
			Efectos.explosion.bind(mapa, mapa.celda_a_pos(celdas[i]), 3.0))
	await get_tree().create_timer(1.3).timeout


## Reparación: un corazón sube desde la unidad entre brillitos verdes.
func animar_reparacion(u: Unidad) -> void:
	await enfocar(u)
	Sonido.reproducir("captura")
	var corazon := Polygon2D.new()
	var pts := PackedVector2Array()
	for k in 24:
		var a := TAU * k / 24.0
		# curva clásica del corazón, escalada a unos 20 px
		pts.append(Vector2(16.0 * pow(sin(a), 3), -(13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a))) * 0.55)
	corazon.polygon = pts
	corazon.color = Color(0.95, 0.25, 0.3)
	corazon.position = u.position + Vector2(0, -30)
	corazon.z_index = 22
	mapa.add_child(corazon)
	Efectos.chispas(mapa, u.position + Vector2(0, 4), 18, 3.0, Color(0.4, 1, 0.5), true)
	var tw := corazon.create_tween()
	tw.tween_property(corazon, "position:y", corazon.position.y - 30, 0.7)
	tw.parallel().tween_property(corazon, "modulate:a", 0.0, 0.7).set_delay(0.3)
	tw.tween_callback(corazon.queue_free)
	await get_tree().create_timer(0.5).timeout


## Marcha forzada: todas las unidades dan un saltito y levantan polvo.
func animar_marcha(equipo: String) -> void:
	Sonido.reproducir("turno")
	var i := 0
	for u in mapa.unidades_de(equipo):
		if u.datos()["movimiento"] == 0 or not u.visible:
			continue
		var base_y := u.position.y
		var tw := u.create_tween()
		tw.tween_interval(i * 0.04)
		tw.tween_property(u, "position:y", base_y - 5, 0.1).set_ease(Tween.EASE_OUT)
		tw.tween_property(u, "position:y", base_y, 0.12).set_ease(Tween.EASE_IN)
		tw.tween_callback(Efectos.chispas.bind(mapa, u.position + Vector2(0, 6), 6, 1.0, Color(0.75, 0.7, 0.6)))
		_numero_flotante(u.position, "+2", Color(1, 0.9, 0.4), 9)
		i += 1
	await get_tree().create_timer(0.4 + i * 0.04).timeout


## Radar: ondas verdes que salen del cuartel general.
func animar_radar(equipo: String) -> void:
	var cuartel := mapa.buscar_edificio("cuartel", equipo)
	var origen := mapa.celda_a_pos(cuartel) if mapa.en_mapa(cuartel) else camara.position
	for k in 3:
		Sonido.reproducir("seleccion", -2.0)
		Efectos.onda(mapa, origen, 520.0, Color(0.4, 1, 0.6), 1.2)
		await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(0.4).timeout


# ---------------------------------------------------------------- combate

## Resuelve un ataque con su animación. La usan el jugador y la IA.
## La unidad ataca en el mapa (los arqueros y magos lanzan un proyectil).
func ejecutar_ataque(atacante: Unidad, objetivo: Unidad) -> void:
	if not is_instance_valid(atacante) or not is_instance_valid(objetivo):
		return
	if not reglas.puede_atacar(atacante, objetivo) or atacante.ya_ataco:
		return
	await _embestida(atacante, objetivo)
	reglas.atacar(atacante, objetivo)


## Animación en el mapa: el atacante hace su ataque; los arqueros y magos lanzan un proyectil.
func _embestida(atacante: Unidad, objetivo: Unidad) -> void:
	var espera := 0.0 if modo_prueba else 1.0
	atacante.mirar_hacia(objetivo.position - atacante.position)
	if is_instance_valid(objetivo):
		objetivo.mirar_hacia(atacante.position - objetivo.position)
	atacante.reproducir("attack")
	await get_tree().create_timer(0.32 * espera).timeout
	if not is_instance_valid(objetivo):
		return
	if Hex.distancia(atacante.celda, objetivo.celda) > 1:
		Sonido.reproducir("canon")
		if not modo_prueba:
			await _lanzar_proyectil(atacante, objetivo)
	else:
		Sonido.reproducir("disparo")
		await get_tree().create_timer(0.12 * espera).timeout
	if is_instance_valid(objetivo):
		objetivo.reproducir("hit")
		Efectos.chispas(mapa, objetivo.position + Vector2(0, -22), 12, 2.4)


## Flecha (arqueros) o bola de energía (magos y otros) que viaja hasta el objetivo.
func _lanzar_proyectil(atacante: Unidad, objetivo: Unidad) -> void:
	var desde := atacante.position + Vector2(0, -26)
	var hasta := objetivo.position + Vector2(0, -22)
	var proyectil := Node2D.new()
	proyectil.z_index = 15
	if atacante.tipo == "antiaerea":   # arquero
		var flecha := Line2D.new()
		flecha.points = PackedVector2Array([Vector2(-9, 0), Vector2(9, 0)])
		flecha.width = 2.0
		flecha.default_color = Color(0.45, 0.3, 0.15)
		proyectil.add_child(flecha)
		var punta := Polygon2D.new()
		punta.polygon = PackedVector2Array([Vector2(9, -3), Vector2(14, 0), Vector2(9, 3)])
		punta.color = Color(0.85, 0.85, 0.9)
		proyectil.add_child(punta)
		proyectil.rotation = (hasta - desde).angle()
	else:
		var orbe := Polygon2D.new()
		var puntos := PackedVector2Array()
		for k in 16:
			puntos.append(Vector2.from_angle(TAU * k / 16.0) * 6.0)
		orbe.polygon = puntos
		orbe.color = Color(0.7, 0.4, 1.0) if equipo_de(atacante) == "azul" else Color(1.0, 0.45, 0.3)
		proyectil.add_child(orbe)
		var brillo := CPUParticles2D.new()
		brillo.amount = 14
		brillo.lifetime = 0.3
		brillo.spread = 180.0
		brillo.gravity = Vector2.ZERO
		brillo.initial_velocity_min = 8.0
		brillo.initial_velocity_max = 20.0
		brillo.scale_amount_min = 2.0
		brillo.scale_amount_max = 3.5
		brillo.color = orbe.color.lightened(0.4)
		proyectil.add_child(brillo)
	proyectil.position = desde
	mapa.add_child(proyectil)
	var tw := proyectil.create_tween()
	tw.tween_property(proyectil, "position", hasta, 0.28)
	await tw.finished
	proyectil.queue_free()


func equipo_de(u: Unidad) -> String:
	return u.equipo


## Número de daño flotando sobre la unidad golpeada, parpadeo y explosión si muere.
## Tres sonidos distintos: golpe normal, golpe crítico y unidad destruida.
func _mostrar_dano(atacante: Unidad, objetivo: Unidad, dano: int, critico := false) -> void:
	Sonido.reproducir(sonido_de_golpe(objetivo.vida <= 0, critico))
	if objetivo.vida <= 0:
		Efectos.explosion(mapa, objetivo.position + Vector2(0, -14), 3.0)
	if critico:
		_numero_flotante(objetivo.position + Vector2(0, -40), "¡CRÍTICO!", Color(1, 0.9, 0.2), 18)
		Efectos.chispas(mapa, objetivo.position + Vector2(0, -22), 18, 3.0, Color(1, 0.95, 0.4))
		sacudir_camara(3.0)
	_numero_flotante(objetivo.position + Vector2(0, -24), "-%d" % dano, Color(1, 0.35, 0.3), 24 if critico else 20)
	if objetivo.vida > 0:
		objetivo.destello()
	else:
		sacudir_camara(2.0)


static func sonido_de_golpe(destruida: bool, critico: bool) -> String:
	if destruida:
		return "destruccion"
	return "critico" if critico else "golpe"


## Pequeño temblor de pantalla (golpes críticos, destrucciones, bomba nuclear).
func sacudir_camara(fuerza: float, veces := 5) -> void:
	var tw := create_tween()
	for i in veces:
		tw.tween_property(camara, "offset", Vector2(randf_range(-fuerza, fuerza), randf_range(-fuerza, fuerza)), 0.03)
	tw.tween_property(camara, "offset", Vector2.ZERO, 0.04)


# ---------------------------------------------------------------- menú de acciones

func _construir_interfaz() -> void:
	menu = PanelContainer.new()
	menu.position = POS_MENU
	menu.visible = false
	caja_menu = VBoxContainer.new()
	caja_menu.add_theme_constant_override("separation", 3)
	menu.add_child(caja_menu)
	hud.add_child(menu)
	# Que quede debajo del menú de pausa y de la pantalla de fin (si no, se podría tocar a través de ellos).
	hud.move_child(menu, hud.get_node("%MenuPausa").get_index())


## opciones: lista de [texto, Callable, (deshabilitado)]. Un texto sin Callable es un título.
func _mostrar_menu(opciones: Array, referencia := Vector2i(-1, -1)) -> void:
	# Si el menú no cabe encima del espacio reservado abajo (letrero del tutorial),
	# se vuelve a armar con letra más pequeña hasta que quepa.
	var limite := get_viewport_rect().size.y - margen_inferior - 4.0
	for fuente in [FUENTE_MENU, 9, 8, 7]:
		_armar_menu(opciones, fuente)
		if POS_MENU.y + menu.size.y <= limite:
			break
	# Ponerlo en el lado contrario a la unidad, para no taparla.
	# Ponerlo en el lado contrario a la unidad, para no taparla.
	if referencia.x < 0:
		referencia = unidad_menu.celda if unidad_menu != null else reglas.celda_base(equipo_actual)
	menu.position.y = POS_MENU.y
	var a_la_derecha := not mapa.en_mapa(referencia) or _en_pantalla(referencia).x < get_viewport_rect().size.x / 2.0
	menu.position = Vector2(get_viewport_rect().size.x - menu.size.x - POS_MENU.x, POS_MENU.y) if a_la_derecha else POS_MENU
	menu.visible = true


func _armar_menu(opciones: Array, fuente: int) -> void:
	for h in caja_menu.get_children():
		caja_menu.remove_child(h)
		h.queue_free()
	var pequeno := fuente < FUENTE_MENU
	caja_menu.add_theme_constant_override("separation", 1 if pequeno else 3)
	for o in opciones:
		if o[1] == null:
			var titulo := Label.new()
			titulo.text = o[0]
			titulo.add_theme_font_size_override("font_size", mini(9, fuente))
			titulo.modulate = Color(0.8, 0.85, 1)
			caja_menu.add_child(titulo)
			continue
		var b := Button.new()
		b.text = o[0]
		b.disabled = o.size() > 2 and o[2]
		b.add_theme_font_size_override("font_size", fuente)
		if pequeno:  # botones más bajitos
			for estilo in ["normal", "hover", "pressed", "disabled"]:
				var caja: StyleBox = b.get_theme_stylebox(estilo).duplicate()
				caja.content_margin_top = 1
				caja.content_margin_bottom = 1
				b.add_theme_stylebox_override(estilo, caja)
		b.pressed.connect(o[1])
		caja_menu.add_child(b)
	menu.size = Vector2.ZERO
	menu.reset_size()


func _cerrar_menu() -> void:
	menu.visible = false
	resaltado.limpiar()
	objetivos_actuales.clear()
	_celdas_apuntar.clear()
	_area_apuntar = Callable()
	_celda_prevista = Vector2i(-1, -1)
	objetivo_previsto = Vector2i(-1, -1)
	unidad_menu = null
	hud.ocultar_info()
	estado = Estado.LIBRE


func _abrir_menu_unidad(u: Unidad) -> void:
	estado = Estado.MENU
	unidad_menu = u
	resaltado.limpiar()
	objetivos_actuales.assign(reglas.objetivos_de(u).filter(func(e): return mapa.se_ve(e.celda)))
	var puede_capturar := reglas.puede_capturar(u)
	var puede_golpear_centro := reglas.puede_atacar_centro_desde(u, u.celda)
	if objetivos_actuales.is_empty() and not puede_capturar and not puede_golpear_centro:
		# No hay nada que elegir: la unidad termina sola, sin preguntar.
		_accion_esperar()
		return
	var opciones := []
	if not objetivos_actuales.is_empty():
		# Los enemigos al alcance quedan marcados con su daño: tocar uno lo ataca.
		var celdas: Array[Vector2i] = []
		for o in objetivos_actuales:
			celdas.append(o.celda)
		resaltado.mostrar([], Resaltado.COLOR_MOVER, u.celda, celdas)
		for o in objetivos_actuales:
			var est := reglas.estimar(u, o, u.celda)
			resaltado.etiquetas[o.celda] = "✖" if est["destruye"] else "-%d" % est["dano"]
		resaltado.queue_redraw()
		opciones.append(["Toca un enemigo para atacar", null])
		estado = Estado.OBJETIVO
	if puede_capturar:
		var turnos := ceili(float(reglas.puntos_para_capturar(u.celda)) / maxi(1, u.vida))
		opciones.append(["Capturar (%d turno%s)" % [turnos, "s" if turnos > 1 else ""], _accion_capturar])
	if puede_golpear_centro:
		opciones.append(["Golpear Centro Urbano (-%d)" % reglas.dano_estructura(u), _accion_golpear_centro])
	opciones.append(["Esperar", _accion_esperar])
	_mostrar_menu(opciones)
	if not objetivos_actuales.is_empty():
		estado = Estado.OBJETIVO


func _accion_capturar() -> void:
	var u := unidad_menu
	_cerrar_menu()
	reglas.capturar(u)
	evento.emit("captura", u)


func _accion_golpear_centro() -> void:
	var u := unidad_menu
	_cerrar_menu()
	estado = Estado.MOVIENDO
	await atacar_centro_animado(u)
	estado = Estado.LIBRE


func _accion_esperar() -> void:
	var u := unidad_menu
	_cerrar_menu()
	reglas.marcar_lista(u)
	evento.emit("usada", u)


# ---------------------------------------------------------------- tienda: unidades y habilidades

func _on_tienda() -> void:
	if estado == Estado.SELECCIONADA:
		deseleccionar()
	if estado == Estado.LIBRE and not turno_ia and not juego_terminado:
		_abrir_compra()


func _abrir_compra() -> void:
	evento.emit("tienda", null)
	estado = Estado.MENU
	_mostrar_menu([
		["$%d   Población %d/%d" % [reglas.creditos[equipo_actual], reglas.poblacion(equipo_actual), reglas.limite_poblacion(equipo_actual)], null],
		[_texto_edad(), null],
		["Unidades", _menu_unidades],
		["Habilidades", _menu_habilidades],
		[_texto_mejora(), _mejorar_centro, reglas.motivo_no_mejora(equipo_actual) != ""],
		["Cerrar", _cerrar_menu],
	])


func _texto_edad() -> String:
	return "%s (nivel %d de %d)" % [Datos.EDADES[reglas.edad[equipo_actual] - 1]["nombre"], reglas.edad[equipo_actual], Datos.EDAD_MAX]


func _texto_mejora() -> String:
	if reglas.edad[equipo_actual] >= Datos.EDAD_MAX:
		return "Centro Urbano al máximo"
	var sig: Dictionary = Datos.EDADES[reglas.edad[equipo_actual]]
	var motivo := reglas.motivo_no_mejora(equipo_actual)
	return "Subir a %s  $%d" % [sig["nombre"], reglas.costo_mejora(equipo_actual)] + ("  (%s)" % motivo if motivo != "" else "")


## Sube el Centro Urbano a la siguiente edad: desbloquea unidades y cambia las habilidades.
func _mejorar_centro() -> void:
	if not reglas.mejorar_centro(equipo_actual):
		return
	Sonido.reproducir("captura")
	var cuartel := mapa.buscar_edificio("cuartel", equipo_actual)
	if mapa.en_mapa(cuartel):
		var pos := mapa.celda_a_pos(cuartel)
		Efectos.chispas(mapa, pos, 28, 3.0, Color(1, 0.85, 0.3), true)
		_numero_flotante(pos + Vector2(0, -50), Datos.EDADES[reglas.edad[equipo_actual] - 1]["nombre"], Color(1, 0.9, 0.4), 14)
	_cerrar_menu()


## Nombre de una unidad en la edad actual del equipo (Dragón en la Imperial, Helicóptero en la Industrial).
func _nombre_tienda(tipo: String) -> String:
	return Datos.nombre_unidad(tipo, reglas.edad[equipo_actual])


func _menu_unidades() -> void:
	var opciones: Array = [["Unidades  ($%d)" % reglas.creditos[equipo_actual], null]]
	for tipo in Datos.UNIDADES:
		var d: Dictionary = Datos.UNIDADES[tipo]
		var motivo := reglas.motivo_no_compra(tipo, equipo_actual)
		if motivo == "Obsoleta":
			continue
		var texto := "%s  $%d" % [_nombre_tienda(tipo), reglas.precio_de(tipo, equipo_actual)] + ("  (%s)" % motivo if motivo != "" else "")
		opciones.append([texto, _detalle_unidad.bind(tipo)])
	opciones.append(["Volver", _abrir_compra])
	_mostrar_menu(opciones)


func _menu_habilidades() -> void:
	var opciones: Array = [["Habilidades  ($%d) · %s" % [reglas.creditos[equipo_actual], Datos.EDADES[reglas.edad[equipo_actual] - 1]["nombre"]], null]]
	for nombre in Datos.habilidades_de_edad(reglas.edad[equipo_actual]):
		var h: Dictionary = Datos.HABILIDADES[nombre]
		if h.get("solo_niebla", false) and not mapa.niebla_activa:
			continue
		var precio := reglas.precio_habilidad(nombre, equipo_actual)
		var texto := "%s  $%d" % [h["nombre"], precio]
		opciones.append([texto, _detalle_habilidad.bind(nombre)])
	opciones.append(["Volver", _abrir_compra])
	_mostrar_menu(opciones)


## Ficha de una unidad en la tienda: para decidir si vale la pena comprarla.
func _detalle_unidad(tipo: String) -> void:
	var d: Dictionary = Datos.UNIDADES[tipo]
	var rango := str(d["rango_min"]) if d["rango_min"] == d["rango_max"] else "%d-%d" % [d["rango_min"], d["rango_max"]]
	var opciones: Array = [
		["%s  ·  $%d" % [_nombre_tienda(tipo), reglas.precio_de(tipo, equipo_actual)], null],
		["De la %s: pega x%.1f y recibe x%.2f" % [Datos.EDADES[reglas.edad[equipo_actual] - 1]["nombre"], Datos.TIER_DANO[reglas.edad[equipo_actual] - 1], Datos.TIER_RECIBIDO[reglas.edad[equipo_actual] - 1]], null],
		["♥%d · Mov %d · Alcance %s%s" % [d["vida_max"], d["movimiento"], rango, " · Vuela" if d.get("aerea", false) else ""], null],
		["Fuerte contra: " + Datos.nombres(Datos.gana_a(tipo)), null],
		["Débil contra: " + Datos.nombres(Datos.pierde_contra(tipo)), null],
		["Daño a cada unidad (con crítico %d%%):" % int(Reglas.PROB_CRITICO * 100), null],
	]
	var linea := []
	for t in Datos.UNIDADES:
		var base: int = Datos.dano_base(tipo, t)
		var dano := int(round(base / 10.0))
		var texto := "%s —" % _nombre_tienda(t) if base == 0 else "%s %d (%d)" % [_nombre_tienda(t), dano, int(ceil(dano * Reglas.MULT_CRITICO))]
		linea.append(texto)
		if linea.size() == 2:
			opciones.append(["   " + "  ·  ".join(linea), null])
			linea = []
	if d.get("construccion", false):
		opciones.append(["Solo junto a tu Centro Urbano. No se mueve.", null])
	var motivo := reglas.motivo_no_compra(tipo, equipo_actual)
	opciones.append(["Comprar $%d" % reglas.precio_de(tipo, equipo_actual) + ("  (%s)" % motivo if motivo != "" else ""), _comprar.bind(tipo), motivo != ""])
	opciones.append(["Volver", _menu_unidades])
	_mostrar_menu(opciones)


## Ficha de una habilidad en la tienda.
func _detalle_habilidad(nombre: String) -> void:
	var h: Dictionary = Datos.HABILIDADES[nombre]
	var precio := reglas.precio_habilidad(nombre, equipo_actual)
	var opciones: Array = [["%s  ·  $%d" % [h["nombre"], precio], null], [h["texto"], null]]
	match nombre:
		"bombardeo", "flechas":
			opciones.append(["%d de daño a cada enemigo del área. Deja mínimo 1 de vida." % h["dano"], null])
		"nuclear":
			opciones.append(["Centro: 10 de daño · cerca: 8 · borde: 5", null])
		"reparacion":
			opciones.append(["+%d de vida (sin pasar del máximo)" % Datos.VIDA_REPARACION, null])
	opciones.append(["El precio sube 50%% con cada uso (usada %d veces)" % reglas.usos_habilidad[equipo_actual].get(nombre, 0), null])
	opciones.append(["Usar $%d" % precio, _usar_habilidad.bind(nombre), not reglas.puede_pagar_habilidad(nombre, equipo_actual)])
	opciones.append(["Volver", _menu_habilidades])
	_mostrar_menu(opciones)


func _comprar(tipo: String) -> void:
	if Datos.UNIDADES[tipo].get("construccion", false):
		_apuntar(reglas.celdas_torreta(equipo_actual), "Toca dónde construir la torreta", _construir_torreta)
		return
	if reglas.comprar(tipo, equipo_actual):
		Sonido.reproducir("compra")
		evento.emit("compra", tipo)
	_cerrar_menu()


func _construir_torreta(celda: Vector2i) -> void:
	if reglas.comprar("torreta", equipo_actual, celda):
		Sonido.reproducir("compra")
		evento.emit("compra", "torreta")


func _usar_habilidad(nombre: String) -> void:
	match nombre:
		"reparacion":
			var heridas: Array[Vector2i] = []
			for u in mapa.unidades_de(equipo_actual):
				if u.vida < u.datos()["vida_max"]:
					heridas.append(u.celda)
			_apuntar(heridas, "Toca la unidad a reparar", _reparar)
		"bombardeo":
			_apuntar(_celdas_visibles(), "Bombardeo: toca dónde caerá (7 casillas)", _bombardear.bind("bombardeo"), true, _area_bombardeo.bind("bombardeo"))
		"marcha":
			_cerrar_menu()
			if reglas.usar_marcha(equipo_actual):
				estado = Estado.MOVIENDO
				await animar_marcha(equipo_actual)
				estado = Estado.LIBRE
		"nuclear":
			var visibles: Array[Vector2i] = []
			for y in mapa.alto:
				for x in mapa.ancho:
					if mapa.se_ve(Vector2i(x, y)):
						visibles.append(Vector2i(x, y))
			_apuntar(visibles, "Bomba nuclear: toca el centro (¡también le pega a lo tuyo!)", _lanzar_nuclear, true, reglas.area_nuclear)
		"radar":
			_cerrar_menu()
			if reglas.usar_radar(equipo_actual):
				estado = Estado.MOVIENDO
				await animar_radar(equipo_actual)
				estado = Estado.LIBRE
		"flechas":
			_apuntar(_celdas_visibles(), "Lluvia de flechas: toca dónde caerán (7 casillas)", _bombardear.bind("flechas"), true, _area_bombardeo.bind("flechas"))
		"muralla":
			_apuntar(_celdas_de_unidades(func(u): return true), "Toca la unidad a proteger", _efecto_en_unidad.bind("muralla"))
		"aliento":
			_apuntar(_celdas_de_unidades(func(u): return u.ya_se_movio or u.ya_ataco), "Toca la unidad que vuelve a actuar", _efecto_en_unidad.bind("aliento"))
		"ascenso":
			_apuntar(_celdas_de_unidades(func(u): return u.rango < Unidad.MAX_RANGO), "Toca la unidad a ascender", _efecto_en_unidad.bind("ascenso"))
		"asedio":
			_apuntar(_celdas_enemigas(), "Fuego de asedio: toca un enemigo", _efecto_en_unidad.bind("asedio"))
		"paralisis":
			_apuntar(_celdas_enemigas(), "Parálisis: toca un enemigo", _efecto_en_unidad.bind("paralisis"))
		"grito", "bendicion", "blindaje", "paracaidistas":
			_cerrar_menu()
			estado = Estado.MOVIENDO
			await _efecto_global(nombre, equipo_actual)
			estado = Estado.LIBRE


func _celdas_visibles() -> Array[Vector2i]:
	var todas: Array[Vector2i] = []
	for y in mapa.alto:
		for x in mapa.ancho:
			if mapa.se_ve(Vector2i(x, y)):
				todas.append(Vector2i(x, y))
	return todas


## Casillas de tus unidades que cumplen una condición.
func _celdas_de_unidades(condicion: Callable) -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	for u in mapa.unidades_de(equipo_actual):
		if condicion.call(u):
			lista.append(u.celda)
	return lista


## Casillas de enemigos que se ven.
func _celdas_enemigas() -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	for u in mapa.unidades_de(reglas.otro_equipo(equipo_actual)):
		if mapa.se_ve(u.celda):
			lista.append(u.celda)
	return lista


## Área del bombardeo / lluvia de flechas: la casilla y sus 6 vecinas; solo daña enemigos y no destruye.
func _area_bombardeo(centro: Vector2i, nombre := "bombardeo") -> Dictionary:
	var area := {}
	for c in Hex.en_radio(centro, 1):
		if mapa.en_mapa(c):
			var u := mapa.unidad_en(c)
			if u == null or u.equipo != equipo_actual:
				area[c] = Datos.HABILIDADES[nombre]["dano"]
	return area


## Primero la animación y después el efecto, para que el daño aparezca cuando caen las bombas.
func _bombardear(centro: Vector2i, nombre := "bombardeo") -> void:
	if not reglas.puede_pagar_habilidad(nombre, equipo_actual):
		return
	estado = Estado.MOVIENDO
	if nombre == "flechas":
		await animar_flechas(centro)
	else:
		await animar_bombardeo(centro, equipo_actual)
	reglas.usar_bombardeo(equipo_actual, centro, nombre)
	estado = Estado.LIBRE


## Habilidades que se aplican a una sola unidad (muralla, segundo aliento, ascenso, asedio, parálisis).
func _efecto_en_unidad(celda: Vector2i, nombre: String) -> void:
	var u := mapa.unidad_en(celda)
	if u == null or not reglas.puede_pagar_habilidad(nombre, equipo_actual):
		return
	estado = Estado.MOVIENDO
	await enfocar(u)
	var color := Color(0.5, 0.8, 1.0)
	var texto := ""
	var ok := false
	match nombre:
		"muralla":
			ok = reglas.usar_muralla(equipo_actual, u)
			texto = "+%d defensa" % Datos.DEFENSA_MURALLA
		"aliento":
			ok = reglas.usar_aliento(equipo_actual, u)
			texto = "¡Otra vez!"
			color = Color(1, 0.9, 0.4)
		"ascenso":
			ok = reglas.usar_ascenso(equipo_actual, u)
			texto = "¡Ascenso!"
			color = Color(1, 0.85, 0.3)
		"asedio":
			await _animar_asedio(u)
			ok = reglas.usar_asedio(equipo_actual, u)
			texto = ""
		"paralisis":
			ok = reglas.usar_paralisis(equipo_actual, u)
			texto = "Paralizado"
			color = Color(0.6, 0.8, 1.0)
	if ok:
		Sonido.reproducir("captura")
		Efectos.chispas(mapa, u.position + Vector2(0, -10), 18, 2.5, color, true)
		if texto != "":
			_numero_flotante(u.position + Vector2(0, -36), texto, color, 12)
		await get_tree().create_timer(0.5 if not modo_prueba else 0.0).timeout
	estado = Estado.LIBRE


## Habilidades sin objetivo: grito de guerra, bendición, blindaje y paracaidistas.
func _efecto_global(nombre: String, equipo: String) -> void:
	var unidades := mapa.unidades_de(equipo)
	var color := Color(1, 0.9, 0.4)
	var texto := ""
	var ok := false
	match nombre:
		"grito":
			ok = reglas.usar_grito(equipo)
			texto = "¡Grito de guerra!"
			color = Color(1, 0.6, 0.3)
		"bendicion":
			ok = reglas.usar_bendicion(equipo)
			texto = "Bendición"
			color = Color(0.5, 1, 0.6)
		"blindaje":
			ok = reglas.usar_blindaje(equipo)
			texto = "Blindaje"
			color = Color(0.6, 0.8, 1.0)
		"paracaidistas":
			var nuevas := reglas.usar_paracaidistas(equipo)
			ok = not nuevas.is_empty()
			unidades = []
			for n in nuevas:
				unidades.append(n)
			texto = "¡Paracaidistas!"
	if not ok:
		return
	Sonido.reproducir("turno")
	var i := 0
	for u in unidades:
		if not u.visible:
			continue
		get_tree().create_timer(0.05 * i).timeout.connect(Efectos.chispas.bind(mapa, u.position + Vector2(0, -10), 12, 2.0, color, true))
		i += 1
	if not unidades.is_empty():
		_numero_flotante(unidades[0].position + Vector2(0, -40), texto, color, 12)
	await get_tree().create_timer(0.6 if not modo_prueba else 0.0).timeout


## Una bola de fuego cae sobre el enemigo elegido.
func _animar_asedio(objetivo: Unidad) -> void:
	var bola := Polygon2D.new()
	var pts := PackedVector2Array()
	for k in 14:
		pts.append(Vector2.from_angle(TAU * k / 14.0) * 5.0)
	bola.polygon = pts
	bola.color = Color(1.0, 0.55, 0.15)
	bola.z_index = 24
	bola.position = objetivo.position + Vector2(-60, -150)
	mapa.add_child(bola)
	Sonido.reproducir("disparo")
	var tw := bola.create_tween()
	tw.tween_property(bola, "position", objetivo.position + Vector2(0, -12), 0.3 if not modo_prueba else 0.01).set_ease(Tween.EASE_IN)
	await tw.finished
	bola.queue_free()
	Efectos.explosion(mapa, objetivo.position + Vector2(0, -12), 1.6)
	Sonido.reproducir("explosion", -3.0)


## Lluvia de flechas: muchas flechas caen del cielo sobre el área.
func animar_flechas(centro: Vector2i) -> void:
	await enfocar_celda(centro)
	Sonido.reproducir("disparo")
	var celdas: Array[Vector2i] = []
	for c in Hex.en_radio(centro, 1):
		if mapa.en_mapa(c):
			celdas.append(c)
	for i in 18:
		var destino := mapa.celda_a_pos(celdas[i % celdas.size()]) + Vector2(randf_range(-9, 9), randf_range(-5, 5))
		var flecha := Line2D.new()
		flecha.points = PackedVector2Array([Vector2(0, 0), Vector2(-3, -12)])
		flecha.width = 1.5
		flecha.default_color = Color(0.85, 0.75, 0.5)
		flecha.z_index = 24
		flecha.position = destino + Vector2(-20, -120)
		mapa.add_child(flecha)
		var tw := flecha.create_tween()
		tw.tween_interval(0.03 * i if not modo_prueba else 0.0)
		tw.tween_property(flecha, "position", destino, 0.25 if not modo_prueba else 0.01).set_ease(Tween.EASE_IN)
		tw.tween_callback(func():
			Efectos.chispas(mapa, destino, 3, 0.8, Color(0.9, 0.8, 0.5))
			flecha.queue_free())
	await get_tree().create_timer(0.9 if not modo_prueba else 0.0).timeout


func _lanzar_nuclear(centro: Vector2i) -> void:
	if not reglas.puede_pagar_habilidad("nuclear", equipo_actual):
		return
	estado = Estado.MOVIENDO
	await animar_nuclear(centro)
	reglas.usar_nuclear(equipo_actual, centro)
	estado = Estado.LIBRE


func _reparar(celda: Vector2i) -> void:
	var u := mapa.unidad_en(celda)
	if u == null or not reglas.puede_pagar_habilidad("reparacion", equipo_actual):
		return
	estado = Estado.MOVIENDO
	await animar_reparacion(u)
	reglas.usar_reparacion(equipo_actual, u)
	estado = Estado.LIBRE


## Modo "apuntar": se resaltan las casillas válidas y el siguiente toque decide.
func _apuntar(celdas: Array[Vector2i], instruccion: String, accion: Callable, sin_resaltar := false,
		area := Callable()) -> void:
	if celdas.is_empty():
		_cerrar_menu()
		return
	_mostrar_menu([[instruccion, null], ["Cancelar", _cerrar_menu]])
	_celdas_apuntar = celdas
	_al_apuntar = accion
	_area_apuntar = area
	_celda_prevista = Vector2i(-1, -1)
	_instruccion_apuntar = instruccion
	if not sin_resaltar:
		resaltado.mostrar(celdas, Color(1, 0.85, 0.3, 0.45), Vector2i(-1, -1))
	estado = Estado.APUNTAR


## Muestra en el mapa el área que afectaría la habilidad y el daño sobre cada unidad.
func _previsualizar_area(centro: Vector2i) -> void:
	_celda_prevista = centro
	var area: Dictionary = _area_apuntar.call(centro)
	var celdas: Array[Vector2i] = []
	celdas.assign(area.keys())
	resaltado.mostrar(celdas, Color(1, 0.25, 0.1, 0.4), centro)
	var afectadas := 0
	for c in area:
		var u := _unidad_visible(c)
		if u != null:
			var no_destruye := _al_apuntar != _lanzar_nuclear  # solo la bomba nuclear destruye
			var dano: int = mini(area[c], u.vida - 1) if no_destruye else mini(area[c], u.vida)
			resaltado.etiquetas[c] = ("✖" if dano >= u.vida else "-%d" % dano)
			afectadas += 1
	resaltado.queue_redraw()
	_mostrar_menu([[_instruccion_apuntar, null],
		["Afecta %d unidad%s. Toca otra vez para lanzar" % [afectadas, "es" if afectadas != 1 else ""], null],
		["Cancelar", _cerrar_menu]], centro)
	Sonido.reproducir("seleccion", -6.0)


# ---------------------------------------------------------------- turnos

## Cambia de equipo, reactiva sus unidades, paga el ingreso y,
## si le toca a la máquina, juega la IA y devuelve el turno.
func terminar_turno() -> void:
	if estado == Estado.MOVIENDO or turno_ia or juego_terminado:
		return
	if unidad_menu != null:  # quedó a medias: se da por usada
		reglas.marcar_lista(unidad_menu)
	_cerrar_menu()
	deseleccionar()
	equipo_actual = "rojo" if equipo_actual == "azul" else "azul"
	if equipo_actual == "azul":
		numero_turno += 1
	for u in mapa.unidades_de(equipo_actual):
		u.reiniciar_turno()
	reglas.al_empezar_turno(equipo_actual)
	reglas.revisar_victoria()
	_actualizar_hud()
	if juego_terminado:
		return
	if equipo_actual == ia.equipo:
		turno_ia = true
		hud.bloquear_botones(true)
		if not modo_prueba:
			await hud.mostrar_cartel("TURNO DEL ROJO", Color(0.8, 0.2, 0.2))
		if tutorial == null:  # en el tutorial el rojo se queda quieto
			await ia.jugar_turno()
		turno_ia = false
		hud.bloquear_botones(false)
		if not juego_terminado:
			terminar_turno()
	else:
		evento.emit("turno_azul", numero_turno)
		_autoguardar()
		if not modo_prueba:
			await hud.mostrar_cartel("TU TURNO", Color(0.2, 0.45, 0.9))


func _on_partida_terminada(ganador: String) -> void:
	terminar_partida(ganador)


## Muestra la pantalla de victoria o derrota con las estadísticas. ganador: "azul" o "rojo".
func terminar_partida(ganador: String) -> void:
	juego_terminado = true
	if _guardable and not modo_prueba:
		Guardado.borrar()  # la partida terminó: ya no hay nada que continuar
	_cerrar_menu()
	deseleccionar()
	var nuevos: Array = []
	if _cuenta_progreso():
		_revisar_veteranos()
		nuevos = Progreso.registrar_partida({"ganador": ganador, "motivo": _motivo_victoria(ganador),
			"turnos": numero_turno, "dificultad": Config.dificultad, "niebla": mapa.niebla_activa,
			"azul": reglas.estadisticas.get("azul", {})})
	# La pantalla final casi no tiene espacio: si hay logros nuevos, uno de ellos reemplaza una fila.
	var nota := ""
	if not modo_prueba and not _cuenta_progreso():
		nota = "tutorial" if tutorial != null else "truco"
	var texto := _texto_estadisticas(not nuevos.is_empty(), nota)
	if nuevos.size() == 1:
		texto += "\n★ Logro nuevo: %s" % Progreso.nombre_de(nuevos[0])
	elif nuevos.size() > 1:
		texto += "\n★ %d logros nuevos (míralos en Logros)" % nuevos.size()
	hud.mostrar_fin(ganador, texto)


## Cómo ganó "ganador": "conquista" (capturó el Centro Urbano), "demolicion" (lo destruyó)
## o "aniquilacion" (se quedó sin ejército).
func _motivo_victoria(ganador: String) -> String:
	var rival := reglas.otro_equipo(ganador)
	var centro: Vector2i = reglas._cuarteles.get(rival, Vector2i(-1, -1))
	if mapa.en_mapa(centro) and mapa.dueno_en(centro) != rival:
		return "conquista"
	if reglas.vida_centro.get(rival, 1) <= 0:
		return "demolicion"
	return "aniquilacion"


## Texto de la pantalla final. Con sin_compradas se quita esa fila para dejar espacio a un logro nuevo.
func _texto_estadisticas(sin_compradas := false, nota := "") -> String:
	if reglas.estadisticas.is_empty():
		return ""
	var a: Dictionary = reglas.estadisticas["azul"]
	var r: Dictionary = reglas.estadisticas["rojo"]
	var filas := [
		["", "Tú", "Rojo"],
		["Unidades destruidas", a["destruidas"], r["destruidas"]],
		["Unidades perdidas", a["perdidas"], r["perdidas"]],
		["Ciudades capturadas", a["capturadas"], r["capturadas"]],
	]
	if not sin_compradas:
		filas.append(["Unidades compradas", a["compradas"], r["compradas"]])
	filas.append(["Habilidades usadas", a["habilidades"], r["habilidades"]])
	filas.append(["Dinero gastado", "$%d" % a["gastado"], "$%d" % r["gastado"]])
	var texto := "Turnos: %d · %s%s\n" % [numero_turno, Datos.DIFICULTADES[Config.dificultad]["nombre"],
		" · sin logros (%s)" % nota if nota != "" else ""]
	for f in filas:
		texto += "%-20s %6s %6s\n" % [f[0], str(f[1]), str(f[2])]
	return texto.strip_edges(false, true)


func _actualizar_hud() -> void:
	var quien := "Tú" if equipo_actual == "azul" else "Rojo"
	var texto := "Turno %d · %s\n$%d · Pob %d/%d   (Rojo $%d)" % [numero_turno, quien,
		reglas.creditos.get("azul", 0), reglas.poblacion("azul") if reglas.mapa else 0,
		reglas.limite_poblacion("azul") if reglas.mapa else 0, reglas.creditos.get("rojo", 0)]
	hud.mostrar_estado(texto)


## Botón "atrás" de Android: abre o cierra el menú de pausa.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not turno_ia:
		if hud.hay_menu_abierto():
			hud.cerrar_pausa()
		else:
			hud.abrir_pausa()
