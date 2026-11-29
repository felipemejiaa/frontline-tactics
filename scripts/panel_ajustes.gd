class_name PanelAjustes
extends ColorRect
## Pantalla de ajustes: sonido, volumen, música, juego de efectos y vibración.
## Se usa tanto en el menú principal como en la pausa. Lo que se cambia se guarda en el teléfono.

signal cerrado

var _boton_sonido: Button
var _boton_vibracion: Button
var _boton_musica: Button
var _boton_efectos: Button
var _etiqueta_volumen: Label
var _deslizador: HSlider


func _init() -> void:
	color = Color(0.05, 0.06, 0.1, 0.85)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centro)
	var panel := PanelContainer.new()
	centro.add_child(panel)
	var lista := VBoxContainer.new()
	panel.add_child(lista)

	var titulo := Label.new()
	titulo.text = "Ajustes"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 16)
	lista.add_child(titulo)

	_boton_sonido = _boton(lista, _alternar_sonido)
	_etiqueta_volumen = Label.new()
	_etiqueta_volumen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_etiqueta_volumen.add_theme_font_size_override("font_size", 10)
	lista.add_child(_etiqueta_volumen)
	_deslizador = HSlider.new()
	_deslizador.min_value = 0
	_deslizador.max_value = 100
	_deslizador.step = 5
	_deslizador.custom_minimum_size = Vector2(170, 18)
	_deslizador.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_deslizador.value_changed.connect(cambiar_volumen)
	_deslizador.drag_ended.connect(func(_cambio): _guardar_con_ejemplo())
	lista.add_child(_deslizador)
	_boton_musica = _boton(lista, _alternar_musica)
	_boton_efectos = _boton(lista, _alternar_efectos)
	_boton_vibracion = _boton(lista, _alternar_vibracion)
	var volver := _boton(lista, cerrar)
	volver.text = "Volver"


func _boton(padre: Control, accion: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(170, 24)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(accion)
	padre.add_child(b)
	return b


func abrir() -> void:
	actualizar()
	show()
	move_to_front()


func cerrar() -> void:
	if not visible:
		return
	hide()
	Config.guardar()
	cerrado.emit()


## Pone en pantalla los valores actuales.
func actualizar() -> void:
	_boton_sonido.text = "Sonido: " + ("Sí" if Sonido.activado else "No")
	_boton_musica.text = "Música: " + ("Sí" if Config.musica else "No")
	_boton_efectos.text = "Efectos: " + ("Nuevos" if Config.efectos == "nuevos" else "Clásicos")
	_boton_vibracion.text = "Vibración: " + ("Sí" if Config.vibracion else "No")
	_deslizador.set_value_no_signal(roundf(Config.volumen * 100.0))
	_etiqueta_volumen.text = "Volumen: %d%%" % roundi(Config.volumen * 100.0)


func cambiar_volumen(valor: float) -> void:
	Config.volumen = clampf(valor / 100.0, 0.0, 1.0)
	_etiqueta_volumen.text = "Volumen: %d%%" % roundi(Config.volumen * 100.0)
	Sonido.refrescar_musica()


## Al soltar el deslizador se guarda y suena un ejemplo para oír cómo quedó.
func _guardar_con_ejemplo() -> void:
	Config.guardar()
	Sonido.reproducir("disparo", -4.0)


func _alternar_sonido() -> void:
	Sonido.activado = not Sonido.activado
	Config.guardar()
	actualizar()
	Sonido.refrescar_musica()


## Cambia entre los dos juegos de efectos y suena uno de muestra.
func _alternar_efectos() -> void:
	Config.efectos = "clasicos" if Config.efectos == "nuevos" else "nuevos"
	Config.guardar()
	Sonido.recargar()
	actualizar()
	Sonido.reproducir("golpe")


func _alternar_musica() -> void:
	Config.musica = not Config.musica
	Config.guardar()
	actualizar()
	Sonido.refrescar_musica()


func _alternar_vibracion() -> void:
	Config.vibracion = not Config.vibracion
	Config.guardar()
	actualizar()
	Sonido.vibrar("critico")  # un ejemplo para sentirla

