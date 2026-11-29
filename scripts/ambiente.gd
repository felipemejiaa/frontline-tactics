class_name Ambiente
extends RefCounted
## Luz y suavizado: corrección de color con viñeta (encima del mapa, debajo de los menús),
## sombras suaves bajo las unidades, sombras de nubes y brillo en el agua.

const SHADER_PANTALLA := """
shader_type canvas_item;
uniform sampler2D pantalla : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec3 c = texture(pantalla, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, 0.97);                       // un pelín menos saturado
	c = pow(c, vec3(1.06));                          // medios tonos algo más oscuros
	c = (c - 0.5) * 1.06 + 0.5;                      // contraste suave
	c += vec3(0.035, 0.018, -0.02) * smoothstep(0.45, 1.0, l);   // luces cálidas
	c += vec3(-0.012, 0.0, 0.025) * (1.0 - smoothstep(0.0, 0.5, l)); // sombras frías
	vec2 d = (SCREEN_UV - 0.5) * vec2(1.0, 1.1);
	c *= 1.0 - 0.34 * smoothstep(0.3, 0.95, length(d));        // viñeta
	c += vec3(1.0, 0.92, 0.75) * 0.05 * smoothstep(0.9, 0.0, length(SCREEN_UV - vec2(0.15, 0.0))); // luz del sol
	COLOR = vec4(c, 1.0);
}
"""

const SHADER_AGUA := """
shader_type canvas_item;
uniform vec2 origen = vec2(0.0);
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 p = UV * 14.0;
	float onda = sin(p.x * 1.7 + TIME * 1.3 + sin(p.y * 1.1 + TIME * 0.7) * 1.4) * sin(p.y * 2.1 - TIME * 0.9 + p.x * 0.6);
	float brillo = smoothstep(0.55, 0.95, onda);
	c.rgb += vec3(0.55, 0.75, 0.9) * brillo * 0.22 * c.a;
	c.rgb *= 1.0 + 0.04 * sin(TIME * 0.8 + UV.x * 6.0);
	COLOR = c;
}
"""

static var _sombra: Texture2D = null
static var _nube: Texture2D = null


## Capa de corrección de color. Va en la capa 1; los menús deben quedar por encima (capa 2 o más).
static func capa_de_color(padre: Node) -> CanvasLayer:
	var capa := CanvasLayer.new()
	capa.layer = 1
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER_PANTALLA
	var mat := ShaderMaterial.new()
	mat.shader = sh
	r.material = mat
	capa.add_child(r)
	padre.add_child(capa)
	return capa


static func material_agua() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SHADER_AGUA
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return mat


## Mancha suave y redonda (para sombras y nubes).
static func textura_suave(radio: int, borde := 1.0) -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.set_offset(0, 0.0)
	g.set_offset(1, borde)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = radio * 2
	t.height = radio * 2
	return t


## Sombra elíptica suave bajo los pies de una unidad (se pone como hija, detrás).
static func sombra_unidad(alpha := 0.38, ancho := 1.0) -> Sprite2D:
	if _sombra == null:
		_sombra = textura_suave(64)
	var s := Sprite2D.new()
	s.texture = _sombra
	s.modulate = Color(0.05, 0.08, 0.04, alpha)
	s.scale = Vector2(0.52 * ancho, 0.22)
	s.show_behind_parent = true
	return s


## Sombras de nubes que cruzan el mapa despacio.
class Nubes extends Node2D:
	var tam := Vector2(1000, 600)
	var _lista: Array[Sprite2D] = []

	func iniciar(tamano_mapa: Vector2) -> void:
		tam = tamano_mapa
		for k in int(clampf(tam.x * tam.y / 160000.0, 4.0, 14.0)):
			var s := Sprite2D.new()
			if Ambiente._nube == null:
				Ambiente._nube = Ambiente.textura_suave(128, 1.0)
			s.texture = Ambiente._nube
			s.modulate = Color(0.0, 0.05, 0.12, randf_range(0.07, 0.13))
			s.scale = Vector2(randf_range(2.0, 4.0), randf_range(1.0, 1.9))
			s.position = Vector2(randf_range(-100, tam.x + 100), randf_range(0, tam.y))
			s.set_meta("vel", randf_range(5.0, 11.0))
			add_child(s)
			_lista.append(s)

	func _process(delta: float) -> void:
		for s in _lista:
			s.position.x += s.get_meta("vel") * delta
			if s.position.x > tam.x + 400:
				s.position.x = -400.0
				s.position.y = randf_range(0, tam.y)
