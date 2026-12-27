shader_type spatial;
// Ein Material für alles Gebaute. Die Nummer des Werkstoffs steckt in UV.x, die Eckfarbe trägt Verschattung (R) und Kante (G).
// Dazu das Schadensbild je Zone: Dellen, Einschusslöcher, abgeplatzter Lack, Ruß.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 base[22] : source_color;
uniform vec4 look_a[22]; // Metall, Rauheit, Abrieb, Rost
uniform vec4 look_b[22]; // Staub, Relief, Maßstab, Leuchten
uniform vec3 half_size = vec3(0.0); // halbe Fahrzeugmaße, 0 = keine Schadenszonen
uniform vec3 accent : source_color = vec3(0.1);
uniform int pattern = 0; // 1 Rennstreifen, 2 Tarnung, 3 Warnbalken, 4 zweifarbig, 5 Flammen, 6 Tiger, 7 Gold
uniform float raw = 0.0; // 1: Lack großteils ab, roher Stahl
// Eigenes Bild auf dem Lack (scripts/livery.gd): Draufsicht, linke und rechte Seite, Bug und Heck untereinander
uniform sampler2D art : source_color, repeat_disable, filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform bool has_art = false;
uniform vec3 art_low = vec3(-1.0);
uniform vec3 art_high = vec3(1.0);
instance uniform vec4 zones = vec4(0.0); // vorn, hinten, links, rechts
instance uniform float burnt = 0.0;
varying flat int id;
varying vec3 op;
varying vec3 on;
varying vec3 wup;
varying float hurt;

vec3 tri(vec3 p, vec3 w) {
	return texture(grain, p.zy).rgb * w.x + texture(grain, p.xz).rgb * w.y + texture(grain, p.xy).rgb * w.z;
}

void vertex() {
	id = int(UV.x * 32.0);
	// Mit Größe des Bauteils, damit große Felsen nicht verwaschen
	op = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	on = NORMAL;
	hurt = 0.0;
	if (half_size.x > 0.0) {
		vec3 q = VERTEX / half_size;
		hurt = clamp(zones.x * smoothstep(0.05, 0.75, -q.z) + zones.y * smoothstep(0.05, 0.75, q.z)
			+ zones.z * smoothstep(0.15, 0.8, -q.x) + zones.w * smoothstep(0.15, 0.8, q.x), 0.0, 1.0);
		// Dellen hängen nur vom Ort ab, damit benachbarte Teile zusammenpassen
		float dent = textureLod(grain, VERTEX.zy * 0.16 + VERTEX.x * 0.09, 0.0).r * 0.6 + textureLod(grain, VERTEX.zx * 0.31 + VERTEX.y * 0.2, 0.0).r * 0.4;
		VERTEX -= normalize(vec3(VERTEX.x, VERTEX.y * 0.7, VERTEX.z * 0.45) + vec3(0.0001)) * smoothstep(0.42, 0.66, dent) * hurt * 0.2 * half_size.y;
	}
	wup = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec4 la = look_a[id];
	vec4 lb = look_b[id];
	vec3 w = pow(abs(on) + vec3(0.001), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 a = tri(op * lb.z, w);
	vec3 b = tri(op * lb.z * 4.3 + 0.37, w);
	float ao = COLOR.r >= 0.0 ? COLOR.r : 1.0;
	float edge = COLOR.g;
	float field = a.r * 0.6 + b.g * 0.4;
	float raw_ = id < 3 ? raw : 0.0;
	float worn = la.z * (1.0 + hurt * 0.55) + (la.z > 0.0 ? burnt * 0.8 : 0.0);
	float lim = 0.93 - 0.22 * worn - 0.36 * raw_;
	float chip = la.z > 0.0 ? smoothstep(0.0, 0.05, edge * 0.34 * la.z + field - lim) : 0.0;
	float near_chip = la.z > 0.0 ? smoothstep(-0.12, 0.05, edge * 0.34 * la.z + field - lim - 0.02) : 0.0;
	float run = texture(grain, vec2((op.x + op.z) * lb.z * 2.2, op.y * lb.z * 0.16)).r;
	float rs = clamp(la.w * (near_chip * 0.8 + smoothstep(0.56, 0.78, run * 0.6 + a.r * 0.45) * 0.8 + (1.0 - ao) * 0.5) + burnt * smoothstep(0.35, 0.7, a.g) * 0.7 + raw_ * 0.55 * smoothstep(0.50, 0.66, a.r * 0.6 + b.g * 0.4), 0.0, 1.0);
	vec3 col = base[id] * (0.82 + 0.36 * (a.g * 0.65 + b.r * 0.35));
	if (id == 12) {
		float bank = sin(op.y * 2.6 + a.r * 7.0) * 0.5 + 0.5;
		col *= mix(vec3(0.72, 0.66, 0.62), vec3(1.12, 1.08, 1.0), bank) * (0.7 + 0.6 * b.g);
	}
	if (id == 0 && pattern > 0) {
		// Muster im Wagenraum, damit es über Türen und Haube durchläuft
		float k = 0.0;
		vec3 paint = accent;
		if (pattern == 1) {
			float s = abs(abs(op.x) - 0.19);
			k = 1.0 - smoothstep(0.10, 0.10 + fwidth(s) + 0.003, s);
		} else if (pattern == 2) {
			vec2 q = op.xz * vec2(0.24, 0.17) + op.y * vec2(0.16, 0.21);
			float v = texture(grain, q).r;
			k = smoothstep(0.50, 0.51, v);
			paint = mix(accent, vec3(0.045, 0.04, 0.03), smoothstep(0.58, 0.59, texture(grain, q * 1.3 + 0.4).r));
			k = max(k, smoothstep(0.58, 0.59, texture(grain, q * 1.3 + 0.4).r));
		} else if (pattern == 3) {
			float s = abs(fract((op.z + op.y * 1.1 + abs(op.x) * 0.9) * 1.5) - 0.5);
			k = smoothstep(0.25 - fwidth(s), 0.25 + fwidth(s), s) * step(half_size.z * 0.5, abs(op.z));
		} else if (pattern == 4) {
			float line = op.y + 0.02 - 0.05 * op.z;
			k = 1.0 - smoothstep(-0.004, 0.004, line);
			k = max(k, step(abs(line - 0.05), 0.012));
		} else if (pattern == 5) {
			float back = (op.z + half_size.z) / half_size.z;
			float u = op.x * 2.3 + op.y * 3.4;
			float wob = texture(grain, vec2(op.z * 0.30, u * 0.11)).r - 0.5;
			float lick = pow(abs(sin(u * 1.9 + wob * 5.0)), 1.6) * 0.75 + 0.35 * texture(grain, vec2(u * 0.13, 0.3)).r;
			float f = 0.22 + lick - back;
			k = smoothstep(0.0, 0.02, f);
			paint = mix(accent, vec3(0.95, 0.62, 0.10), smoothstep(0.12, 0.55, f));
		} else if (pattern == 6) {
			float wob = texture(grain, vec2(op.x + op.y, op.z) * 0.21).r;
			float s = sin(op.z * 11.0 + wob * 12.0 + abs(op.x) * 2.0);
			k = smoothstep(0.42, 0.50, s * (0.75 + 0.5 * texture(grain, op.xz * 0.35 + op.y * 0.3).r));
		}
		col = mix(col, paint * (0.82 + 0.36 * (a.g * 0.65 + b.r * 0.35)), k);
	}
	if (has_art && id < 3) {
		vec3 q = clamp((op - art_low) / (art_high - art_low), 0.002, 0.998);
		vec3 an = abs(on);
		vec2 at;
		if (on.y > 0.0 && an.y > max(an.x * 0.95, an.z * 0.8)) {
			at = vec2(q.z, q.x * 104.0 / 320.0);
		} else if (an.x > an.z) {
			at = vec2(q.z, (104.0 + (on.x > 0.0 ? 72.0 : 0.0) + (1.0 - q.y) * 72.0) / 320.0);
		} else {
			at = vec2((on.z > 0.0 ? 0.5 : 0.0) + q.x * 0.5, (248.0 + (1.0 - q.y) * 72.0) / 320.0);
		}
		// Grundstufe: An den Kanten der Felder springt die Koordinate, eine Ableitung gäbe dort Säume
		vec4 t = textureLod(art, at, clamp(log2(length(fwidth(op)) * 150.0), 0.0, 4.0));
		col = mix(col, t.rgb / max(t.a, 0.01) * (0.85 + 0.3 * (a.g * 0.65 + b.r * 0.35)), smoothstep(0.3, 0.7, t.a));
	}
	float brick_h = 0.0;
	vec3 brick = vec3(0.0);
	if (id >= 20) {
		// Mauerwerk im Läuferverband; unter dem Putz (20) kommt es an den Schadstellen hervor
		vec2 q = vec2(w.x > w.z ? op.z : op.x, w.y > 0.5 ? op.z : op.y) / vec2(0.46, 0.16);
		q.x += 0.5 * mod(floor(q.y), 2.0);
		vec2 f = abs(fract(q) - 0.5);
		vec2 aa = fwidth(q);
		vec2 m2 = smoothstep(vec2(0.47, 0.42) - aa, vec2(0.49, 0.47) + aa, f);
		float mortar = max(m2.x, m2.y) * (1.0 - smoothstep(0.25, 0.7, max(aa.x, aa.y)));
		float tone = fract(sin(dot(floor(q), vec2(12.98, 78.23))) * 43758.5);
		brick = (id == 21 ? base[id] : base[21]) * (0.62 + 0.62 * tone) * (0.7 + 0.6 * b.g);
		brick = mix(brick, vec3(0.36, 0.33, 0.28) * (0.7 + 0.5 * b.g), mortar);
		brick_h = -mortar;
		if (id == 21) {
			col = brick;
		} else {
			col *= 0.72 + 0.42 * run;
		}
	}
	vec3 steel = id == 20 ? brick : vec3(0.30, 0.29, 0.28) * (id == 20 ? 1.0 : 0.7 + 0.6 * b.r);
	vec3 oxide = mix(vec3(0.13, 0.045, 0.02), vec3(0.36, 0.15, 0.055), b.g);
	steel = mix(steel, vec3(0.115, 0.11, 0.105) * (0.6 + 0.8 * b.r), raw_);
	col = mix(col, steel, chip);
	col = mix(col, oxide, rs);
	float m = mix(mix(id == 0 && pattern == 7 ? 0.92 : la.x, id == 20 ? 0.0 : 0.85 - 0.35 * raw_, chip), 0.05, rs);
	float r = mix(mix(la.y, id == 20 ? 0.9 : 0.42, chip), 0.92, rs) + (b.g - 0.5) * 0.25;
	float d = lb.x * smoothstep(0.35, 0.95, normalize(wup).y) * smoothstep(0.30, 0.62, a.r * 0.7 + (1.0 - ao) * 0.5) + lb.x * 0.45 * (1.0 - ao);
	d = clamp(d, 0.0, 0.9);
	col = mix(col, vec3(0.42, 0.33, 0.22), d);
	float hole = 0.0;
	if (hurt > 0.02 || burnt > 0.0) {
		// Einschusslöcher sitzen in den Zellmitten, je mehr Schaden desto mehr davon
		vec3 cell = tri(op * 1.15 + 0.13, w);
		float rnd = tri(op * 0.45 + 0.7, w).r;
		float on_hole = step(1.0 - hurt * 0.85, 1.25 - rnd) * smoothstep(0.1, 0.3, hurt);
		hole = smoothstep(0.80, 0.88, cell.b) * on_hole;
		float rim = smoothstep(0.66, 0.80, cell.b) * on_hole * (1.0 - hole) * (id == 8 ? 0.0 : 1.0);
		col = mix(col, vec3(0.42, 0.40, 0.38), rim * 0.8);
		m = mix(m, 0.8, rim * 0.8);
		float soot = clamp(smoothstep(1.02 - hurt * 0.62, 1.22 - hurt * 0.62, a.r * 0.75 + b.r * 0.4) * 0.92 + burnt * (0.72 + 0.28 * a.b), 0.0, 0.97);
		col = mix(col, vec3(0.018, 0.016, 0.015) + oxide * 0.16 * burnt, soot);
		r = mix(r, 0.95, soot);
		m = mix(m, 0.1, soot);
		col = mix(col, vec3(0.004), hole);
		if (id == 8) {
			// Glas: Risse, später herausgebrochen
			float crack = smoothstep(0.10, 0.03, cell.b) * smoothstep(0.2, 0.45, hurt);
			col = mix(col, vec3(0.62, 0.68, 0.70), crack * (1.0 - burnt));
			r = mix(r, 0.7, crack);
		}
	}
	ALBEDO = col * mix(0.45, 1.0, ao);
	METALLIC = m * (1.0 - d);
	// Untergrenze: Spiegelnde Sonne läuft sonst über und strahlt als weißer Fleck
	ROUGHNESS = clamp(mix(r, 0.95, d), 0.17 + 0.25 * smoothstep(15.0, 70.0, -VERTEX.z), 1.0);
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = base[id] * lb.w * (1.0 - burnt) * (1.0 - step(0.6, hurt) * step(0.5, a.r));
	if (burnt > 0.0) {
		EMISSION += vec3(1.0, 0.22, 0.03) * smoothstep(0.70, 0.80, a.r * 0.45 + b.r * 0.6 + sin(TIME * 2.0 + op.x * 3.0) * 0.02) * burnt * 0.9;
	}
	// Relief aus dem Höhenverlauf der Struktur
	float h = (b.r * 0.6 + b.b * 0.4) * lb.y - chip * 0.35 * lb.y - hole * 0.5 + brick_h * 0.05 * (id == 21 ? 1.0 : chip);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 n = dot(NORMAL, NORMAL) > 1e-6 ? normalize(NORMAL) : VIEW;
	if (hurt > 0.15) {
		// Verbeultes Blech bekommt harte Knicke
		vec3 flat_n = cross(dy, dx);
		if (dot(flat_n, flat_n) > 1e-16) {
			flat_n = normalize(flat_n);
			n = normalize(mix(n, flat_n * sign(dot(flat_n, n) + 0.0001), min(0.65, hurt * 0.8)));
		}
	}
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	float fade = 1.0 - smoothstep(12.0, 45.0, -VERTEX.z);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2) * 0.09 * fade;
	// Ohne Fläche im Bild gibt es keine Ableitung: dann bleibt die Normale, wie sie ist
	vec3 bent = abs(det) * n - g;
	NORMAL = dot(bent, bent) > 1e-14 ? normalize(bent) : n;
	if (!(dot(NORMAL, NORMAL) > 0.5) || !(dot(ALBEDO, ALBEDO) < 100.0) || !(dot(EMISSION, EMISSION) < 1000.0)) {
		NORMAL = VIEW;
		ALBEDO = vec3(0.2);
		EMISSION = vec3(0.0);
		METALLIC = 0.0;
		ROUGHNESS = 0.8;
		AO = 1.0;
	}
}
