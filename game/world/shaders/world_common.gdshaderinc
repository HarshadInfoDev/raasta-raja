// Shared by every world surface: street lamp light baked in a top-down map, large scale colour variation, wetness.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D lamp_map : filter_linear, repeat_disable;
uniform vec4 map_rect = vec4(-250.0, -250.0, 500.0, 500.0);
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform bool fine = true;     // false: the cheap path for slow phones, see CityWorld.set_fine
uniform vec3 dust : source_color = vec3(0.69, 0.59, 0.45);

vec3 lamp_light(vec3 wp, vec3 wn) {
	if (night < 0.004) { return vec3(0.0); }      // no lamp is lit by day: one texture read less
	vec2 u = (wp.xz + wn.xz * 1.3 - map_rect.xy) / map_rect.zw;
	float h = smoothstep(9.5, 2.5, wp.y) * 0.85 + smoothstep(20.0, 6.0, wp.y) * 0.15;
	vec3 l = texture(lamp_map, u).rgb;
	return l * (1.0 + l) * 1.25 * h * (0.72 + 0.28 * wn.y) * night;
}

// The player's headlight on the road. A real lamp that low hardly lights flat ground in a lambert model, while real
// tar and paint throw it back, so its pool is painted here. head_at: lamp position and strength, head_dir: heading.
uniform vec4 head_at = vec4(0.0);
uniform vec2 head_dir = vec2(0.0, -1.0);
vec3 head_light(vec3 p) {
	if (head_at.w <= 0.0) return vec3(0.0);
	vec2 r = p.xz - head_at.xz; float f = dot(r, head_dir); float s = dot(r, vec2(-head_dir.y, head_dir.x));
	float w = 0.9 + f * 0.17;
	return vec3(1.0, 0.86, 0.62) * (smoothstep(0.4, 4.5, f) * smoothstep(48.0, 14.0, f) * exp(-s * s / (w * w)) * head_at.w);
}
