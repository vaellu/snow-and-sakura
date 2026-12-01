// Wet melting-snow asphalt for the main road, including the level-crossing deck.
// World-space: road runs along Z, |x| < road_half. Track centreline passes the
// origin with normal `track_n` (xz).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D micro_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crack_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float crosswalk_z = 11.39;
uniform vec2 track_n = vec2(-0.2588, 0.9659);
uniform vec2 track_d = vec2(0.9659, 0.2588);
uniform float road_half = 4.0;
uniform float crossing_half = 5.0;
uniform float track_c = 1.9;
uniform float gauge = 1.067;
uniform float puddle_amount = 0.5;

varying vec3 v_wpos;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float band(float x, float c, float hw, float aa) {
	return 1.0 - smoothstep(hw, hw + aa, abs(x - c));
}

void fragment() {
	vec2 xz = v_wpos.xz;
	float x = xz.x;
	float z = xz.y;
	float ax = abs(x);
	float s = dot(xz, track_n);
	float t = dot(xz, track_d);
	float abs_s = abs(s);

	float d_mid = texture(detail_tex, xz * 0.31).r;
	float d_fine = texture(detail_tex, xz * 2.7 + 0.13).r;
	float d_big = texture(detail_tex, xz * 0.043 + 0.71).r;
	float d_spk = texture(detail_tex, xz * 9.0).r;

	vec3 col = vec3(0.072, 0.072, 0.078) * (0.7 + 0.6 * d_fine) * (0.8 + 0.35 * d_big);
	col += vec3(0.05) * smoothstep(0.75, 0.9, d_spk); // light aggregate
	float m1 = texture(micro_tex, xz * 3.7).r;
	float m2 = texture(micro_tex, xz * 11.0 + 0.37).r;
	col *= 0.82 + 0.25 * m1;
	col += vec3(0.06, 0.058, 0.055) * smoothstep(0.8, 0.92, m2);      // quartz chips
	col *= 1.0 - 0.35 * (1.0 - smoothstep(0.06, 0.16, m2));          // pores
	// hairline cracks + sealed repair seams
	float cv = texture(crack_tex, xz * 0.09).r;
	float crack = (1.0 - smoothstep(0.0, 0.03, cv)) * smoothstep(0.45, 0.62, d_big);
	float seal = (1.0 - smoothstep(0.0, 0.05, texture(crack_tex, xz * 0.035 + 0.3).r)) * smoothstep(0.6, 0.7, d_mid);
	col = mix(col, vec3(0.025), crack * 0.85);
	col = mix(col, vec3(0.03, 0.03, 0.033), seal * 0.7);
	float rough = 0.82;
	vec3 tn = texture(normal_tex, xz * 1.3).xyz * 2.0 - 1.0;
	vec3 wn = normalize(vec3(tn.x * 0.35, 1.0, tn.y * 0.35));

	float deck = 1.0 - smoothstep(crossing_half - 0.02, crossing_half, abs_s);

	// ---------- Road markings ----------
	float paint = 0.0;
	paint = max(paint, band(ax, road_half - 0.35, 0.075, 0.01));
	float dash = step(fract(z / 9.0), 0.55);
	paint = max(paint, band(x, 0.0, 0.075, 0.01) * dash);
	// stop lines before the crossing, per lane (left-hand traffic)
	paint = max(paint, band(z, 9.2, 0.22, 0.01) * step(x, -0.2) * step(-road_half + 0.4, x));
	paint = max(paint, band(z, -9.2, 0.22, 0.01) * step(0.2, x) * step(x, road_half - 0.4));
	// zebra pedestrian approach marks near the deck edge
	float zebra = step(0.5, fract(x / 0.9)) * band(abs_s, crossing_half + 0.9, 0.35, 0.01);
	paint = max(paint, zebra * 0.0);
	// zebra crosswalks linking the alleys on either side of the road
	float zc = abs(abs(z) - crosswalk_z);
	paint = max(paint, step(zc, 1.5) * step(0.5, fract(x / 0.9 + 0.25)) * step(ax, road_half - 0.45));
	paint *= smoothstep(0.2, 0.55, d_mid + 0.3 * d_fine);
	paint *= 1.0 - crack;
	paint *= 1.0 - deck;
	col = mix(col, vec3(0.78, 0.78, 0.74), paint);
	rough = mix(rough, 0.6, paint);

	// ---------- Level-crossing deck ----------
	if (deck > 0.0) {
		vec3 dcol = vec3(0.11, 0.11, 0.115) * (0.8 + 0.4 * d_fine);
		float seam_t = fract(t / 1.0);
		float seam = 1.0 - smoothstep(0.0, 0.015, min(seam_t, 1.0 - seam_t));
		dcol *= 1.0 - seam * 0.6;
		// grooved rubber texture
		dcol *= 0.9 + 0.1 * sin(s * 60.0);
		// flangeway gaps on the inner side of every rail
		float gap = 0.0;
		for (int i = 0; i < 2; i++) {
			float c = (i == 0) ? -track_c : track_c;
			float r0 = c - gauge * 0.5;
			float r1 = c + gauge * 0.5;
			gap = max(gap, band(s, r0 + 0.065, 0.035, 0.005));
			gap = max(gap, band(s, r1 - 0.065, 0.035, 0.005));
		}
		// panels between rails are concrete, outer panels rubber
		float inner = 0.0;
		inner = max(inner, band(s, -track_c, gauge * 0.5 - 0.1, 0.01));
		inner = max(inner, band(s, track_c, gauge * 0.5 - 0.1, 0.01));
		dcol = mix(dcol, vec3(0.2, 0.2, 0.2) * (0.8 + 0.4 * d_mid), inner * 0.7);
		dcol = mix(dcol, vec3(0.005), gap);
		col = mix(col, dcol, deck);
		rough = mix(rough, 0.7, deck);
	}

	// ---------- Water, slush ----------
	float edge = smoothstep(road_half - 1.3, road_half - 0.05, ax);
	float r1 = (ax - 1.15) / 0.32;
	float r2 = (ax - 2.85) / 0.32;
	float rut = exp(-r1 * r1) + exp(-r2 * r2);
	float pn = texture(detail_tex, xz * 0.085 + vec2(3.1, 1.7)).r;
	float pn2 = texture(detail_tex, xz * 0.4 + vec2(1.1, 5.7)).r;
	float puddle_v = pn * 0.85 + edge * 0.34 + rut * 0.16 + (pn2 - 0.5) * 0.15 - deck * 0.25 + (puddle_amount - 0.5) * 0.2;
	float puddle = smoothstep(0.66, 0.71, puddle_v);
	float damp = smoothstep(0.4, 0.75, puddle_v);

	float slush_n = texture(detail_tex, xz * vec2(1.6, 0.7) + vec2(7.0, 2.0)).r;
	float slush_edge = smoothstep(0.62, 0.8, edge * 0.85 + slush_n * 0.45);
	float lane_mid = 1.0 - smoothstep(0.15, 0.6, abs(ax - 2.0));
	float slush_mid = smoothstep(0.78, 0.9, lane_mid * 0.45 + slush_n * 0.6) * 0.7;
	float slush_center = smoothstep(0.78, 0.9, (1.0 - smoothstep(0.2, 0.6, ax)) * 0.45 + slush_n * 0.6) * 0.6;
	float slush = max(max(slush_edge, slush_mid * 0.35), slush_center * 0.35) * (1.0 - puddle) * (1.0 - deck * 0.7);

	col *= mix(1.0, 0.55, damp);
	rough = mix(rough, 0.42, damp);

	vec3 slush_col = vec3(0.36, 0.38, 0.42) * (0.65 + 0.45 * slush_n);
	slush_col = mix(slush_col, vec3(0.82, 0.85, 0.9), smoothstep(0.85, 1.0, edge * slush_n * 1.6));
	col = mix(col, slush_col, slush);
	rough = mix(rough, 0.38, slush);
	wn = normalize(mix(wn, vec3((slush_n - 0.5) * 0.4, 1.0, (pn2 - 0.5) * 0.4), slush));

	// standing water: near-mirror with slow ripples + floating petals
	vec2 rip_uv = xz * 0.9 + vec2(TIME * 0.013, TIME * 0.009);
	vec3 rip = texture(normal_tex, rip_uv).xyz * 2.0 - 1.0;
	vec3 rip2 = texture(normal_tex, xz * 2.1 - vec2(TIME * 0.02, -TIME * 0.011)).xyz * 2.0 - 1.0;
	vec3 water_n = normalize(vec3((rip.x + rip2.x) * 0.025, 1.0, (rip.y + rip2.y) * 0.025));
	col = mix(col, col * 0.25, puddle);
	rough = mix(rough, 0.015, puddle);
	wn = normalize(mix(wn, water_n, puddle));
	float petal_n = texture(detail_tex, xz * 3.3 + vec2(9.0, 4.0)).r;
	float petals = smoothstep(0.86, 0.9, petal_n) * smoothstep(0.3, 0.9, puddle + damp * 0.2) * step(0.5, texture(detail_tex, xz * 0.21).r);
	col = mix(col, vec3(0.92, 0.62, 0.68), petals);
	rough = mix(rough, 0.45, petals);

	// tyre-polished wheel paths: a touch darker and smoother
	col *= 1.0 - rut * 0.08 * (1.0 - deck);
	rough = mix(rough, rough * 0.82, clamp(rut, 0.0, 1.0) * (1.0 - puddle));
	// oil drips down the lane centres
	float oil = smoothstep(0.7, 0.78, texture(detail_tex, xz * vec2(0.9, 0.35) + 13.0).r) * lane_mid * (1.0 - deck);
	col = mix(col, col * 0.55, oil * 0.6);
	rough = mix(rough, 0.25, oil * 0.5);
	float metal = 0.0;
	// manhole covers in the lane centres and slot grates at the kerbs
	for (int k = 0; k < 4; k++) {
		vec2 mc = vec2((k % 2 == 0) ? -2.0 : 2.0, (k < 2) ? 21.0 : -38.0 + float(k) * 3.0);
		float md = length(xz - mc);
		if (md < 0.33) {
			float ang = atan(xz.y - mc.y, xz.x - mc.x);
			float ring = step(0.29, md);
			float pat = step(0.5, fract(md * 18.0)) * 0.5 + step(0.5, fract(ang * 6.0 / 3.14159)) * 0.5;
			col = mix(vec3(0.06, 0.06, 0.065), vec3(0.13, 0.13, 0.14), pat * (1.0 - ring)) * (0.8 + 0.4 * d_mid);
			col = mix(col, vec3(0.03), ring * 0.7);
			rough = mix(0.45, 0.6, ring);
			metal = 0.7 * (1.0 - ring);
			wn = normalize(vec3(0.0, 1.0, 0.0) + vec3(cos(ang), 0.0, sin(ang)) * (pat - 0.5) * 0.08);
			puddle = 0.0;
		}
	}
	float gz = mod(z + 4.0, 15.0) - 7.5;
	vec2 gq = vec2(ax - (road_half - 0.28), gz);
	if (abs(gq.x) < 0.2 && abs(gq.y) < 0.4 && deck < 0.5) {
		float slot = step(0.5, fract(gq.y * 12.0)) * step(abs(gq.x), 0.15);
		col = mix(vec3(0.09, 0.09, 0.1), vec3(0.01), slot);
		rough = 0.5;
		metal = 0.6 * (1.0 - slot);
		wn = vec3(0.0, 1.0, 0.0);
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = mix(0.5, 0.6, puddle);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
