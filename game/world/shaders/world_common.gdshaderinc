// Shared by every world surface: street lamp light baked in a top-down map, large scale colour variation, wetness.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D lamp_map : source_color, filter_linear, repeat_disable;
uniform vec4 map_rect = vec4(-250.0, -250.0, 500.0, 500.0);
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform vec3 dust : source_color = vec3(0.69, 0.59, 0.45);

vec3 lamp_light(vec3 wp, vec3 wn) {
	vec2 u = (wp.xz + wn.xz * 1.3 - map_rect.xy) / map_rect.zw;
	float h = smoothstep(9.5, 2.5, wp.y) * 0.85 + smoothstep(20.0, 6.0, wp.y) * 0.15;
	vec3 l = texture(lamp_map, u).rgb;
	return l * (1.0 + l) * 2.9 * h * (0.72 + 0.28 * wn.y) * night;
}
