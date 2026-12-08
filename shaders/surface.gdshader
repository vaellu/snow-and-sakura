// Master PBR surface for architecture, pavements & props.
// * Object-space triplanar detail + macro/micro normal maps (no UV authoring)
// * Procedural patterns (wood boards with directional grain, clapboard,
//   kawara tiles, slabs, ishidatami pavers, ribbed metal, gravel)
// * Hairline cracks, aggregate grain, tenji tactile paving
// * World-space dual-layer snow: dot(N, UP) x multi-octave organic coverage
//   mask, soft-feathered into a translucent slush film and a wet, glossy rim
//   (roughness ~0.18), thick granular snow (roughness ~0.85, sparkle, SSS)
//   that piles up along kerbs and walls; damp baseboards and wet undersides.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 albedo : source_color = vec3(0.6);
uniform vec3 albedo_b : source_color = vec3(0.45);
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform int pattern = 0;
uniform float pattern_size = 0.2;
uniform float tex_scale = 0.5;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D micro_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D micro_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crack_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_strength = 0.5;
uniform float micro_normal_strength = 0.25;
uniform float micro_scale = 6.0;
uniform float detail_contrast : hint_range(0.0, 1.0) = 0.6;
uniform float grain_amount : hint_range(0.0, 1.0) = 0.0;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.0;
uniform float snow_amount : hint_range(0.0, 1.0) = 1.0;
uniform float snow_threshold = 0.55;
uniform float snow_patchiness : hint_range(0.0, 1.0) = 0.0;
// edge accumulation: 0 none, 1 = distance |world x| (main-road sidewalks),
// 2 = distance |rail s| (alleys parallel to the tracks)
uniform int snow_edge_mode = 0;
uniform vec2 snow_edges = vec2(4.15, 6.4);
uniform vec2 track_n2 = vec2(-0.2588, 0.9659);
uniform float tenji = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.4;
uniform float grime : hint_range(0.0, 1.0) = 0.3;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform float vertex_color_amount : hint_range(0.0, 1.0) = 1.0;
// parallax offset depth (metres) for tiles, ribs, pavers, board grooves
uniform float parallax_depth = 0.0;
// extra surface detail switches (0 = off)
uniform float knots = 0.0;          // wood knots + nail heads on boards
uniform float formwork = 0.0;       // cast-concrete panel seams and tie holes
uniform float wall_cracks = 0.0;    // hairline cracks + rain staining on walls
uniform float rust = 0.0;           // rust blooms and streaks on metal
uniform float moss = 0.0;           // moss / lichen in joints and troughs
uniform float covers = 0.0;         // cast-iron utility lids in the sidewalk
uniform float closeup = 0.3;        // extra fine grain within ~8 m of the camera
uniform float charred = 0.0;        // yakisugi: charred cedar with alligator cracking
// enterable interior (izakaya "Sakuraya"): its node's world origin and the
// object-space room rectangle (x0, z0, x1, z1) kept free of street snow/salt
// Indoor exclusion, set per mesh instance by builders with an interior (the
// izakaya): object-space xz rect (x0, z0, x1, z1) and ceiling height. A zero
// rect (the default) disables it.
instance uniform vec4 indoor_rect = vec4(0.0);
instance uniform float indoor_ceiling = 0.0;

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_opos;
varying vec3 v_onrm;

float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float hash31(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }

vec3 tri_w(vec3 n) { vec3 w = n * n; w *= w; return w / (w.x + w.y + w.z + 1e-5); }

float tri_sample(sampler2D t, vec3 p, vec3 w) {
	if (w.y > 0.9) { return texture(t, p.xz).r; }
	if (w.x > 0.9) { return texture(t, p.zy).r; }
	if (w.z > 0.9) { return texture(t, p.xy).r; }
	return texture(t, p.zy).r * w.x + texture(t, p.xz).r * w.y + texture(t, p.xy).r * w.z;
}

vec3 tri_normal(sampler2D t, vec3 p, vec3 n, vec3 w, float s) {
	if (w.y > 0.9) {
		vec3 ty = texture(t, p.xz).xyz * 2.0 - 1.0;
		return normalize(vec3(n.x + ty.x * s, n.y, n.z + ty.y * s));
	}
	if (w.x > 0.9) {
		vec3 tx = texture(t, p.zy).xyz * 2.0 - 1.0;
		return normalize(vec3(n.x, n.y + tx.y * s, n.z + tx.x * s));
	}
	if (w.z > 0.9) {
		vec3 tz = texture(t, p.xy).xyz * 2.0 - 1.0;
		return normalize(vec3(n.x + tz.x * s, n.y + tz.y * s, n.z));
	}
	vec3 tx = texture(t, p.zy).xyz * 2.0 - 1.0;
	vec3 ty = texture(t, p.xz).xyz * 2.0 - 1.0;
	vec3 tz = texture(t, p.xy).xyz * 2.0 - 1.0;
	vec3 nx = vec3(n.x, n.y + tx.y * s, n.z + tx.x * s);
	vec3 ny = vec3(n.x + ty.x * s, n.y, n.z + ty.y * s);
	vec3 nz = vec3(n.x + tz.x * s, n.y + tz.y * s, n.z);
	return normalize(nx * w.x + ny * w.y + nz * w.z);
}

// height (0 = deepest groove, 1 = top surface) of the procedural pattern
float pattern_height(vec3 o, vec3 n, float d) {
	bool vf = abs(n.y) < 0.5;
	float hc = abs(n.x) > abs(n.z) ? o.z : o.x;
	if (pattern == 3) {
		float f = fract(o.x / pattern_size);
		float course = fract(abs(o.z) / (pattern_size * 0.9));
		return (0.5 + 0.5 * sin(f * 6.28318)) * (0.6 + 0.4 * smoothstep(0.0, 0.2, course));
	}
	if (pattern == 4) {
		vec2 c = (vf ? vec2(hc, o.y) : o.xz) / pattern_size;
		vec2 f = fract(c);
		return smoothstep(0.0, 0.05, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y))) * (0.85 + 0.15 * d);
	}
	if (pattern == 5) {
		float row = floor(o.z / pattern_size);
		float x = o.x / (pattern_size * 1.6) + hash11(row) * 7.0;
		vec2 f = vec2(fract(x), fract(o.z / pattern_size));
		float line = min(min(f.x, 1.0 - f.x) * 1.6, min(f.y, 1.0 - f.y));
		return smoothstep(0.0, 0.1, line) * (0.8 + 0.2 * d);
	}
	if (pattern == 1) {
		float f = fract((vf ? hc : o.x) / pattern_size);
		return smoothstep(0.0, 0.06, f) * smoothstep(1.0, 0.94, f);
	}
	if (pattern == 2) {
		return smoothstep(0.0, 0.25, fract(o.y / pattern_size));
	}
	return d;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_opos = VERTEX;
	v_onrm = NORMAL;
}

void fragment() {
	vec3 n = normalize(v_onrm + vec3(0.0, 1e-5, 0.0));
	vec3 w = tri_w(n);
	vec3 op = v_opos;
	float par_h = 1.0;
	if (parallax_depth > 0.0) {
		// one-step parallax offset along the dominant projection plane
		vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec3 vo = normalize(transpose(mat3(MODEL_MATRIX)) * vw);
		float d0 = tri_sample(detail_tex, v_opos * tex_scale, w);
		par_h = pattern_height(v_opos, n, d0);
		vec3 shift;
		if (w.y >= w.x && w.y >= w.z) {
			shift = vec3(vo.x, 0.0, vo.z) / max(abs(vo.y), 0.3);
		} else if (w.x >= w.z) {
			shift = vec3(0.0, vo.y, vo.z) / max(abs(vo.x), 0.3);
		} else {
			shift = vec3(vo.x, vo.y, 0.0) / max(abs(vo.z), 0.3);
		}
		op = v_opos - shift * (1.0 - par_h) * parallax_depth;
		par_h = pattern_height(op, n, d0);
	}
	vec3 p = op * tex_scale;
	float d = tri_sample(detail_tex, p, w);
	float lo = 0.5 - detail_contrast * 0.5;
	float hi = 0.5 + detail_contrast * 0.5 + 0.001;
	vec3 base = mix(albedo_b, albedo, smoothstep(lo, hi, d));
	float rough = roughness;
	float ao = 1.0;
	float snow_bias = 0.0;
	float porosity = 1.0;
	vec3 onrm = tri_normal(normal_tex, p, n, w, normal_strength);
	// micro relief (stucco, concrete pores, tile glaze ripple)
	onrm = tri_normal(micro_normal_tex, op * micro_scale, onrm, w, micro_normal_strength);

	float hcoord = abs(n.x) > abs(n.z) ? op.z : op.x;
	vec3 haxis = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	bool vertical_face = abs(n.y) < 0.5;
	float metal_v = metallic;
	// close-up micro detail, faded out with distance (no far-field shimmer)
	float vdist = length(VERTEX);
	float near_f = closeup * (1.0 - smoothstep(4.5, 8.5, vdist));
	if (near_f > 0.001) {
		onrm = tri_normal(micro_normal_tex, op * micro_scale * 3.3 + 0.17, onrm, w, near_f * 0.8);
		float cmi = tri_sample(micro_tex, op * micro_scale * 3.1 + 0.4, w);
		base *= 1.0 + (cmi - 0.5) * 0.22 * near_f;
	}

	if (pattern == 1) {
		// vertical boards with directional grain (normal follows the grain)
		float c = vertical_face ? hcoord : op.x;
		float id = floor(c / pattern_size);
		float f = fract(c / pattern_size);
		vec2 guv = vec2(c * 2.5 + hash11(id) * 17.0, op.y * 0.12 + op.z * 0.12);
		float grain = texture(detail_tex, guv).r;
		float grain_dx = texture(detail_tex, guv + vec2(0.004, 0.0)).r - grain;
		float rings = texture(micro_tex, vec2(c * 3.0 + id * 3.1, op.y * 0.05)).r;
		base = mix(albedo_b, albedo, grain) * (0.8 + 0.4 * hash11(id + 0.5));
		if (charred > 0.0) {
			// alligator-cracked char: deep black fissures, silvery sheen on the scales
			float al = texture(crack_tex, vec2(c * 5.0 + id * 0.37, op.y * 1.4)).r;
			float scale = smoothstep(0.0, 0.09, al);
			base = mix(base * 0.25, base * (1.1 + 0.6 * grain), scale) * mix(1.0, 1.0, charred);
			rough = mix(0.98, 0.5 + 0.2 * grain, scale);
			ao *= mix(0.45, 1.0, scale);
		}
		base *= 0.82 + 0.36 * rings;
		float gap = smoothstep(0.0, 0.05, f) * smoothstep(1.0, 0.95, f);
		ao *= mix(0.35, 1.0, gap);
		if (vertical_face) {
			onrm += haxis * ((f - 0.5) * 0.08 + grain_dx * 18.0);
			onrm = normalize(onrm);
		}
	} else if (pattern == 2) {
		float f = fract(op.y / pattern_size);
		float id = floor(op.y / pattern_size);
		float grain = texture(detail_tex, vec2(hcoord * 0.15, op.y * 3.0 + id)).r;
		base = mix(albedo_b, albedo, grain) * (0.85 + 0.3 * hash11(id));
		ao *= 0.55 + 0.45 * smoothstep(0.0, 0.22, f);
		onrm.y -= (1.0 - smoothstep(0.0, 0.2, f)) * 0.4 * float(vertical_face);
		onrm = normalize(onrm);
	} else if (pattern == 3) {
		// kawara: barrel ribs down the slope, overlapping courses, glaze variation
		float rib = op.x / pattern_size;
		float f = fract(rib);
		float prof = sin(f * 6.28318);
		float course_len = pattern_size * 0.9;
		float course = fract(abs(op.z) / course_len);
		float tid = hash21(vec2(floor(rib), floor(abs(op.z) / course_len)));
		base = mix(albedo_b, albedo, 0.5 + 0.5 * prof) * (0.82 + 0.36 * tid);
		ao *= (0.62 + 0.38 * (0.5 + 0.5 * prof)) * (0.55 + 0.45 * smoothstep(0.0, 0.18, course));
		rough = mix(rough, rough * 0.7, tid);
		if (n.y > 0.2) {
			onrm.x += cos(f * 6.28318) * 0.55;
			onrm.z += (1.0 - smoothstep(0.0, 0.12, course)) * 0.5 * sign(op.z);
			onrm = normalize(onrm);
		}
		snow_bias -= prof * 0.12;
		porosity = 0.4;
	} else if (pattern == 4) {
		vec2 c = (vertical_face ? vec2(hcoord, op.y) : op.xz) / pattern_size;
		vec2 f = fract(c);
		vec2 id = floor(c);
		float line = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		base *= 0.85 + 0.3 * hash21(id);
		ao *= mix(0.45, 1.0, smoothstep(0.0, 0.03, line));
		rough = mix(rough, 1.0, 1.0 - smoothstep(0.0, 0.03, line));
		snow_bias += (1.0 - smoothstep(0.0, 0.05, line)) * 0.1;
	} else if (pattern == 5) {
		float row = floor(op.z / pattern_size);
		float x = op.x / (pattern_size * 1.6) + hash11(row) * 7.0;
		float col = floor(x);
		vec2 f = vec2(fract(x), fract(op.z / pattern_size));
		float line = min(min(f.x, 1.0 - f.x) * 1.6, min(f.y, 1.0 - f.y));
		float sid = hash21(vec2(col, row));
		base = mix(albedo_b, albedo, sid) * (0.8 + 0.4 * d);
		ao *= mix(0.3, 1.0, smoothstep(0.0, 0.06, line));
		// slightly domed stones
		onrm.x += (f.x - 0.5) * 0.25;
		onrm.z += (f.y - 0.5) * 0.25;
		onrm = normalize(onrm);
		snow_bias += (1.0 - smoothstep(0.0, 0.08, line)) * 0.25;
	} else if (pattern == 6) {
		float f = fract(hcoord / pattern_size);
		onrm += haxis * cos(f * 6.28318) * 0.35;
		onrm = normalize(onrm);
		ao *= 0.75 + 0.25 * sin(f * 6.28318);
		porosity = 0.3;
	} else if (pattern == 7) {
		float g1 = texture(detail_tex, op.xz * 1.7).r;
		float g2 = texture(detail_tex, op.xz * 4.3 + 0.3).r;
		base = mix(albedo_b, albedo, g1) * (0.7 + 0.6 * g2);
		ao *= 0.45 + 0.55 * smoothstep(0.15, 0.6, g1);
		porosity = 0.8;
	} else if (pattern == 14) {
		// Somei Yoshino bark: smooth grey-brown skin with horizontal lenticel
		// dashes (tube UV: x around the limb, y along it in metres)
		vec2 bu = UV;
		float row = floor(bu.y * 14.0);
		float band = fract(bu.y * 14.0 + (hash11(floor(bu.x * 5.0) + row) - 0.5) * 0.3);
		float cellx = floor(bu.x * 11.0 + hash11(row) * 5.0);
		float dash = step(0.62, hash21(vec2(cellx, row)));
		float lent = (1.0 - smoothstep(0.025, 0.06, abs(band - 0.5))) * dash * 0.65;
		float plates = texture(detail_tex, vec2(bu.x * 2.0, bu.y * 0.35)).r;
		base = mix(albedo_b, albedo, smoothstep(0.25, 0.75, plates));
		base = mix(base, vec3(0.3, 0.19, 0.14), lent * 0.75);
		ao *= 1.0 - lent * 0.2;
		onrm = normalize(onrm + vec3(0.0, (band - 0.5) * lent * 0.4, 0.0));
	} else if (pattern >= 8 && pattern <= 13) {
		vec2 q = vertical_face ? vec2(hcoord, op.y) : op.xz;
		float sand = texture(micro_tex, q * 2.6).r;
		if (pattern == 8 || pattern == 10) {
			// shikkui lime plaster: soft curved trowel sweeps, fine sand, lime bloom
			float sweep = texture(detail_tex, vec2(q.x * 0.8 + sin(q.y * 2.1 + q.x) * 0.18, q.y * 0.22)).r;
			float bloom = texture(detail_tex, q * 0.11 + 0.7).r;
			base = mix(albedo_b, albedo, clamp(0.6 + 0.35 * (sweep - 0.5) + 0.25 * (bloom - 0.5), 0.0, 1.0));
			base *= 0.97 + 0.06 * sand;
			onrm = normalize(onrm + haxis * (sweep - 0.5) * 0.1 * float(vertical_face));
		}
		if (pattern == 10 && vertical_face) {
			// shinkabe half-timbering: posts every 1.82 m, rails (nuki) and sill
			float px = fract(hcoord / 1.82 + 0.03);
			float post_d = min(px, 1.0 - px) * 1.82;
			float rail_d = min(min(abs(op.y - 0.95), abs(op.y - 2.8)), abs(op.y - 0.12));
			float t_d = min(post_d - 0.06, rail_d - 0.055);
			float timber = 1.0 - smoothstep(-0.004, 0.004, t_d);
			float gr = texture(detail_tex, vec2(hcoord * 4.0, op.y * 0.35)).r;
			vec3 wood = mix(vec3(0.07, 0.045, 0.03), vec3(0.2, 0.13, 0.08), gr);
			base = mix(base, wood, timber);
			rough = mix(rough, 0.62, timber);
			// plaster sits recessed: a soft shadow line along the timber
			ao *= mix(1.0, 0.72, (1.0 - smoothstep(0.0, 0.05, t_d)) * (1.0 - timber));
		}
		if (pattern == 9) {
			// tsuchikabe clay plaster with chopped straw and coarse sand
			vec2 cc = q / 0.055;
			vec2 sid = floor(cc);
			vec2 sf = fract(cc) - 0.5;
			float ang = hash21(sid) * 3.14159;
			vec2 dv = vec2(cos(ang), sin(ang));
			float along = dot(sf, dv);
			float across = dot(sf, vec2(-dv.y, dv.x));
			float straw = step(0.5, hash21(sid + 3.7)) * (1.0 - smoothstep(0.025, 0.05, abs(across))) * (1.0 - smoothstep(0.32, 0.46, abs(along)));
			base = mix(albedo_b, albedo, clamp(0.55 + 0.3 * (d - 0.5), 0.0, 1.0)) * (0.9 + 0.2 * sand);
			base = mix(base, base * 1.35 + vec3(0.06, 0.05, 0.02), straw * 0.75);
			onrm = normalize(onrm + vec3(sand - 0.5, 0.0, sand - 0.5) * 0.18);
		}
		if (pattern == 11) {
			// namako-kabe: dark square tiles on the diagonal, raised white lime joints
			vec2 r = vec2(q.x + q.y, q.x - q.y) * 0.70711 / 0.21;
			vec2 f = fract(r);
			vec2 tid = floor(r);
			float jd = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
			float joint = 1.0 - smoothstep(0.07, 0.1, jd);
			vec3 tile = vec3(0.06, 0.065, 0.075) * (0.75 + 0.5 * hash21(tid));
			base = mix(tile, vec3(0.88, 0.87, 0.83) * (0.94 + 0.08 * sand), joint);
			rough = mix(0.32, 0.85, joint);
			ao *= mix(0.75, 1.0, smoothstep(0.1, 0.16, jd) + joint);
			porosity = mix(0.2, 1.0, joint);
		}
		if (pattern == 12) {
			// glazed mosaic tile cladding (Showa-era shop fronts)
			vec2 cc = q / 0.065;
			vec2 f = fract(cc);
			vec2 tid = floor(cc);
			float g = 1.0 - smoothstep(0.0, 0.08, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
			base = mix(albedo_b, albedo, hash21(tid)) * (0.88 + 0.24 * hash21(tid + 5.0));
			base = mix(base, vec3(0.5, 0.49, 0.46), g);
			rough = mix(0.3, 0.92, g);
			ao *= 1.0 - g * 0.35;
			onrm = normalize(onrm + haxis * (hash21(tid + 2.0) - 0.5) * 0.08);
			porosity = 0.25;
		}
		if (pattern == 13) {
			// sprayed mortar ('lithin'): dimpled texture with fine aggregate
			float dim = texture(micro_tex, q * 5.0).r;
			base = mix(albedo_b, albedo, 0.5 + 0.4 * (d - 0.5)) * (0.86 + 0.28 * dim);
			onrm = normalize(onrm + vec3(dim - 0.5, 0.0, dim - 0.5) * 0.35);
			ao *= 0.85 + 0.15 * dim;
		}
	}

	// aggregate grain (concrete / stone)
	if (grain_amount > 0.0) {
		float m1 = tri_sample(micro_tex, op * micro_scale * 1.7, w);
		float spk = smoothstep(0.72, 0.86, m1);
		float pit = 1.0 - smoothstep(0.08, 0.2, m1);
		base *= 1.0 + (spk * 0.35 - pit * 0.35) * grain_amount;
	}
	// hairline cracks on horizontal slabs
	if (crack_amount > 0.0 && !vertical_face) {
		float cv = texture(crack_tex, v_wpos.xz * 0.11).r;
		float cmask = smoothstep(0.5, 0.68, texture(detail_tex, v_wpos.xz * 0.04 + 0.5).r);
		float crack = (1.0 - smoothstep(0.0, 0.035, cv)) * cmask * crack_amount;
		base *= 1.0 - crack * 0.7;
		rough = mix(rough, 1.0, crack);
		ao *= 1.0 - crack * 0.4;
	}
	// tenji: yellow tactile paving (guidance bars, warning dots near the crossing / crosswalks)
	if (tenji > 0.0 && !vertical_face) {
		float ax = abs(v_wpos.x);
		float s_abs = abs(dot(v_wpos.xz, track_n2));
		float zc = abs(abs(v_wpos.z) - 11.39);
		bool warn = (s_abs > 5.5 && s_abs < 6.3) || (zc < 1.45 && ax < 4.85);
		bool guide = ax > 4.9 && ax < 5.2;
		if (ax > 4.2 && ax < 6.35 && (warn || guide) && (warn ? true : (s_abs > 6.3))) {
			vec2 tp = vec2(v_wpos.x, v_wpos.z) / 0.3;
			vec2 tf = fract(tp);
			float grout = 1.0 - smoothstep(0.0, 0.03, min(min(tf.x, 1.0 - tf.x), min(tf.y, 1.0 - tf.y)));
			vec3 bump = vec3(0.0);
			float relief = 0.0;
			if (warn) {
				vec2 q = fract(tf * 5.0) - 0.5;
				float r = length(q);
				relief = 1.0 - smoothstep(0.2, 0.3, r);
				bump = vec3(q.x, 0.0, q.y) * relief * 2.0;
			} else {
				float q = fract(tf.x * 4.0) - 0.5;
				relief = 1.0 - smoothstep(0.18, 0.3, abs(q));
				bump = vec3(q, 0.0, 0.0) * relief * 2.0;
			}
			base = mix(vec3(0.85, 0.62, 0.05), vec3(0.95, 0.72, 0.1), relief) * (0.85 + 0.2 * d);
			base *= 1.0 - grout * 0.5;
			onrm = normalize(onrm + bump);
			rough = mix(0.55, 0.45, relief);
			snow_bias -= relief * 0.15;
		}
	}

	ao *= mix(0.72, 1.0, par_h);
	// ---------------- extra surface detail ----------------
	if (knots > 0.0 && pattern == 1 && vertical_face) {
		float bid = floor(hcoord / pattern_size);
		float cell_y = floor(op.y / 0.9);
		float hk = hash21(vec2(bid, cell_y) + 0.31);
		if (hk > 1.0 - knots) {
			vec2 kc = vec2((bid + 0.3 + 0.4 * hash11(hk * 7.0)) * pattern_size, (cell_y + 0.2 + 0.6 * fract(hk * 13.0)) * 0.9);
			vec2 dq = vec2(hcoord - kc.x, (op.y - kc.y) * 0.45);
			float kr = length(dq) / (pattern_size * 0.2);
			float knot = 1.0 - smoothstep(0.55, 1.0, kr);
			float ring = smoothstep(0.85, 1.0, kr) * (1.0 - smoothstep(1.0, 1.7, kr));
			base *= 1.0 - knot * 0.55 - ring * 0.25;
			onrm = normalize(onrm - haxis * dq.x * knot * 4.0);
		}
		// nail heads on the hidden battens
		vec2 nq = vec2((fract(hcoord / pattern_size) - 0.5) * pattern_size, (fract(op.y / 0.9 + 0.5) - 0.5) * 0.9);
		float nail = 1.0 - smoothstep(0.009, 0.015, length(nq));
		base = mix(base, vec3(0.07, 0.06, 0.06), nail * 0.85);
		metal_v = mix(metal_v, 0.6, nail);
	}
	if (formwork > 0.0 && vertical_face) {
		vec2 fc = vec2(hcoord / 0.9, op.y / 0.6);
		vec2 ff = fract(fc);
		float seam = 1.0 - smoothstep(0.0, 0.014, min(min(ff.x, 1.0 - ff.x) * 0.9, min(ff.y, 1.0 - ff.y) * 0.6));
		vec2 hq = (fract(fc) - vec2(0.5, 0.5)) * vec2(0.9, 0.6);
		float hole = 1.0 - smoothstep(0.011, 0.017, length(hq));
		base *= (1.0 - seam * 0.22 * formwork - hole * 0.6 * formwork) * (0.95 + 0.1 * hash21(floor(fc)));
		ao *= 1.0 - hole * 0.5 * formwork;
	}
	if (wall_cracks > 0.0 && vertical_face) {
		vec2 wq = vec2(hcoord, op.y);
		float cv2 = texture(crack_tex, wq * 0.16 + 0.37).r;
		float cm2 = smoothstep(0.55, 0.7, texture(detail_tex, wq * 0.05 + 0.2).r);
		float wc = (1.0 - smoothstep(0.0, 0.03, cv2)) * cm2 * wall_cracks;
		base *= 1.0 - wc * 0.55;
		ao *= 1.0 - wc * 0.3;
		float stain = smoothstep(0.55, 0.85, texture(detail_tex, vec2(hcoord * 1.3, op.y * 0.08) + 0.6).r);
		base *= 1.0 - stain * 0.18 * wall_cracks;
	}
	if (rust > 0.0) {
		float rn = texture(detail_tex, op.xz * 0.9 + op.y * 0.7).r;
		float drip = vertical_face ? texture(detail_tex, vec2(hcoord * 2.0, op.y * 0.15)).r * 0.25 : 0.0;
		float rs = smoothstep(0.6, 0.76, rn + drip) * rust;
		base = mix(base, vec3(0.3, 0.14, 0.06) * (0.7 + 0.6 * rn), rs);
		rough = mix(rough, 0.85, rs);
		metal_v *= 1.0 - rs;
	}
	if (moss > 0.0) {
		float mn = texture(micro_tex, op.xz * 0.8 + op.y * 0.5).r;
		float mm = clamp((1.0 - ao) * 1.6, 0.0, 1.0) * smoothstep(0.42, 0.62, mn) * moss;
		base = mix(base, vec3(0.11, 0.16, 0.07) * (0.8 + 0.4 * mn), clamp(mm, 0.0, 0.8));
	}
	if (covers > 0.0 && !vertical_face) {
		// cast-iron utility lids along the sidewalks
		float ax = abs(v_wpos.x);
		float zc = mod(v_wpos.z + 3.0, 12.0) - 6.0;
		vec2 lq = vec2(ax - 5.75, zc);
		float bx = max(abs(lq.x), abs(lq.y));
		if (bx < 0.3) {
			float rim = step(0.26, bx);
			float grid = step(0.5, fract((lq.x + lq.y) * 14.0)) * step(0.5, fract((lq.x - lq.y) * 14.0));
			base = mix(vec3(0.07, 0.07, 0.075), vec3(0.15, 0.15, 0.16), grid) * (0.8 + 0.3 * d);
			base = mix(base, vec3(0.2, 0.2, 0.21), rim * 0.6);
			rough = mix(0.5, 0.35, grid);
			metal_v = 0.75;
			onrm = normalize(onrm + vec3(0.0, 0.0, 0.0));
			snow_bias -= 0.25;
		}
	}

	// grime / water streaks: soft broad wash + discrete rain / meltwater drip
	// trails. Columns along the wall (world metres, never stretched) each get a
	// random lateral offset, width and set of "ledges" (sill / floor lines every
	// ~2.6-3.4 m); a trail starts just under a ledge, wobbles, tapers and fades
	// out over a random length, so streak lengths vary instead of tiling.
	float streak = texture(detail_tex, vec2(hcoord * 0.6, op.y * 0.04)).r;
	float drip = 0.0;
	if (grime > 0.0 && vertical_face) {
		float wy = v_wpos.y;
		float dsx = hcoord * 3.2;
		float dcol = floor(dsx);
		float hA = hash11(dcol * 1.37 + 17.0);
		float hB = hash11(dcol * 2.71 + 5.0);
		float hC = hash11(dcol * 0.73 + 9.0);
		float period = 2.6 + 0.8 * hC;
		float ly = (wy - 0.9 - hA * 1.4) / period;
		float seg = floor(ly);
		float below = (1.0 - fract(ly)) * period;          // metres under the ledge
		float hL = hash21(vec2(dcol, seg) + 0.37);
		float dlen = (0.18 + 0.7 * hL * hL) * period;
		float along = clamp(below / dlen, 0.0, 1.0);
		float dwig = texture(detail_tex, vec2(hcoord * 0.22 + 0.21, wy * 0.07)).r;
		float dwidth = (0.05 + 0.16 * hB) * mix(1.0, 0.45, along);
		float dx = abs(fract(dsx) - 0.5 - (hA - 0.5) * 0.45 + (dwig - 0.5) * 0.3);
		float dprof = 1.0 - smoothstep(dwidth * 0.25, dwidth, dx);
		float live = smoothstep(0.3, 0.55, hash21(vec2(dcol, seg) + 4.1));
		drip = dprof * live * smoothstep(0.0, 0.06, below) * (1.0 - smoothstep(0.0, 1.0, along))
			* (0.55 + 0.45 * dwig);
	}
	base *= mix(1.0, 0.78 + 0.22 * streak, grime * float(vertical_face));
	base *= 1.0 - clamp(grime * 1.4, 0.0, 0.6) * drip * 0.6;
	vec3 vcol = mix(vec3(1.0), COLOR.rgb, vertex_color_amount);
	base *= vcol;

	vec3 wn = normalize(mat3(MODEL_MATRIX) * onrm);
	vec3 gn = normalize(v_wnrm + vec3(0.0, 1e-5, 0.0));

	// ---------- Snow layer ----------
	vec2 sp = v_wpos.xz;
	float f1 = texture(detail_tex, sp * 0.045 + vec2(0.31, 0.77)).r;
	float f2 = texture(detail_tex, sp * 0.17 + vec2(0.53, 0.11)).r;
	float f3 = texture(micro_tex, sp * 0.6 + v_wpos.y * 0.3).r;
	float f4 = f3;
	float fbm = f1 * 0.52 + f2 * 0.3 + f3 * 0.18;
	float sn_hi = texture(detail_tex, sp * 0.9 + v_wpos.y * 0.3).r;
	float upness = gn.y + (sn_hi - 0.5) * 0.3 + snow_bias;
	// the enterable izakaya interior shares exterior materials: no snow, salt
	// or street dirt inside its room box (only matches that building's node)
	float indoor = 0.0;
	if (indoor_rect.z > indoor_rect.x) {
		vec2 iq = v_opos.xz;
		indoor = step(indoor_rect.x, iq.x) * step(iq.x, indoor_rect.z) * step(indoor_rect.y, iq.y) * step(iq.y, indoor_rect.w)
			* step(v_opos.y, indoor_ceiling);
	}
	float up_mask = smoothstep(snow_threshold - 0.1, snow_threshold + 0.09, upness) * snow_amount * (1.0 - indoor);
	float acc = 0.0;
	if (snow_edge_mode > 0) {
		float coord = snow_edge_mode == 1 ? abs(v_wpos.x) : abs(dot(v_wpos.xz, track_n2));
		acc = max(exp(-abs(coord - snow_edges.x) / 0.32), exp(-abs(coord - snow_edges.y) / 0.45));
	}
	float cover_v = snow_patchiness > 0.0 ? (fbm + acc * 0.55 + snow_bias * 0.5 - snow_patchiness) : 1.0;
	float s_thin = smoothstep(-0.05, 0.03, cover_v) * up_mask;     // translucent slush film
	float s_full = smoothstep(0.02, 0.2, cover_v) * up_mask;       // thick granular snow
	float rim = smoothstep(-0.2, -0.04, cover_v) * (1.0 - smoothstep(-0.05, 0.03, cover_v)) * up_mask;
	float edge_slush = clamp(up_mask * (1.0 - up_mask) * 4.0, 0.0, 1.0);

	// ---------- Ground contact (world space, every wall / post / kerb) ----------
	// Ground sits at y ~ 0..0.2 (road .. raised sidewalk). wall_f is a smooth
	// verticality weight (no hard cut on sloped faces); `outdoor` keeps the
	// snow / salt / dirt off interior-only materials (snow_amount = 0).
	float base_y = v_wpos.y;
	float wall_f = 1.0 - smoothstep(0.35, 0.6, abs(gn.y));
	float outdoor = clamp(snow_amount * 4.0, 0.0, 1.0) * (1.0 - indoor);
	// noise in the wall's own plane (world metres along the wall x height)
	float hw = abs(gn.x) > abs(gn.z) ? v_wpos.z : v_wpos.x;
	// (detail_tex has ~12 noise cycles per UV unit, micro_tex ~90)
	float g_fine = texture(micro_tex, vec2(hw, base_y) * 0.16 + 0.29).r;      // ~7 cm grains
	// 1-D along the wall (~6 m swells): the crest undulates but never forms islands
	float g_mid = texture(detail_tex, vec2(hw * 0.014 + 0.63, 0.41)).r;
	// snow drifted against the wall base: wind-varied height (long g_mid
	// swells, ~2 m f1 drifts, small f2 ripples, a cm or two of granular crest)
	float drift_top = 0.06 + 0.2 * smoothstep(0.3, 0.7, g_mid) + 0.14 * smoothstep(0.32, 0.68, f1)
		+ 0.04 * (f2 - 0.5) + 0.025 * (g_fine - 0.5);
	// (not on bark: the trees have their own sculpted snow mounds at the root flare)
	float drift = (1.0 - smoothstep(drift_top - 0.075, drift_top + 0.012, base_y)) * wall_f * snow_amount * (1.0 - indoor)
		* (pattern == 14 ? 0.0 : 1.0);
	float drift_rel = clamp(base_y / max(drift_top, 0.05), 0.0, 1.0);   // 0 ground .. 1 crest
	float crease = smoothstep(0.5, 1.0, drift_rel) * drift;             // shaded wall/snow junction
	// meltwater wicking up a few cm above the crest
	float drift_melt = (1.0 - smoothstep(drift_top, drift_top + 0.05, base_y)) * wall_f * snow_amount * (1.0 - indoor) * (1.0 - drift);
	s_full = max(s_full, drift);

	// ---------- Wetness ----------
	// rising-damp front: long f1 waves + f2 ripples, f3 grain for a ragged edge
	float damp_edge = 0.3 + 0.3 * f1 + 0.14 * f2 + 0.1 * (f3 - 0.5);
	float splash = (1.0 - smoothstep(damp_edge - 0.08, damp_edge, base_y)) * wall_f
		* max(outdoor, clamp(wetness * 2.0, 0.0, 1.0) * (1.0 - indoor));
	float under = smoothstep(-0.1, -0.6, gn.y);
	float wet = clamp(wetness * porosity * (0.6 + 0.6 * f1) + splash * 0.75 + under * 0.5, 0.0, 1.0);
	wet = max(wet * (1.0 - s_thin), rim * 0.95);
	wet = max(wet, drift_melt * 0.5);
	// winter salt / efflorescence tide line: a chalky crust at the drying front
	// just above the damp splash band of porous materials, hazing out upward
	float dz = base_y - (damp_edge - 0.1 * (f3 - 0.5));   // smoothed drying front
	float salt_gate = smoothstep(0.45, 0.9, porosity) * (1.0 - smoothstep(0.05, 0.3, metal_v)) * smoothstep(0.0, 0.2, grime) * outdoor * clamp(wetness * 2.5, 0.0, 1.0)
		* ((pattern == 1 || pattern == 2) ? 0.35 : 1.0) * wall_f;
	float salt_line = exp(-abs(dz - 0.015) / 0.022);
	float salt_haze = smoothstep(-0.015, 0.015, dz) * exp(-max(dz, 0.0) / (0.08 + 0.08 * f1));
	float salt_brk = smoothstep(0.32, 0.68, f2 * 0.55 + g_fine * 0.3 + sn_hi * 0.15);
	float salt = clamp((salt_line * 0.6 + salt_haze * 0.3) * salt_brk, 0.0, 1.0) * salt_gate;
	wet *= 1.0 - salt * 0.7;
	base *= mix(1.0, 0.45, wet);
	base *= mix(1.0, 0.7, under);
	rough = mix(rough, vertical_face ? 0.32 : 0.2, wet * 0.85);
	vec3 salt_col = vec3(0.74, 0.74, 0.72) * (0.9 + 0.2 * g_fine);
	// lighten toward the crust, scaled so dark woods get a faint bloom, not a chalk line
	base = mix(base, max(base, salt_col), salt * mix(0.18, 0.5, smoothstep(0.08, 0.4, dot(base, vec3(0.333)))));
	rough = mix(rough, 0.97, salt * 0.6);
	// contact occlusion over the lowest ~0.4 m and kicked-up road dirt
	// (warm grey-brown) in the bottom band
	float contact = (1.0 - smoothstep(0.0, 0.4 + 0.1 * f2, base_y)) * wall_f;
	ao *= 1.0 - 0.42 * contact;
	float dirt = (1.0 - smoothstep(0.1, 0.32 + 0.06 * sn_hi, base_y)) * wall_f * outdoor * (0.5 + 0.5 * f3);
	base = mix(base, base * vec3(0.74, 0.65, 0.55) + vec3(0.022, 0.017, 0.012), dirt * 0.75);

	vec3 snow_col = vec3(0.88, 0.91, 0.97) * (0.9 + 0.1 * sn_hi);
	// drift snow: cool shadowed tone where it tucks against the wall
	snow_col *= mix(vec3(1.0), vec3(0.74, 0.81, 0.97), crease * 0.8);
	vec3 slush_col = mix(base, vec3(0.6, 0.64, 0.7), 0.55);
	vec3 col = mix(base, slush_col, s_thin);
	col = mix(col, snow_col, s_full);
	col = mix(col, vec3(0.62, 0.66, 0.72), edge_slush * 0.5 * (1.0 - s_thin));
	float r = mix(rough, 0.2, s_thin * (1.0 - s_full));
	r = mix(r, 0.85, s_full);
	r -= edge_slush * 0.3;
	// granular snow normal + view-dependent sparkle
	vec3 sn_n = normalize(gn + (vec3(f4, 0.0, f3) - 0.5) * 0.2 + (vec3(sn_hi, 0.0, f1) - 0.5) * 0.1);
	// drift surface faces up-and-out: shallow at the foot, steep at the crest
	sn_n = normalize(sn_n + vec3(0.0, drift * mix(1.5, 0.3, drift_rel), 0.0)
		+ vec3(g_fine - 0.5, 0.0, sn_hi - 0.5) * 0.25 * drift);
	vec3 final_n = normalize(mix(wn, sn_n, s_full));
	// tiny round ice-crystal glints that twinkle as the view direction changes
	vec3 gp = v_wpos * 220.0;
	vec3 cell = floor(gp);
	float gr = length(fract(gp) - 0.5);
	float glint = step(0.9975, hash31(cell + floor(VIEW * 7.0) * 17.0)) * (1.0 - smoothstep(0.15, 0.35, gr)) * s_full;

	ALBEDO = col;
	ROUGHNESS = clamp(r, 0.02, 1.0);
	METALLIC = metal_v * (1.0 - max(s_thin, s_full));
	SPECULAR = 0.5;
	AO = mix(ao, 1.0, s_full * 0.7) * (1.0 - crease * 0.3);
	AO_LIGHT_AFFECT = 0.35;
	SSS_STRENGTH = s_full * 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(final_n, 0.0)).xyz);
	EMISSION = emission_color * emission_energy * (1.0 - s_full) + vec3(0.75, 0.82, 1.0) * glint * 0.6;
}
