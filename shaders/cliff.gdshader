shader_type spatial;
render_mode cull_disabled;
// Klippenrand der Arena. Eckfarbe: Rot = Verschattung in Klüften und unter Überhängen.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 dust : source_color = vec3(0.66, 0.53, 0.40);
#include "res://shaders/rock.gdshaderinc"
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}

void fragment() {
	vec3 n = normalize(wn);
	float dist = length(VERTEX);
	float relief;
	vec3 c = rock(wp, n, dist, relief);
	float n1 = texture(grain, wp.xz * 0.06).r;
	// Auf Absätzen liegt Sand
	float top = smoothstep(0.55, 0.82, n.y + (n1 - 0.5) * 0.3);
	c = mix(c, dust * (0.62 + 0.55 * n1), top);
	ALBEDO = c * mix(0.32, 1.0, COLOR.r);
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = 0.96;
	SPECULAR = 0.3;
	NORMAL = carve(normalize(NORMAL), VERTEX, relief, 0.16 * (1.0 - top) * (1.0 - smoothstep(30.0, 95.0, dist)));
}
