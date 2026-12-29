shader_type spatial;
// Camera motion blur for the background only. The scene depth keeps everything
// nearer than `near_m` (the player's own vehicle and the road beside it) sharp.
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform mat4 now_to_before;      // current view space -> previous clip space
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float near_m = 7.0;
uniform float full_m = 14.0;
uniform float max_blur = 0.035;  // share of the screen
const int TAPS = 6;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	v.xyz /= v.w;
	float far_share = smoothstep(near_m, full_m, -v.z);
	vec4 before = now_to_before * vec4(v.xyz, 1.0);
	vec2 before_uv = before.xy / before.w * 0.5 + 0.5;
	vec2 vel = (SCREEN_UV - before_uv) * strength * far_share;
	float len = length(vel);
	if (len > max_blur) { vel *= max_blur / len; }
	vec3 sum = vec3(0.0);
	for (int i = 0; i < TAPS; i++) {
		vec2 uv = SCREEN_UV + vel * (float(i) / float(TAPS - 1) - 0.5);
		sum += textureLod(screen_tex, uv, 0.0).rgb;
	}
	ALBEDO = sum / float(TAPS);
}
