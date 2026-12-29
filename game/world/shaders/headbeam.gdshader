shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Headlight haze cards and the pool they throw on the road.
uniform float strength = 0.05;
uniform vec3 tint : source_color = vec3(1.0, 0.86, 0.62);
void fragment() {
	float edge = smoothstep(1.0, 0.0, abs(UV.x));
	ALBEDO = tint * edge * edge * pow(1.0 - UV.y, 1.5) * smoothstep(0.0, 0.08, UV.y) * strength * COLOR.r * 2.4;
}
