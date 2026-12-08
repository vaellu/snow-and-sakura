// Track ballast: two octaves of procedural Voronoi stones (per-stone tone,
// domed relief, dark crevices), vertex-colour tint for the rust staining
// under the rails, snow that settles between the stones first, melt wetness.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D micro_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 stone_a : source_color = vec3(0.52, 0.5, 0.47);
uniform vec3 stone_b : source_color = vec3(0.2, 0.19, 0.18);
uniform float stone_size = 0.042;
uniform float snow_threshold = 0.55;
uniform float snow_patchiness = 0.5;
uniform float wetness = 0.45;

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_opos;

float hash21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
vec2 hash22(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.103, 0.0973)); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.xx + p3.yz) * p3.zy); }
float hash31(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }

// x: distance to the nearest stone edge (F2 - F1), y: stone id hash, zw: offset from its centre
vec4 stones(vec2 p) {
	vec2 ip = floor(p);
	vec2 fp = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	vec2 id = vec2(0.0);
	vec2 off = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 c = g + 0.1 + 0.8 * hash22(ip + g);
			vec2 d = c - fp;
			float l = dot(d, d);
			if (l < f1) {
				f2 = f1;
				f1 = l;
				id = ip + g;
				off = -d;
			} else if (l < f2) {
				f2 = l;
			}
		}
	}
	return vec4(sqrt(f2) - sqrt(f1), hash21(id), off);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_opos = VERTEX;
}

void fragment() {
	// stones live in the object (rail) frame so the bed never swims
	vec2 q = vec2(v_opos.x, v_opos.z + v_opos.y * 0.6);
	// warp the cell lattice so the stones never line up like cobbles
	q += (vec2(texture(detail_tex, q * 0.9).r, texture(detail_tex, q * 0.9 + 0.5).r) - 0.5) * stone_size * 1.6;
	float px = length(fwidth(q / stone_size));
	float detail = 1.0 - smoothstep(0.25, 0.7, px);        // fades stones out where they'd alias
	vec4 s1 = stones(q / stone_size);
	vec4 s2 = stones(q / (stone_size * 0.5) + 17.3);
	// crushed rock: every stone is a tilted facet with a sharp, dark crevice
	vec2 t1 = hash22(vec2(s1.y * 91.0, s1.y * 17.0)) - 0.5;
	vec2 t2 = hash22(vec2(s2.y * 53.0, s2.y * 29.0)) - 0.5;
	float e1 = smoothstep(0.0, 0.1, s1.x);
	float e2 = smoothstep(0.0, 0.14, s2.x);
	float h1 = e1 * (0.75 + dot(s1.zw, t1) * 1.4);
	float h2 = e2 * (0.4 + dot(s2.zw, t2) * 1.2);
	float big = step(0.12, s1.x) * step(0.3, fract(s1.y * 7.31) + 0.25);
	float h = mix(h2 * 0.6, h1, big);
	float sid = mix(s2.y, s1.y, big);
	float sid2 = fract(sid * 13.7);
	vec3 tone = mix(stone_b, stone_a, pow(sid, 0.8));
	tone *= mix(vec3(1.0), vec3(1.1, 0.97, 0.86), step(0.72, sid2));      // some warm granite
	tone *= mix(vec3(1.0), vec3(0.86, 0.93, 1.05), step(sid2, 0.22));     // some blue-grey basalt
	tone *= 0.75 + 0.5 * clamp(dot(mix(s2.zw, s1.zw, big), mix(t2, t1, big)) + 0.5, 0.0, 1.0);
	float grain = texture(micro_tex, q * 3.0).r;
	tone *= 0.82 + 0.36 * grain;
	float far_tone = texture(detail_tex, q * 0.35).r;
	vec3 avg = mix(stone_b, stone_a, 0.5 + 0.3 * (far_tone - 0.5)) * 0.82;
	float crev = mix(e2, e1, big);
	vec3 base = mix(avg, tone * (0.25 + 0.75 * crev), detail);
	base *= COLOR.rgb;
	float ao = mix(0.85, 0.3 + 0.7 * crev, detail);

	// ---------- Snow (same model as surface.gdshader) ----------
	vec2 sp = v_wpos.xz;
	float f1 = texture(detail_tex, sp * 0.045 + vec2(0.31, 0.77)).r;
	float f2 = texture(detail_tex, sp * 0.17 + vec2(0.53, 0.11)).r;
	float f3 = texture(micro_tex, sp * 0.6 + v_wpos.y * 0.3).r;
	float fbm = f1 * 0.52 + f2 * 0.3 + f3 * 0.18;
	float sn_hi = texture(detail_tex, sp * 0.9 + v_wpos.y * 0.3).r;
	// snow lodges between the stones before it covers their tops
	float snow_bias = (0.5 - crev) * 0.16 * detail * smoothstep(0.35, 0.65, f2);
	float upness = v_wnrm.y + (sn_hi - 0.5) * 0.3 + snow_bias;
	float up_mask = smoothstep(snow_threshold - 0.07, snow_threshold + 0.07, upness);
	float cover_v = fbm + snow_bias - snow_patchiness;
	float s_thin = smoothstep(-0.05, 0.03, cover_v) * up_mask;
	float s_full = smoothstep(0.02, 0.2, cover_v) * up_mask;
	float wet = clamp(wetness * 0.8 * (0.6 + 0.6 * f1), 0.0, 1.0) * (1.0 - s_thin);
	base *= mix(1.0, 0.55, wet);
	float rough = mix(0.88 - 0.1 * crev, 0.3, wet * 0.8);
	vec3 snow_col = vec3(0.88, 0.91, 0.97) * (0.9 + 0.1 * sn_hi);
	vec3 col = mix(base, mix(base, vec3(0.6, 0.64, 0.7), 0.55), s_thin);
	col = mix(col, snow_col, s_full);
	rough = mix(rough, 0.2, s_thin * (1.0 - s_full));
	rough = mix(rough, 0.85, s_full);
	vec3 gp = v_wpos * 220.0;
	float gr = length(fract(gp) - 0.5);
	float glint = step(0.9975, hash31(floor(gp) + floor(VIEW * 7.0) * 17.0)) * (1.0 - smoothstep(0.15, 0.35, gr)) * s_full;

	// domed stones: bump the normal with the stone height
	float hb = h * detail * (1.0 - s_full * 0.8);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(hb) * r1 + dFdy(hb) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad * stone_size * 0.5);

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.5;
	AO = mix(ao, 1.0, s_full * 0.7);
	AO_LIGHT_AFFECT = 0.45;
	SSS_STRENGTH = s_full * 0.25;
	EMISSION = vec3(0.75, 0.82, 1.0) * glint * 0.6;
}
