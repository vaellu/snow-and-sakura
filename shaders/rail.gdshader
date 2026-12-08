// Weathered steel rails (object space: x along the rail, y up from the foot,
// z across). A bright wheel-polished running band on the crown of the head,
// flange-burnished gauge face, dark oxidised head sides, rust-brown web and
// foot with drip streaks and brake-dust grime, dark fishplate joint gaps and
// a patchy film of snow on the foot.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D micro_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 rust_light : source_color = vec3(0.42, 0.2, 0.09);
uniform vec3 rust_dark : source_color = vec3(0.16, 0.085, 0.05);
uniform vec3 oxide : source_color = vec3(0.13, 0.115, 0.11);
uniform vec3 steel : source_color = vec3(0.9, 0.9, 0.92);
uniform float head_y = 0.153;
uniform float gauge_sign = 1.0;        // object +z is the gauge side when 1
uniform float joint_spacing = 25.2;
uniform float joint_offset = 0.0;
uniform float glint_strength = 1.1;

varying vec3 v_opos;
varying vec3 v_onrm;
varying vec3 v_wpos;
varying vec3 v_wnrm;
varying float v_seed;

void vertex() {
	v_opos = VERTEX;
	v_onrm = NORMAL;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_seed = fract(MODEL_MATRIX[3].z * 3.71 + MODEL_MATRIX[3].x * 1.37) * 10.0;
}

void fragment() {
	vec3 o = v_opos;
	vec3 n = normalize(v_onrm);
	float gz = o.z * gauge_sign;
	float seed = v_seed;
	float nl = texture(detail_tex, vec2(o.x * 0.045 + seed * 0.13, 0.31)).r;          // long patches
	float nm = texture(detail_tex, vec2(o.x * 0.55, (o.y + o.z) * 2.5) + 0.37).r;    // blotches
	float nf = texture(micro_tex, vec2(o.x * 3.0, (o.y + o.z) * 14.0)).r;            // fine grain
	float scratch = texture(micro_tex, vec2(o.x * 0.05, gz * 90.0) + 0.6).r;          // lengthwise scratches

	// ---- zones ----
	float crown = smoothstep(0.7, 0.95, n.y) * step(head_y - 0.004, o.y);
	float bc = 0.004 + (nm - 0.5) * 0.008;
	float bw = 0.017 + nl * 0.006;
	float band = crown * (1.0 - smoothstep(bw - 0.004, bw + 0.002, abs(gz - bc)));
	// rounded gauge corner and gauge face of the head, burnished by flanges
	float gauge_corner = step(0.142, o.y) * step(0.0, gz) * smoothstep(0.3, 0.6, n.z * gauge_sign) * (1.0 - crown);
	float gauge_face = step(0.112, o.y) * smoothstep(0.75, 0.95, n.z * gauge_sign) * smoothstep(0.112, 0.14, o.y);
	float bright = max(band, max(gauge_corner * 0.9, gauge_face * (0.35 + 0.3 * nm)));
	float is_head = step(0.106, o.y);

	// ---- colours ----
	vec3 rust = mix(rust_dark, rust_light, smoothstep(0.25, 0.8, nm * 0.7 + nl * 0.3));
	rust *= 0.75 + 0.5 * nf;
	// drip streaks running down the web and over the foot
	float vert = 1.0 - abs(n.y);
	float streak = texture(detail_tex, vec2(o.x * 3.2, o.y * 0.35 + 0.2)).r;
	float drip = smoothstep(0.55, 0.78, streak) * vert * (1.0 - is_head);
	rust = mix(rust, vec3(0.5, 0.24, 0.08), drip * 0.55);
	rust = mix(rust, rust_dark * 0.6, smoothstep(0.62, 0.8, 1.0 - streak) * vert * 0.35);
	// brake dust / oil grime gathers low down on the foot
	float low = 1.0 - smoothstep(0.0, 0.05, o.y);
	rust = mix(rust, vec3(0.06, 0.045, 0.04), low * 0.55 * (0.6 + 0.4 * nm));

	vec3 head_col = mix(oxide, rust * 0.8, smoothstep(0.45, 0.75, nm) * 0.6) * (0.85 + 0.3 * nf);
	vec3 base = mix(rust, head_col, is_head);
	vec3 polish = steel * (0.86 + 0.14 * scratch) * mix(1.0, 0.82, nl);
	// a thin brown halo where the band fades into the oxide
	float halo = crown * (1.0 - band) * (1.0 - smoothstep(0.0, 0.006, abs(abs(gz - bc) - bw)));
	base = mix(base, vec3(0.24, 0.16, 0.11), halo * 0.6);
	base = mix(base, polish, bright);

	float rough = mix(0.86 - 0.12 * nf, 0.5, is_head);
	rough = mix(rough, 0.06 + 0.1 * scratch, bright);
	float metal = mix(0.25, 0.65, is_head);
	metal = mix(metal, 1.0, bright);

	// ---- fishplated joint gap ----
	float jf = mod(o.x - joint_offset, joint_spacing);
	float jd = min(jf, joint_spacing - jf);
	float gap = 1.0 - smoothstep(0.003, 0.0055, jd);
	// batter: a dull, dark patch on the head either side of the gap
	float batter = (1.0 - smoothstep(0.02, 0.09, jd)) * crown;
	base = mix(base, base * 0.55, batter * 0.6);
	rough = mix(rough, 0.5, batter * 0.6);
	base = mix(base, vec3(0.01), gap);
	metal = mix(metal, 0.0, gap);

	// ---- snow on the foot and the dull parts of the head ----
	float f1 = texture(detail_tex, v_wpos.xz * 0.045 + vec2(0.31, 0.77)).r;
	float f2 = texture(detail_tex, v_wpos.xz * 0.17 + vec2(0.53, 0.11)).r;
	float f3 = texture(micro_tex, v_wpos.xz * 0.6).r;
	float cover = f1 * 0.52 + f2 * 0.3 + f3 * 0.18 - 0.48;
	float up = v_wnrm.y + (nf - 0.5) * 0.2;
	float snow = smoothstep(0.78, 0.9, up) * smoothstep(0.0, 0.12, cover) * (1.0 - bright) * (1.0 - is_head * 0.7);
	base = mix(base, vec3(0.86, 0.89, 0.95) * (0.92 + 0.08 * f3), snow);
	rough = mix(rough, 0.8, snow);
	metal = mix(metal, 0.0, snow);
	// melt water wets the rusty steel below the snow
	float wet = (1.0 - snow) * (1.0 - bright) * 0.45 * (0.6 + 0.4 * f1);
	base *= mix(1.0, 0.7, wet);
	rough = mix(rough, 0.35, wet);

	// the polished band catches the bright twilight sky at grazing angles
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 sky_glint = vec3(0.55, 0.5, 0.62) * fres * band * (1.0 - gap) * (1.0 - snow) * glint_strength;

	ALBEDO = base;
	EMISSION = sky_glint;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = 0.5;
	AO = 1.0 - low * 0.35 - gap * 0.8;
	AO_LIGHT_AFFECT = 0.3;
	// brushed along the rail: anisotropy follows the UV.x (length) tangent
	ANISOTROPY = 0.75 * bright * (1.0 - gap);
	ANISOTROPY_FLOW = vec2(1.0, 0.0);
}
