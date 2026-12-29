shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Leaves, grilles, garlands. COLOR.a is how much the wind moves the vertex.
#include "world_common.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float wind = 1.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.3 + wp.x * 0.35 + wp.z * 0.27;
	VERTEX += vec3(sin(t), 0.35 * sin(t * 1.7 + 1.0), cos(t * 0.83)) * COLOR.a * wind * 0.09;
	wn = NORMAL;
}
void fragment() {
	vec4 t = texture(albedo_tex, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = t.rgb * COLOR.rgb * mix(1.0, 0.75, wet);
	ROUGHNESS = 0.9;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn), 0.0)).xyz);
	BACKLIGHT = ALBEDO * 0.35 * step(0.05, COLOR.a);
	EMISSION = ALBEDO * lamp_light(wp, vec3(0.0, 0.6, 0.0)) * 0.8;
}
