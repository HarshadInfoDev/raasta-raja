shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The light of a lit signal lamp in the air. It never gets smaller than a few pixels, so red is red from far away.
varying vec3 ink;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz; vec3 to = CAMERA_POSITION_WORLD - at; float d = length(to); to /= max(d, 0.01);
	float seen = smoothstep(0.50, 0.78, dot(to, normalize(MODEL_MATRIX[2].xyz)));     // only from the front
	float r = max(0.27, d * 0.0125) * step(0.01, seen);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to)); vec3 up = cross(to, side);
	VERTEX = (VIEW_MATRIX * vec4(at + to * 0.10 + (side * VERTEX.x + up * VERTEX.y) * r, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	ink = COLOR.rgb * seen * smoothstep(210.0, 150.0, d) * mix(0.6, 1.5, smoothstep(8.0, 45.0, d));
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = ink * (smoothstep(0.42, 0.30, r) * 0.9 + pow(max(1.0 - r, 0.0), 2.2) * 0.55);
}
