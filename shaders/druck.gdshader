shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Druckwelle: heller Rand, nach innen auslaufend
instance uniform vec4 tint = vec4(1.0);
uniform float thin = 0.22;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float edge = smoothstep(1.0 - thin, 0.97, r) * (1.0 - smoothstep(0.97, 1.0, r));
	ALBEDO = tint.rgb * edge * edge * tint.a;
}
