// Master PBR surface for architecture & props.
// * Object-space triplanar detail + normal maps (no UV authoring needed)
// * Procedural patterns (wood boards, siding, kawara roof tiles, pavers, ...)
// * World-space dual-layer snow: crisp white on up-facing surfaces
//   (dot(N, UP)), dark & wet undersides and splash zones.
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
uniform float normal_strength = 0.5;
uniform float detail_contrast : hint_range(0.0, 1.0) = 0.6;
uniform float snow_amount : hint_range(0.0, 1.0) = 1.0;
uniform float snow_threshold = 0.55;
uniform float snow_patchiness : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.4;
uniform float grime : hint_range(0.0, 1.0) = 0.3;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform float vertex_color_amount : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_opos;
varying vec3 v_onrm;

float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }

vec3 tri_w(vec3 n) { vec3 w = pow(abs(n), vec3(4.0)); return w / (w.x + w.y + w.z + 1e-5); }

float tri_detail(vec3 p, vec3 w) {
	return texture(detail_tex, p.zy).r * w.x + texture(detail_tex, p.xz).r * w.y + texture(detail_tex, p.xy).r * w.z;
}

vec3 tri_normal(vec3 p, vec3 n, vec3 w, float s) {
	vec3 tx = texture(normal_tex, p.zy).xyz * 2.0 - 1.0;
	vec3 ty = texture(normal_tex, p.xz).xyz * 2.0 - 1.0;
	vec3 tz = texture(normal_tex, p.xy).xyz * 2.0 - 1.0;
	vec3 nx = vec3(n.x, n.y + tx.y * s, n.z + tx.x * s);
	vec3 ny = vec3(n.x + ty.x * s, n.y, n.z + ty.y * s);
	vec3 nz = vec3(n.x + tz.x * s, n.y + tz.y * s, n.z);
	return normalize(nx * w.x + ny * w.y + nz * w.z);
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
	vec3 p = v_opos * tex_scale;
	float d = tri_detail(p, w);
	float lo = 0.5 - detail_contrast * 0.5;
	float hi = 0.5 + detail_contrast * 0.5 + 0.001;
	vec3 base = mix(albedo_b, albedo, smoothstep(lo, hi, d));
	float rough = roughness;
	float ao = 1.0;
	float snow_bias = 0.0;
	float porosity = 1.0;
	vec3 onrm = tri_normal(p, n, w, normal_strength);

	// horizontal coordinate along a vertical face
	float hcoord = abs(n.x) > abs(n.z) ? v_opos.z : v_opos.x;
	bool vertical_face = abs(n.y) < 0.5;

	if (pattern == 1) {
		// vertical wooden boards (itabari)
		float c = vertical_face ? hcoord : v_opos.x;
		float id = floor(c / pattern_size);
		float f = fract(c / pattern_size);
		float grain = texture(detail_tex, vec2(c * 2.5 + hash11(id) * 17.0, v_opos.y * 0.12 + v_opos.z * 0.12)).r;
		float rings = texture(detail_tex, vec2(c * 9.0 + id * 3.1, v_opos.y * 0.6)).r;
		base = mix(albedo_b, albedo, grain) * (0.8 + 0.4 * hash11(id + 0.5));
		base *= 0.85 + 0.3 * rings;
		float gap = smoothstep(0.0, 0.05, f) * smoothstep(1.0, 0.95, f);
		ao *= mix(0.35, 1.0, gap);
		onrm.x += (f - 0.5) * 0.08 * float(vertical_face);
	} else if (pattern == 2) {
		// horizontal clapboard siding (shitami-bari)
		float f = fract(v_opos.y / pattern_size);
		float id = floor(v_opos.y / pattern_size);
		float grain = texture(detail_tex, vec2(hcoord * 0.15, v_opos.y * 3.0 + id)).r;
		base = mix(albedo_b, albedo, grain) * (0.85 + 0.3 * hash11(id));
		ao *= 0.55 + 0.45 * smoothstep(0.0, 0.22, f);
		snow_bias += (1.0 - smoothstep(0.85, 1.0, f)) * 0.0;
	} else if (pattern == 3) {
		// kawara roof tiles: barrel ribs running down the slope (local Z)
		float rib = v_opos.x / pattern_size;
		float f = fract(rib);
		float prof = sin(f * 6.28318);
		float course = fract(abs(v_opos.z) / (pattern_size * 0.9));
		float tid = hash21(vec2(floor(rib), floor(abs(v_opos.z) / (pattern_size * 0.9))));
		base = mix(albedo_b, albedo, 0.5 + 0.5 * prof) * (0.85 + 0.3 * tid);
		ao *= (0.65 + 0.35 * (0.5 + 0.5 * prof)) * (0.6 + 0.4 * smoothstep(0.0, 0.18, course));
		if (n.y > 0.2) {
			onrm.x += cos(f * 6.28318) * 0.55;
			onrm = normalize(onrm);
		}
		snow_bias -= prof * 0.12;
		porosity = 0.4;
	} else if (pattern == 4) {
		// square tiles / sidewalk slabs
		vec2 c = (vertical_face ? vec2(hcoord, v_opos.y) : v_opos.xz) / pattern_size;
		vec2 f = fract(c);
		vec2 id = floor(c);
		float line = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		base *= 0.85 + 0.3 * hash21(id);
		ao *= mix(0.45, 1.0, smoothstep(0.0, 0.03, line));
		rough = mix(rough, 1.0, 1.0 - smoothstep(0.0, 0.03, line));
	} else if (pattern == 5) {
		// irregular stone pavers (ishidatami)
		float row = floor(v_opos.z / pattern_size);
		float x = v_opos.x / (pattern_size * 1.6) + hash11(row) * 7.0;
		float col = floor(x);
		vec2 f = vec2(fract(x), fract(v_opos.z / pattern_size));
		float line = min(min(f.x, 1.0 - f.x) * 1.6, min(f.y, 1.0 - f.y));
		float sid = hash21(vec2(col, row));
		base = mix(albedo_b, albedo, sid) * (0.8 + 0.4 * d);
		ao *= mix(0.3, 1.0, smoothstep(0.0, 0.06, line));
		snow_bias += (1.0 - smoothstep(0.0, 0.08, line)) * 0.25;
	} else if (pattern == 6) {
		// corrugated / ribbed metal & shutters
		float f = fract(hcoord / pattern_size);
		onrm += vec3(abs(n.x) > abs(n.z) ? 0.0 : 1.0, 0.0, abs(n.x) > abs(n.z) ? 1.0 : 0.0) * cos(f * 6.28318) * 0.35;
		onrm = normalize(onrm);
		ao *= 0.75 + 0.25 * sin(f * 6.28318);
		porosity = 0.3;
	} else if (pattern == 7) {
		// gravel ballast
		float g1 = texture(detail_tex, v_opos.xz * 1.7).r;
		float g2 = texture(detail_tex, v_opos.xz * 4.3 + 0.3).r;
		base = mix(albedo_b, albedo, g1) * (0.7 + 0.6 * g2);
		ao *= 0.45 + 0.55 * smoothstep(0.15, 0.6, g1);
		porosity = 0.8;
	}

	// grime / water streaks
	float streak = texture(detail_tex, vec2(hcoord * 0.6, v_opos.y * 0.04)).r;
	base *= mix(1.0, 0.65 + 0.35 * streak, grime * float(vertical_face));
	vec3 vcol = mix(vec3(1.0), COLOR.rgb, vertex_color_amount);
	base *= vcol;

	// world-space normal of the perturbed surface
	vec3 wn = normalize(mat3(MODEL_MATRIX) * onrm);
	vec3 gn = normalize(v_wnrm + vec3(0.0, 1e-5, 0.0));

	// ---------- Snow layer ----------
	float sn_low = texture(detail_tex, v_wpos.xz * 0.07 + vec2(0.31, 0.77)).r;
	float sn_hi = texture(detail_tex, v_wpos.xz * 0.9 + v_wpos.y * 0.3).r;
	float upness = gn.y + (sn_hi - 0.5) * 0.3 + snow_bias;
	float snow = smoothstep(snow_threshold - 0.07, snow_threshold + 0.07, upness);
	snow *= smoothstep(snow_patchiness - 0.18, snow_patchiness + 0.18, sn_low + 0.12);
	snow *= snow_amount;
	float slush = clamp(snow * (1.0 - snow) * 4.0, 0.0, 1.0);

	// ---------- Wetness ----------
	float splash = 1.0 - smoothstep(0.0, 1.1, v_wpos.y);
	float under = smoothstep(-0.1, -0.6, gn.y);
	float wet = clamp(wetness * porosity * (0.7 + 0.6 * sn_low) + splash * 0.35 + under * 0.5, 0.0, 1.0) * (1.0 - snow);
	base *= mix(1.0, 0.5, wet);
	base *= mix(1.0, 0.7, under);
	rough = mix(rough, 0.18, wet * 0.85);

	vec3 snow_col = vec3(0.88, 0.91, 0.97) * (0.9 + 0.1 * sn_hi);
	snow_col = mix(snow_col, vec3(0.62, 0.66, 0.72), slush * 0.6);
	vec3 final_n = normalize(mix(wn, normalize(gn + (vec3(sn_hi, 0.0, sn_low) - 0.5) * 0.12), snow));

	ALBEDO = mix(base, snow_col, snow);
	ROUGHNESS = clamp(mix(rough, 0.62, snow) - slush * 0.35, 0.02, 1.0);
	METALLIC = metallic * (1.0 - snow);
	SPECULAR = 0.5;
	AO = mix(ao, 1.0, snow * 0.7);
	AO_LIGHT_AFFECT = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(final_n, 0.0)).xyz);
	EMISSION = emission_color * emission_energy * (1.0 - snow);
}
