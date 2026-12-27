shader_type spatial;
// Fenster, Türen, Gesimse, Rollläden und Feuertreppen der Häuser. UV.x: Lage im Bildstapel (tools/fotos.py), UV2: Bildkoordinaten,
// Eckfarbe wie überall Verschattung (R) und Kante (G). Lage 31 ist Fensterglas.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray bild_f : source_color, repeat_enable, filter_linear_mipmap_anisotropic; // Farbe, Rauheit
uniform sampler2DArray bild_n : repeat_enable, filter_linear_mipmap_anisotropic; // Neigung, Verschattung, Metall
uniform vec4 tone[9]; // Anstrich (linear), Abblättern
uniform vec3 earth : source_color = vec3(0.68, 0.61, 0.51);
varying flat int id;
varying vec3 op;
varying vec3 wup;

void vertex() {
	id = int(UV.x * 32.0);
	op = VERTEX;
	wup = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	float ao = COLOR.r;
	vec3 g = texture(grain, vec2(op.x + op.z, op.y) * 0.42).rgb;
	vec3 g2 = texture(grain, vec2(op.x - op.z, op.y) * 1.7).rgb;
	float up = smoothstep(0.35, 0.95, normalize(wup).y);
	float foot = 1.0 - smoothstep(0.0, 1.3, op.y + (g.r - 0.5) * 1.5);
	float d = clamp(up * (0.25 + 0.5 * g.r) + foot * 0.35 + 0.25 * (1.0 - ao), 0.0, 0.85);
	if (id == 31) {
		// Staubige Scheiben, manche fehlen ganz
		float gone = step(0.60, texture(grain, floor(vec2(op.x + op.z, op.y) * vec2(1.4, 1.25)) * 0.137 + 0.21).r);
		ALBEDO = mix(mix(vec3(0.030, 0.040, 0.042), earth * 0.5, smoothstep(0.35, 0.75, g.r) * 0.35 + d * 0.3), vec3(0.008), gone);
		ROUGHNESS = mix(0.10 + 0.35 * smoothstep(0.35, 0.7, g.r), 1.0, gone);
		SPECULAR = mix(0.9, 0.0, gone);
		AO = ao;
		AO_LIGHT_AFFECT = 0.3;
	} else {
		vec4 f = texture(bild_f, vec3(UV2, float(id)));
		vec4 n = texture(bild_n, vec3(UV2, float(id)));
		vec4 t = tone[id];
		vec3 col = f.rgb * t.rgb;
		float grey = dot(f.rgb, vec3(0.33));
		// Farbe blättert an Kanten und in Flecken ab, darunter graues Holz und Grundierung
		float flake = t.a > 0.0 ? smoothstep(0.0, 0.05, COLOR.g * 0.30 + g.r * 0.55 + g2.g * 0.45 - (1.02 - 0.42 * t.a)) : 0.0;
		col = mix(col, vec3(0.30, 0.245, 0.19) * (0.35 + grey * 1.5), flake * 0.85);
		col = mix(col, earth, d * 0.8);
		ALBEDO = col * mix(0.5, 1.0, ao) * mix(0.6, 1.0, n.b);
		ROUGHNESS = clamp(mix(f.a, 0.95, max(d, flake * 0.7)), 0.25, 1.0);
		METALLIC = n.a * 0.25 * (1.0 - d) * (1.0 - flake);
		AO = ao * n.b;
		AO_LIGHT_AFFECT = 0.45;
		// Neigung aus dem Bild, die Richtung des Bildes kommt aus den Ableitungen
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec2 ux = dFdx(UV2);
		vec2 uy = dFdy(UV2);
		vec3 nn = normalize(NORMAL);
		vec3 p1 = cross(dy, nn);
		vec3 p2 = cross(nn, dx);
		vec3 tt = p1 * ux.x + p2 * uy.x;
		vec3 bb = p1 * ux.y + p2 * uy.y;
		float big = max(dot(tt, tt), dot(bb, bb));
		if (big > 1e-20) {
			float inv = inversesqrt(big);
			vec2 s = n.xy * 2.0 - 1.0;
			NORMAL = normalize(nn + (tt * s.x + bb * s.y) * inv);
		}
	}
}
