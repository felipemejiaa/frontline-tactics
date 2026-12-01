shader_type canvas_item;
// Suelo continuo del mapa. TEXTURE trae los "pesos" de cada terreno:
//   r = bosque, g = roca (montaña), b = agua, a = tierra (plazas y caminos).
// Se mezclan con ruido para que los bordes no sigan los hexágonos y el pasto tenga
// manchas y pinceladas en vez de un verde liso.

uniform sampler2D ruido : repeat_enable, filter_linear;
uniform vec2 tam_px = vec2(1024.0, 1024.0);   // tamaño del suelo en píxeles del juego
uniform vec4 zona = vec4(0.0, 0.0, 1024.0, 1024.0);  // dónde está el mapa jugable (px), para oscurecer afuera

const float ESC_Y = 0.70710678;


void fragment() {
	vec2 px = UV * tam_px;
	vec2 pv = vec2(px.x, px.y / ESC_Y);          // el suelo está aplastado por la cámara
	vec4 n_g = texture(ruido, pv / 420.0);          // manchas grandes
	vec4 n_m = texture(ruido, pv / 120.0 + 0.37);   // manchas medianas
	vec4 n_f = texture(ruido, pv / 34.0 + 0.71);    // grano fino
	// Bordes orgánicos: se corre un poco el punto donde se leen los pesos.
	vec2 corrido = (vec2(n_m.g, n_g.g) - 0.5) * 26.0 / tam_px;
	vec2 uv = UV + corrido;
	vec2 d = 10.0 / tam_px;
	vec4 w = texture(TEXTURE, uv) * 0.4;
	w += texture(TEXTURE, uv + vec2(d.x, d.y)) * 0.15;
	w += texture(TEXTURE, uv + vec2(-d.x, d.y)) * 0.15;
	w += texture(TEXTURE, uv + vec2(d.x, -d.y)) * 0.15;
	w += texture(TEXTURE, uv + vec2(-d.x, -d.y)) * 0.15;

	// Pasto: dos verdes, manchas amarillentas y pinceladas de briznas.
	vec3 pasto = mix(vec3(0.30, 0.47, 0.18), vec3(0.47, 0.62, 0.25), smoothstep(0.25, 0.75, n_g.r));
	pasto = mix(pasto, vec3(0.58, 0.62, 0.27), smoothstep(0.62, 0.85, n_m.r) * 0.55);
	pasto = mix(pasto, vec3(0.22, 0.36, 0.14), smoothstep(0.6, 0.9, n_m.b) * 0.4);
	float brizna = texture(ruido, pv * vec2(1.0 / 26.0, 1.0 / 15.0)).a;
	float brizna2 = texture(ruido, pv * vec2(1.0 / 13.0, 1.0 / 8.0) + 0.5).a;
	pasto *= 0.84 + 0.2 * brizna + 0.12 * brizna2;
	pasto *= 0.95 + 0.1 * n_f.b;

	// Suelo de bosque: más oscuro, con hojarasca.
	vec3 bosque = mix(vec3(0.20, 0.30, 0.12), vec3(0.33, 0.30, 0.16), smoothstep(0.4, 0.8, n_m.g));
	bosque *= 0.85 + 0.25 * brizna;
	// Roca: gris verdoso con grietas.
	vec3 roca = mix(vec3(0.40, 0.42, 0.36), vec3(0.56, 0.57, 0.50), n_m.r);
	roca *= 0.85 + 0.25 * n_f.b;
	roca = mix(roca, pasto, smoothstep(0.55, 0.8, n_g.b) * 0.35);
	// Tierra: marrón con piedritas.
	vec3 tierra = mix(vec3(0.50, 0.39, 0.25), vec3(0.64, 0.52, 0.35), n_m.g);
	tierra *= 0.9 + 0.18 * n_f.r;

	vec3 col = pasto;
	col = mix(col, bosque, smoothstep(0.3, 0.7, w.r));
	col = mix(col, roca, smoothstep(0.3, 0.62, w.g));
	float t = smoothstep(0.3, 0.55, w.a + (n_m.b - 0.5) * 0.35);
	col = mix(col, tierra, t);

	// Agua con orilla de arena húmeda y brillo que se mueve.
	float a = w.b + (n_m.r - 0.5) * 0.18;
	float arena = smoothstep(0.30, 0.42, a);
	col = mix(col, vec3(0.70, 0.63, 0.45) * (0.92 + 0.12 * n_f.g), arena * (1.0 - smoothstep(0.42, 0.5, a)));
	float agua = smoothstep(0.44, 0.52, a);
	float hondo = smoothstep(0.55, 0.95, a);
	vec3 c_agua = mix(vec3(0.20, 0.45, 0.55), vec3(0.10, 0.27, 0.42), hondo);
	float ola = texture(ruido, pv / 60.0 + vec2(TIME * 0.012, TIME * 0.007)).b;
	float ola2 = texture(ruido, pv / 37.0 - vec2(TIME * 0.009, -TIME * 0.011)).b;
	c_agua += vec3(0.25, 0.3, 0.3) * smoothstep(0.72, 0.9, ola * ola2 * 1.9);
	c_agua = mix(c_agua, vec3(0.42, 0.62, 0.62), (1.0 - smoothstep(0.5, 0.6, a)) * 0.6);  // agua bajita junto a la orilla
	col = mix(col, c_agua, agua);

	// Luz suave a gran escala.
	col *= 0.93 + 0.14 * n_g.b;
	// Fuera del mapa jugable el suelo se oscurece de a poco.
	vec2 fuera = max(zona.xy - px, px - zona.zw);
	float afuera = smoothstep(0.0, 70.0, max(fuera.x, fuera.y));
	col = mix(col, col * vec3(0.45, 0.5, 0.55), afuera);
	COLOR = vec4(col, 1.0);
}
