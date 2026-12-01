extends Control
## Menú principal: muestra un mapa aleatorio de fondo y los botones Jugar, Cómo jugar y Salir.

@onready var mapa_fondo: GameMap = $MapaFondo


var _ajustes: PanelAjustes
var _logros: PanelLogros


func _ready() -> void:
	_adornar_titulo()
	Config.cargar()  # lee los ajustes guardados (volumen, dificultad, etc.)
	# Conectar cada botón con la función que debe ejecutar al presionarlo.
	%BotonJugar.pressed.connect(_on_jugar)
	%BotonComoJugar.pressed.connect(_on_como_jugar)
	%BotonSalir.pressed.connect(_on_salir)
	_crear_ajustes()
	_crear_continuar()
	_poner_mapa_de_fondo()
	Sonido.iniciar()
	Sonido.musica(true, "menu")


## Si hay una partida guardada, aparece "Continuar" arriba de todo, con el turno y la dificultad.
func _crear_continuar() -> void:
	var resumen := Guardado.resumen()
	if resumen == "":
		return
	var boton := Button.new()
	boton.name = "BotonContinuar"
	boton.text = "Continuar (%s)" % resumen
	boton.custom_minimum_size = Vector2(140, 24)
	boton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var lista := %BotonJugar.get_parent()
	lista.add_child(boton)
	lista.move_child(boton, %BotonJugar.get_index())
	boton.pressed.connect(_on_continuar)
	# "Borrar partida": pide confirmar con un segundo toque.
	var borrar := Button.new()
	borrar.name = "BotonBorrarPartida"
	borrar.text = "Borrar partida guardada"
	borrar.custom_minimum_size = Vector2(140, 20)
	borrar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lista.add_child(borrar)
	lista.move_child(borrar, boton.get_index() + 1)
	borrar.pressed.connect(_on_borrar_partida.bind(borrar, boton))


## Primer toque: pide confirmación. Segundo toque: borra el guardado y quita "Continuar".
func _on_borrar_partida(borrar: Button, continuar: Button) -> void:
	if not borrar.has_meta("confirmar"):
		borrar.set_meta("confirmar", true)
		borrar.text = "¿Seguro? Toca otra vez"
		get_tree().create_timer(3.0).timeout.connect(func():
			if is_instance_valid(borrar) and borrar.has_meta("confirmar"):
				borrar.remove_meta("confirmar")
				borrar.text = "Borrar partida guardada")
		return
	Guardado.borrar()
	continuar.queue_free()
	borrar.queue_free()


func _on_continuar() -> void:
	Config.tutorial = false
	Config.continuar = true
	get_tree().change_scene_to_file("res://scenes/main.tscn")


## Fila con "Logros" y "Ajustes" (entre "Cómo jugar" y "Salir") y sus pantallas.
func _crear_ajustes() -> void:
	Progreso.cargar()
	var fila := HBoxContainer.new()
	fila.name = "FilaLogrosAjustes"
	fila.add_theme_constant_override("separation", 4)
	fila.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var lista := %BotonSalir.get_parent()
	lista.add_child(fila)
	lista.move_child(fila, %BotonSalir.get_index())
	var b_logros := _boton_fila(fila, "BotonLogros", "Logros (%d/%d)" % [Progreso.cuantos(), Progreso.LOGROS.size()])
	var b_ajustes := _boton_fila(fila, "BotonAjustes", "Ajustes")
	_ajustes = PanelAjustes.new()
	add_child(_ajustes)
	b_ajustes.pressed.connect(_ajustes.abrir)
	_logros = PanelLogros.new()
	add_child(_logros)
	b_logros.pressed.connect(_logros.abrir)


func _boton_fila(fila: Control, nombre: String, texto: String) -> Button:
	var b := Button.new()
	b.name = nombre
	b.text = texto
	b.custom_minimum_size = Vector2(68, 24)
	fila.add_child(b)
	return b


## Reutiliza el generador del juego para que el fondo sea distinto cada vez.
func _poner_mapa_de_fondo() -> void:
	var generado := GeneradorMapa.new().generar(randi())
	if generado.is_empty():
		return
	mapa_fondo.cargar_desde_texto(generado["lineas"])
	for u in generado["unidades"]:
		mapa_fondo.crear_unidad(u["tipo"], u["equipo"], u["celda"])
	var tamano := Hex.tamano_mapa(mapa_fondo.ancho, mapa_fondo.alto)
	mapa_fondo.scale = Vector2.ONE * (size.y / tamano.y) * 1.0
	mapa_fondo.position = ((size - tamano * mapa_fondo.scale.x) / 2.0).floor()


## "Jugar" abre el panel de nueva partida (dificultad y niebla).
func _on_jugar() -> void:
	if _panel_partida == null:
		_construir_panel_partida()
	_actualizar_opciones()
	_panel_partida.show()


func _empezar() -> void:
	Config.tutorial = false
	get_tree().change_scene_to_file("res://scenes/main.tscn")


var _panel_partida: Control
var _boton_dificultad: Button
var _boton_niebla: Button
var _boton_maravilla: Button
var _boton_reliquias: Button
var _boton_tamano: Button
var _texto_victoria: Label
var _texto_dificultad: Label


func _construir_panel_partida() -> void:
	_panel_partida = ColorRect.new()
	_panel_partida.color = Color(0.05, 0.06, 0.1, 0.7)
	_panel_partida.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_panel_partida)
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel_partida.add_child(centro)
	var panel := PanelContainer.new()
	centro.add_child(panel)
	var lista := VBoxContainer.new()
	panel.add_child(lista)
	var titulo := Label.new()
	titulo.text = "Nueva partida"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 16)
	lista.add_child(titulo)
	_boton_dificultad = _boton(lista, "", _cambiar_dificultad)
	_texto_dificultad = Label.new()
	_texto_dificultad.add_theme_font_size_override("font_size", 9)
	_texto_dificultad.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_texto_dificultad.custom_minimum_size = Vector2(220, 0)
	_texto_dificultad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lista.add_child(_texto_dificultad)
	_boton_niebla = _boton(lista, "", _cambiar_niebla)
	var fila_victoria := HBoxContainer.new()
	fila_victoria.alignment = BoxContainer.ALIGNMENT_CENTER
	lista.add_child(fila_victoria)
	_boton_maravilla = _boton(fila_victoria, "", func():
		Config.maravilla = not Config.maravilla
		Config.guardar()
		_actualizar_opciones())
	_boton_reliquias = _boton(fila_victoria, "", func():
		Config.reliquias = not Config.reliquias
		Config.guardar()
		_actualizar_opciones())
	_boton_tamano = _boton(fila_victoria, "", func():
		var orden := GeneradorMapa.TAMANOS.keys()
		Config.tamano_mapa = orden[(orden.find(Config.tamano_mapa) + 1) % orden.size()]
		Config.guardar()
		_actualizar_opciones())
	_texto_victoria = Label.new()
	_texto_victoria.add_theme_font_size_override("font_size", 9)
	_texto_victoria.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_texto_victoria.custom_minimum_size = Vector2(220, 0)
	_texto_victoria.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lista.add_child(_texto_victoria)
	_boton(lista, "¡Empezar!", _empezar)
	_boton(lista, "Volver", func(): _panel_partida.hide())


func _boton(padre: Control, texto: String, accion: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(170, 24)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(accion)
	padre.add_child(b)
	return b


const ORDEN_DIFICULTAD := ["facil", "normal", "dificil"]
const EXPLICACION := {
	"facil": "El rival gana menos oro y a veces se equivoca.",
	"normal": "Un rival equilibrado.",
	"dificil": "Concentra sus ataques, retira a sus heridos, usa habilidades y levanta muros y torres.",
}


func _cambiar_dificultad() -> void:
	var i := ORDEN_DIFICULTAD.find(Config.dificultad)
	Config.dificultad = ORDEN_DIFICULTAD[(i + 1) % ORDEN_DIFICULTAD.size()]
	Config.guardar()
	_actualizar_opciones()


func _cambiar_niebla() -> void:
	Config.niebla = not Config.niebla
	Config.guardar()
	_actualizar_opciones()


func _actualizar_opciones() -> void:
	_boton_dificultad.text = "Dificultad: " + Datos.DIFICULTADES[Config.dificultad]["nombre"]
	_texto_dificultad.text = EXPLICACION[Config.dificultad]
	_boton_niebla.text = "Niebla de guerra: " + ("Sí" if Config.niebla else "No")
	if _boton_maravilla:
		_boton_maravilla.text = "Maravilla: " + ("Sí" if Config.maravilla else "No")
		_boton_reliquias.text = "Reliquias: " + ("Sí" if Config.reliquias else "No")
		_boton_tamano.text = "Mapa: " + GeneradorMapa.NOMBRES_TAMANO[Config.tamano_mapa]
		_boton_tamano.custom_minimum_size.x = 100
		_boton_maravilla.custom_minimum_size.x = 100
		_boton_reliquias.custom_minimum_size.x = 100
		var formas := ["conquistar o destruir el Centro Urbano"]
		if Config.maravilla:
			formas.append("una Maravilla que resista %d turnos" % Datos.TURNOS_MARAVILLA)
		if Config.reliquias:
			formas.append("las %d reliquias durante %d turnos" % [Datos.NUM_RELIQUIAS, Datos.TURNOS_RELIQUIAS])
		_texto_victoria.text = "Se gana con: " + ", ".join(formas) + ". Los primeros %d turnos son de tregua." % Datos.TURNOS_TREGUA


## "Cómo jugar" abre el tutorial interactivo (una partida guiada paso a paso).
func _on_como_jugar() -> void:
	Config.tutorial = true
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_salir() -> void:
	get_tree().quit()


## Botón "atrás" de Android: cierra la ayuda si está abierta; si no, sale del juego.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _logros != null and _logros.visible:
			_logros.cerrar()
		elif _ajustes != null and _ajustes.visible:
			_ajustes.cerrar()
		elif _panel_partida != null and _panel_partida.visible:
			_panel_partida.hide()
		else:
			_on_salir()


## Título con los estandartes de los dos reinos y un lema debajo.
func _adornar_titulo() -> void:
	var titulo: Label = $Centro/Lista/Titulo
	var lista := titulo.get_parent()
	var fila := HBoxContainer.new()
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_theme_constant_override("separation", 10)
	lista.add_child(fila)
	lista.move_child(fila, titulo.get_index())
	titulo.reparent(fila)
	fila.add_child(Heraldica.Estandarte.new(Color(0.18, 0.36, 0.85)))
	fila.move_child(fila.get_child(fila.get_child_count() - 1), 0)
	fila.add_child(Heraldica.Estandarte.new(Color(0.82, 0.18, 0.15)))
	titulo.add_theme_color_override("font_color", Color(1, 0.88, 0.55))
	var lema := Label.new()
	lema.text = "Acero, magia y estrategia por turnos"
	lema.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lema.add_theme_font_size_override("font_size", 11)
	lema.add_theme_color_override("font_color", Color(0.98, 0.94, 0.82))
	lema.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.1))
	lema.add_theme_constant_override("outline_size", 4)
	lista.add_child(lema)
	lista.move_child(lema, fila.get_index() + 1)
