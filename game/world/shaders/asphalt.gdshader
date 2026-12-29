shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// UV is (metres right of the centreline, metres along). COLOR: r dust by the kerb, g pothole, b speed breaker paint.
#include "world_common.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nr_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mirror_tex : source_color, filter_linear, repeat_disable;
uniform float mirror = 0.0;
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
	vec3 fine = texture(albedo_tex, wp.zx * 0.61).rgb;
	vec3 a = texture(albedo_tex, u).rgb * mix(0.72, 1.28, texture(albedo_tex, far_u).g * 2.4) * (0.55 + fine.g * 1.45);
	vec3 nr = texture(nr_tex, u).rgb;
	a *= mix(0.80, 1.22, m.r);
	a = mix(a, vec3(dot(a, vec3(0.33))) * vec3(1.03, 1.01, 0.97), 0.75);
	// Wheel tracks: bleached and polished lines either side of each lane middle.
	float lane = abs(fract(UV.x / 3.3) - 0.5);
	a *= 1.0 + 0.16 * smoothstep(0.10, 0.0, abs(lane - 0.24)) * (1.0 - COLOR.r) * m2.g * 1.6;
	float hole = COLOR.g;
	a = mix(a, a * 0.45 + dust * 0.10, hole);
	float d = clamp(COLOR.r * (0.55 + 1.3 * m2.r) + smoothstep(0.62, 0.82, m2.b) * 0.22, 0.0, 1.0);
	d = smoothstep(0.42, 1.0, d);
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
	if (mirror > 0.0 && wet > 0.02) {
		// Four taps stretched down the screen: a wet rough road smears lights into streaks, puddles keep them sharp.
		float f = 0.05 + 0.95 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		vec2 q = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + nn.xz * vec2(0.05, 0.10);
		float sp = mix(0.055, 0.004, pud) * (0.7 + 0.6 * m2.g);
		vec3 r = texture(mirror_tex, q).rgb * 0.34 + texture(mirror_tex, q + vec2(0.003, sp)).rgb * 0.26
			+ texture(mirror_tex, q - vec2(0.003, sp)).rgb * 0.22 + texture(mirror_tex, q + vec2(-0.002, sp * 2.1)).rgb * 0.18;
		EMISSION += r * r * mix(1.0, 2.2, night) * f * mirror * wet * mix(0.75, 1.25, pud);
		SPECULAR *= 1.0 - 0.7 * mirror;
	}
}
