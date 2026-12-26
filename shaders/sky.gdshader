shader_type sky;
// Endzeithimmel: tiefe Sonne im Staub, darüber ziehende Rauchwolken. `storm` verdunkelt alles zum Sandsturm.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float storm = 0.0;
uniform vec3 low = vec3(0.82, 0.54, 0.31);
uniform vec3 mid = vec3(0.47, 0.42, 0.39);
uniform vec3 high = vec3(0.12, 0.17, 0.22);
uniform vec3 halo = vec3(1.0, 0.50, 0.18);
uniform float cloud = 1.0;
uniform float night = 0.0; // 1: Mond statt Sonne, Sterne, Feuerschein am Horizont

float spark(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 0.4, -0.9);
	float s = max(dot(d, sun), 0.0);
	vec3 col = mix(low, mid, smoothstep(0.0, 0.26, h));
	col = mix(col, high, smoothstep(0.16, 0.9, h));
	if (night > 0.0 && h > 0.0) {
		// Sterne: je Zelle höchstens einer
		vec2 cell = vec2(atan(d.x, d.z) * 64.0, d.y * 95.0);
		vec2 id = floor(cell);
		float on = step(0.90, spark(id));
		vec2 q = fract(cell) - 0.5 - (vec2(spark(id + 3.0), spark(id + 7.0)) - 0.5) * 0.6;
		col += vec3(0.75, 0.82, 1.0) * on * smoothstep(0.007, 0.0, dot(q, q)) * night * smoothstep(0.06, 0.4, h) * (0.35 + 0.65 * spark(id + 11.0));
		// Ferne Brände färben den Dunst
		float a = atan(d.x, d.z);
		float fires = 0.5 + 0.22 * sin(a * 3.0 + 1.0) + 0.16 * sin(a * 7.0 + 4.0) + 0.08 * sin(a * 13.0);
		col += vec3(0.42, 0.15, 0.035) * night * smoothstep(0.35, 0.85, fires) * exp(-h * 11.0);
	}
	col += halo * pow(s, 6.0) * 0.55 * (1.0 - h * 0.6);
	if (d.y > 0.01) {
		vec2 uv = d.xz / (d.y + 0.14);
		float a = texture(grain, uv * vec2(0.05, 0.085) + TIME * 0.0011).r;
		float b = texture(grain, uv * vec2(0.15, 0.24) + TIME * 0.0021).g;
		float f = a * 0.74 + b * 0.32;
		float c = smoothstep(0.44, 0.74, f) * smoothstep(0.0, 0.14, d.y) * cloud;
		vec3 lit = mix(vec3(0.17, 0.13, 0.13), vec3(1.25, 0.72, 0.38), (0.22 + 0.78 * pow(s, 1.6)) * (1.0 - smoothstep(0.55, 0.85, f) * 0.6));
		lit = mix(lit, vec3(0.022, 0.024, 0.030) + vec3(0.10, 0.12, 0.17) * pow(s, 5.0) + vec3(0.05, 0.02, 0.005) * exp(-h * 5.0), night);
		col = mix(col, lit, c * 0.9);
	}
	vec3 disc = mix(vec3(1.0, 0.78, 0.46), vec3(0.16, 0.17, 0.19) * (0.6 + 0.8 * texture(grain, d.xy * 9.0).r), night);
	col += disc * (smoothstep(0.9990, 0.9996, s) * 12.0 + pow(s, 200.0) * 1.8);
	if (d.y < 0.0) {
		col = mix(col, low * vec3(0.49, 0.48, 0.52), smoothstep(0.0, -0.2, d.y));
	}
	vec3 dusty = vec3(0.42, 0.235, 0.12) * (0.75 + 0.5 * texture(grain, d.xz * 0.35 + d.y + TIME * vec2(0.03, 0.01)).r) + vec3(0.5, 0.25, 0.08) * pow(s, 4.0) * 0.4;
	COLOR = mix(col, dusty * mix(1.0, 0.22, night), storm);
}
