// One-off bake: draws a 4x4 atlas of Somei Yoshino blossom clusters
// (five notched petals, pink centres, stamens) into a SubViewport. The result
// is reused by the blossom cards so the per-pixel flower maths runs once at
// startup instead of for every card fragment every frame.
shader_type canvas_item;

uniform vec3 petal_color : source_color = vec3(1.0, 0.93, 0.95);
uniform vec3 petal_edge : source_color = vec3(1.0, 0.82, 0.88);
uniform vec3 center_color : source_color = vec3(0.78, 0.22, 0.38);

float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }

void fragment() {
	vec2 g = UV * 4.0;
	vec2 cell = floor(g);
	// small margin inside each cell so mipmaps don't bleed between variants
	vec2 uv = (fract(g) - 0.5) * 2.0 / 0.92;
	float seed = cell.x + cell.y * 4.0 + 1.0;
	float alpha = 0.0;
	float center = 0.0;
	float rim = 0.0;
	float stamen = 0.0;
	for (int i = 0; i < 7; i++) {
		float fi = float(i) + seed * 7.0;
		vec2 c = vec2(hash11(fi * 1.7) * 2.0 - 1.0, hash11(fi * 3.1 + 0.4) * 2.0 - 1.0) * 0.55;
		float size = mix(0.22, 0.36, hash11(fi * 5.3));
		float rot = hash11(fi * 9.7) * 6.2831;
		vec2 q = (uv - c) / size;
		float r = length(q);
		float a = atan(q.y, q.x) + rot;
		float lobe = abs(cos(a * 2.5));
		float pr = 0.55 + 0.45 * sqrt(lobe) - 0.16 * smoothstep(0.92, 1.0, lobe);
		if (r < pr) {
			alpha = 1.0;
			center = max(center, 1.0 - smoothstep(0.05, 0.38, r));
			rim = max(rim, smoothstep(pr - 0.25, pr, r));
			stamen = max(stamen, step(0.9, abs(cos(a * 9.0))) * step(r, 0.35) * step(0.12, r));
		}
	}
	if (max(abs(uv.x), abs(uv.y)) > 1.0) {
		alpha = 0.0;
	}
	vec3 col = mix(petal_color, petal_edge, rim * 0.5);
	col = mix(col, center_color, center * 0.4);
	col = mix(col, vec3(0.95, 0.85, 0.5), stamen * 0.7);
	COLOR = vec4(col * alpha, alpha);
}
