shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Every solid thing in the street: one material, texture slices picked by vertex colour alpha.
#include "world_common.gdshaderinc"
uniform sampler2DArray albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nr_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray sign_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool moving = false;
varying flat int layer;
varying flat float seed;
varying vec3 wp;
varying vec3 wn;
varying vec4 inst;

void vertex() {
	layer = int(COLOR.a * 255.0 / 5.0 + 0.5);
	inst = INSTANCE_CUSTOM;
	if (moving && layer == 28 && VERTEX.y < 0.75) {
		VERTEX.z += sin(inst.a * 6.2832 + (VERTEX.x * VERTEX.z > 0.0 ? 0.0 : 3.1416)) * (0.75 - VERTEX.y) * 0.38;
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	seed = fract(sin(dot(floor(wp * 4.0), vec3(12.99, 78.23, 37.72))) * 43758.5);
}

void fragment() {
	vec3 base = COLOR.rgb;
	vec3 n = normalize(wn);
	vec3 glow = vec3(0.0);
	float rough = 0.8;
	float porous = 1.0;
	// Large stains, read once and used everywhere on the cheap path. Mean 0.5 in every channel.
	vec3 big = moving ? vec3(0.5) : texture(noise_tex, wp.xz * 0.021 + wp.y * vec2(0.013, 0.027)).rgb;
	if (layer >= 24 && layer < 28) {
		vec3 s = texture(sign_tex, vec3(UV, float(layer - 24))).rgb;
		base *= s;
		rough = 0.55; porous = 0.2;
		glow = base * night * step(0.35, seed) * 1.15;
	} else if (layer == 32) {
		vec3 s = texture(sign_tex, vec3(UV, 4.0)).rgb;
		base = s * 0.55 + 0.015;
		rough = 0.35; porous = 0.0;
		glow = s * s * mix(0.10, 3.4, night);
	} else {
		int slice = layer < 24 ? layer : 0;

		vec3 a = texture(albedo_tex, vec3(UV, float(slice))).rgb;
		// Relief and roughness: the cheap path keeps them only where panes must be told from frames.
		vec3 nr = fine || layer == 8 || layer == 9 ? texture(nr_tex, vec3(UV, float(slice))).rgb : vec3(0.5, 0.5, 0.86);
		rough = nr.b;
		if (layer == 30) { base *= inst.rgb; rough = 0.32; porous = 0.0; }
		base *= a;
		if (!moving && (layer == 1 || layer == 2)) {
			// Buildings age differently: some freshly painted, some streaked where water runs down.
			float age = fine ? texture(noise_tex, wp.xz / 37.0).b : big.b;
			float run = fine ? texture(noise_tex, vec2((wp.x + wp.z) * 0.13, wp.y * 0.030)).b : 0.60;
			float g = dot(a, vec3(0.333));
			vec3 tint = pow(COLOR.rgb, vec3(1.9));       // wall paint is given as screen colour
			a = mix(a, vec3(0.80), 0.42 + smoothstep(0.62, 0.38, age) * 0.40);
			base = tint * a * (1.0 - 0.26 * smoothstep(0.50, 0.80, run) * smoothstep(0.40, 0.62, age)) * mix(1.0, g * 1.25, 0.2);
		}
		if (!moving && layer >= 1 && layer <= 3) {
			// Large plain walls: fields painted over at different times, damp rising from the ground, dirt washed down
			// from the parapet. Everything is keyed to the place, so neighbours differ and nothing repeats.
			float along = wp.x * 0.71 + wp.z * 1.13;
			float wob = fine ? texture(noise_tex, vec2(along, wp.y) * 0.21).g - 0.5 : big.g - 0.5;
			vec2 cell = floor(vec2(along / 6.7, wp.y / 3.9) + wob * 0.035);
			float h = fract(sin(dot(cell, vec2(41.3, 289.1))) * 43758.5);
			float top = floor(along / 23.0); float dado = step(0.45, fract(sin(top * 91.7) * 4375.5)) * smoothstep(0.03, 0.0, wp.y - 1.35 + wob * 0.05);
			vec3 field = h > 0.80 ? vec3(1.16, 1.12, 1.04) : (h < 0.22 ? vec3(0.80, 0.80, 0.83) : (h < 0.34 ? vec3(0.96, 0.84, 0.70) : vec3(1.0)));
			if (layer == 3) { base = mix(base, vec3(dot(base, vec3(0.333))) * vec3(1.02, 1.0, 0.96), 0.4); }
			base *= field;
			base = mix(base, base * mix(vec3(0.62, 0.40, 0.34), vec3(0.42, 0.54, 0.56), step(0.5, fract(top * 0.37))) * 1.25, dado * 0.8);
			// Streaks are what makes a wall look old, so one of the two layers stays.
			float wash = texture(noise_tex, vec2(along * 0.085, wp.y * 0.010 + 0.4)).b;
			if (fine) { wash = wash * 0.6 + texture(noise_tex, vec2(along * 0.21, wp.y * 0.022)).b * 0.4; }
			base *= 1.0 - 0.34 * smoothstep(0.50, 0.72, wash) * smoothstep(1.0, 9.0, wp.y);
			float damp = smoothstep(1.7, 0.2, wp.y + wob * 2.2);
			base = mix(base, base * vec3(0.58, 0.55, 0.50), damp * 0.7);
		}
		if (layer < 24) {
			// Tangent frame for faces that are mapped along the horizontal and up.
			vec3 t = abs(n.y) < 0.7 ? normalize(cross(vec3(0.0, 1.0, 0.0), n)) : vec3(1.0, 0.0, 0.0);
			vec3 b = cross(n, t);
			if (layer == 14 && !moving) { base *= 0.80; }
			vec2 nt = nr.rg * 2.0 - 1.0;
			if (fine && layer == 2 && !moving) {
				// Peeling only where damp gathers: patches a few metres wide, more of them low down.
				vec3 whole = texture(albedo_tex, vec3(UV, 1.0)).rgb;
				float damp = texture(noise_tex, vec2(wp.x + wp.z, wp.y * 1.4) * 0.043 + 0.17).r + smoothstep(3.5, 0.0, wp.y) * 0.12;
				base = pow(COLOR.rgb, vec3(1.9)) * mix(whole, a, smoothstep(0.56, 0.68, damp));
			}
			if (fine) { n = normalize(n * max(0.35, 1.0 - dot(nt, nt) * 0.5) + t * nt.x + b * nt.y); }
		}
		if (layer >= 10 && layer <= 12) { glow = base * mix(0.30, 1.5 * step(0.25, seed), night); }
		else if (layer == 8 || layer == 9) {
			float pane = 1.0 - smoothstep(0.24, 0.34, nr.b);
			vec3 warm = seed > 0.80 ? vec3(0.75, 0.88, 1.0) : vec3(1.0, 0.74, 0.40);
			glow = pane * warm * step(0.52, seed) * night * (0.35 + 1.1 * fract(seed * 17.0)) * (0.5 + 1.6 * a.r);
		}
		else if (layer == 21) { porous = 0.0; glow = vec3(0.9, 0.7, 0.45) * 0.05 * night; }
		else if (layer == 31) { glow = COLOR.rgb * mix(0.55, 2.4, night) * (inst.a > 0.5 && moving && COLOR.r > 0.8 && COLOR.g < 0.4 ? 2.5 : 1.0); }
		else if (layer == 29) { glow = COLOR.rgb * night * 3.2; }
	}
	if (!moving) {
		float m1 = big.r;
		float m2 = fine ? texture(noise_tex, vec2(wp.x + wp.z, wp.y) * 0.11).g : 0.5;
		base *= mix(0.76, 1.16, m1) * mix(0.90, 1.08, m2);
		// Street dust thrown up on the first metre of walls, and settled on ledges.
		float up = smoothstep(1.4, 0.05, wp.y + m2 * 0.7 - 0.25) * (1.0 - abs(wn.y));
		base = mix(base, dust * 0.62, up * 0.55);
		base = mix(base, dust * 0.8, max(wn.y, 0.0) * 0.22 * porous);
	}
	float w = wet * porous * (0.45 + 0.55 * max(wn.y, 0.0));
	base *= mix(1.0, 0.58, w);
	rough = mix(rough, 0.28, w * max(wn.y, 0.25));
	ALBEDO = base;
	ROUGHNESS = clamp(rough, 0.08, 1.0);
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	EMISSION = glow + base * lamp_light(wp, wn);
}
