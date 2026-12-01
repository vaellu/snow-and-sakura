// Blue-hour sky: deep indigo zenith, lavender mid sky, a band of warm
// afterglow hugging the horizon towards the (just set) sun, faint cirrus lit
// pink from below, a crescent moon and the first stars.
shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.035, 0.055, 0.16);
uniform vec3 mid_color : source_color = vec3(0.16, 0.19, 0.38);
uniform vec3 horizon_cool : source_color = vec3(0.42, 0.42, 0.6);
uniform vec3 horizon_warm : source_color = vec3(1.0, 0.56, 0.38);
uniform vec3 ground_color : source_color = vec3(0.05, 0.06, 0.09);
uniform float sky_energy = 1.0;
uniform float glow_energy = 1.6;
uniform vec3 moon_dir = vec3(0.45, 0.42, 0.79);
uniform float cloud_amount = 0.42;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
// smooth gradient noise (quintic fade, sin-free hash) and an fbm whose
// octaves are rotated, so no lattice-aligned facets show up in the cirrus
vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy) * 2.0 - 1.0;
}
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(hash22(i), f);
	float b = dot(hash22(i + vec2(1, 0)), f - vec2(1, 0));
	float c = dot(hash22(i + vec2(0, 1)), f - vec2(0, 1));
	float d = dot(hash22(i + vec2(1, 1)), f - vec2(1, 1));
	return 0.5 + 0.7 * mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = rot * p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 sun = normalize(LIGHT0_DIRECTION);
	float h = d.y;
	vec2 dh = normalize(d.xz + vec2(1e-5));
	vec2 sh = normalize(sun.xz + vec2(1e-5));
	float toward = clamp(dot(dh, sh) * 0.5 + 0.5, 0.0, 1.0);

	vec3 horizon = mix(horizon_cool, horizon_warm, pow(toward, 3.0));
	float hpos = max(h, 0.0);
	vec3 col = mix(horizon, mid_color, smoothstep(0.0, 0.22 + 0.1 * toward, hpos));
	col = mix(col, zenith_color, smoothstep(0.18, 0.85, hpos));
	// afterglow
	float glow = pow(toward, 6.0) * exp(-hpos * 9.0);
	col += horizon_warm * glow * glow_energy * 0.6;
	// Belt of Venus (pink band opposite the sun)
	float bh = (hpos - 0.12) / 0.08;
	float belt = pow(1.0 - toward, 3.0) * exp(-bh * bh);
	col += vec3(0.55, 0.35, 0.45) * belt * 0.35;

	if (h > 0.0) {
		// cirrus streaks
		vec2 cp = d.xz / (h + 0.35) * 1.1;   // gentler stretch toward the horizon
		vec2 warp = vec2(fbm(cp * 0.7 + 3.0), fbm(cp * 0.7 + 7.0)) - 0.5;
		float c = fbm(cp * vec2(0.8, 1.5) + warp * 1.2 + vec2(TIME * 0.002, 0.0));
		c = smoothstep(1.0 - cloud_amount, 1.0, c) * smoothstep(0.0, 0.08, h) * (1.0 - smoothstep(0.5, 0.9, h));
		vec3 ccol = mix(vec3(0.25, 0.25, 0.38), vec3(1.0, 0.6, 0.55), pow(toward, 2.0) * 0.8 + 0.1);
		col = mix(col, ccol * (0.6 + glow_energy * 0.35), c * 0.65);
		// stars
		vec2 sp = d.xz / (h + 0.6) * 260.0;
		float st = step(0.9975, hash(floor(sp))) * smoothstep(0.25, 0.7, h) * (1.0 - c);
		// stars and moon are drawn only in the visible sky, not in the
		// radiance cubemap: otherwise glossy glass reflects them as glowing balls
		if (!AT_CUBEMAP_PASS) {
			col += vec3(0.8, 0.85, 1.0) * st * 0.6;
		}
		// crescent moon
		vec3 md = normalize(moon_dir);
		float mdot = dot(d, md);
		float disc = smoothstep(0.99985, 0.99992, mdot);
		vec3 off = normalize(md + vec3(0.012, 0.004, -0.004));
		float shadow = smoothstep(0.99985, 0.99992, dot(d, off));
		if (!AT_CUBEMAP_PASS) {
			col += vec3(1.0, 0.95, 0.85) * disc * (1.0 - shadow) * 6.0;
			col += vec3(0.5, 0.55, 0.75) * pow(max(mdot, 0.0), 900.0) * 0.25;
		}
	} else {
		col = mix(horizon * 0.6, ground_color, smoothstep(0.0, -0.15, h));
	}
	COLOR = max(col, vec3(0.0)) * sky_energy;
}
