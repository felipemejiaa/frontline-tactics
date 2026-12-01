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
## Unidades del jugador que van caminando: mientras caminan se puede seguir jugando con las demás.
var caminando := {}
## Ataques que esperan a que su unidad llegue (y a que el jugador no esté en medio de algo).
var _ataques_en_espera := 0
## Se está terminando el turno: ya no se acepta nada nuevo.
var _terminando := false
## Las pruebas automáticas esperan a que cada unidad llegue (salvo la que prueba esto mismo).
var paralelo_en_prueba := false
var menu: PanelContainer
var caja_menu: VBoxContainer
## Al apuntar una habilidad o una torre: casillas válidas y qué hacer al tocar una.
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
## Dedos que tocan la pantalla ahora (índice → posición), para el pellizco con dos dedos.
var _dedos := {}
var _pellizco_dist := 0.0
var _pellizco_medio := Vector2.ZERO


func _ready() -> void:
	Sonido.iniciar()
	Unidad.animar_pasos = not modo_prueba
	if not modo_prueba:
		Sonido.musica.call_deferred(true, "partida")
	add_child(camara)
	camara.make_current()
	Ambiente.capa_de_color(self)
	reglas = Reglas.new()
	add_child(reglas)
	reglas.partida_terminada.connect(_on_partida_terminada)
	reglas.creditos_cambiados.connect(func(_e, _c): _actualizar_hud())
	reglas.unidad_atacada.connect(_mostrar_dano)
	reglas.unidad_danada.connect(_mostrar_dano_meteoros)
	reglas.unidad_curada.connect(_mostrar_curacion)
	reglas.unidad_quemada.connect(func(u: Unidad, dano: int):
		if mapa.se_ve(u.celda):
			_numero_flotante(u.position, "-%d" % dano, Color(1, 0.55, 0.15))
			_llamarada(u)
			Sonido.reproducir("chisporroteo", -3.0))
	reglas.unidad_envenenada.connect(func(u: Unidad, dano: int):
		if is_instance_valid(u) and mapa.se_ve(u.celda):
			_numero_flotante(u.position, "-%d" % dano, Color(0.6, 1.0, 0.35))
			Efectos.chispas(mapa, u.position + Vector2(0, -16), 10, 1.4, Color(0.7, 0.4, 1.0), true)
			Sonido.reproducir("burbujas", -3.0))
	reglas.ciudad_capturada.connect(_celebrar_captura)
	reglas.centro_danado.connect(_mostrar_dano_centro)
	reglas.base_temporal_asignada.connect(_avisar_base_temporal)
	reglas.milicia_activada.connect(_avisar_milicia)
	reglas.unidad_se_cubre.connect(cubrirse)
	reglas.estado_aplicado.connect(mostrar_estado)
	reglas.edad_subida.connect(_avisar_edad)
	reglas.reliquia_tomada.connect(_celebrar_reliquia)
	reglas.reliquias_descubiertas.connect(_avisar_reliquia_encontrada)
	hud.tienda_pedida.connect(_on_tienda)
	hud.truco_dinero.connect(_alternar_dinero_infinito)
	hud.guardar_y_salir_pedido.connect(_guardar_y_salir)
	unidad_movida.connect(_on_unidad_movida)
	_construir_interfaz()
	hud.terminar_turno_pedido.connect(_pedir_terminar_turno)
	hud.nuevo_mapa_pedido.connect(nuevo_mapa)
	reglas.unidad_atacada.connect(func(a, _o, _d, _c): if a.equipo == "azul": evento.emit("ataque", a))
	reglas.unidad_atacada.connect(func(a, _o, _d, critico): if a.equipo == "azul" and critico: _logro("golpe_critico"))
	reglas.habilidad_usada.connect(func(nombre, equipo): if equipo == "azul" and nombre == "cataclismo": _logro("cataclismo"))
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
		mapa.actualizar_vision("azul", reglas.halcon_activo.has("azul"))


## Genera un mapa aleatorio. Con semilla_fija >= 0 repite siempre el mismo mapa.
func nuevo_mapa(semilla_fija: int = -1) -> void:
	if estado == Estado.MOVIENDO or turno_ia:
		return
	deseleccionar()
	semilla = semilla_fija if semilla_fija >= 0 else randi()
	var generado := GeneradorMapa.new().generar(semilla, Config.tamano_mapa)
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
	mapa.crear_unidad("caballeria", "azul", Vector2i(3, 2))
	mapa.crear_unidad("catapulta", "azul", Vector2i(1, 6))
	mapa.crear_unidad("infanteria", "rojo", Vector2i(13, 4))
	mapa.crear_unidad("caballeria", "rojo", Vector2i(12, 2))
	mapa.crear_unidad("catapulta", "rojo", Vector2i(14, 6))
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
	_configurar_objetivos()
	reglas.al_empezar_turno(equipo_actual)  # el azul cobra al empezar
	mapa.niebla_activa = Config.niebla and not modo_prueba and tutorial == null
	mapa.actualizar_vision("azul")
	mapa.position = Vector2.ZERO
	var centro_urbano := mapa.buscar_edificio("centro", "azul")
	camara.position = _limitar_camara(mapa.celda_a_pos(centro_urbano) if mapa.en_mapa(centro_urbano) else Vector2.ZERO)
	camara.reset_smoothing()
	_actualizar_hud()
	if not modo_prueba:
		hud.mostrar_cartel("TU TURNO", Color(0.2, 0.45, 0.9))


## Formas de ganar opcionales (Maravilla y Reliquias) según "Nueva partida".
## El tutorial y las pruebas automáticas juegan sin ellas.
func _configurar_objetivos() -> void:
	var partida_normal := not modo_prueba and tutorial == null
	reglas.modo_maravilla = Config.maravilla and partida_normal
	reglas.modo_reliquias = Config.reliquias and partida_normal
	reglas.turno = numero_turno
	if reglas.modo_reliquias:
		reglas.colocar_reliquias()
		if not modo_prueba:
			hud.mostrar_aviso.call_deferred("Hay %d reliquias escondidas por el mapa, en lugares parejos para los dos reinos. ¡Explora para encontrarlas!" % Datos.NUM_RELIQUIAS, 5.0)


## Texto corto de los objetivos para la barra de arriba.
func _texto_objetivos() -> String:
	if reglas.mapa == null:
		return ""
	var partes: Array[String] = []
	if reglas.modo_reliquias and not reglas.reliquias.is_empty():
		var halladas: int = reglas.reliquias_vistas["azul"].size()
		partes.append("Reliquias %d/%d" % [reglas.reliquias_de("azul"), reglas.reliquias.size()]
			+ (" (halladas %d)" % halladas if halladas < reglas.reliquias.size() else ""))
	if reglas.modo_maravilla:
		for e in ["azul", "rojo"]:
			if reglas.maravilla_de(e) != null:
				partes.append("Maravilla %s %d/%d" % ["tuya" if e == "azul" else "roja", reglas.turnos_maravilla[e], Datos.TURNOS_MARAVILLA])
	return " · ".join(partes)


## Avisos de objetivos al empezar tu turno (reliquias, Maravilla).
func _avisar_objetivos() -> void:
	if modo_prueba:
		return
	if reglas.modo_reliquias and reglas.turnos_reliquias["rojo"] > 0:
		hud.mostrar_aviso("¡El rojo tiene todas las reliquias! Gana en %d turno(s) si no le quitas una." % (Datos.TURNOS_RELIQUIAS - reglas.turnos_reliquias["rojo"]), 5.0)
	if reglas.modo_maravilla and reglas.maravilla_de("rojo") != null:
		hud.mostrar_aviso("¡La Maravilla roja sigue en pie! Gana en %d turno(s) si no la destruyes." % (Datos.TURNOS_MARAVILLA - reglas.turnos_maravilla["rojo"]), 5.0)


## Se construyó una Maravilla: cartel para los dos reinos.
func anunciar_maravilla(equipo: String) -> void:
	if modo_prueba:
		return
	Sonido.reproducir("victoria", -6.0)
	if equipo == "azul":
		Espectaculo.cartel(self, "¡MARAVILLA CONSTRUIDA!", Color(1, 0.85, 0.4), "Si resiste %d turnos, ganas la partida" % Datos.TURNOS_MARAVILLA)
	else:
		Espectaculo.cartel(self, "¡EL ROJO CONSTRUYÓ UNA MARAVILLA!", Color(1, 0.4, 0.3), "Destrúyela antes de %d turnos o perderás" % Datos.TURNOS_MARAVILLA)


## El jugador encontró una reliquia escondida.
func _avisar_reliquia_encontrada(equipo: String, celdas: Array) -> void:
	_actualizar_hud()
	if equipo != "azul" or modo_prueba:
		return
	for c in celdas:
		var pos := mapa.celda_a_pos(c)
		Efectos.onda(mapa, pos, 60.0, Color(1, 0.9, 0.5), 0.7)
		Efectos.chispas(mapa, pos + Vector2(0, -16), 20, 1.8, Color(1, 0.9, 0.5), true)
	Sonido.reproducir("coro", -8.0)
	hud.mostrar_aviso("¡Encontraste una reliquia! Párate encima para tomarla.", 3.5)


## Una unidad tomó una reliquia: destello dorado y aviso.
func _celebrar_reliquia(celda: Vector2i, equipo: String) -> void:
	_actualizar_hud()
	if modo_prueba:
		return
	var pos := mapa.celda_a_pos(celda)
	Efectos.onda(mapa, pos, 50.0, Color(1, 0.85, 0.35), 0.6)
	Efectos.chispas(mapa, pos + Vector2(0, -14), 18, 1.8, Color(1, 0.9, 0.5), true)
	Sonido.reproducir("captura")
	var quien := "Tomaste" if equipo == "azul" else "El rojo tomó"
	hud.mostrar_aviso("%s una reliquia (%d/%d)" % [quien, reglas.reliquias_de(equipo), reglas.reliquias.size()], 3.0)


func _reiniciar_truco() -> void:
	uso_truco = false
	Reglas.dinero_infinito = false


## Retoma la partida guardada (botón "Continuar"). Devuelve false si no se pudo.
func continuar_partida() -> bool:
	var datos := Guardado.leer()
	if datos.is_empty():
		return false
	var generado := GeneradorMapa.new().generar(int(datos["semilla"]), str(datos.get("tamano", "mediano")))
	if generado.is_empty():
		return false
	Config.tamano_mapa = str(datos.get("tamano", "mediano"))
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
	var centro_urbano := mapa.buscar_edificio("centro", "azul")
	camara.position = _limitar_camara(mapa.celda_a_pos(centro_urbano) if mapa.en_mapa(centro_urbano) else Vector2.ZERO)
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
	# Pellizco con dos dedos: Android no manda gestos de zoom, solo los toques de cada dedo.
	if event is InputEventScreenTouch:
		if event.pressed:
			_dedos[event.index] = event.position
		else:
			_dedos.erase(event.index)
		_pellizco_dist = 0.0
		if _dedos.size() >= 2:
			# Con dos dedos ya no es un toque ni un arrastre de un dedo.
			_arrastrando = true
			_presion_larga_hecha = true
		return
	if event is InputEventScreenDrag:
		_dedos[event.index] = event.position
		if _dedos.size() >= 2:
			_pellizcar()
		return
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
		if _dedos.size() >= 2:
			return  # el pellizco ya mueve la cámara
		if not _arrastrando and event.position.distance_to(_inicio_toque) > UMBRAL_ARRASTRE:
			_arrastrando = true
		if _arrastrando:
			camara.position = _limitar_camara(camara.position - event.relative / camara.zoom.x)


const ZOOM_MIN := 0.25
const ZOOM_MAX := 2.0


## Acerca o aleja la cámara (rueda del ratón o pellizco en el celular).
## Si se da un punto de la pantalla, lo que está bajo ese punto se queda quieto.
func cambiar_zoom(factor: float, foco := Vector2(-1, -1)) -> void:
	var antes := camara.zoom.x
	var z := clampf(antes * factor, ZOOM_MIN, ZOOM_MAX)
	camara.zoom = Vector2(z, z)
	if foco.x >= 0.0:
		var desde_centro := foco - get_viewport_rect().size / 2.0
		camara.position += desde_centro * (1.0 / antes - 1.0 / z)
	camara.position = _limitar_camara(camara.position)


## Dos dedos: separarlos acerca, juntarlos aleja y moverlos juntos desplaza el mapa.
func _pellizcar() -> void:
	var claves := _dedos.keys()
	var a: Vector2 = _dedos[claves[0]]
	var b: Vector2 = _dedos[claves[1]]
	var dist := a.distance_to(b)
	var medio := (a + b) / 2.0
	if _pellizco_dist > 1.0 and dist > 1.0:
		camara.position -= (medio - _pellizco_medio) / camara.zoom.x
		cambiar_zoom(dist / _pellizco_dist, medio)
	_pellizco_dist = dist
	_pellizco_medio = medio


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
	elif _es_centro(celda) and estado in [Estado.LIBRE, Estado.SELECCIONADA]:
		abrir_centro(celda)   # mantener presionado el Centro (aunque haya alguien encima) abre su ficha
		return
	else:
		var u := _unidad_visible(celda)
		if u != null:
			hud.mostrar_info(_texto_info(u, true), _en_pantalla(celda).x < get_viewport_rect().size.x / 2.0)
	Sonido.reproducir("seleccion", -8.0)


func _es_centro(celda: Vector2i) -> bool:
	return mapa.en_mapa(celda) and mapa.terreno_en(celda) == "centro" and mapa.dueno_en(celda) != ""


## Unidad que el jugador puede ver en esa casilla (con niebla, las enemigas escondidas no cuentan).
func _unidad_visible(celda: Vector2i) -> Unidad:
	var u := mapa.unidad_en(celda)
	if u != null and u.equipo != equipo_actual and not mapa.se_ve(celda):
		return null
	if u != null and caminando.has(u):
		return null   # todavía va en camino
	return u


func tocar_celda(celda: Vector2i) -> void:
	if turno_ia or juego_terminado or _terminando:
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
			if u == null and _es_centro(celda):
				abrir_centro(celda)
			elif u != null and _pendiente_de_ordenes(u):
				_abrir_menu_unidad(u)   # ya caminó pero todavía puede atacar o capturar
			elif u != null:
				seleccionar(u)
			elif celda == reglas.celda_compra(equipo_actual):
				_abrir_compra()
		Estado.SELECCIONADA:
			if _puede_mover(seleccionada) and ataques_posibles.has(celda):
				# Tocar un enemigo marcado en rojo: la unidad va y lo ataca (el daño ya se ve encima).
				# Si la casilla es el Centro Urbano vacío, lo golpea (no se puede entrar).
				var blanco = mapa.unidad_en(celda)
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
				if otra == null and _es_centro(celda):
					abrir_centro(celda)
				elif otra != null and otra != anterior and _pendiente_de_ordenes(otra):
					_abrir_menu_unidad(otra)
				elif otra != null and otra != anterior:
					seleccionar(otra)


# ---------------------------------------------------------------- selección y movimiento

## Unidad propia que ya se movió (llegó mientras hacías otra cosa) y todavía puede actuar.
func _pendiente_de_ordenes(u: Unidad) -> bool:
	return u.equipo == equipo_actual and u.ya_se_movio and not u.ya_ataco and not caminando.has(u) \
		and not u.has_meta("va_a_atacar") and not turno_ia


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
	if u.equipo == equipo_actual:
		var voz := sonido_seleccion(u)
		if voz != "":
			Sonido.reproducir(voz, -5.0)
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
		origenes = [u.celda]  # la asedio y la torre atacan sin moverse
	var en_movimiento := {}
	for c in destinos:
		en_movimiento[c] = true
	var zona := {}
	for o in origenes:
		for c in Hex.en_radio(o, d["rango_max"]):
			var dist := Hex.distancia(o, c)
			# Si ataca sin moverse (asedio), se muestra toda su zona aunque se cruce con el movimiento.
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
		desde_posibles = [u.celda]  # la asedio no ataca después de moverse; la torre no se mueve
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
	if est["primero"]:
		extras.append("¡Arrollar: él pega primero!")
	if est["especial"]:
		extras.append("con %s" % _habilidad_activa(atacante, desde))
	if est["flanqueo"] > 0:
		extras.append("flanqueo +%d%%" % int(est["flanqueo"] * Reglas.BONO_FLANQUEO * 100))
	var defensa: int = reglas.nivel_defensa(objetivo, objetivo.celda) + objetivo.datos()["defensa"]
	if defensa > 0:
		extras.append("su defensa -%d%%" % int(minf(defensa * Datos.DEFENSA_POR_PUNTO, Datos.DEFENSA_MAXIMA) * 100))
	texto += "\n" + " · ".join(extras)
	hud.mostrar_info(texto, _en_pantalla(atacante.celda).x < get_viewport_rect().size.x / 2.0)


## Qué habilidad hace especial el golpe (para la vista previa).
func _habilidad_activa(u: Unidad, desde: Vector2i) -> String:
	if u.tiene("carga") and mapa.en_mapa(u.celda_inicio) and mapa.distancia(u.celda_inicio, desde) >= Datos.CASILLAS_CARGA:
		return "Carga +%d" % Datos.BONO_CARGA
	if u.tiene("furia"):
		return "Furia +%d" % Datos.BONO_FURIA
	return "habilidad"


## Habilidades de una unidad en texto corto: "Volar, Carga".
static func texto_habilidades(d: Dictionary) -> String:
	var lista := []
	for h in d["habilidades"]:
		lista.append(Datos.HABILIDADES_UNIDAD[h][0])
	return ", ".join(lista) if not lista.is_empty() else "—"


func _mover_y_atacar(u: Unidad, desde: Vector2i, objetivo) -> void:
	_ataques_en_espera += 1
	u.set_meta("va_a_atacar", true)
	if desde != u.celda:
		await mover(u, desde)
	else:
		deseleccionar()
	# camina sin bloquear al jugador; el ataque espera a que llegue y a que el jugador esté libre
	while is_instance_valid(u) and not juego_terminado and (estado != Estado.LIBRE or seleccionada != null):
		await get_tree().process_frame
	_ataques_en_espera -= 1
	if is_instance_valid(u):
		u.remove_meta("va_a_atacar")
	if not is_instance_valid(u) or u.vida <= 0 or u.ya_ataco or juego_terminado:
		return  # cayó en una emboscada en el camino
	if objetivo is Unidad and not is_instance_valid(objetivo):
		return
	u.ya_se_movio = true
	estado = Estado.MOVIENDO
	if objetivo is Unidad:
		await ejecutar_ataque(u, objetivo)
	else:
		await atacar_centro_animado(u)
	estado = Estado.LIBRE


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
	var terreno: int = reglas.nivel_defensa(u, u.celda)
	var texto := "%s  ♥%d/%d\n" % [u.nombre_con_rango(), u.vida, d["vida_max"]]
	texto += "Atq %d · Def %d%s · Mov %d · Alc %s" % [d["ataque"], d["defensa"], ("+%d" % terreno) if terreno > 0 else "", u.movimiento(), rango]
	if u.equipo == equipo_actual:
		var peligro: int = calcular_peligro(u.equipo).get(u.celda, 0)
		if peligro > 0:
			texto += " · ⚠%d" % peligro
	if completo:
		var fuerza := int(100.0 * u.vida / d["vida_max"] * (1.0 + Reglas.BONO_RANGO * u.rango))
		texto += "\nFuerza %d%% · %s" % [fuerza, texto_habilidades(d)]
		if u.ardiendo > 0:
			texto += " · Quemado (%d)" % u.ardiendo
		if u.envenenado > 0:
			texto += " · Envenenado (%d)" % u.envenenado
		if u.electrocutado:
			texto += " · Electrocutado"
		texto += "\nFuerte contra: %s\nDébil contra: %s" % [Datos.nombres(Datos.gana_a(u.tipo, u.edad), u.edad), Datos.nombres(Datos.pierde_contra(u.tipo, u.edad), u.edad)]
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
	u.ya_se_movio = true
	# El jugador no espera: mientras esta unidad camina puede mover otras, comprar o usar habilidades.
	var libre := not turno_ia and not puntos.is_empty() and (not modo_prueba or paralelo_en_prueba)
	if libre:
		caminando[u] = true
		seleccionada = null
		alcance = {}
		estado = Estado.LIBRE
	await u.recorrer(puntos)
	caminando.erase(u)
	if not is_instance_valid(u) or u.vida <= 0:
		return
	reglas.descubrir_reliquias(u.equipo)
	reglas.tomar_reliquia(u)
	for e in Reglas.EQUIPOS:
		reglas.revisar_milicia(e)
	if turno_ia:
		u.marcar_usada(true)  # la IA no usa el menú
	if not libre:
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
	if turno_ia or u.equipo != "azul" or u.has_meta("va_a_atacar") or _terminando:
		return  # la IA no usa el menú; ella decide si ataca o captura
	if estado != Estado.LIBRE or seleccionada != null:
		return  # el jugador está haciendo otra cosa: la unidad queda pendiente (se toca para darle órdenes)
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
		cosas.append("oro para comprar (%d)" % reglas.creditos["azul"])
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
	hud.mostrar_aviso("Modo prueba: oro infinito " + ("ACTIVADO (esta partida no da logros)" if Reglas.dinero_infinito else "desactivado (esta partida ya no da logros)" if uso_truco else "desactivado"), 2.5)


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


func _mostrar_dano_meteoros(u: Unidad, dano: int) -> void:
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
	var centro := mapa.buscar_edificio("centro", equipo)
	if not mapa.en_mapa(centro):
		return
	var pos := mapa.celda_a_pos(centro)
	Sonido.reproducir("destruccion" if vida <= 0 else "golpe")
	Efectos.explosion(mapa, pos, 1.6 if vida <= 0 else 0.7)
	_numero_flotante(pos, "-%d" % dano, Color(1, 0.35, 0.3), 12)
	_numero_flotante(pos + Vector2(0, -10), "Centro: %d/%d" % [vida, reglas.vida_centro_max(equipo)], Color(1, 0.85, 0.3), 9)
	sacudir_camara(2.5)


func _avisar_base_temporal(equipo: String, celda: Vector2i) -> void:
	if equipo != "azul":
		return
	hud.mostrar_aviso("Tu cuartel no está disponible: ahora reclutas en este edificio", 3.0)
	Efectos.chispas(mapa, mapa.celda_a_pos(celda), 16, 1.2, Color(1, 0.9, 0.35))


## El rival subió de edad: cartel y aviso (para que el jugador sepa que viene algo más fuerte).
func _avisar_edad(equipo: String, edad_nueva: int) -> void:
	if modo_prueba or equipo == "azul":
		return
	var nombre: String = Datos.EDADES[edad_nueva - 1]["nombre"]
	Sonido.reproducir("cuerno", -4.0)
	hud.mostrar_aviso("¡El reino rojo avanzó a la %s! Ahora tiene unidades y habilidades nuevas." % nombre, 5.0)
	var centro := mapa.buscar_edificio("centro", "rojo")
	if mapa.en_mapa(centro) and mapa.se_ve(centro):
		Efectos.chispas(mapa, mapa.celda_a_pos(centro), 28, 3.0, Color(1, 0.5, 0.35), true)


## El enemigo llegó al Centro Urbano: se puede reclutar Milicia (tocando el Centro) hasta el final.
func _avisar_milicia(equipo: String) -> void:
	if modo_prueba:
		return
	if equipo == "azul":
		hud.mostrar_aviso("¡El enemigo llegó a tu Centro Urbano! Toca tu Centro Urbano para reclutar Milicia (barata y débil, para estorbar).", 5.0)
		Sonido.reproducir("cuerno", -4.0)
	else:
		hud.mostrar_aviso("El rojo llama a su Milicia para defender su Centro Urbano.", 3.0)


## Al terminar una captura: sonido, chispas del color del equipo y un letrerito.
func _celebrar_captura(celda: Vector2i, equipo: String) -> void:
	Sonido.reproducir("captura")
	var color := Color(0.4, 0.7, 1.0) if equipo == "azul" else Color(1.0, 0.4, 0.35)
	var pos := mapa.celda_a_pos(celda)
	Efectos.chispas(mapa, pos, 16, 1.2, color)
	_numero_flotante(pos, "¡Capturada!", color, 10)


# ---------------------------------------------------------------- animaciones de habilidades

## Rectángulo del mapa que se ve en pantalla (con margen).
func _vista_mundo() -> Rect2:
	var vista := get_viewport_rect().size / camara.zoom
	var centro := camara.get_screen_center_position()
	return Rect2(centro - vista / 2.0 - Vector2(200, 200), vista + Vector2(400, 400))


## Muestra el cartel grande de la habilidad y espera a que se vaya, para que después se vea la acción.
func _anunciar(texto: String, color: Color, subtitulo := "", equipo := "") -> void:
	if modo_prueba:
		return
	if equipo != "" and equipo != "azul":
		subtitulo = "¡Cuidado! Lo lanza el enemigo"
	Espectaculo.cartel(self, texto, color, subtitulo)
	await get_tree().create_timer(1.3).timeout


## Lleva la cámara hasta un punto del mapa.
func _mover_camara(pos: Vector2, duracion := 0.45) -> void:
	if modo_prueba:
		return
	var tw := create_tween()
	tw.tween_property(camara, "position", _limitar_camara(pos), duracion).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


## Oscurece el mapa (las unidades y el suelo); los efectos se dibujan encima.
func _oscurecer(alfa: float, duracion: float, color := Color(0.03, 0.0, 0.08)) -> ColorRect:
	var r := ColorRect.new()
	# cubre todo el mapa con margen (la cámara se puede mover durante la habilidad)
	var esquina := mapa.celda_a_pos(Vector2i(mapa.ancho, mapa.alto))
	r.position = Vector2(-1500, -1500)
	r.size = esquina + Vector2(3000, 3000)
	r.color = Color(color, 0.0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.z_index = 18
	mapa.add_child(r)
	r.create_tween().tween_property(r, "color:a", alfa, duracion if not modo_prueba else 0.0)
	return r


func _aclarar(r: ColorRect, duracion := 0.6) -> void:
	if not is_instance_valid(r):
		return
	var tw := r.create_tween()
	tw.tween_property(r, "color:a", 0.0, duracion if not modo_prueba else 0.0)
	tw.tween_callback(r.queue_free)


func _esperar(segundos: float) -> void:
	await get_tree().create_timer(0.0 if modo_prueba else segundos).timeout


## Temblor largo de la cámara (sin bloquear).
func _temblor(fuerza: float, segundos: float) -> void:
	if modo_prueba:
		return
	var tw := create_tween()
	var pasos := int(segundos / 0.04)
	for i in pasos:
		var f := fuerza * (0.6 + 0.4 * sin(i * 0.7))
		tw.tween_property(camara, "offset", Vector2(randf_range(-f, f), randf_range(-f, f)), 0.04)
	tw.tween_property(camara, "offset", Vector2.ZERO, 0.05)


## Las casillas del área brillan de un color mientras dura la habilidad.
func _marcar_area(celdas: Array, color: Color) -> Node2D:
	var zona := Node2D.new()
	zona.z_index = 19
	mapa.add_child(zona)
	for c in celdas:
		if not mapa.en_mapa(c):
			continue
		var r := Polygon2D.new()
		r.color = color
		r.polygon = Hex.poligono(c, 0.92)
		zona.add_child(r)
	var tw := zona.create_tween().set_loops(6)
	tw.tween_property(zona, "modulate:a", 0.35, 0.25)
	tw.tween_property(zona, "modulate:a", 1.0, 0.25)
	return zona


## Lluvia de meteoros: el cielo se oscurece, tiembla la tierra y caen meteoros de fuego sobre el área.
func animar_meteoros(centro: Vector2i, equipo := "azul") -> void:
	await enfocar_celda(centro)
	await _anunciar("¡LLUVIA DE METEOROS!", Color(1, 0.55, 0.15), "El cielo arde sobre tus enemigos", equipo)
	Sonido.reproducir("trueno")
	var sombra := _oscurecer(0.7, 0.8, Color(0.1, 0.0, 0.02))
	_temblor(2.5, 2.8)
	var area: Array[Vector2i] = []
	for c in Hex.en_radio(centro, 1):
		if mapa.en_mapa(c):
			area.append(c)
	var zona := _marcar_area(area, Color(1, 0.25, 0.05, 0.4))
	await _esperar(0.9)
	# Un meteoro por casilla del área y algunos pequeños alrededor, uno detrás de otro.
	var objetivos: Array = []
	for c in area:
		objetivos.append([mapa.celda_a_pos(c) + Vector2(randf_range(-6, 6), randf_range(-4, 4)), 13.0])
	objetivos.shuffle()
	for i in 5:
		var extra := mapa.celda_a_pos(centro) + Vector2(randf_range(-150, 150), randf_range(-90, 90))
		objetivos.insert(randi_range(0, objetivos.size()), [extra, 6.0])
	for i in objetivos.size():
		var destino: Vector2 = objetivos[i][0]
		var radio: float = objetivos[i][1]
		get_tree().create_timer(0.0 if modo_prueba else i * 0.16).timeout.connect(_caer_meteoro.bind(destino, radio))
	await _esperar(objetivos.size() * 0.16 + 0.8)
	zona.queue_free()
	_aclarar(sombra, 0.8)
	await _esperar(0.3)


func _caer_meteoro(destino: Vector2, radio: float) -> void:
	if modo_prueba:
		return
	var m := Espectaculo.meteoro(radio)
	m.z_index = 26
	var inicio := destino + Vector2(260, -520) * (1.0 + randf() * 0.2)
	m.rotation = (destino - inicio).angle()
	if radio > 10.0:
		Sonido.reproducir("meteoro", -4.0)
	await _volar(m, inicio, destino, 0.55, 0.0, false)
	m.queue_free()
	Efectos.explosion(mapa, destino, radio / 5.0)
	Espectaculo.estallido(mapa, destino, radio / 10.0)
	Efectos.onda(mapa, destino, radio * 4.0, Color(1, 0.6, 0.2), 0.5)
	Espectaculo.crater(mapa, destino + Vector2(0, 6), radio * 1.5, 3.0)
	if radio > 10.0:
		Sonido.reproducir("explosion", -2.0)
		sacudir_camara(5.0, 6)


## Cataclismo: el mundo se oscurece, suena el cuerno de guerra, cae un meteoro gigante,
## destello, onda expansiva y columna de fuego.
func animar_cataclismo(centro: Vector2i) -> void:
	await enfocar_celda(centro)
	var pos := mapa.celda_a_pos(centro)
	await _anunciar("¡CATACLISMO!", Color(1, 0.2, 0.15), "Nada sobrevive al fin del mundo", equipo_actual)
	# 1. Oscuridad, trueno y cuerno de guerra; la zona afectada parpadea en rojo.
	Sonido.reproducir("trueno")
	Sonido.reproducir("cuerno", -2.0)
	var sombra := _oscurecer(0.78, 1.0, Color(0.06, 0.0, 0.03))
	_temblor(3.5, 2.6)
	var zona := _marcar_area(reglas.area_cataclismo(centro).keys(), Color(1, 0.0, 0.0, 0.5))
	await _esperar(2.0)
	zona.queue_free()
	# 2. Cae un meteoro gigante con su estela de fuego.
	var meteoro := Espectaculo.meteoro(34.0)
	meteoro.z_index = 26
	Sonido.reproducir("meteoro")
	if not modo_prueba:
		var inicio_m := pos + Vector2(380, -get_viewport_rect().size.y * 1.1)
		meteoro.rotation = (pos - inicio_m).angle()
		await _volar(meteoro, inicio_m, pos, 1.0, 0.0, false)
	meteoro.queue_free()
	_aclarar(sombra, 1.2)
	# 3. ¡Boom! Destello blanco, temblor, ondas, explosiones y hongo de humo.
	Sonido.reproducir("cataclismo", 4.0)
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
	Espectaculo.estallido(mapa, pos, 4.5, 27)
	for k in 6:
		get_tree().create_timer(0.15 * k).timeout.connect(Espectaculo.efimero.bind(mapa, "nube_%d" % (k % 4),
			pos + Vector2(randf_range(-60, 60), -40 - k * 30), 1.2, 2.4, Color(0.35, 0.3, 0.3, 0.85), 2.6, 26, 0.6, false))
	Espectaculo.crater(mapa, pos, 90.0, 4.0)
	var celdas: Array = reglas.area_cataclismo(centro).keys()
	celdas.shuffle()
	for i in mini(14, celdas.size()):
		get_tree().create_timer(0.05 * i).timeout.connect(
			Efectos.explosion.bind(mapa, mapa.celda_a_pos(celdas[i]), 3.0))
		get_tree().create_timer(0.05 * i).timeout.connect(
			Espectaculo.estallido.bind(mapa, mapa.celda_a_pos(celdas[i]), 1.4, 23))
		if i % 4 == 2:
			# explosiones secundarias que se oyen por encima del estruendo
			get_tree().create_timer(0.25 + 0.12 * i).timeout.connect(Sonido.reproducir.bind("explosion", -3.0))
		if i < 6:
			get_tree().create_timer(0.3 + 0.15 * i).timeout.connect(
				Espectaculo.crater.bind(mapa, mapa.celda_a_pos(celdas[i]), randf_range(14.0, 22.0), 4.0))
	await get_tree().create_timer(1.3).timeout


## Curación: cartel, todo se oscurece menos la unidad, aparece un círculo mágico que gira,
## sube una columna de luz verde con chispas en espiral y la unidad se cura con un destello.
## "aplicar" se llama en el momento del destello (ahí aparece el +5).
func animar_curacion(u: Unidad, aplicar := Callable()) -> void:
	await enfocar(u)
	await _anunciar("CURACIÓN", Color(0.5, 1, 0.6), "+%d de vida a una unidad" % reglas.cura_de(u), u.equipo)
	Sonido.reproducir("curacion")
	var sombra := _oscurecer(0.5, 0.4, Color(0.0, 0.05, 0.04))
	u.z_index = 20
	var base := u.position + Vector2(0, 4)
	var circulo := Espectaculo.circulo_magico(Color(0.45, 1, 0.55))
	circulo.position = base
	circulo.z_index = 19
	circulo.scale = Vector2.ZERO
	mapa.add_child(circulo)
	var tw := circulo.create_tween()
	tw.tween_property(circulo, "scale", Vector2.ONE, 0.0 if modo_prueba else 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var columna := Espectaculo.haz(36.0, Color(0.5, 1, 0.6))
	columna.position = base
	columna.z_index = 21
	mapa.add_child(columna)
	columna.create_tween().tween_property(columna, "abierto", 1.0, 0.0 if modo_prueba else 0.5).set_delay(0.0 if modo_prueba else 0.3)
	# chispas que suben girando alrededor de la unidad
	var espiral := CPUParticles2D.new()
	espiral.position = base
	espiral.z_index = 22
	espiral.amount = 60
	espiral.lifetime = 1.2
	espiral.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	espiral.emission_sphere_radius = 22.0
	espiral.gravity = Vector2(0, -70)
	espiral.orbit_velocity_min = 0.5
	espiral.orbit_velocity_max = 0.8
	espiral.initial_velocity_min = 0.0
	espiral.initial_velocity_max = 5.0
	espiral.texture = Espectaculo.textura("star6")
	espiral.scale_amount_min = 0.15
	espiral.scale_amount_max = 0.3
	espiral.material = Espectaculo._aditivo()
	var rampa := Gradient.new()
	rampa.set_color(0, Color(0.6, 1, 0.6))
	rampa.add_point(0.6, Color(1, 0.95, 0.5))
	rampa.set_color(1, Color(1, 1, 0.8, 0.0))
	espiral.color_ramp = rampa
	mapa.add_child(espiral)
	await _esperar(1.0)
	# ¡destello! la unidad se cura
	Efectos.onda(mapa, base, 60.0, Color(0.5, 1, 0.6), 0.6)
	Efectos.onda(mapa, base, 36.0, Color(1, 1, 0.7), 0.4)
	Efectos.chispas(mapa, u.position + Vector2(0, -12), 26, 2.6, Color(0.6, 1, 0.6), true)
	if not modo_prueba:
		Espectaculo.destello(self, Color(0.6, 1, 0.7, 0.25), 0.5)
		var corazon := Sprite2D.new()
		corazon.texture = Espectaculo.textura("symbol1")
		corazon.modulate = Color(1, 0.35, 0.45)
		Espectaculo.efimero(mapa, "light3", base + Vector2(0, -20), 0.2, 0.9, Color(0.6, 1, 0.6), 0.7, 22)
		corazon.position = u.position + Vector2(0, -40)
		corazon.z_index = 23
		mapa.add_child(corazon)
		var tc := corazon.create_tween()
		corazon.scale = Vector2.ONE * 0.6
		tc.tween_property(corazon, "scale", Vector2.ONE * 0.85, 0.15)
		tc.tween_property(corazon, "scale", Vector2.ONE * 0.6, 0.15)
		tc.tween_property(corazon, "position:y", corazon.position.y - 30, 0.7)
		tc.parallel().tween_property(corazon, "modulate:a", 0.0, 0.7).set_delay(0.3)
		tc.tween_callback(corazon.queue_free)
	if aplicar.is_valid():
		aplicar.call()
	await _esperar(1.0)
	espiral.emitting = false
	var tf := circulo.create_tween()
	tf.tween_property(circulo, "modulate:a", 0.0, 0.0 if modo_prueba else 0.4)
	tf.parallel().tween_property(columna, "abierto", 0.0, 0.0 if modo_prueba else 0.4)
	tf.tween_callback(func():
		circulo.queue_free()
		columna.queue_free()
		espiral.queue_free())
	_aclarar(sombra, 0.5)
	if is_instance_valid(u):
		u.z_index = 0
	await _esperar(0.4)


## Marcha forzada: entra el general gritando "¡Muévanse!" y todas tus unidades salen disparadas.
func animar_marcha(equipo: String) -> void:
	await _anunciar("¡MARCHA FORZADA!", Color(1, 0.85, 0.35), "+2 de movimiento a todas tus unidades", equipo)
	Sonido.reproducir("tambores")
	var capa: CanvasLayer = null
	if not modo_prueba:
		var edad_general: int = reglas.edad.get(equipo, 1)
		capa = Espectaculo.general(self, Arte.cuadros("infanteria", equipo, "attack", false, edad_general),
			["¡MUÉVANSE, HOLGAZANES!", "¡MARCHEN, MARCHEN!", "¡MÁS RÁPIDO, GUSANOS!"].pick_random())
	await _esperar(0.7)
	Sonido.reproducir("turno")
	var i := 0
	for u in mapa.unidades_de(equipo):
		if u.datos()["movimiento"] == 0 or not u.visible:
			continue
		var base_y := u.position.y
		var tw := u.create_tween()
		tw.tween_interval(0.0 if modo_prueba else i * 0.06)
		tw.tween_property(u, "position:y", base_y - 12, 0.12).set_ease(Tween.EASE_OUT)
		tw.tween_property(u, "position:y", base_y, 0.14).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BOUNCE)
		tw.tween_callback(func():
			Efectos.chispas(mapa, u.position + Vector2(0, 6), 10, 1.4, Color(0.78, 0.7, 0.55))
			Espectaculo.rayas(mapa, u.position)
			_numero_flotante(u.position, "+2 mov", Color(1, 0.9, 0.4), 11))
		i += 1
	await _esperar(0.6 + i * 0.06)
	Espectaculo.salir_general(capa)
	await _esperar(0.3)


## Ojo del halcón: cartel, chillido y un águila enorme baja en picada desde el cielo, pasa rasante
## sobre el campo batiendo las alas (con su sombra en el suelo) y se va subiendo. A su paso
## se levantan ondas doradas y la niebla se va despejando detrás de ella: al terminar ves
## todo el mapa este turno.
func animar_halcon(equipo: String) -> void:
	var lado := 1.0 if equipo == "azul" else -1.0
	# hasta que pase el águila la niebla sigue como estaba (nada se destapa durante el cartel)
	if not modo_prueba:
		mapa.barrido_halcon = [-lado * 1e9, lado]
	await _anunciar("OJO DEL HALCÓN", Color(0.95, 0.85, 0.55), "Un halcón vigila todo el mapa este turno", equipo)
	if modo_prueba:
		return
	Sonido.reproducir("aguila")
	var vista := _vista_mundo()
	var c := vista.get_center()
	# picada desde arriba (cerca de la cámara, grande) y salida subiendo por el otro lado
	var p0 := Vector2(c.x - lado * (vista.size.x * 0.5 + 60), vista.position.y - 60)
	var p1 := Vector2(c.x - lado * vista.size.x * 0.15, c.y + vista.size.y * 0.75)
	var p2 := Vector2(c.x + lado * (vista.size.x * 0.5 + 160), vista.position.y - 40)
	var curva := func(k: float) -> Vector2:
		return p0.lerp(p1, k).lerp(p1.lerp(p2, k), k)
	# la niebla se va borrando detrás del águila (la vista se repinta sola cada cuadro)
	var aguila := Espectaculo.aguila()
	aguila.z_index = 30
	mapa.add_child(aguila)
	var sombra := Espectaculo.aguila(true)
	sombra.z_index = 6
	mapa.add_child(sombra)
	var plumas := Espectaculo.estela(Color(0.95, 0.85, 0.6), 0.9, 30, 0.9)
	plumas.gravity = Vector2(0, 50)
	plumas.local_coords = false
	aguila.add_child(plumas)
	var duracion := 2.4
	var ondas := [0.3, 0.5, 0.7]
	var tw := aguila.create_tween()
	tw.tween_method(func(t: float):
		var k := 1.0 - pow(1.0 - t, 1.5)   # baja rápido en picada y se va planeando
		var pos: Vector2 = curva.call(k)
		var dir: Vector2 = curva.call(minf(k + 0.01, 1.0)) - curva.call(maxf(k - 0.01, 0.0))
		# más grande arriba (cerca de la cámara) y más chica al pasar rasante
		var cerca := 1.0 - sin(clampf(k, 0.0, 1.0) * PI) * 0.55
		var tam := 1.55 * cerca
		aguila.position = pos
		mapa.barrido_halcon = [pos.x, lado]
		aguila.scale = Vector2(tam * signf(dir.x if dir.x != 0.0 else 1.0), tam)
		aguila.rotation = (dir * signf(dir.x if dir.x != 0.0 else 1.0)).angle() * 0.6
		# la sombra va por el suelo, más nítida cuanto más baja vuela
		sombra.position = Vector2(pos.x + 30, lerpf(c.y + 60, pos.y + 90, 0.35))
		sombra.scale = aguila.scale * Vector2(0.9, 0.45)
		sombra.rotation = aguila.rotation * 0.5
		sombra.modulate.a = 0.35 * (1.0 - cerca + 0.3)
		while not ondas.is_empty() and k >= ondas[0]:
			ondas.pop_front()
			Efectos.onda(mapa, Vector2(pos.x, c.y + randf_range(-40, 40)), vista.size.x * 0.45, Color(1, 0.92, 0.6), 1.0)
		, 0.0, 1.0, duracion)
	get_tree().create_timer(duracion * 0.45).timeout.connect(func():
		Sonido.reproducir("aguila", -7.0)
		Espectaculo.destello(self, Color(1, 0.95, 0.75, 0.45), 0.4))
	await tw.finished
	mapa.barrido_halcon = []
	Sonido.reproducir("seleccion", -4.0)
	Efectos.onda(mapa, c, vista.size.x * 0.7, Color(1, 0.95, 0.7), 0.9)
	aguila.queue_free()
	sombra.queue_free()
	await _esperar(0.3)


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


## Animación en el mapa: el atacante hace su ataque. Los cuerpo a cuerpo dan un espadazo;
## arqueros, magos, catapultas, torres y dragones lanzan su proyectil (aunque estén pegados).
func _embestida(atacante: Unidad, objetivo: Unidad) -> void:
	var espera := 0.0 if modo_prueba else 1.0
	atacante.mirar_hacia(objetivo.position - atacante.position)
	if is_instance_valid(objetivo):
		objetivo.mirar_hacia(atacante.position - objetivo.position)
	var clase := tipo_de_ataque(atacante)
	# Cuerpo a cuerpo débil: pegado al enemigo, el arquero saca el cuchillo (el ballestero, el hacha)
	if atacante.tiene("cuerpo_debil") and is_instance_valid(objetivo) and mapa.distancia(atacante.celda, objetivo.celda) == 1:
		clase = "espada"
		atacante.reproducir("melee")
	else:
		atacante.reproducir("attack")
	if clase == "espada":
		if atacante.tipo == "dragon":
			Sonido.reproducir("rugido", -3.0)   # el dragón joven ruge y muerde
		else:
			Sonido.reproducir("espada", -2.0)
		await get_tree().create_timer(0.3 * espera).timeout
		if is_instance_valid(objetivo) and not modo_prueba:
			_corte(objetivo)
			# si el otro también pelea con espada, las hojas chocan
			if tipo_de_ataque(objetivo) == "espada":
				Sonido.reproducir("choque", -5.0)
		await get_tree().create_timer(0.08 * espera).timeout
	elif clase == "coz":
		# el hipogrifo se encabrita relinchando y descarga los cascos
		Sonido.reproducir("relincho", -2.0)
		await get_tree().create_timer(0.5 * espera).timeout
		if is_instance_valid(objetivo) and not modo_prueba:
			Sonido.reproducir("critico", -3.0)
			Efectos.chispas(mapa, objetivo.position + Vector2(0, -14), 18, 2.0, Color(1, 0.95, 0.75))
			Efectos.onda(mapa, objetivo.position, 30.0, Color(1, 1, 0.85), 0.35)
			sacudir_camara(2.5, 4)
		await get_tree().create_timer(0.1 * espera).timeout
	else:
		await get_tree().create_timer(0.25 * espera).timeout
		if not is_instance_valid(objetivo):
			return
		if not modo_prueba:
			await _lanzar_proyectil(atacante, objetivo, clase)
	if is_instance_valid(objetivo):
		var proyectil := is_instance_valid(atacante) and reglas._es_proyectil(atacante, mapa.distancia(atacante.celda, objetivo.celda))
		if proyectil and reglas.se_cubre(objetivo):
			cubrirse(objetivo)
		else:
			objetivo.reproducir("hit")
			Efectos.chispas(mapa, objetivo.position + Vector2(0, -22), 12, 2.4)


## Escudo / Cúpula mágica: el caballero se cubre con el escudo y el mago levanta una cúpula
## (reciben la mitad del daño de flechas, virotes y magia).
func cubrirse(u: Unidad) -> void:
	if not is_instance_valid(u):
		return
	if u.tiene("cupula"):
		u.reproducir("hit")
		if not modo_prueba:
			Espectaculo.cupula(mapa, u.position + Vector2(0, -2), 24.0)
		Sonido.reproducir("magia", -6.0)
	else:
		u.reproducir("bloqueo")
		if not modo_prueba:
			Efectos.chispas(mapa, u.position + Vector2(8, -18), 10, 1.8, Color(1, 0.95, 0.7))
		Sonido.reproducir("choque", -6.0)
	if not modo_prueba:
		_numero_flotante(u.position + Vector2(0, -44), "¡Se cubre!", Color(0.7, 0.9, 1.0), 12)


## Estado alterado: el ícono salta sobre la unidad con su nombre (quemado, envenenado...).
func mostrar_estado(u: Unidad, estado: String) -> void:
	if modo_prueba or not is_instance_valid(u) or not mapa.se_ve(u.celda):
		return
	Espectaculo.estado(mapa, u.position, estado)
	u.destello(Espectaculo.ESTADOS.get(estado, {}).get("color", Color(1, 0.6, 0.2)))
	Sonido.reproducir({"quemado": "chisporroteo", "envenenado": "burbujas", "electrocutado": "trueno"}.get(estado, "magia"), -4.0)
	if estado == "quemado":
		_llamarada(u)


## Llamarada sobre una unidad que se quema (al prenderse y cada vez que el fuego le quita vida).
func _llamarada(u: Unidad) -> void:
	for i in 3:
		Espectaculo.efimero(mapa, "flame6", u.position + Vector2(randf_range(-10, 10), -14 - i * 6),
			Espectaculo._escala_para("flame6", 18.0), Espectaculo._escala_para("flame6", 40.0), Color(1, 0.5, 0.1), 0.5 + i * 0.1, 22)
	Efectos.chispas(mapa, u.position + Vector2(0, -16), 12, 1.4, Color(1, 0.6, 0.2), true)


## Lo que suena al elegir una unidad propia: el guerrero contesta, el arco cruje, el caballo
## resopla, el dragón ruge...
static func sonido_seleccion(u: Unidad) -> String:
	match u.tipo:
		"infanteria", "milicia":
			return "voz"
		"arquero":
			return ["arco_tensar", "ballesta_cargar", "magia"][clampi(u.edad, 1, 3) - 1]
		"caballeria":
			return "resoplido"
		"dragon":
			return ["rugido", "relincho", "rugido_ancestral"][clampi(u.edad, 1, 3) - 1]
		"catapulta":
			return "madera"
		"torre", "muro", "maravilla":
			return "piedra"
	return ""


## Qué lanza cada unidad según su tipo y su edad.
static func tipo_de_ataque(u: Unidad) -> String:
	match u.tipo:
		"arquero":
			return ["flecha", "virote", "fuego_mago"][clampi(u.edad, 1, 3) - 1]
		"torre":
			return "arcano" if u.edad >= 3 else "flecha"
		"catapulta":
			return "roca_fuego" if u.edad >= 3 else "roca"
		"dragon":
			return ["espada", "coz", "aliento"][clampi(u.edad, 1, 3) - 1]   # el hipogrifo patea con los cascos
	return "espada"


## Espadazo: el tajo de luz pasa barriendo sobre el enemigo.
func _corte(objetivo: Unidad) -> void:
	var c := Espectaculo.corte()
	c.position = objetivo.position + Vector2(0, -22)
	c.rotacion_base = randf_range(-0.4, 0.4)
	c.z_index = 21
	mapa.add_child(c)
	var tw := c.create_tween()
	tw.tween_property(c, "avance", 1.0, 0.25)
	tw.tween_callback(c.queue_free)


## Mueve un nodo de "desde" a "hasta" en arco (altura en píxeles) y lo gira según la curva.
func _volar(nodo: Node2D, desde: Vector2, hasta: Vector2, duracion: float, altura := 0.0, girar := true) -> void:
	nodo.position = desde
	if nodo.get_parent() == null:
		mapa.add_child(nodo)
	var tw := nodo.create_tween()
	tw.tween_method(func(k: float):
		nodo.position = desde.lerp(hasta, k) + Vector2(0, -4.0 * altura * k * (1.0 - k))
		if girar:
			nodo.rotation = ((hasta - desde) + Vector2(0, -4.0 * altura * (1.0 - 2.0 * k))).angle(), 0.0, 1.0, duracion)
	await tw.finished


## Proyectil de cada unidad: flecha en arco, virote, bola de fuego, rayo arcano, roca o aliento de dragón.
func _lanzar_proyectil(atacante: Unidad, objetivo: Unidad, clase := "flecha") -> void:
	var alto_boca := -42.0 if atacante.es_aerea() else -26.0
	var desde := atacante.position + Vector2(0, alto_boca)
	var hasta := objetivo.position + Vector2(0, -20)
	var distancia := desde.distance_to(hasta)
	match clase:
		"flecha":
			Sonido.reproducir("disparo", -2.0)
			var f := Espectaculo.flecha()
			f.z_index = 21
			await _volar(f, desde, hasta, 0.32 + distancia / 1400.0, 22.0 + distancia * 0.18)
			f.queue_free()
			Sonido.reproducir("flecha", -3.0)
		"virote":
			Sonido.reproducir("ballesta", -2.0)
			var v := Espectaculo.flecha(15.0, "virote")
			v.z_index = 21
			var raya := Line2D.new()
			raya.width = 1.5
			raya.default_color = Color(1, 1, 1, 0.5)
			raya.points = PackedVector2Array([desde, desde])
			raya.z_index = 20
			mapa.add_child(raya)
			var tw_r := raya.create_tween()
			tw_r.tween_method(func(k: float): raya.points = PackedVector2Array([desde.lerp(hasta, maxf(0.0, k - 0.35)), desde.lerp(hasta, k)]), 0.0, 1.0, 0.18)
			tw_r.tween_property(raya, "modulate:a", 0.0, 0.15)
			tw_r.tween_callback(raya.queue_free)
			await _volar(v, desde, hasta, 0.18, 3.0)
			v.queue_free()
			Sonido.reproducir("flecha", -3.0)
		"fuego_mago", "arcano":
			var fuego := clase == "fuego_mago"
			Sonido.reproducir("fuego", -1.0)
			var color := Color(1, 0.45, 0.1) if fuego else Color(0.65, 0.35, 1.0)
			var o: Node2D = Espectaculo.meteoro(8.0) if fuego else Espectaculo.orbe(color, 8.0)
			o.z_index = 21
			if fuego:
				o.rotation = (hasta - desde).angle()
			mapa.add_child(o)
			var e := Espectaculo.estela(color, 1.8, 60, 0.45)
			o.add_child(e)
			await _volar(o, desde, hasta, 0.38 if fuego else 0.3, 18.0 if fuego else 4.0, false)
			e.emitting = false
			e.reparent(mapa)
			get_tree().create_timer(0.6).timeout.connect(e.queue_free)
			o.queue_free()
			if fuego:
				Efectos.explosion(mapa, hasta, 1.8)
				Espectaculo.estallido(mapa, hasta + Vector2(0, 10), 0.6)
				Efectos.onda(mapa, hasta, 40.0, Color(1, 0.6, 0.2), 0.4)
				Sonido.reproducir("explosion", -6.0)
			else:
				Efectos.chispas(mapa, hasta, 22, 2.2, Color(0.75, 0.5, 1.0))
				Espectaculo.efimero(mapa, "spark2", hasta, 0.2, 0.6, Color(0.8, 0.55, 1.0), 0.35, 22, 1.5)
				Efectos.onda(mapa, hasta, 34.0, Color(0.75, 0.5, 1.0), 0.4)
		"roca", "roca_fuego":
			Sonido.reproducir("canon", -3.0)
			var r := Node2D.new()
			r.z_index = 21
			r.add_child(Espectaculo.roca(6.5))
			var estela_r: CPUParticles2D = null
			if clase == "roca_fuego":
				r.add_child(Espectaculo.orbe(Color(1, 0.4, 0.05), 5.0, Color(1, 0.7, 0.2)))
				r.move_child(r.get_child(1), 0)
				r.get_child(1).modulate = Color(0.55, 0.35, 0.25)
				estela_r = Espectaculo.estela(Color(1, 0.4, 0.05), 1.2, 50, 0.5)
				r.add_child(estela_r)
			mapa.add_child(r)
			var giro := r.create_tween()
			giro.tween_property(r, "rotation", TAU * 2, 0.6)
			await _volar(r, desde, hasta, 0.6, 70.0 + distancia * 0.25, false)
			if estela_r:
				estela_r.emitting = false
				estela_r.reparent(mapa)
				get_tree().create_timer(0.7).timeout.connect(estela_r.queue_free)
			r.queue_free()
			Efectos.explosion(mapa, hasta, 1.5 if clase == "roca_fuego" else 0.8)
			Espectaculo.estallido(mapa, hasta + Vector2(0, 10), 0.9 if clase == "roca_fuego" else 0.6)
			Sonido.reproducir("explosion", -5.0)
			Espectaculo.crater(mapa, objetivo.position, 12.0, 1.2)
			sacudir_camara(2.0)
		"aliento":
			Sonido.reproducir("aliento")
			var llamas := CPUParticles2D.new()
			llamas.position = desde
			llamas.z_index = 21
			llamas.amount = 160
			llamas.lifetime = 0.45
			llamas.direction = (hasta - desde).normalized()
			llamas.spread = 9.0
			llamas.gravity = Vector2(0, -20)
			llamas.initial_velocity_min = distancia / 0.4 * 0.85
			llamas.initial_velocity_max = distancia / 0.4 * 1.05
			llamas.texture = Espectaculo.textura("flame5")
			llamas.scale_amount_min = 0.3
			llamas.scale_amount_max = 0.6
			var curva := Curve.new()
			curva.add_point(Vector2(0, 0.35))
			curva.add_point(Vector2(1, 1.0))
			llamas.scale_amount_curve = curva
			var rampa := Gradient.new()
			rampa.set_color(0, Color(1, 1, 0.7))
			rampa.add_point(0.3, Color(1, 0.6, 0.1))
			rampa.add_point(0.7, Color(0.9, 0.2, 0.05, 0.8))
			rampa.set_color(1, Color(0.25, 0.2, 0.2, 0.0))
			llamas.color_ramp = rampa
			var m := CanvasItemMaterial.new()
			m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			llamas.material = m
			mapa.add_child(llamas)
			await get_tree().create_timer(0.35).timeout
			Efectos.explosion(mapa, hasta, 1.6)
			await get_tree().create_timer(0.25).timeout
			llamas.emitting = false
			get_tree().create_timer(0.5).timeout.connect(llamas.queue_free)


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
		if o[1] is Dictionary:
			# fila con barra: [nombre, {"barra": valor, "max": tope, "color": Color, "texto": ""}]
			var fila := HBoxContainer.new()
			fila.add_theme_constant_override("separation", 6)
			var nombre := Label.new()
			nombre.text = o[0]
			nombre.custom_minimum_size.x = 62
			nombre.add_theme_font_size_override("font_size", mini(9, fuente))
			fila.add_child(nombre)
			var barra := Barra.new()
			barra.configurar(float(o[1]["barra"]), float(o[1]["max"]), o[1].get("color", Color(0.4, 0.8, 0.4)),
				str(o[1].get("texto", "")), 9.0 if pequeno else 11.0, 150.0)
			fila.add_child(barra)
			caja_menu.add_child(fila)
			continue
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
		["%d oro   Población %d/%d" % [reglas.creditos[equipo_actual], reglas.poblacion(equipo_actual), reglas.limite_poblacion(equipo_actual)], null],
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
	return "Subir a %s  · %d oro" % [sig["nombre"], reglas.costo_mejora(equipo_actual)] + ("  (%s)" % motivo if motivo != "" else "")


## Sube el Centro Urbano a la siguiente edad: desbloquea unidades y cambia las habilidades.
func _mejorar_centro() -> void:
	if not reglas.mejorar_centro(equipo_actual):
		return
	Sonido.reproducir("captura")
	var centro_urbano := mapa.buscar_edificio("centro", equipo_actual)
	if mapa.en_mapa(centro_urbano):
		var pos := mapa.celda_a_pos(centro_urbano)
		Efectos.chispas(mapa, pos, 28, 3.0, Color(1, 0.85, 0.3), true)
		_numero_flotante(pos + Vector2(0, -50), Datos.EDADES[reglas.edad[equipo_actual] - 1]["nombre"], Color(1, 0.9, 0.4), 14)
	_cerrar_menu()


## Nombre de una unidad en la edad actual del equipo (Hipogrifo en la Imperial, Dragón ancestral en la Arcana).
func _nombre_tienda(tipo: String) -> String:
	return Datos.nombre_unidad(tipo, reglas.edad[equipo_actual])


func _menu_unidades() -> void:
	var opciones: Array = [["Unidades  (%d oro)" % reglas.creditos[equipo_actual], null]]
	for tipo in Datos.UNIDADES:
		var d: Dictionary = Datos.UNIDADES[tipo]
		var motivo := reglas.motivo_no_compra(tipo, equipo_actual)
		if motivo in ["Obsoleta", "Inactiva"] or d.get("milicia", false):
			continue   # la Milicia se recluta tocando el Centro Urbano
		var texto := "%s  · %d oro" % [_nombre_tienda(tipo), reglas.precio_de(tipo, equipo_actual)] + ("  (%s)" % motivo if motivo != "" else "")
		opciones.append([texto, _detalle_unidad.bind(tipo)])
	opciones.append(["Volver", _abrir_compra])
	_mostrar_menu(opciones)


func _menu_habilidades() -> void:
	var opciones: Array = [["Habilidades  (%d oro) · %s" % [reglas.creditos[equipo_actual], Datos.EDADES[reglas.edad[equipo_actual] - 1]["nombre"]], null]]
	for nombre in Datos.habilidades_de_edad(reglas.edad[equipo_actual]):
		var h: Dictionary = Datos.HABILIDADES[nombre]
		if h.get("solo_niebla", false) and not mapa.niebla_activa:
			continue
		var precio := reglas.precio_habilidad(nombre, equipo_actual)
		var texto := "%s  · %d oro" % [h["nombre"], precio]
		if reglas.usos_restantes_turno(nombre, equipo_actual) <= 0:
			texto += "  (ya no este turno)"
		opciones.append([texto, _detalle_habilidad.bind(nombre)])
	opciones.append(["Volver", _abrir_compra])
	_mostrar_menu(opciones)


## Filas con barras para la ficha de una unidad (vida, ataque, defensa, movimiento).
static func filas_ficha(d: Dictionary, vida := -1) -> Array:
	var v: int = d["vida_max"] if vida < 0 else vida
	var filas := [["Vida", {"barra": v, "max": d["vida_max"] if vida >= 0 else 40, "color": color_vida(float(v) / d["vida_max"]),
		"texto": "%d / %d" % [v, d["vida_max"]] if vida >= 0 else str(v)}]]
	if d["ataque"] > 0:
		filas.append(["Ataque", {"barra": d["ataque"], "max": 13, "color": Color(0.9, 0.35, 0.25), "texto": str(d["ataque"])}])
	filas.append(["Defensa", {"barra": d["defensa"], "max": 6, "color": Color(0.45, 0.65, 0.95), "texto": str(d["defensa"])}])
	if d["movimiento"] > 0:
		filas.append(["Movimiento", {"barra": d["movimiento"], "max": 7, "color": Color(0.95, 0.8, 0.3), "texto": str(d["movimiento"])}])
	return filas


## Verde con la vida llena, amarillo a la mitad, rojo casi sin vida.
static func color_vida(fraccion: float) -> Color:
	if fraccion > 0.5:
		return Color(0.35, 0.8, 0.35).lerp(Color(0.9, 0.8, 0.2), (1.0 - fraccion) * 2.0)
	return Color(0.9, 0.8, 0.2).lerp(Color(0.85, 0.2, 0.15), (0.5 - fraccion) * 2.0)


## Ficha del Centro Urbano (al tocarlo): vida, edad y, si es tuyo, dinero, población y la Milicia.
func abrir_centro(celda: Vector2i) -> void:
	var dueno := mapa.dueno_en(celda)
	if dueno == "":
		return
	deseleccionar()
	estado = Estado.MENU
	var propio := dueno == equipo_actual
	var e: int = reglas.edad[dueno]
	var vida: int = reglas.vida_centro.get(dueno, 0)
	var vida_max: int = reglas.vida_centro_max(dueno)
	var opciones: Array = [["Centro Urbano %s · %s" % ["tuyo" if propio else ("rojo" if dueno == "rojo" else "azul"), Datos.EDADES[e - 1]["nombre"]], null]]
	opciones.append(["Vida", {"barra": vida, "max": vida_max, "color": color_vida(float(vida) / vida_max)}])
	opciones.append(["Edad", {"barra": e, "max": Datos.EDAD_MAX, "color": Color(0.85, 0.65, 0.25),
		"texto": "%s (%d de %d)" % [Datos.EDADES[e - 1]["romano"], e, Datos.EDAD_MAX]}])
	var encima := mapa.unidad_en(celda)
	if encima != null and (propio or mapa.se_ve(celda)):
		opciones.append(["Encima: %s ♥%d/%d (mientras esté, no se le puede pegar)" % [encima.nombre_con_rango(), encima.vida, encima.datos()["vida_max"]], null])
	else:
		opciones.append(["Solo se destruye a golpes desde afuera. Las catapultas pegan doble.", null])
	if propio:
		opciones.append(["Población", {"barra": reglas.poblacion(dueno), "max": reglas.limite_poblacion(dueno), "color": Color(0.55, 0.75, 0.95)}])
		opciones.append(["%d oro · +%d por turno" % [reglas.creditos[dueno], reglas.ingreso_de(dueno)], null])
		opciones.append([_texto_mejora(), _mejorar_centro, reglas.motivo_no_mejora(equipo_actual) != ""])
		if reglas.milicia_activa.get(dueno, false):
			var motivo := reglas.motivo_no_compra("milicia", dueno)
			opciones.append(["Reclutar Milicia · %d oro  (%d/%d)" % [reglas.precio_de("milicia", dueno), reglas.cuantas_milicias(dueno), Datos.MAX_MILICIA]
				+ ("  (%s)" % motivo if motivo != "" else ""), _reclutar_milicia.bind(celda), motivo != ""])
		else:
			opciones.append(["Milicia: se habilita cuando el enemigo llegue a tu Centro", null])
	opciones.append(["Cerrar", _cerrar_menu])
	_mostrar_menu(opciones, celda)
	Sonido.reproducir("piedra", -6.0)


func _reclutar_milicia(celda: Vector2i) -> void:
	if reglas.comprar("milicia", equipo_actual):
		Sonido.reproducir("compra")
		Sonido.reproducir("voz", -4.0)
		evento.emit("compra", "milicia")
	abrir_centro(celda)   # sigue abierto para reclutar otra


## Ficha de una unidad en la tienda: para decidir si vale la pena comprarla.
func _detalle_unidad(tipo: String) -> void:
	var edad_t: int = reglas.edad[equipo_actual]
	var d: Dictionary = Datos.ficha(tipo, edad_t)
	var rango := str(d["rango_min"]) if d["rango_min"] == d["rango_max"] else "%d-%d" % [d["rango_min"], d["rango_max"]]
	var opciones: Array = [
		["%s  ·  %d oro" % [_nombre_tienda(tipo), reglas.precio_de(tipo, equipo_actual)], null],
	]
	opciones.append_array(filas_ficha(d))
	if d["ataque"] > 0:
		opciones.append(["Alcance %s" % rango, null])
	else:
		opciones.append(["No ataca", null])
	for h in d["habilidades"]:
		opciones.append(["%s: %s" % Datos.HABILIDADES_UNIDAD[h], null])
	if d["ataque"] > 0:
		opciones.append(["Fuerte contra: " + Datos.nombres(Datos.gana_a(tipo, edad_t), edad_t), null])
		opciones.append(["Débil contra: " + Datos.nombres(Datos.pierde_contra(tipo, edad_t), edad_t), null])
	if tipo == "maravilla":
		opciones.append(["Si resiste %d turnos, ganas. Se construye cerca del centro del mapa (en tu mitad)." % Datos.TURNOS_MARAVILLA, null])
	elif tipo == "muro":
		opciones.append(["No ataca: bloquea el paso y aguanta mucho. Las catapultas lo rompen rápido.", null])
		opciones.append(["Hasta %d casillas de tu Centro Urbano. No cuenta para la población." % Datos.DISTANCIA_MURO, null])
	elif d.get("construccion", false):
		opciones.append(["Solo junto a tu Centro Urbano. No se mueve.", null])
	elif tipo == "milicia":
		opciones.append(["Aparece en tu Centro Urbano. Máximo %d a la vez. No cuenta para la población." % Datos.MAX_MILICIA, null])
	var motivo := reglas.motivo_no_compra(tipo, equipo_actual)
	opciones.append(["Comprar · %d oro" % reglas.precio_de(tipo, equipo_actual) + ("  (%s)" % motivo if motivo != "" else ""), _comprar.bind(tipo), motivo != ""])
	opciones.append(["Volver", _menu_unidades])
	_mostrar_menu(opciones)


## Ficha de una habilidad en la tienda.
func _detalle_habilidad(nombre: String) -> void:
	var h: Dictionary = Datos.HABILIDADES[nombre]
	var precio := reglas.precio_habilidad(nombre, equipo_actual)
	var opciones: Array = [["%s  ·  %d oro" % [h["nombre"], precio], null], [h["texto"], null]]
	match nombre:
		"meteoros", "flechas", "asedio":
			opciones.append(["La Defensa de la unidad y del terreno bajan el daño. No le pega al Centro Urbano.", null])
		"rayo":
			opciones.append(["Ignora la Defensa. No le pega al Centro Urbano.", null])
		"cataclismo":
			opciones.append(["Centro: destruye · cerca: 70 %% · borde: 45 %% · Centro Urbano: hasta %d %%" % int(Datos.CATACLISMO_CENTRO * 100), null])
	opciones.append(["Máximo %d por turno (te quedan %d)" % [h.get("max_turno", 99), reglas.usos_restantes_turno(nombre, equipo_actual)], null])
	opciones.append(["El precio sube 50%% con cada uso (usada %d veces)" % reglas.usos_habilidad[equipo_actual].get(nombre, 0), null])
	opciones.append(["Usar · %d oro" % precio, _usar_habilidad.bind(nombre), not reglas.puede_pagar_habilidad(nombre, equipo_actual)])
	opciones.append(["Volver", _menu_habilidades])
	_mostrar_menu(opciones)


func _comprar(tipo: String) -> void:
	if tipo == "muro":
		# como en Age of Empires: se toca dónde empieza y dónde termina, y se levanta todo el tramo
		_apuntar(reglas.celdas_construccion(equipo_actual, "muro"), "Muro: toca dónde EMPIEZA", _muro_inicio)
		return
	if Datos.UNIDADES[tipo].get("construccion", false):
		var nombre := Datos.nombre_unidad(tipo, reglas.edad[equipo_actual]).to_lower()
		_apuntar(reglas.celdas_construccion(equipo_actual, tipo), "Toca dónde construir: " + nombre, _construir.bind(tipo))
		return
	if reglas.comprar(tipo, equipo_actual):
		Sonido.reproducir("compra")
		evento.emit("compra", tipo)
	_cerrar_menu()


var _muro_desde := Vector2i(-1, -1)
var _muro_previsto := Vector2i(-1, -1)


func _muro_inicio(celda: Vector2i) -> void:
	_muro_desde = celda
	_muro_previsto = Vector2i(-1, -1)
	var precio := reglas.precio_de("muro", equipo_actual)
	_apuntar(reglas.celdas_construccion(equipo_actual, "muro"),
		"Ahora toca dónde TERMINA (%d oro por casilla; la misma casilla = un solo tramo)" % precio, _muro_fin)
	resaltado.etiquetas[celda] = "▶"
	resaltado.queue_redraw()


## Casillas de la línea donde de verdad se puede levantar muro (libres, en zona y con oro).
func _tramo_de_muro(hasta: Vector2i) -> Array[Vector2i]:
	var validas := reglas.celdas_construccion(equipo_actual, "muro")
	var tramo: Array[Vector2i] = []
	var oro: int = reglas.creditos[equipo_actual]
	var precio := reglas.precio_de("muro", equipo_actual)
	for c in Hex.linea(_muro_desde, hasta):
		if c in validas and oro >= precio:
			tramo.append(c)
			oro -= precio
	return tramo


## Primer toque en el final: muestra la línea y lo que cuesta. Segundo toque: la levanta,
## en todas las casillas válidas de la línea, hasta donde alcance el oro.
func _muro_fin(celda: Vector2i) -> void:
	if celda != _muro_previsto and not modo_prueba:
		_muro_previsto = celda
		var tramo := _tramo_de_muro(celda)
		_apuntar(reglas.celdas_construccion(equipo_actual, "muro"), "", _muro_fin)
		resaltado.mostrar(tramo, Color(0.95, 0.75, 0.35, 0.6), _muro_desde)
		_mostrar_menu([["Muro de %d casilla(s) · %d oro" % [tramo.size(), tramo.size() * reglas.precio_de("muro", equipo_actual)], null],
			["Toca otra vez el final para construir, u otra casilla para cambiarlo", null],
			["Cancelar", _cerrar_menu]], celda)
		Sonido.reproducir("seleccion", -6.0)
		return
	var validas := reglas.celdas_construccion(equipo_actual, "muro")
	var puestos := 0
	var gastado := 0
	for c in Hex.linea(_muro_desde, celda):
		if not c in validas:
			continue
		var precio := reglas.precio_de("muro", equipo_actual)
		if reglas.comprar("muro", equipo_actual, c):
			puestos += 1
			gastado += precio
			Efectos.chispas(mapa, mapa.celda_a_pos(c), 10, 1.4, Color(0.78, 0.7, 0.55))
	if puestos > 0:
		Sonido.reproducir("compra")
		evento.emit("compra", "muro")
		hud.mostrar_aviso("Levantaste %d tramo(s) de muro (%d oro)" % [puestos, gastado], 3.0)
	else:
		hud.mostrar_aviso("No se pudo construir ahí (sin oro o casillas ocupadas)", 3.0)
	_actualizar_hud()


func _construir(celda: Vector2i, tipo := "torre") -> void:
	if reglas.comprar(tipo, equipo_actual, celda):
		if tipo == "maravilla":
			anunciar_maravilla(equipo_actual)
		Sonido.reproducir("compra")
		Efectos.chispas(mapa, mapa.celda_a_pos(celda), 14, 1.6, Color(0.78, 0.7, 0.55))
		evento.emit("compra", tipo)


func _usar_habilidad(nombre: String) -> void:
	match nombre:
		"curacion":
			var heridas: Array[Vector2i] = []
			for u in mapa.unidades_de(equipo_actual):
				if u.vida < u.datos()["vida_max"]:
					heridas.append(u.celda)
			_apuntar(heridas, "Toca la unidad a curar", _reparar)
		"meteoros":
			_apuntar(_celdas_visibles(), "Lluvia de meteoros: toca dónde caerán (7 casillas)", _bombardear.bind("meteoros"), true, _area_meteoros.bind("meteoros"))
		"marcha":
			_cerrar_menu()
			if reglas.usar_marcha(equipo_actual):
				estado = Estado.MOVIENDO
				await animar_marcha(equipo_actual)
				estado = Estado.LIBRE
		"cataclismo":
			var visibles: Array[Vector2i] = []
			for y in mapa.alto:
				for x in mapa.ancho:
					if mapa.se_ve(Vector2i(x, y)):
						visibles.append(Vector2i(x, y))
			_apuntar(visibles, "Cataclismo: toca el centro (¡también le pega a lo tuyo!)", _lanzar_cataclismo, true, reglas.area_cataclismo)
		"halcon":
			_cerrar_menu()
			if reglas.usar_halcon(equipo_actual):
				estado = Estado.MOVIENDO
				await animar_halcon(equipo_actual)
				estado = Estado.LIBRE
		"flechas":
			_apuntar(_celdas_visibles(), "Lluvia de flechas: toca dónde caerán (7 casillas)", _bombardear.bind("flechas"), true, _area_meteoros.bind("flechas"))
		"asedio":
			_apuntar(_celdas_enemigas(true), "Fuego de asedio: toca un enemigo de tierra", _efecto_en_unidad.bind("asedio"))
		"rayo":
			_apuntar(_celdas_enemigas(), "Rayo celestial: toca un enemigo", _efecto_en_unidad.bind("rayo"))
		"grito":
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


## Casillas de enemigos que se ven (solo_tierra: sin los que vuelan).
func _celdas_enemigas(solo_tierra := false) -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	for u in mapa.unidades_de(reglas.otro_equipo(equipo_actual)):
		if mapa.se_ve(u.celda) and not (solo_tierra and u.es_aerea()):
			lista.append(u.celda)
	return lista


## Área de los meteoros / lluvia de flechas: la casilla y sus 6 vecinas; solo daña enemigos y no destruye.
## Devuelve celda -> nombre de la habilidad (el daño depende de cada unidad).
func _area_meteoros(centro: Vector2i, nombre := "meteoros") -> Dictionary:
	var area := {}
	for c in Hex.en_radio(centro, 1):
		if mapa.en_mapa(c):
			var u := mapa.unidad_en(c)
			if u == null or u.equipo != equipo_actual:
				area[c] = nombre
	return area


## Primero la animación y después el efecto, para que el daño aparezca cuando caen las bombas.
func _bombardear(centro: Vector2i, nombre := "meteoros") -> void:
	if not reglas.puede_pagar_habilidad(nombre, equipo_actual):
		return
	estado = Estado.MOVIENDO
	if nombre == "flechas":
		await animar_flechas(centro)
	else:
		await animar_meteoros(centro, equipo_actual)
	reglas.usar_meteoros(equipo_actual, centro, nombre)
	estado = Estado.LIBRE


## Habilidades que se aplican a una sola unidad (fuego de asedio y rayo celestial).
func _efecto_en_unidad(celda: Vector2i, nombre: String) -> void:
	var u := mapa.unidad_en(celda)
	if u == null or not reglas.puede_pagar_habilidad(nombre, equipo_actual):
		return
	estado = Estado.MOVIENDO
	var color := Color(0.5, 0.8, 1.0)
	var texto := ""
	var ok := false
	match nombre:
		"asedio":
			await _animar_asedio(u)
			ok = reglas.usar_asedio(equipo_actual, u)
			texto = ""
		"rayo":
			var resultado := [false]
			await animar_rayo(u, func(): resultado[0] = reglas.usar_rayo(equipo_actual, u))
			ok = resultado[0]
			color = Color(0.7, 0.85, 1.0)
	if ok and is_instance_valid(u) and u.vida > 0:
		Sonido.reproducir("captura")
		Efectos.chispas(mapa, u.position + Vector2(0, -10), 18, 2.5, color, true)
		if texto != "":
			_numero_flotante(u.position + Vector2(0, -36), texto, color, 12)
		await get_tree().create_timer(0.5 if not modo_prueba else 0.0).timeout
	estado = Estado.LIBRE


## Habilidades sin objetivo: grito de guerra.
func _efecto_global(nombre: String, equipo: String) -> void:
	if not reglas.puede_pagar_habilidad(nombre, equipo):
		return
	match nombre:
		"grito":
			if reglas.usar_grito(equipo):
				await animar_grito(equipo)


## Grito de guerra: tambores, la pantalla se tiñe de rojo y cada unidad lanza una onda de furia.
func animar_grito(equipo: String) -> void:
	await _anunciar("¡GRITO DE GUERRA!", Color(1, 0.35, 0.2), "+%d de ataque a todas tus unidades este turno" % Datos.ATAQUE_GRITO, equipo)
	Sonido.reproducir("grito", 3.0)
	Sonido.reproducir("tambores", -2.0)
	if not modo_prueba:
		Espectaculo.destello(self, Color(0.8, 0.05, 0.0, 0.35), 0.9)
	_temblor(2.0, 0.8)
	var i := 0
	for u in mapa.unidades_de(equipo):
		if not u.visible:
			continue
		var unidad := u
		get_tree().create_timer(0.0 if modo_prueba else 0.06 * i).timeout.connect(func():
			if not is_instance_valid(unidad):
				return
			Efectos.onda(mapa, unidad.position + Vector2(0, -10), 48.0, Color(1, 0.3, 0.15), 0.5)
			Espectaculo.efimero(mapa, "flame6", unidad.position + Vector2(0, -24), 0.5, 1.3, Color(1, 0.25, 0.1), 0.7, 22)
			Espectaculo.efimero(mapa, "twirl2", unidad.position + Vector2(0, -14), 0.3, 0.7, Color(1, 0.4, 0.15), 0.6, 22, 3.0)
			Efectos.chispas(mapa, unidad.position + Vector2(0, -10), 16, 2.2, Color(1, 0.35, 0.15), true)
			unidad.destello(Color(1, 0.4, 0.3))
			var y := unidad.position.y
			var tw := unidad.create_tween()
			tw.tween_property(unidad, "position:y", y - 8, 0.1)
			tw.tween_property(unidad, "position:y", y, 0.12))
		i += 1
	await _esperar(1.1 + 0.06 * i)


## Rayo celestial: se oscurece todo, nubes negras se juntan sobre el enemigo, relampaguean
## y de la nada cae un rayo gigante que lo parte. "aplicar" se llama en el momento del rayo.
func animar_rayo(objetivo: Unidad, aplicar := Callable()) -> void:
	await _anunciar("¡RAYO CELESTIAL!", Color(0.65, 0.85, 1.0), "El cielo se cierra sobre tu enemigo", equipo_actual)
	var pos := objetivo.position
	# la cámara mira un poco arriba del enemigo, donde se juntan las nubes
	if not modo_prueba:
		var tw_c := create_tween()
		tw_c.tween_property(camara, "position", _limitar_camara(pos + Vector2(0, -60)), 0.45).set_trans(Tween.TRANS_SINE)
		await tw_c.finished
	var sombra := _oscurecer(0.72, 0.7, Color(0.02, 0.03, 0.09))
	Sonido.reproducir("trueno", -8.0)
	# 1. Nubes negras que llegan de los lados y se juntan arriba del enemigo.
	var nubes: Array[Sprite2D] = []
	for i in 12:
		var n := Sprite2D.new()
		n.texture = Espectaculo.textura("nube_%d" % (i % 4))
		n.rotation = randf() * TAU
		n.z_index = 27
		n.modulate = Color(0.36, 0.38, 0.47, 0.0)
		var lado := -1.0 if i % 2 == 0 else 1.0
		var destino := pos + Vector2(randf_range(-70, 70), -150 + randf_range(-22, 22))
		n.position = destino + Vector2(lado * randf_range(220, 320), randf_range(-40, 40))
		n.scale = Vector2(randf_range(0.9, 1.3), randf_range(0.6, 0.85))
		mapa.add_child(n)
		nubes.append(n)
		var tw := n.create_tween().set_parallel()
		tw.tween_property(n, "position", destino, 0.0 if modo_prueba else randf_range(0.9, 1.3)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "modulate:a", 0.92, 0.0 if modo_prueba else 0.6)
	await _esperar(1.3)
	# 2. Relámpagos dentro de las nubes.
	for k in 3:
		for n in nubes:
			n.modulate = Color(0.85, 0.9, 1.0, 0.95) if randf() < 0.5 else n.modulate
		await _esperar(0.06)
		for n in nubes:
			n.modulate = Color(0.36, 0.38, 0.47, 0.92)
		await _esperar(0.22)
	# 3. ¡El rayo!
	Sonido.reproducir("trueno", 4.0)
	Sonido.reproducir("explosion", -2.0)
	if not modo_prueba:
		Espectaculo.destello(self, Color(0.85, 0.92, 1.0, 0.85), 0.45)
	sacudir_camara(9.0, 16)
	var rayos: Array[Node2D] = []
	for k in 3:
		var r := _dibujar_rayo(pos + Vector2(randf_range(-30, 30), -165), pos + Vector2(0, -6))
		rayos.append(r)
	if aplicar.is_valid():
		aplicar.call()
	Efectos.explosion(mapa, pos, 2.2)
	Efectos.onda(mapa, pos, 110.0, Color(0.6, 0.8, 1.0), 0.6)
	Efectos.chispas(mapa, pos + Vector2(0, -8), 30, 3.2, Color(0.75, 0.9, 1.0), true)
	Espectaculo.efimero(mapa, "spark2", pos + Vector2(0, -10), 0.5, 1.6, Color(0.7, 0.85, 1.0), 0.5, 28, 1.0)
	Espectaculo.efimero(mapa, "light3", pos, 0.6, 2.2, Color(0.6, 0.8, 1.0), 0.6, 27, 0.0, true, 0.45)
	Espectaculo.estallido(mapa, pos + Vector2(0, 6), 1.2, 24)
	Espectaculo.crater(mapa, pos + Vector2(0, 3), 20.0, 3.0)
	# el rayo parpadea unas veces antes de apagarse
	for k in 4:
		await _esperar(0.07)
		for r in rayos:
			r.visible = not r.visible
	await _esperar(0.15)
	for r in rayos:
		r.queue_free()
	# 4. Las nubes se deshacen.
	for n in nubes:
		var tw := n.create_tween().set_parallel()
		tw.tween_property(n, "modulate:a", 0.0, 0.0 if modo_prueba else 0.9)
		tw.tween_property(n, "position:y", n.position.y - 30, 0.0 if modo_prueba else 0.9)
		tw.chain().tween_callback(n.queue_free)
	_aclarar(sombra, 0.8)
	await _esperar(0.6)


## Rayo de "desde" a "hasta": dibujo de rayo de verdad (Lightning animation de Calinou)
## estirado entre los dos puntos, con un resplandor azul; cambia de forma mientras está prendido.
func _dibujar_rayo(desde: Vector2, hasta: Vector2) -> Node2D:
	var raiz := Node2D.new()
	raiz.z_index = 28
	mapa.add_child(raiz)
	var largo := desde.distance_to(hasta)
	var giro := (hasta - desde).angle() - PI / 2
	for capa in [[2.2, Color(0.45, 0.65, 1.0, 0.6)], [1.0, Color(1, 1, 1, 1)]]:
		var r := Espectaculo.animado("rayo", 16.0)
		r.lista.shuffle()
		r.position = (desde + hasta) / 2.0
		r.rotation = giro
		r.scale = Vector2(capa[0] * 0.9, largo / 400.0)
		r.modulate = capa[1]
		r.material = Espectaculo._aditivo()
		raiz.add_child(r)
	return raiz


## Fuego de asedio: cartel, la cámara va al Centro Urbano, de ahí sale una bola de fuego gigante,
## la cámara la sigue por el cielo y revienta sobre el enemigo.
func _animar_asedio(objetivo: Unidad) -> void:
	await _anunciar("¡FUEGO DE ASEDIO!", Color(1, 0.6, 0.2), "Las catapultas del castillo apuntan al enemigo", equipo_actual)
	var hasta := objetivo.position + Vector2(0, -12)
	var centro_urbano := mapa.buscar_edificio("centro", equipo_actual)
	var desde_castillo := mapa.en_mapa(centro_urbano) and mapa.se_ve(centro_urbano)
	var desde: Vector2
	if desde_castillo:
		desde = mapa.celda_a_pos(centro_urbano) + Vector2(0, -40)
		await _mover_camara(desde, 0.5)
	else:
		var lado := -1.0 if equipo_actual == "azul" else 1.0
		desde = hasta + Vector2(lado * 420, -120)
		await enfocar(objetivo)
	# roca de verdad envuelta en la bola de fuego animada, con estela de llamas y humo
	var bola := Node2D.new()
	bola.z_index = 24
	var fuego := Espectaculo.meteoro(15.0)
	bola.add_child(fuego)
	var roca := Espectaculo.roca(9.0, Color(0.9, 0.72, 0.6))
	bola.add_child(roca)
	var e := Espectaculo.estela(Color(1, 0.4, 0.05), 2.0, 80, 0.7)
	e.texture = Espectaculo.textura("flame5")
	e.scale_amount_min = 0.25
	e.scale_amount_max = 0.5
	bola.add_child(e)
	if not modo_prueba:
		Sonido.reproducir("asedio_lanzar")
		if desde_castillo:
			Efectos.explosion(mapa, desde + Vector2(0, 20), 1.2)
			sacudir_camara(3.0, 5)
		await _esperar(0.15)
		Sonido.reproducir("asedio_vuelo", -2.0)
		var distancia := desde.distance_to(hasta)
		var duracion := clampf(distancia / 420.0, 0.8, 1.7)
		# la bola apunta hacia donde va (el fuego queda atrás)
		var tw_f := fuego.create_tween()
		tw_f.tween_method(func(k: float):
			var d := (hasta - desde) + Vector2(0, -4.0 * (120.0 + distancia * 0.2) * (1.0 - 2.0 * k))
			fuego.rotation = d.angle(), 0.0, 1.0, duracion)
		# la cámara acompaña a la bola en su vuelo
		var tw_c := create_tween()
		tw_c.tween_method(func(k: float): camara.position = _limitar_camara(desde.lerp(hasta, k)), 0.0, 1.0, duracion).set_trans(Tween.TRANS_SINE)
		await _volar(bola, desde, hasta, duracion, 120.0 + distancia * 0.2, false)
		e.emitting = false
		e.reparent(mapa)
		get_tree().create_timer(0.9).timeout.connect(e.queue_free)
	bola.queue_free()
	Efectos.explosion(mapa, hasta, 2.8)
	Espectaculo.estallido(mapa, hasta + Vector2(0, 12), 2.2, 24)
	for k in 3:
		Espectaculo.efimero(mapa, "nube_%d" % k, hasta + Vector2(randf_range(-30, 30), -30 - k * 22), 0.4, 0.9,
			Color(0.3, 0.27, 0.26, 0.8), 1.8, 23, 0.5, false)
	Efectos.onda(mapa, hasta, 80.0, Color(1, 0.55, 0.2), 0.6)
	Espectaculo.crater(mapa, objetivo.position + Vector2(0, 4), 24.0, 2.5)
	Sonido.reproducir("asedio_impacto")
	sacudir_camara(6.0, 10)
	await _esperar(0.3)


## Lluvia de flechas: cartel, la cámara va al Centro Urbano, las flechas se encienden y salen en
## tres andanadas; la cámara las sigue por el aire durante todo el trayecto y se ve cómo caen,
## se clavan y quedan ardiendo. Sin Centro Urbano a la vista llegan desde fuera de la pantalla.
func animar_flechas(centro: Vector2i, equipo := "") -> void:
	if equipo == "":
		equipo = equipo_actual
	await _anunciar("¡LLUVIA DE FLECHAS!", Color(1, 0.6, 0.2), "¡Fuego! ¡Arqueros, disparen!", equipo)
	var destino_pos := mapa.celda_a_pos(centro)
	var centro_urbano := mapa.buscar_edificio("centro", equipo)
	var desde_castillo := mapa.en_mapa(centro_urbano) and mapa.se_ve(centro_urbano)
	var sombra := _oscurecer(0.3, 0.4)
	var origen: Vector2
	if desde_castillo:
		origen = mapa.celda_a_pos(centro_urbano) + Vector2(0, -34)
		await _mover_camara(origen, 0.5)
	else:
		var lado := -1.0 if equipo == "azul" else 1.0
		origen = destino_pos + Vector2(lado * 650, 120)
		await _mover_camara(destino_pos.lerp(origen, 0.45), 0.5)
	var area: Array[Vector2i] = []
	for c in Hex.en_radio(centro, 1):
		if mapa.en_mapa(c):
			area.append(c)
	var zona := _marcar_area(area, Color(1, 0.2, 0.1, 0.35))
	Sonido.reproducir("lluvia_flechas")
	var distancia := origen.distance_to(destino_pos)
	var vuelo := clampf(distancia / 520.0, 1.0, 1.7)
	var altura := 140.0 + distancia * 0.3
	if not modo_prueba:
		await _esperar(0.25)   # se encienden las puntas
		# la cámara acompaña a la andanada por el aire hasta donde cae
		var tw_c := create_tween()
		tw_c.tween_method(func(k: float):
			camara.position = _limitar_camara(origen.lerp(destino_pos, k) + Vector2(0, -4.0 * altura * k * (1.0 - k) * 0.6)),
			0.0, 1.0, vuelo + 0.35).set_trans(Tween.TRANS_SINE)
		for ola in 3:
			for i in 28:
				var c: Vector2i = area[randi() % area.size()]
				var destino := mapa.celda_a_pos(c) + Vector2(randf_range(-20, 20), randf_range(-11, 11))
				var ini := origen + Vector2(randf_range(-26, 26), randf_range(-10, 12))
				var f := Espectaculo.flecha(17.0, "flecha", true)
				f.z_index = 25
				get_tree().create_timer(ola * 0.22 + randf() * 0.18).timeout.connect(
					_caer_flecha.bind(f, ini, destino, vuelo * randf_range(0.95, 1.05), altura * randf_range(0.9, 1.1)))
			get_tree().create_timer(ola * 0.22 + vuelo + 0.1).timeout.connect(func():
				sacudir_camara(1.5, 4)
				Sonido.reproducir("flecha", -6.0))
		await _esperar(vuelo + 0.9)
	await _esperar(0.4)
	zona.queue_free()
	_aclarar(sombra, 0.5)
	await _esperar(0.2)


## Una flecha de la andanada: vuela en arco, se clava, se apaga la punta y queda ardiendo.
func _caer_flecha(f: Node2D, inicio: Vector2, destino: Vector2, duracion := 0.28, altura := 0.0) -> void:
	await _volar(f, inicio, destino, duracion, altura)
	# queda clavada (más corta, como si entrara en la tierra) y se desvanece
	f.scale = Vector2(0.7, 1.0)
	f.z_index = 8
	# se apaga la punta y queda ardiendo en el suelo
	for hijo in f.get_children():
		if hijo is Espectaculo.Animado:
			hijo.queue_free()
	if randf() < 0.45:
		Espectaculo.llamita(mapa, destino, randf_range(1.0, 1.8))
	if randf() < 0.3:
		Efectos.chispas(mapa, destino, 4, 0.8, Color(1, 0.6, 0.2))
	var tw := f.create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(f, "modulate:a", 0.0, 0.5)
	tw.tween_callback(f.queue_free)


func _lanzar_cataclismo(centro: Vector2i) -> void:
	if not reglas.puede_pagar_habilidad("cataclismo", equipo_actual):
		return
	estado = Estado.MOVIENDO
	await animar_cataclismo(centro)
	reglas.usar_cataclismo(equipo_actual, centro)
	estado = Estado.LIBRE


func _reparar(celda: Vector2i) -> void:
	var u := mapa.unidad_en(celda)
	if u == null or not reglas.puede_pagar_habilidad("curacion", equipo_actual):
		return
	estado = Estado.MOVIENDO
	await animar_curacion(u, reglas.usar_curacion.bind(equipo_actual, u))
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
			# meteoros y flechas: celda -> nombre; Cataclismo: celda -> parte de la vida máxima
			var dano: int = reglas.dano_habilidad(area[c], u) if area[c] is String \
				else reglas.dano_habilidad("cataclismo", u, area[c])
			resaltado.etiquetas[c] = ("✖" if dano >= u.vida else "-%d" % dano)
			afectadas += 1
		elif not area[c] is String and mapa.terreno_en(c) == "centro" and mapa.dueno_en(c) != "":
			resaltado.etiquetas[c] = "-%d" % reglas.dano_cataclismo_centro(mapa.dueno_en(c), area[c])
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
	# esperar a que lleguen las que van caminando y a que se hagan los ataques ya ordenados
	if not caminando.is_empty() or _ataques_en_espera > 0:
		_terminando = true
		hud.bloquear_botones(true)
		while _ataques_en_espera > 0 or caminando.keys().any(func(x): return is_instance_valid(x) and x.vida > 0):
			await get_tree().process_frame
		caminando.clear()
		_terminando = false
		if juego_terminado:
			return
		while estado == Estado.MOVIENDO:
			await get_tree().process_frame
	# Torres automáticas: las que no dispararon, disparan solas antes de pasar el turno.
	var disparos: Array = reglas.disparos_automaticos(equipo_actual)
	if not disparos.is_empty():
		estado = Estado.MOVIENDO
		hud.bloquear_botones(true)
		for par in disparos:
			if juego_terminado:
				return
			var torre: Unidad = par[0]
			var blanco: Unidad = par[1]
			if is_instance_valid(torre) and is_instance_valid(blanco) and reglas.puede_atacar(torre, blanco):
				if not modo_prueba and mapa.se_ve(torre.celda):
					await enfocar(blanco)
				await ejecutar_ataque(torre, blanco)
		estado = Estado.LIBRE
		hud.bloquear_botones(turno_ia)
		if juego_terminado:
			return
	equipo_actual = "rojo" if equipo_actual == "azul" else "azul"
	if equipo_actual == "azul":
		numero_turno += 1
	reglas.turno = numero_turno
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
		_avisar_objetivos()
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
	hud.mostrar_fin(ganador, texto, reglas.motivo_victoria)


## Cómo ganó "ganador": "demolicion" (destruyó el Centro Urbano), "maravilla" o "reliquias".
func _motivo_victoria(ganador: String) -> String:
	if reglas.motivo_victoria in ["maravilla", "reliquias"]:
		return reglas.motivo_victoria
	return "demolicion"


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
		["Aldeas capturadas", a["capturadas"], r["capturadas"]],
	]
	if not sin_compradas:
		filas.append(["Unidades compradas", a["compradas"], r["compradas"]])
	filas.append(["Habilidades usadas", a["habilidades"], r["habilidades"]])
	filas.append(["Oro gastado", "%d" % a["gastado"], "%d" % r["gastado"]])
	var texto := "Turnos: %d · %s%s\n" % [numero_turno, Datos.DIFICULTADES[Config.dificultad]["nombre"],
		" · sin logros (%s)" % nota if nota != "" else ""]
	for f in filas:
		texto += "%-20s %6s %6s\n" % [f[0], str(f[1]), str(f[2])]
	return texto.strip_edges(false, true)


func _actualizar_hud() -> void:
	var quien := "Tú" if equipo_actual == "azul" else "Rojo"
	var texto := "Turno %d · %s\n%d oro · Pob %d/%d   (Rojo %d oro)" % [numero_turno, quien,
		reglas.creditos.get("azul", 0), reglas.poblacion("azul") if reglas.mapa else 0,
		reglas.limite_poblacion("azul") if reglas.mapa else 0, reglas.creditos.get("rojo", 0)]
	var objetivos := _texto_objetivos()
	if objetivos != "":
		texto = texto.replace("\n", " · " + objetivos + "\n")
	hud.mostrar_estado(texto)


## Botón "atrás" de Android: abre o cierra el menú de pausa.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not turno_ia:
		if hud.hay_menu_abierto():
			hud.cerrar_pausa()
		else:
			hud.abrir_pausa()
