shader_type spatial;
// Salzwüste: Sand mit Windrippeln, helle Salzkruste mit Trockenrissen, dunkler Grund in der Schlucht, geschichteter Fels.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform float salty = 1.0; // Anteil heller Salzkruste
uniform float bedrock = 1.0; // 0: steile Hänge bleiben Sand statt Fels
#include "res://shaders/rock.gdshaderinc"
varying vec3 wp;
varying vec3 wn;

float height_at(vec2 p, float n1, float flat_) {
	float w = p.x * 2.3 + p.y * 0.9 + n1 * 26.0;
	float rip = (1.0 - abs(sin(w))) * smoothstep(0.46, 0.62, n1);
	return (rip * 0.05 + texture(grain, p * 0.55).g * 0.035 + texture(grain, p * 0.13).r * 0.10) * mix(0.3, 1.0, flat_);
}

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
}

void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * tint;
	vec3 n = normalize(wn);
	float flat_ = max(smoothstep(0.80, 0.93, n.y), 1.0 - bedrock);
	float n1 = texture(grain, wp.xz * 0.017).r;
	float n2 = texture(grain, wp.xz * 0.11).r;
	float n3 = texture(grain, wp.xz * 0.72).g;
	float n4 = texture(grain, wp.xz * 0.006 + 0.3).r;
	float cell = texture(grain, wp.xz * 0.19).b;
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(14.0, 55.0, dist);
	float salt = smoothstep(0.50, 0.42, n1) * flat_ * smoothstep(9.0, 6.0, wp.y) * salty;
	float crack = smoothstep(0.10, 0.02, cell) * salt * mix(0.25, 1.0, near);
	c *= 0.62 + 0.42 * n2 + 0.28 * n3;
	// Großflächige Flecken: rostige Erde und graue Asche
	c = mix(c, c * vec3(0.92, 0.74, 0.60), smoothstep(0.50, 0.68, n4) * 0.7);
	c = mix(c, vec3(dot(c, vec3(0.33))) * vec3(0.62, 0.60, 0.58), smoothstep(0.46, 0.34, n4) * 0.55);
	c = mix(c, vec3(0.58, 0.54, 0.47) * (0.70 + 0.4 * n3), salt * 0.62);
	c = mix(c, c * 0.35, crack);
	float grit = smoothstep(0.66, 0.74, n3) * near;
	c = mix(c, vec3(0.13, 0.10, 0.08), grit * 0.5 * (1.0 - salt));
	// Aufgebrochener Asphalt, vom Rand her mit Sand überweht (Deckkraft der Eckfarbe)
	float road = smoothstep(0.35, 0.62, (1.0 - COLOR.a) - (n1 - 0.5) * 0.9 - (n2 - 0.5) * 0.35);
	if (road > 0.0) {
		float gap = smoothstep(0.045, 0.0, texture(grain, wp.xz * 0.052 + 0.4 + (n2 - 0.5) * 0.03).b) * smoothstep(0.40, 0.56, n2 * 0.6 + n4 * 0.4);
		gap = max(gap, 0.7 * smoothstep(0.06, 0.0, texture(grain, wp.xz * 0.27).b) * smoothstep(0.56, 0.64, texture(grain, wp.xz * 0.031 + 0.7).r));
		vec3 tar = vec3(0.105, 0.098, 0.090) * (0.45 + 0.75 * n2 + 0.5 * n3);
		tar = mix(tar, vec3(0.022, 0.020, 0.018), gap * mix(0.4, 1.0, near));
		c = mix(c, tar, road);
	}
	float relief = 0.0;
	if (flat_ < 0.99) {
		c = mix(rock(wp, n, dist, relief), c, flat_);
	}
	float deep = smoothstep(-0.8, -3.6, wp.y) * flat_;
	c = mix(c, c * vec3(0.66, 0.55, 0.47), deep);
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.97, 0.6, salt * n2), 0.72, road);
	SPECULAR = 0.35;
	if (flat_ < 0.6 && dist < 90.0) {
		NORMAL = carve(normalize(NORMAL), VERTEX, relief, 0.16 * (1.0 - flat_) * (1.0 - smoothstep(30.0, 90.0, dist)));
	}
	if (near > 0.01 && flat_ > 0.4) {
		float e = 0.06;
		float h0 = height_at(wp.xz, n1, flat_) - crack * 0.05;
		float hx = height_at(wp.xz + vec2(e, 0.0), n1, flat_) - crack * 0.05;
		float hz = height_at(wp.xz + vec2(0.0, e), n1, flat_) - crack * 0.05;
		vec3 bump = normalize(n + vec3(h0 - hx, 0.0, h0 - hz) / e * near * 0.55 * (1.0 - 0.75 * road));
		NORMAL = normalize((VIEW_MATRIX * vec4(bump, 0.0)).xyz);
	}
}
