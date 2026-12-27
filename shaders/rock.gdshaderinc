// Verwitterter Sandstein für Klippen und Schluchtwände. Erwartet die Struktur `grain`.
// Das Bild der Wand liegt von zwei Seiten auf; darüber färbt jede Bank aus ihrer Nummer ein, deshalb wiederholt sich nichts sichtbar.
uniform sampler2D fels_f : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D fels_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 rock_light : source_color = vec3(0.68, 0.52, 0.39);
uniform vec3 rock_dark : source_color = vec3(0.52, 0.35, 0.26);
uniform vec3 rock_pale : source_color = vec3(0.64, 0.56, 0.47);

float roll(float x) {
	return fract(sin(x * 127.1 + 3.7) * 43758.5453);
}

// Liefert die Farbe; bump ist die Neigung in Weltachsen, shade die Verschattung in den Fugen
vec3 rock(vec3 p, vec3 n, float dist, out vec3 bump, out float shade) {
	vec2 w = pow(abs(n.xz) + 0.001, vec2(4.0));
	w /= w.x + w.y;
	float drift = (texture(grain, p.xz * 0.0053).r - 0.5) * 8.0;
	vec2 a = vec2(p.z, -p.y) / 9.0;
	vec2 b = vec2(p.x + 4.0, -p.y) / 9.0;
	// Dieselbe Wand noch einmal viel größer: trägt aus der Ferne und bricht die Wiederholung
	vec2 a2 = a * 0.23 + 0.37;
	vec2 b2 = b * 0.23 + 0.61;
	vec4 fa = texture(fels_f, a) * w.x + texture(fels_f, b) * w.y;
	vec4 fb = texture(fels_f, a2) * w.x + texture(fels_f, b2) * w.y;
	vec4 na = texture(fels_n, a);
	vec4 nb = texture(fels_n, b);
	vec4 ma = texture(fels_n, a2);
	vec4 mb = texture(fels_n, b2);
	float far = smoothstep(35.0, 140.0, dist);
	float s = p.y * 0.21 + drift + (fb.a - 0.5) * 0.5;
	float bed = floor(s);
	float f = s - bed;
	// Farbe wechselt weich von Bank zu Bank
	float hard = mix(roll(bed), roll(bed + 1.0), smoothstep(0.82, 1.0, f));
	float pale = mix(step(0.70, roll(bed + 41.0)), step(0.70, roll(bed + 42.0)), smoothstep(0.82, 1.0, f));
	vec3 c = mix(rock_dark, rock_light, smoothstep(0.1, 0.9, hard));
	c = mix(c, rock_pale, pale * 0.55);
	c *= mix(fa.rgb / 0.42, vec3(1.0), far * 0.45) * mix(vec3(1.0), fb.rgb / 0.42, 0.55 + 0.4 * far);
	// Wüstenlack: dunkle Fahnen, die das Regenwasser über die Wand gezogen hat, daneben ausgeblichene Bahnen
	float along = p.z * w.x + p.x * w.y;
	float streak = texture(grain, vec2(along * 0.045, p.y * 0.005 + 0.2)).r * 0.6 + texture(grain, vec2(along * 0.16 + 0.5, p.y * 0.012)).r * 0.4;
	c *= mix(vec3(1.0), vec3(0.50, 0.44, 0.43), smoothstep(0.53, 0.66, streak) * 0.75);
	c = mix(c, c * vec3(1.30, 1.24, 1.16), smoothstep(0.45, 0.34, streak));
	// Fugen und Spalten zeichnen tiefer
	c *= 0.62 + 0.38 * smoothstep(0.12, 0.50, fa.a) * smoothstep(0.08, 0.42, fb.a) + 0.10 * far;
	vec2 ta = (na.xy * 2.0 - 1.0) * (1.0 - far * 0.6) + (ma.xy * 2.0 - 1.0) * (0.55 + 0.4 * far);
	vec2 tb = (nb.xy * 2.0 - 1.0) * (1.0 - far * 0.6) + (mb.xy * 2.0 - 1.0) * (0.55 + 0.4 * far);
	bump = vec3(tb.x * w.y, -(ta.y * w.x + tb.y * w.y), ta.x * w.x);
	shade = mix(na.b * w.x + nb.b * w.y, 1.0, far * 0.5) * mix(1.0, ma.b * w.x + mb.b * w.y, 0.8);
	return c;
}
