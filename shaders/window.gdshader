// Window glazing for every building. One material, per-window variation via
// vertex colour: rgb = interior light colour * intensity, a = window type
//   a < 0.15 : dark glass (reflective, sky/SSR)
//   a < 0.45 : lit shoji / paper screen with kumiko lattice
//   a < 0.75 : shop glass with a fake interior (shelves, people silhouettes)
//   else     : curtained apartment window
// UV = metres across the pane, UV2 = pane size (metres).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float emission_scale = 2.4;
uniform vec3 frame_color : source_color = vec3(0.06, 0.05, 0.045);

varying vec3 v_wnrm;

float hash21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }

void vertex() {
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV;
	vec2 sz = max(UV2, vec2(0.01));
	vec2 n01 = uv / sz;
	float type = COLOR.a;
	vec3 light = COLOR.rgb;
	float frame_w = 0.045;
	float frame = step(min(min(uv.x, sz.x - uv.x), min(uv.y, sz.y - uv.y)), frame_w);
	float d = texture(detail_tex, uv * 0.35 + n01 * 0.2).r;
	vec3 emis = vec3(0.0);
	vec3 alb = vec3(0.02);
	float rough = 0.05;
	float metal = 0.0;

	if (type < 0.15) {
		// dark glass with a faint cold interior
		alb = vec3(0.015, 0.017, 0.022);
		rough = 0.04 + 0.05 * d;
		emis = vec3(0.004, 0.005, 0.008) * (0.5 + d);
		// central mullion
		frame = max(frame, step(abs(uv.x - sz.x * 0.5), 0.02));
	} else if (type < 0.45) {
		// shoji: translucent paper with kumiko grid, backlit
		vec2 g = fract(uv / vec2(0.3, 0.27));
		float kumiko = step(min(min(g.x, 1.0 - g.x) * 0.3, min(g.y, 1.0 - g.y) * 0.27), 0.012);
		float paper = 0.75 + 0.25 * d;
		float falloff = 0.65 + 0.35 * sin(n01.x * 3.14159) * (0.6 + 0.4 * n01.y);
		emis = light * paper * falloff * (1.0 - kumiko * 0.85);
		alb = vec3(0.75, 0.72, 0.65) * (1.0 - kumiko * 0.8);
		rough = 0.85;
	} else if (type < 0.75) {
		// shop interior: ceiling glow, shelves, product dots, silhouettes
		float ceiling = smoothstep(0.55, 1.0, n01.y);
		vec3 base = light * (0.45 + 0.6 * ceiling);
		float shelf = step(0.82, fract(n01.y * 5.0)) * step(n01.y, 0.8);
		vec2 cell = floor(vec2(uv.x * 7.0, n01.y * 5.0));
		vec3 prod = vec3(hash21(cell), hash21(cell + 3.1), hash21(cell + 7.7));
		float pmask = step(0.35, hash21(cell + 1.3)) * step(n01.y, 0.8) * step(0.15, n01.y) * (1.0 - shelf);
		base = mix(base, base * (0.45 + prod * 0.9), pmask * 0.7);
		base *= 1.0 - shelf * 0.6;
		// silhouettes of a couple of customers
		float person = 0.0;
		for (int i = 0; i < 2; i++) {
			float px = hash21(vec2(float(i) * 7.1, floor(sz.x * 3.0))) * sz.x;
			float dx = abs(uv.x - px);
			float body = step(dx, 0.2) * step(uv.y, 1.45) * step(0.0, uv.y);
			float head = step(length(vec2(dx, uv.y - 1.6)), 0.12);
			person = max(person, max(body, head) * step(0.4, hash21(vec2(float(i), sz.y * 9.0))));
		}
		base *= 1.0 - person * 0.75;
		// mullions
		frame = max(frame, step(abs(fract(uv.x / 1.8) - 0.5), 0.012) * step(1.8, sz.x));
		frame = max(frame, step(abs(uv.y - 2.2), 0.02));
		emis = base * 0.7;
		alb = vec3(0.02);
		rough = 0.04;
	} else {
		// curtained window: soft fabric folds, warm glow
		float folds = 0.75 + 0.25 * sin(uv.x * 22.0 + d * 3.0);
		emis = light * folds * (0.7 + 0.3 * n01.y);
		alb = vec3(0.2, 0.18, 0.15);
		rough = 0.08;
		frame = max(frame, step(abs(uv.x - sz.x * 0.5), 0.02));
	}

	// snow on the sill / lower frame
	float sill_snow = step(uv.y, 0.05) * step(0.6, d);
	ALBEDO = mix(alb, frame_color, frame);
	ALBEDO = mix(ALBEDO, vec3(0.85, 0.88, 0.93), sill_snow);
	EMISSION = emis * emission_scale * (1.0 - frame) * (1.0 - sill_snow);
	ROUGHNESS = mix(rough, 0.6, max(frame, sill_snow));
	METALLIC = metal;
	SPECULAR = 0.6;
}
