shader_type spatial;
render_mode cull_disabled;
// Felswände, Tafelberge und Bögen. Eckfarbe: Rot = Verschattung in Klüften und unter Überhängen.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D kies_f : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 dust : source_color = vec3(0.66, 0.53, 0.40);
#include "res://shaders/rock.gdshaderinc"
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(wn) * (FRONT_FACING ? 1.0 : -1.0);
	float dist = length(VERTEX);
	vec3 bump;
	float shade;
	vec3 c = rock(wp, n, dist, bump, shade);
	float n1 = texture(grain, wp.xz * 0.06).r;
	// Auf Absätzen liegt Sand
	float top = smoothstep(0.50, 0.78, n.y + (n1 - 0.5) * 0.35);
	c = mix(c, dust * texture(kies_f, wp.xz * 0.2).rgb / 0.42, top);
	shade = mix(shade, 1.0, top);
	float ao = COLOR.r;
	ALBEDO = c * mix(0.42, 1.0, ao) * mix(0.55, 1.0, shade);
	AO = ao * shade;
	AO_LIGHT_AFFECT = 0.2;
	ROUGHNESS = 0.94;
	SPECULAR = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(n + bump * 0.95 * (1.0 - top), 0.0)).xyz);
}
