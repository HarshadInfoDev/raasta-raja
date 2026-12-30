shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Paper kites on the wind. The instance stands where the kite hovers, custom data: x phase, y restlessness.
void vertex() {
	float p = INSTANCE_CUSTOM.x * 6.2832; float r = INSTANCE_CUSTOM.y;
	float t = TIME * (0.5 + 0.4 * r) + p;
	vec3 sway = vec3(sin(t) * 3.0 + sin(t * 2.3 + p) * 1.2, sin(t * 1.4 + p * 2.0) * 1.8, cos(t * 0.8) * 2.0) * (0.5 + r);
	float a = sin(t * 1.7 + p) * 0.5 * (0.4 + r);
	// UV2.x is 0 on the paper, up to 1 at the far end of the string, which stays with the person on the ground.
	float loose = 1.0 - UV2.x;
	mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	if (UV2.x < 0.001) VERTEX.xy = turn * VERTEX.xy;
	VERTEX.x += sin(UV2.y * 9.0 - TIME * 7.0 + p) * 0.10 * UV2.y;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(sway * loose, 0.0)).xyz;
}
void fragment() { ALBEDO = COLOR.rgb * COLOR.rgb; }
