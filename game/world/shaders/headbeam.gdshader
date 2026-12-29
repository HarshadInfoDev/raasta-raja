shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Headlight haze cards and the pool they throw on the road.
uniform float strength = 0.05;
uniform vec3 tint : source_color = vec3(1.0, 0.86, 0.62);
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	// Width measured from the real shape, because texture coordinates bend on a widening card.
	float w; float x;
	if (COLOR.r > 1.5) { w = mix(0.5, 2.4, clamp((-lp.z - 0.3) / 10.7, 0.0, 1.0)); x = lp.x; }
	else { float t = clamp(-lp.z / 7.0, 0.0, 1.0); w = mix(0.35, 1.7, t); x = abs(lp.x) > 0.001 ? lp.x : (lp.y - mix(0.70, 0.87, t)) * w / mix(0.15, 0.83, t); }
	float edge = smoothstep(1.0, 0.0, abs(x) / w);
	ALBEDO = tint * edge * edge * pow(1.0 - UV.y, 1.5) * smoothstep(0.0, 0.08, UV.y) * strength * COLOR.r * 2.4;
}
