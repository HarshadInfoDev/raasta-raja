shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Cards that fake light in dusty air under a street lamp. UV.x across (-1..1), UV.y 0 at the lamp to 1 at the ground.
uniform float strength = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.72, 0.36);
varying float dist;
varying vec2 card;
void vertex() {
	card = VERTEX.xy;
	// Turn the card about its own upright axis to face the camera.
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 d = CAMERA_POSITION_WORLD - c; d.y = 0.0; dist = length(d); d = normalize(d + vec3(0.0001, 0.0, 0.0));
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), d));
	vec3 w = c + r * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	float edge = smoothstep(1.0, 0.0, abs(card.x) / mix(0.35, 3.0, clamp(-card.y / 6.3, 0.0, 1.0)));
	float fall = pow(1.0 - UV.y, 1.7);
	ALBEDO = tint * edge * edge * fall * strength * smoothstep(1.5, 7.0, dist) * smoothstep(110.0, 50.0, dist);
}
