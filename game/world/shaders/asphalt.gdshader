shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// UV is (metres right of the centreline, metres along). COLOR: r dust by the kerb, g pothole, b speed breaker paint.
#include "world_common.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nr_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}

void fragment() {
	vec2 u = wp.xz * 0.25;
	vec2 far_u = vec2(wp.x * 0.8 - wp.z * 0.6, wp.x * 0.6 + wp.z * 0.8) * 0.071;
	vec4 m = texture(noise_tex, wp.xz * 0.017);
	vec4 m2 = texture(noise_tex, wp.xz * 0.083 + 0.31);
	vec3 a = texture(albedo_tex, u).rgb * mix(0.72, 1.28, texture(albedo_tex, far_u).g * 2.4);
	vec3 nr = texture(nr_tex, u).rgb;
	a *= mix(0.80, 1.22, m.r);
	a = mix(a, a * vec3(1.10, 1.03, 0.92), m.b);
	float hole = COLOR.g;
	a = mix(a, a * 0.45 + dust * 0.10, hole);
	float d = clamp(COLOR.r * (0.55 + 1.3 * m2.r) + smoothstep(0.62, 0.82, m2.b) * 0.22, 0.0, 1.0);
	d = smoothstep(0.32, 0.95, d);
	a = mix(a, dust * mix(0.62, 0.85, m2.g), d * 0.72);
	if (COLOR.b > 0.02) {
		float stripe = step(0.5, fract(UV.x * 1.1)) * smoothstep(0.36, 0.52, m2.g + nr.b * 0.12);
		a = mix(a, mix(vec3(0.72, 0.68, 0.58), vec3(0.75, 0.52, 0.10), step(0.5, fract(UV.x * 0.55))), stripe * COLOR.b * 0.8);
	}
	float rough = nr.b;
	vec3 n = vec3(nr.r * 2.0 - 1.0, 0.0, -(nr.g * 2.0 - 1.0));
	float pud = smoothstep(0.56, 0.66, m2.r * 0.55 + m.g * 0.45 + hole * 0.5 + COLOR.r * 0.08) * smoothstep(0.25, 0.8, wet);
	a *= mix(1.0, 0.50, wet);
	rough = mix(rough, 0.34, wet);
	rough = mix(rough, 0.04, pud);
	n *= (1.0 - 0.55 * wet) * (1.0 - pud);
	vec3 nn = normalize(normalize(wn) + n);
	ALBEDO = a * mix(1.0, 0.7, pud);
	ROUGHNESS = rough;
	SPECULAR = mix(0.35, 0.6, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	EMISSION = ALBEDO * lamp_light(wp, wn) * (1.0 + wet * 0.6);
}
