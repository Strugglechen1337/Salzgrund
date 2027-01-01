shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Bildfolgen aus der Gassimulation auf Partikeln. Farbe ist mit der Deckung verrechnet: Rauch deckt, Feuer leuchtet nur.
uniform sampler2D book : filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(6.0);
uniform float first = 0.0;
uniform float pages = 36.0;
uniform int play = 0;      // 0 einmal über die Lebenszeit, 1 Schleife mit zufälligem Anfang, 2 zufälliges Standbild
uniform float loops = 1.0; // Durchläufe je Partikelleben bei Schleifen
uniform bool axis = false; // um die eigene Längsachse zur Kamera drehen statt ganz
uniform bool lying = false; // Bild läuft von links nach rechts entlang der Achse
uniform float glow = 1.0;  // zusätzliche Leuchtkraft des Feueranteils
uniform float side = 1.0;  // -1 spiegelt
// Flach: Eine ganze Seitenzahl springt sonst beim Mischen über die Fläche zwischen zwei Bildern
varying flat float page;
uniform float dim = 1.0; // nachts leuchtet Staub nicht, Feuer schon
uniform float shy = 0.0; // Feuerbälle: schon auf Wagenabstand durchscheinend, damit man den eigenen Wagen noch sieht
uniform float pull = 0.0; // rückt das Bild zur Kamera, damit der Boden es nicht gerade abschneidet
varying vec2 at;
varying flat float close;
uniform float lift = 0.0; // hellt tiefschwarzen Rauch auf

void vertex() {
	float age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float luck = INSTANCE_CUSTOM.z;
	at = UV;
	if (side < 0.0) {
		at.x = 1.0 - at.x;
	}
	if (play == 0) {
		page = first + age * (pages - 1.0);
	} else if (play == 1) {
		page = first + fract(luck + age * loops) * pages;
		COLOR.a *= smoothstep(0.0, 0.22, age) * (1.0 - smoothstep(0.72, 1.0, age));
	} else {
		page = first + floor(min(luck, 0.999) * pages);
	}
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 spot = MODEL_MATRIX[3].xyz;
	vec3 look = CAMERA_POSITION_WORLD - spot;
	vec3 wp;
	if (axis) {
		vec3 y = MODEL_MATRIX[1].xyz / max(size.y, 0.0001);
		vec3 x = cross(y, look);
		x = dot(x, x) > 0.0001 ? normalize(x) : INV_VIEW_MATRIX[0].xyz;
		wp = spot + x * VERTEX.x * size.x + y * VERTEX.y * size.y;
	} else {
		float c = cos(INSTANCE_CUSTOM.x);
		float s = sin(INSTANCE_CUSTOM.x);
		vec2 v = VERTEX.xy * size.xy;
		v = vec2(c * v.x - s * v.y, s * v.x + c * v.y);
		wp = spot + INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y;
	}
	if (lying) {
		at = vec2(1.0 - at.y, at.x);
	}
	// Dicht vor der Kamera durchsichtig, sonst fährt man blind durch jede Wolke
	close = smoothstep(mix(0.12, 0.16, shy), mix(0.62, 1.05, shy), length(look) / max(max(size.x, size.y) * abs(VERTEX.x) * 2.0 + 3.0, 0.1));
	// Zur Kamera hin gerückt und dabei verkleinert: auf dem Schirm bleibt alles, wo es war
	float near = clamp(1.0 - pull * abs(VERTEX.x) * 2.0 * size.x / max(length(look), 0.1), 0.3, 1.0);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = CAMERA_POSITION_WORLD + (wp - CAMERA_POSITION_WORLD) * near;
}

vec4 sheet(float n) {
	float col = mod(n, grid.x);
	return texture(book, (vec2(col, floor(n / grid.x + 0.001)) + at) / grid);
}

void fragment() {
	float a = floor(page);
	vec4 c;
	if (play == 2) {
		c = sheet(a);
	} else {
		float b = a + 1.0;
		if (b >= first + pages) {
			b = play == 1 ? first : a;
		}
		c = mix(sheet(a), sheet(b), page - a);
	}
	if (lift > 0.0) {
		c.rgb = min(c.rgb, vec3(c.a)); // Reste der Bildkompression rund um den Feuerball
	}
	float whole = max(max(c.a, 0.004), max(c.r, max(c.g, c.b)));
	vec3 light = pow(max(c.rgb / whole, vec3(0.0)), vec3(2.2)) * whole;
	// Was heller ist als seine Deckung erlaubt, ist Feuer
	float hot = clamp((max(light.r, max(light.g, light.b)) - c.a * 0.35) * 1.6, 0.0, 1.0);
	// Feuer satter: sonst brennt die Mitte bei Tageslicht zu einer weißen Fläche aus
	light = mix(light, light * light / max(max(light.r, max(light.g, light.b)), 0.02), hot * 0.85);
	// Explosionen glühen orange statt weiß auszubrennen
	light *= mix(vec3(1.0), vec3(0.95, 0.60, 0.27), hot * lift * 0.85);
	light += vec3(0.050, 0.044, 0.040) * lift * c.a * (1.0 - hot);
	// Flammen am Fuß weich und gewölbt auslaufen lassen, sonst schneidet der Boden sie als gerade Kante ab
	float foot = axis && !lying ? smoothstep(0.97, 0.78, at.y + 0.6 * (at.x - 0.5) * (at.x - 0.5)) : 1.0;
	ALBEDO = foot * close * light * COLOR.rgb * COLOR.a * mix(dim, 1.0, hot) * (1.0 + glow * hot * 0.25);
	ALPHA = c.a * COLOR.a * close * foot;
}
