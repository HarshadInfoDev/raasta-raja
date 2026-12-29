shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// Solid surface of a person: skin, eyes, clothes and shoes in one draw. Texture alpha says how far a spot may be tinted;
// vertex colour red marks the upper garment, green the lower one. Skin has neither and is never tinted.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D nr_tex : hint_default_white, filter_linear_mipmap;    // normal xy, roughness
uniform bool detail = true;                                            // false: no normal map, for LOD1 and slow phones
instance uniform vec3 tint_a : source_color = vec3(1.0);
instance uniform vec3 tint_b : source_color = vec3(1.0);
varying vec3 tint;
varying flat float skin;

void vertex() {
	tint = mix(mix(vec3(1.0), tint_a, step(0.5, COLOR.r)), tint_b, step(0.5, COLOR.g));
	skin = 1.0 - step(0.5, COLOR.r + COLOR.g);
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	ALBEDO = a.rgb * mix(vec3(1.0), tint, a.a);
	ROUGHNESS = 0.8;
	SPECULAR = 0.35;
	if (detail) {
		vec3 n = texture(nr_tex, UV).rgb;
		vec2 q = n.rg * 2.0 - 1.0;
		NORMAL = normalize(TANGENT * q.x + BINORMAL * q.y + NORMAL * sqrt(max(0.02, 1.0 - dot(q, q))));
		ROUGHNESS = n.b;
		// Light passes through ears, nostrils and fingers: a warm rim stands in for it.
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		ALBEDO *= mix(vec3(1.0), vec3(1.18, 0.96, 0.90), rim * skin * step(0.3, n.b));
	}
	// Inside of a skirt or kurta, seen when a knee is up.
	if (!FRONT_FACING) { NORMAL = -NORMAL; ALBEDO *= 0.6; }
}
