// Creosoted timber sleepers (MultiMesh). Object space: x across the sleeper
// (+-0.1), y up (0..0.14), z along it (+-1.05). Grain and drying checks run
// along z, end faces show growth rings and radial splits; the rail seats are
// oily and black, the open top weathers to a dusty grey-brown; patchy snow.
// Instance colour: rgb = creosote tone, a = random seed.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D micro_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crack_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 wood_a : source_color = vec3(0.17, 0.12, 0.085);
uniform vec3 wood_b : source_color = vec3(0.055, 0.042, 0.034);
uniform vec3 weathered : source_color = vec3(0.3, 0.27, 0.24);
uniform vec3 dust : source_color = vec3(0.2, 0.11, 0.06);
uniform float rail_z = 0.5335;
uniform float snow_threshold = 0.62;
uniform float snow_patchiness = 0.4;

varying vec3 v_opos;
varying vec3 v_onrm;
varying vec3 v_wpos;
varying vec3 v_wnrm;

void vertex() {
	v_opos = VERTEX;
	v_onrm = NORMAL;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 o = v_opos;
	vec3 n = normalize(v_onrm);
	float seed = COLOR.a * 31.7;
	vec3 tone = COLOR.rgb;
	bool end_face = abs(n.z) > 0.7;
	bool top = n.y > 0.5;
	// coordinate across the grain on this face
	float across = top ? o.x : o.y;
	vec2 guv = vec2(across * 5.5 + seed, o.z * 0.2 + seed * 0.37);
	float grain = texture(detail_tex, guv).r;
	float fine = texture(micro_tex, vec2(across * 22.0 + seed, o.z * 0.9)).r;
	float h = 0.0;
	vec3 base = mix(wood_b, wood_a, smoothstep(0.3, 0.75, grain * 0.65 + fine * 0.35));
	// drying checks: long, thin splits along the grain
	float ck = texture(crack_tex, vec2(across * 1.6 + seed * 0.21, o.z * 0.11)).r;
	float check_mask = smoothstep(0.35, 0.6, texture(detail_tex, vec2(seed * 0.05 + across * 0.5, o.z * 0.35)).r);
	float check = (1.0 - smoothstep(0.0, 0.03, ck)) * check_mask;
	if (end_face) {
		// end grain: growth rings about a heart below the sawn face, radial splits
		vec2 c = vec2(o.x - 0.03 * sin(seed), o.y + 0.09);
		float r = length(c);
		float ring = fract(r * 48.0 + texture(detail_tex, o.xy * 2.0 + seed).r * 1.5);
		base = mix(wood_b * 0.8, wood_a * 1.1, smoothstep(0.2, 0.7, ring));
		float ang = atan(c.y, c.x);
		float rs = texture(crack_tex, vec2(ang * 1.2 + seed, r * 1.5)).r;
		check = (1.0 - smoothstep(0.0, 0.04, rs)) * 0.8;
		h += ring * 0.3;
	}
	base *= tone;
	h += grain * 0.6 + fine * 0.4 - check * 2.0;
	base = mix(base, vec3(0.012, 0.01, 0.009), check * 0.85);

	// open top weathers to a dusty grey, the rail seats stay oily and black
	float seat_d = abs(abs(o.z) - rail_z);
	float seat = 1.0 - smoothstep(0.1, 0.26, seat_d);
	float wn = texture(detail_tex, vec2(o.x * 2.0 + seed, o.z * 0.6)).r;
	float weather = (top ? 0.3 : 0.12) * smoothstep(0.35, 0.75, wn) * (1.0 - seat);
	base = mix(base, weathered * (0.8 + 0.3 * fine), weather);
	// brake dust: rusty brown film thickest between the rails
	float four_foot = 1.0 - smoothstep(rail_z - 0.05, rail_z + 0.2, abs(o.z));
	base = mix(base, dust * (0.7 + 0.5 * wn), (0.18 + 0.3 * four_foot) * float(top) * smoothstep(0.3, 0.7, fine + wn * 0.4));
	base = mix(base, vec3(0.02, 0.017, 0.015), seat * 0.65);
	float rough = mix(0.88, 0.5, seat) - 0.08 * fine;
	// arris wear: the chamfers catch a little light
	float arris = smoothstep(0.3, 0.6, n.y) * (1.0 - step(0.9, n.y));
	base *= 1.0 + arris * 0.25;

	// ---- snow ----
	vec2 sp = v_wpos.xz;
	float f1 = texture(detail_tex, sp * 0.045 + vec2(0.31, 0.77)).r;
	float f2 = texture(detail_tex, sp * 0.17 + vec2(0.53, 0.11)).r;
	float f3 = texture(micro_tex, sp * 0.6 + v_wpos.y * 0.3).r;
	float fbm = f1 * 0.58 + f2 * 0.36 + f3 * 0.06;
	float upness = v_wnrm.y + (f2 - 0.5) * 0.2;
	float up_mask = smoothstep(snow_threshold - 0.07, snow_threshold + 0.07, upness);
	float cover = fbm - snow_patchiness - seat * 0.12;
	float s_thin = smoothstep(-0.03, 0.04, cover) * up_mask;
	float s_full = smoothstep(0.04, 0.14, cover) * up_mask;
	// wetness from melt
	float wet = clamp(0.35 + 0.4 * f1, 0.0, 1.0) * (1.0 - s_thin);
	base *= mix(1.0, 0.62, wet);
	rough = mix(rough, 0.35, wet * 0.8);
	vec3 col = mix(base, mix(base, vec3(0.6, 0.64, 0.7), 0.5), s_thin);
	col = mix(col, vec3(0.86, 0.89, 0.95) * (0.9 + 0.1 * f2), s_full);
	rough = mix(rough, 0.25, s_thin * (1.0 - s_full));
	rough = mix(rough, 0.85, s_full);

	// bump from the grain height (screen-space derivatives), faded with distance
	float fade = 1.0 - smoothstep(6.0, 16.0, length(VERTEX));
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	float bump = 0.0025 * fade * (1.0 - s_full);
	NORMAL = normalize(abs(det) * NORMAL - grad * bump);

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.4;
	AO = 1.0 - check * 0.6 * (1.0 - s_full);
	AO_LIGHT_AFFECT = 0.4;
}
