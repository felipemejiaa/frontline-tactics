class_name PanelLogros
extends ColorRect
## Pantalla "Logros y estadísticas" del menú principal.

signal cerrado

var _lista: VBoxContainer
var _resumen: Label


func _init() -> void:
	color = Color(0.05, 0.06, 0.1, 0.88)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centro)
	var panel := PanelContainer.new()
	centro.add_child(panel)
	var caja := VBoxContainer.new()
	panel.add_child(caja)
	var titulo := Label.new()
	titulo.text = "Logros y estadísticas"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 14)
	caja.add_child(titulo)
	_resumen = Label.new()
	_resumen.add_theme_font_size_override("font_size", 9)
	_resumen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resumen.custom_minimum_size = Vector2(330, 0)
	_resumen.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caja.add_child(_resumen)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(330, 130)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	caja.add_child(scroll)
	_lista = VBoxContainer.new()
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_lista)
	var volver := Button.new()
	volver.text = "Volver"
	volver.custom_minimum_size = Vector2(120, 22)
	volver.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	volver.pressed.connect(cerrar)
	caja.add_child(volver)


func abrir() -> void:
	Progreso.cargar()
	actualizar()
	show()
	move_to_front()


func cerrar() -> void:
	if visible:
		hide()
		cerrado.emit()


func actualizar() -> void:
	var e := Progreso.estadisticas
	_resumen.text = "Partidas: %d · Victorias: %d · Derrotas: %d · Mejor racha: %d\nUnidades destruidas: %d · Edificios capturados: %d · Habilidades: %d%s" % [
		e["partidas"], e["victorias"], e["derrotas"], e["mejor_racha"],
		e["destruidas"], e["capturadas"], e["habilidades"],
		"\nVictoria más rápida: %d turnos" % e["mejor_turnos"] if e["mejor_turnos"] > 0 else ""]
	for h in _lista.get_children():
		_lista.remove_child(h)
		h.queue_free()
	for l in Progreso.LOGROS:
		var tiene := Progreso.tiene(l["id"])
		var fila := Label.new()
		fila.text = "%s %s: %s" % ["★" if tiene else "·", l["nombre"], l["texto"]]
		fila.add_theme_font_size_override("font_size", 9)
		fila.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fila.custom_minimum_size = Vector2(320, 0)
		fila.modulate = Color(1, 0.88, 0.4) if tiene else Color(0.6, 0.62, 0.7)
		_lista.add_child(fila)
