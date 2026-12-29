shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// One material per look. A vertex colour names the colour zone, textures hold the detail,
// and the seven zone colours are per-instance parameters, so everybody shares the same material.
uniform sampler2D color_tex : hint_default_white, filter_linear_mipmap;
uniform sampler2D data_tex : hint_default_white, filter_linear_mipmap;   // normal xy, occlusion, second-zone / skin mix
uniform float normal_strength = 1.0;
instance uniform vec3 skin_color : source_color = vec3(0.55, 0.36, 0.25);
instance uniform vec3 hair_color : source_color = vec3(0.08, 0.06, 0.05);
instance uniform vec3 top_color : source_color = vec3(0.7);
instance uniform vec3 bottom_color : source_color = vec3(0.3);
instance uniform vec3 shoe_color : source_color = vec3(0.2);
instance uniform vec3 accent_color : source_color = vec3(0.8, 0.6, 0.2);
instance uniform vec3 extra_color : source_color = vec3(0.2, 0.3, 0.5);
instance uniform float hide_hair = 0.0;
varying flat vec3 v_first;
varying flat vec3 v_second;
varying flat vec2 v_surface;

vec3 zone_color(int z) {
	if (z == 0) return skin_color;
	if (z == 1 || z == 7) return hair_color;
	if (z == 2) return top_color;
	if (z == 3) return bottom_color;
	if (z == 4) return shoe_color;
	if (z == 5) return accent_color;
	return extra_color;
}

void vertex() {
	int a = int(COLOR.r * 255.0 / 32.0 + 0.5);
	int b = int(COLOR.g * 255.0 / 32.0 + 0.5);
	v_first = zone_color(a);
	v_second = zone_color(b);
	v_surface = vec2(COLOR.b, a == 0 ? 0.45 : (a == 1 || a == 7 ? 0.42 : 0.28));
	if (a == 1 && hide_hair > 0.5) VERTEX = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 c = texture(color_tex, UV);
	vec4 d = texture(data_tex, UV);
	float second = clamp(d.a * 2.0, 0.0, 1.0);
	float bare = clamp(d.a * 2.0 - 1.0, 0.0, 1.0);
	vec3 zone = mix(mix(v_first, v_second, second), skin_color, bare);
	// detail was painted in display space: bring the factor to linear before tinting
	vec3 detail = pow(c.rgb * 2.0, vec3(2.2));
	ALBEDO = clamp(detail * mix(vec3(1.0), zone, c.a), 0.0, 1.0) * mix(0.45, 1.0, d.b);
	vec2 n = (d.rg * 2.0 - 1.0) * normal_strength;
	vec3 t = vec3(n, sqrt(max(0.02, 1.0 - dot(n, n))));
	NORMAL = normalize(TANGENT * t.x + BINORMAL * t.y + NORMAL * t.z);
	ROUGHNESS = v_surface.x;
	SPECULAR = v_surface.y;
	AO = d.b;
	AO_LIGHT_AFFECT = 0.35;
}
