shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Strings of small coloured bulbs. COLOR.a 1 is a bulb, 0 is the wire.
uniform float night = 0.0;
uniform float wet = 0.0;
void fragment() { ALBEDO = COLOR.rgb * mix(1.0, mix(0.35, 3.2, night), COLOR.a); }
