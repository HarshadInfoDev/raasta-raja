shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// The dark patch under a vehicle or a person, and on phones without real shadows also the shadow the sun throws.
// UV: corners -1..1. UV2: half width and half length. COLOR.r: height / 4, COLOR.g: 1 = round.
uniform vec3 sun_off = vec3(0.3, 0.0, 0.3);     // where the shadow of a point 1 m up falls
uniform float contact : hint_range(0.0, 1.0) = 0.55;
uniform float cast : hint_range(0.0, 1.0) = 0.0;
varying vec2 at; varying flat vec2 half_size; varying flat vec2 off; varying flat float round_;
void vertex() {
	half_size = UV2; round_ = COLOR.g;
	off = cast > 0.0 ? (transpose(mat3(MODEL_MATRIX)) * sun_off).xz * COLOR.r * 4.0 : vec2(0.0);
	vec2 p = UV * (half_size + vec2(0.34)); p += max(sign(UV) * off, vec2(0.0)) * sign(UV);
	at = p; VERTEX = vec3(p.x, VERTEX.y, p.y);
	float d = distance(CAMERA_POSITION_WORLD, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz); VERTEX.y += d * 0.0012;
}
float box(vec2 q) { vec2 d = abs(q) - half_size; float b = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0); return mix(b, (length(q / half_size) - 1.0) * min(half_size.x, half_size.y), round_); }
void fragment() {
	float a = smoothstep(0.30, -0.28 * mix(1.0, 0.4, round_), box(at)) * contact;
	if (cast > 0.0) { float t = clamp(dot(at, off) / max(dot(off, off), 0.0001), 0.0, 1.0); float s = 0.07 + 0.13 * t; a = 1.0 - (1.0 - a) * (1.0 - smoothstep(s, -s, box(at - off * t)) * cast); }
	ALBEDO = vec3(0.012, 0.014, 0.022); ALPHA = a;
}
