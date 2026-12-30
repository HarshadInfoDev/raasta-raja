shader_type canvas_item;
// Life in the still picture of the home screen: the sun breathes, lamps glow, leaves move a little, the pot steams.
uniform float share = 1.0;                 // 0 stands still
const vec2 SIZE = vec2(1672.0, 941.0);

float lamp(vec2 p, vec2 at, float r) { float d = length(p - at) / r; return exp(-d * d * 3.0); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float cloud(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y); }

void fragment() {
	vec2 p = UV * SIZE; float t = TIME;
	float leaf = (1.0 - smoothstep(60.0, 150.0, p.y)) * smoothstep(500.0, 640.0, p.x) * (1.0 - smoothstep(1180.0, 1260.0, p.x));
	vec2 sway = vec2(sin(t * 0.9 + p.x * 0.021 + p.y * 0.05), 0.6 * sin(t * 1.3 + p.x * 0.034)) * leaf * 1.5 * share;
	vec3 c = texture(TEXTURE, UV + sway / SIZE).rgb;
	float slow = 0.5 + 0.5 * sin(t * 0.8);
	c += vec3(1.0, 0.62, 0.22) * lamp(p, vec2(1365.0, 297.0), 150.0) * (0.10 + 0.12 * slow) * share;
	float beat = 0.8 + 0.2 * sin(t * 1.7);
	c += vec3(1.0, 0.84, 0.52) * beat * share * (0.22 * lamp(p, vec2(1072.0, 541.0), 92.0) + 0.20 * lamp(p, vec2(1245.0, 541.0), 74.0)
		+ 0.16 * lamp(p, vec2(716.0, 508.0), 46.0) + 0.13 * lamp(p, vec2(1440.0, 547.0), 44.0));
	vec2 s = (p - vec2(646.0, 486.0)) / vec2(40.0, 78.0);             // steam over the pot of the stall
	float rise = clamp(-s.y, 0.0, 1.0); float wide = 0.18 + rise * 0.5;
	float body = (1.0 - smoothstep(0.0, wide, abs(s.x + 0.14 * sin(rise * 5.0 - t * 1.1)))) * smoothstep(0.0, 0.12, -s.y) * (1.0 - smoothstep(0.35, 1.0, rise));
	c += vec3(0.9, 0.82, 0.76) * body * cloud(vec2(s.x * 3.0, s.y * 4.0 + t * 1.3)) * 0.26 * share;
	COLOR = vec4(c, COLOR.a);
}
