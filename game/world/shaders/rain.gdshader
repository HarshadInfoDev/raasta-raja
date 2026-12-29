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
		vec3 box = vec3(24.0, 12.0, 24.0);
		vec3 p = o + vec3(0.6, -11.0 - 3.0 * fract(o.x * 7.7), 0.2) * TIME;
		p = mod(p - cam, box) - box * 0.5 + cam;
		float dist = length(p - cam);
		vec3 side = normalize(cross(vec3(0.05, -1.0, 0.02), normalize(cam - p)));
		// About one pixel wide at any distance, and nothing right in front of the lens.
		w = p + side * VERTEX.x * (0.25 + dist * 0.11) + vec3(-0.05, 1.0, -0.02) * VERTEX.y;
		life = -smoothstep(2.0, 4.5, dist) * smoothstep(12.0, 9.0, dist) - 0.001;
	} else {
		// Small ripple lying flat on the ground.
		float t = TIME * 2.4 + fract(o.x * 5.13) * 7.0;
		life = fract(t);
		vec2 h = fract(sin(vec2(dot(o.xz + floor(t), vec2(12.98, 78.23)), dot(o.zx + floor(t), vec2(39.34, 11.13)))) * 43758.5);
		vec2 p = mod(h * 20.0 + o.xz - cam.xz, 20.0) - 10.0 + cam.xz;
		w = vec3(p.x + VERTEX.x * (0.3 + life), 0.022, p.y + VERTEX.y * (0.3 + life));
	}
	if (fract(o.z * 3.37) > amount) { w = cam + vec3(0.0, -100.0, 0.0); }
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	ALBEDO = vec3(0.75, 0.79, 0.84) * bright;
	if (life < 0.0) { ALPHA = 0.20 * -life * smoothstep(0.0, 0.4, UV.y) * smoothstep(1.0, 0.6, UV.y); }
	else {
		float r = length(UV - 0.5) * 2.0;
		ALPHA = smoothstep(0.30, 0.0, abs(r - 0.72)) * (1.0 - life) * 0.34;
	}
}
