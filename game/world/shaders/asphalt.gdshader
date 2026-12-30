shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// UV is (metres right of the centreline, metres along). COLOR: r dust by the kerb, g pothole, b speed breaker
// paint, a lane width and median (see RoadMesher.lane_code).
#include "world_common.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nr_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear_tex : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mirror_tex : source_color, filter_linear, repeat_disable;
uniform float mirror = 0.0;
varying vec3 wp;
varying vec3 wn;
varying flat vec2 lane;       // width, half median. Width 0 means no lanes (junction).

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
	int code = int(COLOR.a * 255.0 + 0.5);
	int m = code & 15;
	float w = 2.6 + float(code >> 4) * 0.1;
	lane = m == 14 ? vec2(0.0) : vec2(w, m == 15 ? -w * 0.5 : float(m) * 0.2);
}

void fragment() {
	vec3 a = texture(albedo_tex, wp.xz / 3.0).rgb * 0.66;
	vec3 nr = fine ? texture(nr_tex, wp.xz / 3.0).rgb : vec3(0.5, 0.5, 0.852);
	vec3 m = texture(noise_tex, wp.xz / 59.0).rgb;
	vec3 m2 = fine ? texture(noise_tex, wp.xz / 13.0 + 0.31).rgb : m.brg;
	vec3 wear = texture(wear_tex, wp.xz / 17.0).rgb;
	// Macro: bleached and darker stretches, then square repairs in newer, darker tar.
	a *= mix(0.80, 1.24, m.r) * mix(0.92, 1.08, m2.g);
	float patch_on = wear.g * step(0.42, m.b);
	a *= 1.0 - 0.34 * patch_on;
	float rough = nr.b + 0.05 * patch_on;
	// Wheel tracks follow the real lanes: paler and smoother.
	if (lane.x > 0.0) {
		float f = fract((abs(UV.x) - lane.y) / lane.x) - 0.5;
		float d = abs(abs(f) * lane.x - 0.72);
		float t = smoothstep(0.42, 0.08, d) * (1.0 - COLOR.r) * mix(0.55, 1.0, m2.r);
		a *= 1.0 + 0.24 * t;
		rough -= 0.10 * t;
		a *= 1.0 - 0.12 * smoothstep(0.30, 0.0, abs(f) * lane.x) * m2.b;      // drips down the middle
	}
	a *= 1.0 - 0.22 * wear.b * (1.0 - patch_on);
	float crack = wear.r * (1.0 - patch_on * 0.8) * (1.0 - COLOR.b);
	a *= 1.0 - 0.40 * crack;
	float hole = COLOR.g;
	a = mix(a, a * 0.55 + dust * 0.06, hole);
	// Dust lies along kerb and median only.
	float d2 = smoothstep(0.35, 1.0, COLOR.r * (0.62 + 0.95 * m2.r));
	a = mix(a, dust * mix(0.52, 0.72, m2.g), d2 * 0.62);
	if (COLOR.b > 0.02) {
		float worn = smoothstep(0.36, 0.52, m2.g * 0.7 + nr.b * 0.30);
		a = mix(a, mix(vec3(0.60, 0.58, 0.52), vec3(0.62, 0.42, 0.07), step(0.5, fract(UV.x * 0.55))), step(0.5, fract(UV.x * 1.1)) * worn * COLOR.b * 0.85);
	}
	vec3 n = vec3(nr.r * 2.0 - 1.0, 0.0, -(nr.g * 2.0 - 1.0)) * smoothstep(40.0, 8.0, -VERTEX.z);
	float pud = smoothstep(0.50, 0.74, m2.r * 0.55 + m.g * 0.45 + hole * 0.5 + COLOR.r * 0.08) * smoothstep(0.25, 0.8, wet);
	a *= mix(1.0, 0.62, wet);
	rough = mix(mix(rough, 0.30, wet), 0.05, pud);
	n *= (1.0 - 0.55 * wet) * (1.0 - pud);
	// Rings from rain drops on standing water.
	if (fine && wet > 0.3 && -VERTEX.z < 16.0) {
		vec2 g = wp.xz * 3.4; vec2 id = floor(g); vec2 r = fract(sin(vec2(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)))) * 43758.5);
		float ph = fract(TIME * 0.9 + r.x); vec2 q = fract(g) - 0.5 - (r - 0.5) * 0.5; float l = length(q);
		n.xz += q / max(l, 0.02) * sin((l - ph * 0.30) * 60.0) * smoothstep(0.07, 0.0, abs(l - ph * 0.30)) * (1.0 - ph) * (0.14 + 0.32 * pud) * wet;
	}
	vec3 nn = normalize(normalize(wn) + n);
	ALBEDO = a * mix(1.0, 0.75, pud);
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	SPECULAR = mix(0.35, 0.55, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	vec3 e = ALBEDO * (lamp_light(wp, wn) + head_light(wp));
	if (wet > 0.02) {
		float f = 0.04 + 0.96 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		// Without the mirror camera, stretch the lamp map towards the viewer: warm streaks under every lamp.
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(-VERTEX, 0.0)).xyz);
		vec2 away = v.xz * -1.0;
		vec3 s = vec3(0.0);
		if (!fine) { s = lamp_light(wp + vec3(away.x, 0.0, away.y) * 5.0, vec3(0.0, 1.0, 0.0)); }
		else s = lamp_light(wp + vec3(away.x, 0.0, away.y) * 3.0 + vec3(n.x, 0.0, n.z) * 5.0, vec3(0.0, 1.0, 0.0)) * 0.5
			+ lamp_light(wp + vec3(away.x, 0.0, away.y) * 7.0 + vec3(n.x, 0.0, n.z) * 9.0, vec3(0.0, 1.0, 0.0)) * 0.3
			+ lamp_light(wp + vec3(away.x, 0.0, away.y) * 13.0 + vec3(n.x, 0.0, n.z) * 14.0, vec3(0.0, 1.0, 0.0)) * 0.2;
		e += s * s * (0.12 + f) * wet * mix(0.48, 0.72, pud) * mix(1.0, 0.45, mirror);
		if (mirror > 0.0) {
			// A wet rough road smears lights into vertical streaks, puddles keep them sharp.
			vec2 q = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + nn.xz * vec2(0.05, 0.10);
			float sp = mix(0.055, 0.004, pud) * (0.7 + 0.6 * m2.g);
			vec3 r = texture(mirror_tex, q).rgb * 0.34 + texture(mirror_tex, q + vec2(0.003, sp)).rgb * 0.26
				+ texture(mirror_tex, q - vec2(0.003, sp)).rgb * 0.22 + texture(mirror_tex, q + vec2(-0.002, sp * 2.1)).rgb * 0.18;
			e += r * mix(0.55, 1.0 + 1.4 * max(r.r, max(r.g, r.b)), night) * (0.10 + 0.90 * f) * mirror * wet * mix(0.75, 1.25, pud);
			SPECULAR *= 1.0 - 0.7 * mirror;
		}
	}
	EMISSION = e;
}
