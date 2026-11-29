class_name Estilo
extends RefCounted
## Estilo visual de los menús: madera y pergamino (Kenney UI Pack Adventure, CC0)
## con tipografía Almendra (OFL). El tema se guarda en ui/tema.tres (ver tests/generar_tema.gd).

const MADERA := Color(0.30, 0.19, 0.10)
const PERGAMINO := Color(1.0, 0.94, 0.80)
const TINTA := Color(0.27, 0.15, 0.07)
const ORO := Color(1.0, 0.82, 0.35)

static var _tema: Theme = null


static func _caja(ruta: String, origen: float, destino: float, tinte := Color.WHITE,
		margen_contenido := Vector4(8, 4, 8, 4)) -> CajaTextura:
	var c := CajaTextura.new()
	c.textura = load(ruta)
	c.margen_origen = origen
	c.margen_destino = destino
	c.tinte = tinte
	c.set_content_margin(SIDE_LEFT, margen_contenido.x)
	c.set_content_margin(SIDE_TOP, margen_contenido.y)
	c.set_content_margin(SIDE_RIGHT, margen_contenido.z)
	c.set_content_margin(SIDE_BOTTOM, margen_contenido.w)
	return c


static func tema() -> Theme:
	if _tema != null:
		return _tema
	var t := Theme.new()
	var fuente: Font = load("res://ui/fuentes/almendra-latin-700-normal.woff2")
	t.default_font = fuente
	t.default_font_size = 12
	var b := "res://ui/kenney/button_brown.png"
	t.set_stylebox("normal", "Button", _caja(b, 14, 5, Color.WHITE, Vector4(8, 2, 8, 3)))
	t.set_stylebox("hover", "Button", _caja(b, 14, 5, Color(1.1, 1.08, 1.0), Vector4(8, 2, 8, 3)))
	t.set_stylebox("pressed", "Button", _caja(b, 14, 5, Color(0.82, 0.74, 0.62), Vector4(8, 3, 8, 2)))
	t.set_stylebox("disabled", "Button", _caja(b, 14, 5, Color(0.62, 0.6, 0.58, 0.85), Vector4(8, 2, 8, 3)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TINTA)
	t.set_color("font_hover_color", "Button", Color(0.4, 0.2, 0.05))
	t.set_color("font_pressed_color", "Button", TINTA)
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.45, 0.4))
	t.set_color("font_focus_color", "Button", TINTA)
	var p := _caja("res://ui/kenney/panel_brown_dark.png", 28, 7, Color(0.8, 0.62, 0.5, 0.97), Vector4(10, 7, 10, 7))
	t.set_stylebox("panel", "PanelContainer", p)
	t.set_stylebox("panel", "Panel", p)
	t.set_constant("separation", "VBoxContainer", 4)
	t.set_color("font_color", "Label", Color(1.0, 0.96, 0.88))
	_tema = t
	return t


