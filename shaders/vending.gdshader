// Jidōhanbaiki front panel: backlit product display (rows of cans/bottles
// with price lights), illuminated header band, coin/bill panel and dispenser.
// UV = metres (0..1 x 0..1.83). Vertex colour = machine body colour.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float glow = 3.0;
uniform float seed = 0.0;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

float hash21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }

void fragment() {
	vec2 uv = UV;
	vec3 body = COLOR.rgb;
	vec3 alb = body;
	vec3 emis = vec3(0.0);
	float rough = 0.35;
	float s = seed + COLOR.r * 13.0 + COLOR.b * 7.0;

	// header band
	if (uv.y > 1.7 && uv.y < 1.8 && uv.x > 0.05 && uv.x < 0.95) {
		emis = mix(vec3(1.0), body * 1.4 + 0.2, 0.5) * 1.1;
		alb = vec3(0.1);
	}
	// product window
	if (uv.y > 0.98 && uv.y < 1.68 && uv.x > 0.05 && uv.x < 0.95) {
		vec2 w = (uv - vec2(0.05, 0.98)) / vec2(0.9, 0.7);
		vec3 back = vec3(0.92, 0.96, 1.0);
		float row = floor(w.y * 3.0);
		float colx = floor(w.x * 8.0);
		vec2 c = vec2(fract(w.x * 8.0), fract(w.y * 3.0));
		vec3 pc = vec3(hash21(vec2(colx, row) + s), hash21(vec2(colx, row) + s + 5.3), hash21(vec2(colx, row) + s + 9.1));
		pc = mix(pc, vec3(pc.r, pc.r * 0.4, 0.1), step(0.6, hash21(vec2(row, colx) + s + 2.0)));
		float can = step(box(c - vec2(0.5, 0.55), vec2(0.28, 0.3), 0.08), 0.0);
		float button = step(length(c - vec2(0.5, 0.12)), 0.08);
		float shelf = step(c.y, 0.2);
		vec3 col = back * (0.85 + 0.15 * w.y);
		col = mix(col, vec3(0.75, 0.78, 0.82), shelf);
		col = mix(col, pc * 0.9 + 0.05, can);
		vec3 btn = mix(vec3(0.1, 0.5, 1.0), vec3(1.0, 0.25, 0.1), step(0.75, hash21(vec2(colx, row) + s + 4.0)));
		col = mix(col, btn * 1.5, button);
		emis = col * 0.85;
		alb = col * 0.06;
		rough = 0.05;
	}
	// control panel
	if (uv.y > 0.42 && uv.y < 0.95 && uv.x > 0.62 && uv.x < 0.92) {
		alb = vec3(0.1);
		float slot = step(abs(uv.x - 0.77), 0.03) * step(abs(uv.y - 0.85), 0.006);
		float bill = step(abs(uv.x - 0.77), 0.07) * step(abs(uv.y - 0.72), 0.012);
		float lcd = step(abs(uv.x - 0.77), 0.1) * step(abs(uv.y - 0.6), 0.03);
		emis = vec3(0.1, 1.0, 0.4) * lcd * 0.8 + vec3(0.3, 0.6, 1.0) * bill;
		alb = mix(alb, vec3(0.0), slot);
	}
	// ad panel on the left lower door
	if (uv.y > 0.42 && uv.y < 0.95 && uv.x > 0.06 && uv.x < 0.58) {
		vec2 a = (uv - vec2(0.06, 0.42)) / vec2(0.52, 0.53);
		vec3 g = mix(body, vec3(1.0), 0.35 + 0.3 * a.y);
		float wave = step(abs(a.y - 0.4 - 0.1 * sin(a.x * 6.0 + s)), 0.06);
		emis = mix(g, vec3(1.0), wave) * 0.45;
		alb = g * 0.1;
	}
	// dispenser
	if (uv.y > 0.1 && uv.y < 0.33 && uv.x > 0.12 && uv.x < 0.88) {
		alb = vec3(0.02);
		emis = vec3(0.0);
		rough = 0.6;
	}
	float d = texture(detail_tex, uv * 3.0).r;
	ALBEDO = alb * (0.9 + 0.1 * d);
	EMISSION = emis * glow;
	ROUGHNESS = rough;
	SPECULAR = 0.6;
}
