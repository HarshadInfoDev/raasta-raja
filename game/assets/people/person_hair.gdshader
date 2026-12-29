shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// Hair, brows, lashes and beards. Texture alpha is coverage.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D nr_tex : hint_default_white, filter_linear_mipmap;
uniform float cut = 0.42;

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec3 n = texture(nr_tex, UV).rgb;
	vec2 q = n.rg * 2.0 - 1.0;
	vec3 g = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = normalize(TANGENT * q.x + BINORMAL * q.y + g * sqrt(max(0.02, 1.0 - dot(q, q))));
	ALBEDO = a.rgb;
	ROUGHNESS = n.b;
	SPECULAR = 0.30;
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
}
