shader_type sky;
// Endzeithimmel: tiefe Sonne im Staub, darüber ziehende Rauchwolken. `storm` verdunkelt alles zum Sandsturm.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float storm = 0.0;
void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 0.4, -0.9);
	float s = max(dot(d, sun), 0.0);
	vec3 col = mix(vec3(0.82, 0.54, 0.31), vec3(0.47, 0.42, 0.39), smoothstep(0.0, 0.26, h));
	col = mix(col, vec3(0.12, 0.17, 0.22), smoothstep(0.16, 0.9, h));
	col += vec3(1.0, 0.50, 0.18) * pow(s, 6.0) * 0.55 * (1.0 - h * 0.6);
	if (d.y > 0.01) {
		vec2 uv = d.xz / (d.y + 0.14);
		float a = texture(grain, uv * vec2(0.05, 0.085) + TIME * 0.0011).r;
		float b = texture(grain, uv * vec2(0.15, 0.24) + TIME * 0.0021).g;
		float f = a * 0.74 + b * 0.32;
		float c = smoothstep(0.44, 0.74, f) * smoothstep(0.0, 0.14, d.y);
		vec3 lit = mix(vec3(0.17, 0.13, 0.13), vec3(1.25, 0.72, 0.38), (0.22 + 0.78 * pow(s, 1.6)) * (1.0 - smoothstep(0.55, 0.85, f) * 0.6));
		col = mix(col, lit, c * 0.9);
	}
	col += vec3(1.0, 0.78, 0.46) * (smoothstep(0.9990, 0.9996, s) * 12.0 + pow(s, 200.0) * 1.8);
	if (d.y < 0.0) {
		col = mix(col, vec3(0.40, 0.26, 0.16), smoothstep(0.0, -0.2, d.y));
	}
	vec3 dusty = vec3(0.42, 0.235, 0.12) * (0.75 + 0.5 * texture(grain, d.xz * 0.35 + d.y + TIME * vec2(0.03, 0.01)).r) + vec3(0.5, 0.25, 0.08) * pow(s, 4.0) * 0.4;
	COLOR = mix(col, dusty, storm);
}
