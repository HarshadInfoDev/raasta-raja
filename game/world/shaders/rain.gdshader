shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// One MultiMesh of streaks wrapped in a box around the camera.
uniform float amount = 0.0;
uniform float bright = 0.6;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 box = vec3(22.0, 12.0, 22.0);
	vec3 p = o + vec3(0.6, -11.0 - 3.0 * fract(o.x * 7.7), 0.2) * TIME;
	vec3 cam = CAMERA_POSITION_WORLD;
	p = mod(p - cam, box) - box * 0.5 + cam;
	vec3 d = normalize(cam - p); vec3 side = normalize(cross(vec3(0.05, -1.0, 0.02), d));
	vec3 w = p + side * VERTEX.x + vec3(-0.05, 1.0, -0.02) * VERTEX.y;
	if (fract(o.z * 3.37) > amount) { w = cam + vec3(0.0, -100.0, 0.0); }
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	ALBEDO = vec3(0.75, 0.78, 0.80) * bright;
	ALPHA = 0.20 * smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.7, UV.y);
}
