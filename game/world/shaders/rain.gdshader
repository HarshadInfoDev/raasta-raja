shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Streaks and ground splashes wrapped in a box around the camera, so a fixed count covers any place.
uniform float amount = 0.0;
uniform float bright = 0.6;
varying float life;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 w;
	if (o.y > -10.0) {
		vec3 box = vec3(22.0, 12.0, 22.0);
		vec3 p = o + vec3(0.6, -11.0 - 3.0 * fract(o.x * 7.7), 0.2) * TIME;
		p = mod(p - cam, box) - box * 0.5 + cam;
		vec3 side = normalize(cross(vec3(0.05, -1.0, 0.02), normalize(cam - p)));
		w = p + side * VERTEX.x + vec3(-0.05, 1.0, -0.02) * VERTEX.y;
		life = -1.0;
	} else {
		float t = TIME * 3.1 + fract(o.x * 5.13) * 7.0;
		life = fract(t);
		vec2 h = fract(sin(vec2(dot(o.xz + floor(t), vec2(12.98, 78.23)), dot(o.zx + floor(t), vec2(39.34, 11.13)))) * 43758.5);
		vec2 p = mod(h * 24.0 + o.xz - cam.xz, 24.0) - 12.0 + cam.xz;
		vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), cam - vec3(p.x, 0.0, p.y)));
		w = vec3(p.x, 0.02, p.y) + side * VERTEX.x * (0.4 + life) + vec3(0.0, (VERTEX.y + 0.05) * (0.5 + life * 0.8), 0.0);
	}
	if (fract(o.z * 3.37) > amount) { w = cam + vec3(0.0, -100.0, 0.0); }
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	ALBEDO = vec3(0.75, 0.79, 0.84) * bright;
	if (life < 0.0) { ALPHA = 0.22 * smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.7, UV.y); }
	else {
		// A crown: two arcs of droplets thrown up from the middle.
		float x = abs(UV.x - 0.5) * 2.0;
		float arc = 1.0 - abs((1.0 - UV.y) - (x * (1.6 - x)) * 0.95) * 7.0;
		ALPHA = clamp(arc, 0.0, 1.0) * (1.0 - life) * 0.55;
	}
}
