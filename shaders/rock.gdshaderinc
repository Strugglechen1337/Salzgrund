// Geschichteter Fels für Klippen und Schluchtwände. Erwartet die Struktur `grain`.
// Jede Bank bekommt aus ihrer Nummer Farbe und Härte, deshalb wiederholt sich nichts sichtbar.
uniform vec3 rock_light : source_color = vec3(0.68, 0.52, 0.39);
uniform vec3 rock_dark : source_color = vec3(0.52, 0.35, 0.26);
uniform vec3 rock_pale : source_color = vec3(0.64, 0.56, 0.47);

float roll(float x) {
	return fract(sin(x * 127.1 + 3.7) * 43758.5453);
}

vec3 side(vec3 p, vec2 w, vec2 s) {
	return texture(grain, p.zy * s).rgb * w.x + texture(grain, p.xy * s).rgb * w.y;
}

vec3 rock(vec3 p, vec3 n, float dist, out float relief) {
	vec2 w = pow(abs(n.xz) + 0.001, vec2(3.0));
	w /= w.x + w.y;
	vec3 big = side(p, w, vec2(0.023, 0.041));
	vec3 mid = side(p, w, vec2(0.087, 0.21));
	vec3 fine = side(p, w, vec2(0.43, 0.57));
	float s = p.y * 0.40 + (texture(grain, p.xz * 0.0053).r - 0.5) * 8.0 + (mid.r - 0.5) * 0.7;
	float bed = floor(s);
	float f = s - bed;
	float hard = roll(bed);
	vec3 c = mix(rock_dark, rock_light, smoothstep(0.1, 0.9, hard));
	c = mix(c, rock_pale, step(0.70, roll(bed + 41.0)) * 0.6);
	// Dünne Lagen in jeder Bank, in der Ferne ausgeblendet
	float thin = s * (4.0 + floor(hard * 5.0)) + fine.r * 0.35;
	float leaf = roll(floor(thin) + bed * 13.0);
	float close = 1.0 - smoothstep(45.0, 120.0, dist);
	c *= mix(1.0, 0.76 + 0.48 * leaf, 0.35 + 0.65 * close);
	// Fuge unter jeder Bank
	float joint = smoothstep(0.0, 0.10, f) * smoothstep(1.0, 0.94, f);
	c *= mix(0.42, 1.0, joint);
	// Senkrechte Klüfte und dunkle Ablaufspuren
	float gap = smoothstep(0.10, 0.015, side(p, w, vec2(0.061, 0.019)).b + (fine.g - 0.5) * 0.08);
	float run = smoothstep(0.52, 0.70, side(p + 31.0, w, vec2(0.13, 0.011)).r + (fine.r - 0.5) * 0.12);
	gap *= smoothstep(0.80, 0.45, n.y) * mix(0.35, 1.0, close);
	c = mix(c, c * vec3(0.55, 0.47, 0.45), run * 0.55);
	c *= 1.0 - 0.42 * gap;
	c *= 0.52 + 0.40 * big.g + 0.36 * mid.g + 0.34 * fine.g;
	relief = joint * 0.5 + leaf * 0.3 * close + fine.g * 0.35 + mid.g * 0.5 - gap * 0.8;
	return c;
}

// Relief ohne Texturkoordinaten: aus dem Verlauf im Bild
vec3 carve(vec3 n, vec3 pos, float h, float power) {
	vec3 dx = dFdx(pos);
	vec3 dy = dFdy(pos);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 bent = abs(det) * n - sign(det) * (dFdx(h) * r1 + dFdy(h) * r2) * power;
	return dot(bent, bent) > 1e-14 ? normalize(bent) : n;
}
