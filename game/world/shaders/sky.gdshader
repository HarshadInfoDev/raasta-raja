shader_type sky;
// No TIME here on purpose: the reflection map is only redrawn when the hour changes.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 top : source_color = vec3(0.30, 0.47, 0.70);
uniform vec3 horizon : source_color = vec3(0.80, 0.78, 0.70);
uniform vec3 ground : source_color = vec3(0.42, 0.37, 0.30);
uniform vec3 sun_glow : source_color = vec3(1.0, 0.85, 0.6);
uniform float glow_amount = 0.6;
uniform float cloud = 0.35;
uniform float night = 0.0;
float cloud_layer(vec2 p) {
	return texture(noise_tex, p).r * 0.62 + texture(noise_tex, p * 3.1 + 0.2).g * 0.28 + texture(noise_tex, p * 7.7).g * 0.12;
}
void sky() {
	float y = EYEDIR.y;
	vec3 c = mix(horizon, top, pow(clamp(y, 0.0, 1.0), 0.48));
	c = mix(c, ground, smoothstep(0.0, -0.12, y));
	float d = LIGHT0_ENABLED ? max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0) : 0.0;
	c += sun_glow * glow_amount * (pow(d, 6.0) * 0.28 + pow(d, 60.0) * 0.45);
	if (y > 0.01) {
		vec2 p = EYEDIR.xz / (y + 0.18) * 0.085;
		float k = smoothstep(0.60 - cloud * 0.32, 0.80 - cloud * 0.10, cloud_layer(p)) * smoothstep(0.01, 0.22, y);
		vec3 lit = mix(horizon * 1.08, vec3(1.0, 0.98, 0.95), 0.45) * mix(1.0, 0.10, night);
		c = mix(c, mix(lit, lit * 0.62, smoothstep(0.35, 1.0, cloud)), k * (0.50 + 0.45 * cloud));
		if (!AT_CUBEMAP_PASS) {
			c += LIGHT0_COLOR * smoothstep(0.99955, 0.99975, d) * (1.0 - k) * 6.0 * (1.0 - night * 0.75);
			vec2 sp = floor(EYEDIR.xz / (y + 0.4) * 230.0);
			float st = fract(sin(dot(sp, vec2(12.9898, 78.233))) * 43758.5453);
			c += vec3(smoothstep(0.9975, 1.0, st)) * night * (1.0 - k) * smoothstep(0.1, 0.5, y) * 0.8;
		}
	}
	COLOR = c;
}
