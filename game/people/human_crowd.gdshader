shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;
// Distant people: the light model, posed in the vertex shader from a texture of bone matrices. One draw per body.
// Texture: 3 texels a bone (the rows of a 3x4 matrix), one row of the picture a frame. See human_crowd.gd.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D bones_tex : filter_nearest, repeat_disable;
uniform vec4 clips[16];               // first row, frames, 1 = loops, not used
uniform vec3 tints_a[8] : source_color;   // cloth colours of this body, see people.json
uniform vec3 tints_b[8] : source_color;
uniform float now = 0.0;
varying vec3 tint;
varying flat float hair;

mat4 bone(int b, int row) {
	vec4 x = texelFetch(bones_tex, ivec2(b * 3, row), 0);
	vec4 y = texelFetch(bones_tex, ivec2(b * 3 + 1, row), 0);
	vec4 z = texelFetch(bones_tex, ivec2(b * 3 + 2, row), 0);
	return transpose(mat4(x, y, z, vec4(0.0, 0.0, 0.0, 1.0)));
}

void vertex() {
	// INSTANCE_CUSTOM: clip, phase (0 to 1) when `now` is 0, turns of the clip a second, which cloth colours
	vec4 c = clips[int(INSTANCE_CUSTOM.x + 0.5)];
	float p = INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.z * now;
	p = c.z > 0.5 ? fract(p) : clamp(p, 0.0, 1.0);
	float f = p * (c.y - 1.0);        // the last frame of a loop equals the first
	int r0 = int(c.x + floor(f));
	int r1 = int(c.x + min(floor(f) + 1.0, c.y - 1.0));
	float t = fract(f);
	int a = int(CUSTOM0.x + 0.5);
	int b = int(CUSTOM0.y + 0.5);
	float w = CUSTOM0.z;
	mat4 m = bone(a, r0) * (w * (1.0 - t)) + bone(a, r1) * (w * t);
	if (w < 0.99) m += bone(b, r0) * ((1.0 - w) * (1.0 - t)) + bone(b, r1) * ((1.0 - w) * t);
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(m) * NORMAL);
	hair = CUSTOM0.w;
	int k = int(INSTANCE_CUSTOM.w + 0.5) % 8;
	tint = COLOR.r > 0.5 ? tints_a[k] : (COLOR.g > 0.5 ? tints_b[k] : vec3(1.0));
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	if (hair > 0.5) {
		if (a.a < 0.35) discard;
		ALBEDO = a.rgb;
	} else ALBEDO = a.rgb * mix(vec3(1.0), tint, a.a);
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
