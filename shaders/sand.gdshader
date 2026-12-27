shader_type spatial;
// Wüstenboden aus fotografierten Oberflächen (tools/fotos.py): festgefahrene Erde mit Splitt, aufgeplatzte Salzkruste,
// verwehter Sand. Sie greifen nach ihrer Höhe ineinander. Steile Hänge zeigen Fels.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D kies_f : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D kies_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D kruste_f : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D kruste_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_f : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D teer_f : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D teer_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 crust : source_color = vec3(0.76, 0.72, 0.65);
uniform float salty = 1.0; // Anteil heller Salzkruste
uniform float bedrock = 1.0; // 0: steile Hänge bleiben Sand statt Fels
uniform float piste = 0.0; // 1: Wege sind Staubpisten statt Asphalt
// Bodenkarten der Arena (arena.gd, _footprint): Schatten am Fuß der Dinge und Fahrspuren
uniform sampler2D ground_shade : repeat_disable, filter_linear_mipmap, hint_default_black;
uniform sampler2D ground_marks : repeat_disable, filter_linear_mipmap_anisotropic, hint_default_black;
uniform sampler2D ground_sun : repeat_disable, filter_linear_mipmap, hint_default_black; // Schatten jenseits des Schattenwurfs
uniform float sun_edge = 60.0;
uniform float sun_power = 1.0;
#include "res://shaders/rock.gdshaderinc"
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
}

void fragment() {
	vec3 soil = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * tint;
	vec3 n = normalize(wn);
	vec2 p = wp.xz;
	// Draußen zeigen die Hänge Fels, auch wo die Arena selbst nur Erde kennt
	float wild = smoothstep(112.0, 126.0, max(abs(p.x), abs(p.y))) * 0.75;
	float flat_ = max(smoothstep(0.80, 0.93, n.y), 1.0 - max(bedrock, wild));
	float n1 = texture(grain, p * 0.017).r;
	float n2 = texture(grain, p * 0.11).r;
	float n4 = texture(grain, p * 0.006 + 0.3).r;
	float dist = length(VERTEX);
	float far = smoothstep(20.0, 95.0, dist);
	// Gedreht und größer noch einmal, damit sich in der Ferne nichts wiederholt
	vec2 q = vec2(p.x * 0.83 - p.y * 0.56, p.x * 0.56 + p.y * 0.83);
	float road = smoothstep(0.35, 0.62, (1.0 - COLOR.a) - (n1 - 0.5) * 0.9 - (n2 - 0.5) * 0.35);
	vec4 kf = mix(texture(kies_f, p / 5.0), texture(kies_f, q / 17.0), 0.35 + 0.45 * far);
	vec4 kn = texture(kies_n, p / 5.0);
	vec4 sf = mix(texture(sand_f, q / 4.0), texture(sand_f, p / 15.0), 0.6 * far);
	vec4 sn = texture(sand_n, q / 4.0);
	// Wo welche Lage liegt; die Höhe entscheidet am Übergang, so läuft Sand erst in die Fugen
	float w_salt = smoothstep(0.53, 0.40, n1) * flat_ * smoothstep(9.0, 6.0, wp.y) * salty;
	float w_sand = smoothstep(0.50, 0.66, n1 + (n2 - 0.5) * 0.15) * (1.0 - road * 0.8);
	vec4 cf = texture(kruste_f, p / 6.0);
	vec4 cn = texture(kruste_n, p / 6.0);
	float a_salt = smoothstep(-0.12, 0.12, w_salt * 1.3 - 0.5 + (cf.a - kf.a) * 0.45) * step(0.01, w_salt);
	float a_sand = smoothstep(-0.10, 0.14, w_sand * 1.3 - 0.45 + (sf.a - kf.a) * 0.35);
	// Großflächige Flecken: rostige Erde und graue Asche
	soil = mix(soil, soil * vec3(0.94, 0.78, 0.66), smoothstep(0.50, 0.68, n4) * 0.65);
	soil = mix(soil, vec3(dot(soil, vec3(0.33))) * vec3(0.72, 0.68, 0.64), smoothstep(0.46, 0.34, n4) * 0.45);
	soil *= 0.86 + 0.30 * n2;
	vec3 c = soil * kf.rgb / 0.42;
	vec3 bump = vec3(kn.x, 0.5, kn.y) * 2.0 - 1.0;
	float shade = kn.b;
	float rough = kn.a;
	c = mix(c, soil * vec3(1.10, 1.04, 0.96) * sf.rgb / 0.42, a_sand);
	// Die gedrehte Lage dreht auch ihre Neigung zurück
	vec2 st = sn.xy * 2.0 - 1.0;
	bump = mix(bump, vec3(st.x * 0.83 + st.y * 0.56, 0.0, -st.x * 0.56 + st.y * 0.83), a_sand);
	shade = mix(shade, sn.b, a_sand);
	vec3 pan = crust * mix(cf.rgb / 0.42, vec3(1.0), 0.35 * far) * (0.80 + 0.35 * n2);
	c = mix(c, mix(pan, soil * cf.rgb / 0.42, 0.28), a_salt);
	bump = mix(bump, vec3(cn.x, 0.5, cn.y) * 2.0 - 1.0, a_salt);
	shade = mix(shade, cn.b, a_salt);
	// Feines Kristall-Glitzern auf trockener Salzkruste im Sonnenlicht
	float crystal = smoothstep(0.74, 0.92, texture(grain, p * 3.7 + VIEW.xz * 0.15).b) * a_salt * (1.0 - far);
	rough = mix(rough, 0.68 - 0.28 * crystal, a_salt);
	if (road > 0.0) {
		if (piste > 0.5) {
			// Staubpiste: hell, glatt gefahren, die Steine liegen am Rand
			float g1 = dot(soil, vec3(0.34));
			vec3 dusty = mix(soil, vec3(g1) * vec3(1.18, 1.0, 0.84), 0.45) * 1.55 * mix(kf.rgb / 0.42, vec3(1.0), 0.5) * (0.82 + 0.4 * texture(grain, p * 0.31).g);
			c = mix(c, dusty, road * 0.9);
			bump *= 1.0 - 0.45 * road;
		} else {
			// Aufgebrochener Asphalt, vom Rand her mit Sand überweht (Deckkraft der Eckfarbe)
			float n3 = texture(grain, p * 0.72).g;
			float near = 1.0 - smoothstep(14.0, 55.0, dist);
			float gap = smoothstep(0.06, 0.0, texture(grain, p * 0.052 + 0.4 + (n2 - 0.5) * 0.03).b) * smoothstep(0.40, 0.56, n2 * 0.6 + n4 * 0.4);
			vec4 tf = texture(teer_f, p / 3.5);
			vec4 tn = texture(teer_n, p / 3.5);
			vec3 tar = vec3(0.105, 0.098, 0.090) * (0.55 + 0.6 * n2 + 0.2 * n3) * mix(tf.rgb / 0.42, vec3(1.0), 0.5 * far);
			tar = mix(tar, vec3(0.022, 0.020, 0.018), gap * mix(0.4, 1.0, near));
			c = mix(c, tar, road);
			bump = mix(bump * 0.2, vec3(tn.x, 0.5, tn.y) * 2.0 - 1.0, road);
			shade = mix(shade, tn.b, road);
			rough = mix(rough, 0.78, road);
		}
	}
	bump *= 1.0 - 0.40 * far;
	if (flat_ < 0.99) {
		vec3 rb;
		float rs;
		vec3 rc = rock(wp, n, dist, rb, rs);
		// Geröll und Sand liegen auf, wo der Hang flacher wird
		float lie = smoothstep(0.35, 0.65, flat_ + (kf.a - 0.5) * 0.3);
		c = mix(rc, c, lie);
		bump = mix(rb, bump, lie);
		shade = mix(rs, shade, lie);
	}
	float deep = smoothstep(-0.8, -3.6, wp.y) * flat_;
	c = mix(c, c * vec3(0.72, 0.62, 0.55), deep);
	vec2 map = p / 240.0 + 0.5;
	float under = texture(ground_shade, map).r;
	float mark = texture(ground_marks, map).r * (0.65 + 0.7 * n2) * (1.0 - 0.5 * road) * (1.0 - smoothstep(50.0, 110.0, dist));
	// Fahrspuren: verdichtet, dunkler, mit Profil quer zur Spur
	c *= 1.0 - 0.42 * clamp(mark, 0.0, 1.0);
	bump *= 1.0 - 0.5 * mark;
	// Rund um Bauten liegt Dreck und kommt weniger Himmelslicht hin
	c *= mix(vec3(1.0), vec3(0.40, 0.37, 0.36), under);
	// Ferner Schatten der Sonne, übergeblendet wo der echte ausläuft
	float gone = smoothstep(sun_edge * 0.72, sun_edge * 0.94, dist) * sun_power;
	c *= mix(vec3(1.0), vec3(0.36, 0.38, 0.43), texture(ground_sun, map).r * gone);
	ALBEDO = c * mix(0.52, 1.0, shade);
	AO = shade * (1.0 - 0.65 * under);
	AO_LIGHT_AFFECT = 0.28;
	ROUGHNESS = clamp(rough - 0.08 * clamp(mark, 0.0, 1.0), 0.35, 0.98);
	SPECULAR = mix(0.28, 0.48, a_salt * 0.7 + road * 0.3);
	NORMAL = normalize((VIEW_MATRIX * vec4(n + bump * (1.16 - 0.45 * far), 0.0)).xyz);
}
