shader_type canvas_item;
// The road of the loading page: the part that is done is lit.
uniform vec2 box = vec2(596.0, 64.0);
uniform float share = 0.0;

void fragment() {
	vec2 p = UV * box; vec2 q = abs(p - box * 0.5) - box * 0.5 + 12.0; float d = length(max(q, vec2(0.0))) - 12.0;
	float done = 1.0 - smoothstep(-1.0, 1.0, p.x - share * box.x);
	vec3 c = mix(vec3(0.085, 0.10, 0.145), vec3(0.15, 0.155, 0.18), done);
	float kerb = step(p.y, 4.0) + step(box.y - 4.0, p.y);
	c = mix(c, mix(vec3(0.17, 0.20, 0.28), vec3(1.0, 0.69, 0.13), done), clamp(kerb, 0.0, 1.0));
	float dash = step(abs(p.y - box.y * 0.5), 2.2) * step(fract(p.x / 46.0), 0.55);
	c = mix(c, mix(vec3(0.30, 0.34, 0.43), vec3(1.0, 0.95, 0.86), done), dash);
	COLOR = vec4(c, (1.0 - smoothstep(-1.0, 0.5, d)) * COLOR.a);
}
