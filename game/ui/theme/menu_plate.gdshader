shader_type canvas_item;
// Every plate of the menu: round corners, a picture or two colours, a line of light round it and a soft glow. One quad.
uniform vec2 full = vec2(100.0);           // size of the quad
uniform float margin = 0.0;                // room round the plate for the glow
uniform float radius = 12.0;
uniform vec2 sides = vec2(0.0);            // above 0: another radius for the corners on the left, on the right
uniform vec4 top_color : source_color = vec4(0.05, 0.08, 0.14, 1.0);
uniform vec4 low_color : source_color = vec4(0.05, 0.08, 0.14, 1.0);
uniform sampler2D picture : source_color, filter_linear_mipmap, hint_default_transparent;
uniform vec4 place = vec4(0.0, 0.0, 1.0, 1.0);   // of the picture on the plate: from x, y to x, y
uniform float cover = 0.0;                 // 1: the picture fills the plate, 0: lies on it
uniform float dusk = 0.0;                  // darkens the foot of the picture for the name
uniform vec4 line_color : source_color = vec4(1.0);
uniform float line = 1.5;
uniform vec4 glow_color : source_color = vec4(0.0);
uniform float shine = 0.0;                 // light in the middle, for the gold button

float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - r; }

void fragment() {
	vec2 at = UV * full - margin; vec2 size = full - 2.0 * margin; vec2 c = at - size * 0.5;
	float r = c.x < 0.0 ? (sides.x > 0.0 ? sides.x : radius) : (sides.y > 0.0 ? sides.y : radius);
	float d = box(c, size * 0.5, r); float px = max(fwidth(at.x), 0.0001);
	vec2 u = clamp(at / size, 0.0, 1.0);
	vec4 col = mix(top_color, low_color, u.y);
	col.rgb += shine * vec3(0.16, 0.13, 0.05) * (1.0 - smoothstep(0.0, 0.62, length((u - vec2(0.5, 0.42)) * vec2(1.0, 0.7))));
	vec2 pic = (u - place.xy) / (place.zw - place.xy);
	if (pic.x > 0.0 && pic.y > 0.0 && pic.x < 1.0 && pic.y < 1.0) {
		vec4 t = texture(picture, pic); col = mix(col, vec4(t.rgb, 1.0), t.a);
	}
	col.rgb = mix(col.rgb, vec3(0.012, 0.030, 0.075), dusk * smoothstep(0.42, 0.98, u.y));
	float edge = 1.0 - smoothstep(0.0, px * 1.2, abs(d + line * 0.5) - line * 0.5);
	col = mix(col, vec4(line_color.rgb, 1.0), edge * line_color.a);
	col.a *= 1.0 - smoothstep(-px * 0.6, px * 0.6, d);
	float g = margin > 0.0 ? glow_color.a * pow(clamp(1.0 - d / margin, 0.0, 1.0), 2.4) * step(0.0, d + px) : 0.0;
	COLOR = vec4(mix(glow_color.rgb, col.rgb, col.a), max(col.a, g)) * vec4(1.0, 1.0, 1.0, COLOR.a);
}
