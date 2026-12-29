shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_lambert, specular_schlick_ggx, shadows_disabled;
// Road paint, tar patches and stains laid just above the asphalt. UV.x over 5 means a hard-edged worn stripe.
#include "world_common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float g = texture(noise_tex, wp.xz * 0.61).g;
	float g2 = texture(noise_tex, wp.xz * 0.13).r;
	float a = COLOR.a;
	if (UV.x > 5.0) { a *= smoothstep(0.30, 0.52, g * 0.6 + g2 * 0.55); }
	else if (UV.x < -5.0) { vec2 q = abs(UV + vec2(10.0, 0.0)); a *= smoothstep(1.0, 0.93, max(q.x, q.y) + (g - 0.5) * 0.12) * (0.75 + 0.5 * g); }
	else { a *= smoothstep(1.0, 0.25, length(UV) + (g2 - 0.5) * 0.7); }
	ALBEDO = COLOR.rgb * mix(1.0, 0.6, wet) * mix(0.8, 1.1, g);
	ALPHA = clamp(a, 0.0, 1.0);
	ROUGHNESS = mix(0.8, 0.25, wet);
	EMISSION = ALBEDO * lamp_light(wp, vec3(0.0, 1.0, 0.0));
}
