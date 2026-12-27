shader_type sky;
// Endzeithimmel: fotografierte Wolken (tools/himmel.py), davor Dunst in den Farben der Arena und die Sonne des Spiels. `storm` verdunkelt alles zum Sandsturm.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float storm = 0.0;
uniform float drift = 0.0; // Zeit im Sturm; TIME würde die Umgebungsspiegelung in jedem Bild neu berechnen lassen
uniform vec3 low = vec3(0.82, 0.54, 0.31);
uniform vec3 mid = vec3(0.47, 0.42, 0.39);
uniform vec3 high = vec3(0.12, 0.17, 0.22);
uniform vec3 halo = vec3(1.0, 0.50, 0.18);
uniform sampler2D photo : source_color, filter_linear;
uniform vec4 tone = vec4(1.0, 1.0, 1.0, 0.7); // Farbe und Buntheit des Fotos
uniform float gain = 1.0;
uniform float haze = 7.0; // je größer, desto flacher liegt der Dunst
uniform float night = 0.0; // 1: Mond statt Sonne, Sterne, Feuerschein am Horizont

void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 0.4, -0.9);
	float s = max(dot(d, sun), 0.0);
	vec3 col = mix(low, mid, smoothstep(0.0, 0.26, h));
	col = mix(col, high, smoothstep(0.16, 0.9, h));
	if (h > 0.0) {
		// Die Sonne steht in der Mitte des Fotos; hier dreht es sich zum Licht der Arena
		float turn = (atan(d.x, -d.z) - atan(sun.x, -sun.z)) / 6.2831853;
		vec3 shot = textureLod(photo, vec2(fract(turn + 0.5), 1.0 - asin(min(h, 1.0)) / 1.5707963), 0.0).rgb;
		shot = mix(vec3(dot(shot, vec3(0.3, 0.55, 0.15))), shot, tone.a) * tone.rgb * gain;
		// Am Horizont schluckt der Staub alles, bei Nacht auch die Berge auf dem Foto
		col = mix(shot, col, mix(exp(-h * haze), 1.0 - smoothstep(0.10, 0.34, h), night));
	}
	if (night > 0.0 && h > 0.0) {
		// Ferne Brände färben den Dunst
		float a = atan(d.x, d.z);
		float fires = 0.5 + 0.30 * sin(a * 2.0 + 1.0) + 0.18 * sin(a * 3.0 + 4.0) + 0.05 * sin(a * 7.0);
		col += vec3(0.24, 0.085, 0.022) * night * smoothstep(-0.05, 1.05, fires) * exp(-h * 9.0);
	}
	col += halo * pow(s, 7.0) * 0.46 * (1.0 - h * 0.55);
	// Zarte, langsam ziehende Höhenschleier fangen das Sonnenlicht
	if (h > 0.02 && night < 0.5) {
		float wisp = smoothstep(0.42, 0.78, texture(grain, d.xz / (h + 0.18) * 0.09).r) * smoothstep(0.02, 0.24, h) * (1.0 - smoothstep(0.55, 0.95, h));
		col += mix(low * 0.14, halo * 0.28, pow(s, 3.0)) * wisp * (1.0 - storm);
	}
	vec3 disc = mix(vec3(1.0, 0.80, 0.50), vec3(0.16, 0.17, 0.19) * (0.6 + 0.8 * texture(grain, d.xy * 9.0).r), night);
	col += disc * (smoothstep(0.9990, 0.9996, s) * 12.0 + pow(s, 200.0) * 1.8);
	if (d.y < 0.0) {
		col = mix(col, low * vec3(0.49, 0.48, 0.52), smoothstep(0.0, -0.2, d.y));
	}
	vec3 dusty = vec3(0.42, 0.235, 0.12) * (0.75 + 0.5 * texture(grain, d.xz * 0.35 + d.y + drift * vec2(0.03, 0.01)).r) + vec3(0.5, 0.25, 0.08) * pow(s, 4.0) * 0.4;
	COLOR = mix(col, dusty * mix(1.0, 0.22, night), storm);
}
