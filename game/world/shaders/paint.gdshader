shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_lambert, specular_schlick_ggx, shadows_disabled;
// Road paint, tar patches and stains laid just above the asphalt. UV.x over 5 means a hard-edged worn stripe.
#include "world_common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float g = texture(noise_tex, wp.xz * 0.61).g;
	float g2 = fine ? texture(noise_tex, wp.xz * 0.13).r : 0.5;
	float a = COLOR.a;
	if (UV.x > 5.0) {
		// Worn by tyres: scuffed everywhere, gone in places.
		float g3 = fine ? texture(noise_tex, wp.xz * 2.3).g : g;
		a *= smoothstep(0.36, 0.56, g * 0.45 + g2 * 0.42 + g3 * 0.20) * mix(0.62, 1.0, g3);
	}
	else if (UV.x > -4.0 && UV.x < -0.999) { vec2 q = UV + vec2(2.0, 0.0); vec2 e = smoothstep(vec2(1.0), vec2(0.35), abs(q)); a *= e.x * e.y; }
	else if (UV.x < -5.0) { vec2 q = abs(UV + vec2(10.0, 0.0)); a *= smoothstep(1.0, 0.93, max(q.x, q.y) + (g - 0.5) * 0.12) * (0.75 + 0.5 * g); }
	else { a *= smoothstep(1.0, 0.25, length(UV) + (g2 - 0.5) * 0.7); }
	ALBEDO = COLOR.rgb * mix(1.0, 0.6, wet) * mix(0.8, 1.1, g);
	ALPHA = clamp(a, 0.0, 1.0);
	ROUGHNESS = mix(0.8, 0.25, wet);
	EMISSION = ALBEDO * (lamp_light(wp, vec3(0.0, 1.0, 0.0)) + head_light(wp) * 1.3);
}
