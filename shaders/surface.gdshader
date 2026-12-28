shader_type spatial;
// Ein Material für alles Gebaute. Die Nummer des Werkstoffs steckt in UV.x, die Eckfarbe trägt Verschattung (R) und Kante (G).
// Dazu das Schadensbild je Zone: Dellen, Einschusslöcher, abgeplatzter Lack, Ruß.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
// Fotografierte Werkstoffe (tools/fotos.py): Farbe mit Höhe, Neigung mit Verschattung und Rauheit
uniform sampler2DArray stoff_f : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray stoff_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 look_c[22]; // Lage (-1 ohne), Meter je Kachel, Kraft der Farbe, Kraft des Reliefs
uniform vec3 base[22] : source_color;
uniform vec4 look_a[22]; // Metall, Rauheit, Abrieb, Rost
uniform vec4 look_b[22]; // Staub, Relief, Maßstab, Leuchten
uniform vec3 half_size = vec3(0.0); // halbe Fahrzeugmaße, 0 = keine Schadenszonen
uniform float band = 0.0; // Häuser: bis zu dieser Höhe ist der Putz in der zweiten Farbe (accent) gestrichen
uniform float low = 0.0; // Schrottwagen: Mitte über dem Boden, ihr Ursprung liegt unten
uniform vec3 accent : source_color = vec3(0.1);
uniform int pattern = 0; // 1 Rennstreifen, 2 Tarnung, 3 Warnbalken, 4 zweifarbig, 5 Flammen, 6 Tiger, 7 Gold
uniform vec3 earth : source_color = vec3(0.68, 0.61, 0.51); // Staub dieser Arena
uniform float fill = 1.0; // Aufhellung für Wagen, nachts schwächer
// Der Himmel der Arena, scharf gespiegelt in Lack, Glas und Chrom der Wagen
uniform sampler2D sky : source_color, repeat_enable, filter_linear_mipmap, hint_default_black;
uniform vec4 sky_tone = vec4(1.0);
uniform vec3 sky_low = vec3(0.6, 0.5, 0.4);
uniform float sky_gain = 0.0; // 0: keine Spiegelung
uniform float raw = 0.0; // 1: Lack großteils ab, roher Stahl
// Eigenes Bild auf dem Lack (scripts/livery.gd): Draufsicht, linke und rechte Seite, Bug und Heck untereinander
uniform sampler2D art : source_color, repeat_disable, filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform bool has_art = false;
uniform vec3 art_low = vec3(-1.0);
uniform vec3 art_high = vec3(1.0);
// Bilder fremder Wagen (tools/wagen_bilder.py): Farbe mit Lackmaske, Relief mit Metall und Rauheit. Koordinaten um 2 verschoben in UV2
uniform sampler2D eigen_f : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D eigen_n : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
instance uniform vec4 zones = vec4(0.0); // vorn, hinten, links, rechts
instance uniform float burnt = 0.0;
instance uniform float brake = 0.0; // >0 Bremslichter hell, <0 Rückfahrlicht
varying flat int id;
varying vec3 op;
varying vec3 on;
varying vec3 wup;
varying float hurt;
varying vec2 pic;

vec3 tri(vec3 p, vec3 w) {
	return texture(grain, p.zy).rgb * w.x + texture(grain, p.xz).rgb * w.y + texture(grain, p.xy).rgb * w.z;
}

// Nur die zwei wichtigsten Seiten, das spart gegenüber dreien ein Drittel
vec2 face(vec3 p, int k) {
	return k == 0 ? vec2(p.z, -p.y) : (k == 1 ? p.xz : vec2(p.x, -p.y));
}

vec3 lift(vec4 s, int k) {
	vec2 b = s.xy * 2.0 - 1.0;
	return k == 0 ? vec3(0.0, -b.y, b.x) : (k == 1 ? vec3(b.x, 0.0, b.y) : vec3(b.x, -b.y, 0.0));
}

void vertex() {
	id = int(UV.x * 32.0);
	pic = UV2;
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
	vec4 lc = look_c[id];
	vec3 an_ = abs(on);
	int k1 = an_.x > an_.y && an_.x > an_.z ? 0 : (an_.y > an_.z ? 1 : 2);
	int k2 = k1 == 0 ? (an_.y > an_.z ? 1 : 2) : (k1 == 1 ? (an_.x > an_.z ? 0 : 2) : (an_.x > an_.y ? 0 : 1));
	vec2 kw = clamp((vec2(an_[k1], an_[k2]) - 0.5) * 2.0, 0.0, 1.0);
	kw = kw * kw + vec2(0.0001, 0.0);
	kw /= kw.x + kw.y;
	vec3 px = dFdx(op);
	vec3 py = dFdy(op);
	float s1 = 1.0 / max(lc.y, 0.1);
	vec4 foto = vec4(0.42, 0.42, 0.42, 0.5);
	vec4 fine = vec4(0.5, 0.5, 1.0, 0.5);
	vec3 slope = vec3(0.0);
	if (lc.x >= 0.0) {
		vec3 u1 = vec3(face(op, k1) * s1, lc.x);
		vec3 u2 = vec3(face(op, k2) * s1 + 0.37, lc.x);
		vec2 x1 = face(px, k1) * s1;
		vec2 y1 = face(py, k1) * s1;
		vec2 x2 = face(px, k2) * s1;
		vec2 y2 = face(py, k2) * s1;
		foto = textureGrad(stoff_f, u1, x1, y1) * kw.x + textureGrad(stoff_f, u2, x2, y2) * kw.y;
		vec4 m1 = textureGrad(stoff_n, u1, x1, y1);
		vec4 m2_ = textureGrad(stoff_n, u2, x2, y2);
		fine = m1 * kw.x + m2_ * kw.y;
		slope = (lift(m1, k1) * kw.x + lift(m2_, k2) * kw.y) * lc.w;
	}
	vec3 cloth = mix(vec3(1.0), foto.rgb / 0.42, lc.z);
	bool own = pic.x > 1.5;
	vec4 of = vec4(0.42, 0.42, 0.42, 1.0);
	vec4 orm = vec4(0.5);
	vec2 px2 = dFdx(pic);
	vec2 py2 = dFdy(pic);
	if (own) {
		of = textureGrad(eigen_f, pic, px2, py2);
		orm = textureGrad(eigen_n, pic, px2, py2);
		of.a = clamp((of.a - 0.12) / 0.86, 0.0, 1.0);
		cloth = mix(vec3(1.0), cloth, 0.5) * mix(vec3(1.0), of.rgb / 0.42, of.a);
		if (id > 2) {
			of.a = 0.0;
		}
		// Eigene Bilder bringen Rost und Kratzer schon mit
		la.z *= 0.55 * of.a;
		la.w *= 0.4;
	}
	// Rost und abgeplatzter Lack nur dort laden, wo sie vorkommen können
	vec3 rusty = vec3(0.13, 0.045, 0.02);
	float flake = 0.4;
	if (la.w > 0.0 || la.z > 0.0 || burnt > 0.0) {
		rusty = textureGrad(stoff_f, vec3(face(op, k1) * 0.7, 1.0), face(px, k1) * 0.7, face(py, k1) * 0.7).rgb * kw.x
			+ textureGrad(stoff_f, vec3(face(op, k2) * 0.7, 1.0), face(px, k2) * 0.7, face(py, k2) * 0.7).rgb * kw.y;
		flake = textureGrad(stoff_f, vec3(face(op, k1) * 0.55, 7.0), face(px, k1) * 0.55, face(py, k1) * 0.55).a * kw.x
			+ textureGrad(stoff_f, vec3(face(op, k2) * 0.55, 7.0), face(px, k2) * 0.55, face(py, k2) * 0.55).a * kw.y;
	}
	float field = a.r * 0.6 + b.g * 0.4 + (flake - 0.45) * 0.30;
	float raw_ = id < 3 ? raw : 0.0;
	float worn = la.z * (1.0 + hurt * 0.55) + (la.z > 0.0 ? burnt * 0.8 : 0.0);
	float lim = 0.93 - 0.22 * worn - 0.36 * raw_;
	float chip = la.z > 0.0 ? smoothstep(0.0, 0.05, edge * 0.34 * la.z + field - lim) : 0.0;
	float near_chip = la.z > 0.0 ? smoothstep(-0.12, 0.05, edge * 0.34 * la.z + field - lim - 0.02) : 0.0;
	float run = texture(grain, vec2((op.x + op.z) * lb.z * 2.2, op.y * lb.z * 0.16)).r;
	float rs = clamp(la.w * (near_chip * 0.8 + smoothstep(0.56, 0.78, run * 0.6 + a.r * 0.45) * 0.8 * (1.0 - 0.85 * smoothstep(0.6, 0.9, abs(on.y))) + (1.0 - ao) * 0.5) + burnt * smoothstep(0.35, 0.7, a.g) * 0.7 + raw_ * 0.55 * smoothstep(0.50, 0.66, a.r * 0.6 + b.g * 0.4), 0.0, 1.0);
	vec3 tint_ = base[id];
	vec3 mark_ = accent;
	if (half_size.x > 0.0 && id < 2) {
		// Autolack satter: Die Filmkurve bleicht helle Farben sonst zu Pastell aus
		tint_ = max(mix(vec3(dot(tint_, vec3(0.3, 0.55, 0.15))), tint_, 1.28), vec3(0.0)) * 0.80;
		mark_ = max(mix(vec3(dot(mark_, vec3(0.3, 0.55, 0.15))), mark_, 1.28), vec3(0.0)) * 0.80;
	}
	if (id == 20 && op.y < band) {
		tint_ = accent;
	}
	vec3 col = tint_ * (lc.x >= 0.0 ? 0.92 + 0.16 * a.g : 0.82 + 0.36 * (a.g * 0.65 + b.r * 0.35)) * cloth;
	if (id == 11) {
		col = foto.rgb * vec3(0.62, 0.47, 0.39) * (0.70 + 0.5 * a.g);
	}
	if (id == 12) {
		float bank = sin(op.y * 2.6 + a.r * 7.0) * 0.5 + 0.5;
		col *= mix(vec3(0.72, 0.66, 0.62), vec3(1.12, 1.08, 1.0), bank) * (0.7 + 0.6 * b.g);
	}
	if (id == 0 && pattern > 0) {
		// Muster im Wagenraum, damit es über Türen und Haube durchläuft
		float k = 0.0;
		vec3 paint = mark_;
		if (pattern == 1) {
			float s = abs(abs(op.x) - 0.19);
			k = 1.0 - smoothstep(0.10, 0.10 + fwidth(s) + 0.003, s);
		} else if (pattern == 2) {
			vec2 q = op.xz * vec2(0.24, 0.17) + op.y * vec2(0.16, 0.21);
			float v = texture(grain, q).r;
			k = smoothstep(0.50, 0.51, v);
			paint = mix(mark_, vec3(0.045, 0.04, 0.03), smoothstep(0.58, 0.59, texture(grain, q * 1.3 + 0.4).r));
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
			paint = mix(mark_, vec3(0.95, 0.62, 0.10), smoothstep(0.12, 0.55, f));
		} else if (pattern == 6) {
			float wob = texture(grain, vec2(op.x + op.y, op.z) * 0.21).r;
			float s = sin(op.z * 11.0 + wob * 12.0 + abs(op.x) * 2.0);
			k = smoothstep(0.42, 0.50, s * (0.75 + 0.5 * texture(grain, op.xz * 0.35 + op.y * 0.3).r));
		}
		col = mix(col, paint * (0.92 + 0.16 * a.g) * cloth, k);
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
		col = mix(col, t.rgb / max(t.a, 0.01) * (0.92 + 0.16 * a.g) * cloth, smoothstep(0.3, 0.7, t.a));
	}
	if (own) {
		col = mix(of.rgb, col, of.a);
		la.x = mix(orm.b, la.x, of.a);
		la.y = mix(orm.a, clamp(la.y + (orm.a - 0.6) * 0.5, 0.15, 0.95), of.a);
	}
	vec3 brick = vec3(0.0);
	if (id >= 20) {
		// Unter dem Putz (20) kommen an den Schadstellen die Ziegel hervor
		if (id == 21) {
			brick = col;
		} else {
			vec3 bf = textureGrad(stoff_f, vec3(face(op, k1) * 0.5, 5.0), face(px, k1) * 0.5, face(py, k1) * 0.5).rgb;
			brick = base[21] * bf / 0.42;
			col *= 0.80 + 0.32 * run;
			// Wo die Farbe abgeplatzt ist, kommt grauer Putz zum Vorschein
			col = mix(foto.rgb * vec3(0.80, 0.72, 0.60), col, smoothstep(0.25, 0.75, foto.a));
			col *= 1.0 - 0.45 * smoothstep(0.035, 0.0, abs(op.y - band)) * step(0.01, band);
		}
	}
	vec3 steel = id == 20 ? brick : vec3(0.30, 0.29, 0.28) * (id == 20 ? 1.0 : 0.7 + 0.6 * b.r);
	vec3 oxide = rusty * vec3(0.68, 0.53, 0.45) * (0.7 + 0.6 * b.g);
	steel = mix(steel, vec3(0.115, 0.11, 0.105) * (0.6 + 0.8 * b.r), raw_);
	col = mix(col, steel, chip);
	col = mix(col, oxide, rs);
	float m = mix(mix(id == 0 && pattern == 7 ? 0.92 : la.x, id == 20 ? 0.0 : 0.85 - 0.35 * raw_, chip), 0.05, rs);
	float r = mix(mix(la.y, id == 20 ? 0.9 : 0.42, chip), 0.92, rs) + (lc.x >= 0.0 ? (fine.a - 0.6) * 0.45 : (b.g - 0.5) * 0.25);
	float d = lb.x * smoothstep(0.35, 0.95, normalize(wup).y) * smoothstep(0.30, 0.62, a.r * 0.7 + (1.0 - ao) * 0.5) + lb.x * 0.45 * (1.0 - ao);
	d = clamp(d, 0.0, 0.9);
	if (half_size.x == 0.0) {
		// Am Sockel hängt hochgespritzte Erde, dadurch steht alles fest auf dem Boden
		float foot = 1.0 - smoothstep(0.0, 1.1, op.y + (a.r - 0.5) * 1.5);
		d = max(d, foot * 0.32 * (1.0 - lb.w));
		ao *= 1.0 - 0.4 * (1.0 - smoothstep(-0.1, 0.55, op.y));
	} else {
		// Wagen: Schweller und Räder tragen den Staub der Arena
		float skirt = smoothstep(0.1, -0.95, (op.y - low) / max(half_size.y, 0.1) + (a.r - 0.5) * 0.9);
		d = max(d, skirt * 0.38 * (1.0 - lb.w));
	}
	col = mix(col, earth, d);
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
			float crack = smoothstep(0.07, 0.015, cell.b) * smoothstep(0.2, 0.45, hurt) * 0.75;
			col = mix(col, vec3(0.62, 0.68, 0.70), crack * (1.0 - burnt));
			r = mix(r, 0.7, crack);
			// Einschüsse: milchiger Kranz aus zersplittertem Glas um das Loch
			float frost = smoothstep(0.52, 0.80, cell.b) * on_hole * (1.0 - hole) * (1.0 - burnt);
			col = mix(col, vec3(0.74, 0.78, 0.78), frost * (0.55 + 0.45 * step(0.5, fract(b.g * 9.0))));
			r = mix(r, 0.8, frost);
		}
	}
	ALBEDO = col * mix(0.45, 1.0, ao) * mix(1.0, fine.b, 0.65 * lc.w);
	METALLIC = m * (1.0 - d);
	// Untergrenze: Spiegelnde Sonne läuft sonst über und strahlt als weißer Fleck
	ROUGHNESS = clamp(mix(r, 0.95, d), 0.14 + 0.24 * smoothstep(18.0, 80.0, -VERTEX.z), 1.0);
	SPECULAR = id == 8 ? 0.85 : (id == 4 ? 0.20 : (id < 3 ? 0.58 : 0.42));
	// Klarlack auf intaktem Autolack und Glas: realistischer Doppellack-Glanz ohne Plastik-Look
	if ((id < 2 || id == 8) && burnt < 0.8) {
		float coat_mask = (1.0 - chip) * (1.0 - rs) * (1.0 - d) * (1.0 - raw_) * (1.0 - burnt);
		float gloss = clamp(1.0 - (la.y - 0.15) * 1.4, 0.0, 1.0);
		CLEARCOAT = (id == 8 ? 0.95 : 0.72 * gloss) * coat_mask;
		CLEARCOAT_ROUGHNESS = id == 8 ? 0.05 : clamp(0.08 + la.y * 0.28 + hurt * 0.35, 0.06, 0.65);
	}
	AO = ao;
	AO_LIGHT_AFFECT = 0.45;
	float glow_pow = lb.w;
	vec3 glow_col = base[id];
	if (id == 17) {
		// Bremslichter leuchten beim Bremsen/Driften stark auf, Rückwärtsgang mischt helles Licht bei
		glow_pow = lb.w * (1.0 + max(brake, 0.0) * 3.4 + max(-brake, 0.0) * 1.8);
		glow_col = mix(glow_col, vec3(1.0, 0.92, 0.78), max(-brake, 0.0) * 0.65);
	}
	if (id == 16 || id == 17) {
		// Streuscheibe: in der Mitte hell, mit Riffelung, zum Rand hin dunkler
		float eye = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
		glow_pow *= (0.35 + 0.65 * eye * eye) * (0.78 + 0.22 * sin((op.x + op.z) * 95.0) * (1.0 - smoothstep(6.0, 16.0, -VERTEX.z)));
	}
	EMISSION = glow_col * glow_pow * (1.0 - burnt) * (1.0 - step(0.6, hurt) * step(0.5, a.r));
	if (half_size.x > 0.0 && burnt < 1.0) {
		// Dezenter Boden-/Himmels-Reflex statt flacher Aufhellung: Wagen wirken plastischer und schwerer
		float rim_ = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 4.0);
		vec3 sky_ = mix(earth * 0.75, vec3(0.66, 0.76, 0.88), smoothstep(-0.25, 0.65, normalize(wup).y));
		EMISSION += (col * 0.045 + sky_ * rim_ * 0.10 * (1.0 - 0.55 * r)) * fill * ao * (1.0 - burnt);
	}
	if (half_size.x > 0.0 && sky_gain > 0.0 && burnt < 1.0) {
		vec3 nn = normalize(NORMAL);
		vec3 rd = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, nn), 0.0)).xyz;
		float fres = pow(1.0 - clamp(dot(nn, VIEW), 0.0, 1.0), 5.0);
		// Klarlack und Glas spiegeln farblos, blankes Metall in seiner Farbe
		float slick = 1.0 - smoothstep(0.12, 0.62, ROUGHNESS);
		float coat = id == 8 ? 1.0 : (id < 3 ? 0.85 * (1.0 - chip) * (1.0 - rs) * (1.0 - d) * (1.0 - raw_ * 0.7) : slick * 0.5);
		vec3 f0 = mix(vec3(id == 8 ? 0.10 : 0.05), col, METALLIC * slick);
		float up = rd.y;
		vec3 mirror = textureLod(sky, vec2(atan(rd.x, -rd.z) / 6.2831853 + 0.5, 1.0 - asin(clamp(up, 0.0, 1.0)) / 1.5707963), 1.0 + 3.0 * (1.0 - slick)).rgb;
		mirror = mix(vec3(dot(mirror, vec3(0.3, 0.55, 0.15))), mirror, sky_tone.a) * sky_tone.rgb * sky_gain;
		mirror = mix(mirror, sky_low * 1.15, exp(-max(up, 0.0) * 9.0));
		// Unter dem Horizont liegt der Boden: die Kante dazwischen macht aus Farbe Lack
		mirror = mix(mirror, earth * 0.22, smoothstep(0.03, -0.05, up));
		EMISSION += mirror * (f0 + (1.0 - f0) * fres) * coat * ao * (1.0 - hole);
	}
	if (burnt > 0.0) {
		EMISSION += vec3(1.0, 0.22, 0.03) * smoothstep(0.70, 0.80, a.r * 0.45 + b.r * 0.6 + sin(TIME * 2.0 + op.x * 3.0) * 0.02) * burnt * 0.9;
	}
	// Relief aus dem Höhenverlauf der Struktur
	float h = (b.r * 0.6 + b.b * 0.4) * lb.y * (lc.x >= 0.0 ? 0.25 : 1.0) - chip * 0.35 * lb.y - hole * 0.5;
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
	if (lc.x >= 0.0) {
		vec3 lean = (VIEW_MATRIX * MODEL_MATRIX * vec4(slope, 0.0)).xyz;
		NORMAL = normalize(NORMAL + lean * (1.0 - 0.7 * chip) * (1.0 - smoothstep(30.0, 90.0, -VERTEX.z)));
	}
	if (own) {
		vec3 tu = r1 * px2.x + r2 * py2.x;
		vec3 tv = r1 * px2.y + r2 * py2.y;
		float big = max(dot(tu, tu), dot(tv, tv));
		if (big > 1e-20) {
			vec2 q = orm.rg * 2.0 - 1.0;
			NORMAL = normalize(NORMAL + (tu * q.x - tv * q.y) * inversesqrt(big) * sign(det));
		}
	}
	if (!(dot(NORMAL, NORMAL) > 0.5) || !(dot(ALBEDO, ALBEDO) < 100.0) || !(dot(EMISSION, EMISSION) < 1000.0)) {
		NORMAL = VIEW;
		ALBEDO = vec3(0.2);
		EMISSION = vec3(0.0);
		METALLIC = 0.0;
		ROUGHNESS = 0.8;
		AO = 1.0;
	}
}
