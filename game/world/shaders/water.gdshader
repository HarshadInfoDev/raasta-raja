shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D mirror_tex : source_color, filter_linear, repeat_disable;
uniform float mirror = 0.0;
uniform vec3 deep : source_color = vec3(0.23, 0.27, 0.22);
uniform float night = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 u = wp.xz;
	vec3 a = texture(noise_tex, u * vec2(0.020, 0.055) + TIME * vec2(0.006, 0.010)).rgb;
	vec3 b = texture(noise_tex, u * vec2(0.093, 0.21) - TIME * vec2(0.012, 0.017)).rgb;
	vec2 s = (vec2(a.g, b.g) - 0.5) * 0.10 + (vec2(b.r, a.r) - 0.5) * 0.05;
	vec3 n = normalize(vec3(s.x, 1.0, s.y));
	ALBEDO = deep * mix(0.8, 1.15, a.b) * mix(1.0, 0.25, night);
	ROUGHNESS = 0.12;
	SPECULAR = 0.55;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	if (mirror > 0.0) {
		float f = 0.04 + 0.96 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
		vec3 r = texture(mirror_tex, vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + s * vec2(0.35, 0.9)).rgb;
		ROUGHNESS = mix(0.12, 0.6, mirror);
		EMISSION = r * f * mirror;
	}
}
