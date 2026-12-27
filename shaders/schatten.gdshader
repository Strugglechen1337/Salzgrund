shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;
// Weicher Schatten direkt unter dem Wagen: hält ihn auch im Schatten und nachts am Boden
uniform vec2 body = vec2(1.0, 2.0); // halbe Breite und Länge
uniform float power = 0.7;
varying vec2 at;

void vertex() {
	at = VERTEX.xz;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// Ein wenig zur Kamera gezogen, damit Bodenwellen ihn nicht verschlucken
	POSITION.z += 0.0022 * POSITION.w * (1.0 / (1.0 + POSITION.w * 0.12));
}

void fragment() {
	vec2 q = max(abs(at) - body * 0.72, 0.0);
	ALBEDO = vec3(0.012, 0.011, 0.012);
	ALPHA = power * exp(-dot(q, q) * 3.4) * smoothstep(1.0, 0.75, max(abs(at.x) / (body.x + 0.9), abs(at.y) / (body.y + 0.9)));
}
