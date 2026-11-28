// Somei Yoshino blossom cluster card. Each MultiMesh instance is a quad
// carrying a procedurally drawn bunch of five-petalled flowers (notched
// petals, darker pink centres, stamens). INSTANCE_CUSTOM.a = colour variation.
// Up-facing clusters catch a dusting of snow.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

uniform vec3 petal_color : source_color = vec3(1.0, 0.93, 0.95);
uniform vec3 petal_edge : source_color = vec3(1.0, 0.82, 0.88);
uniform vec3 center_color : source_color = vec3(0.78, 0.22, 0.38);
uniform vec3 snow_color : source_color = vec3(0.92, 0.94, 0.98);
uniform float snow_amount = 0.55;

varying float v_var;
varying vec3 v_wnrm;

float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }

void vertex() {
	v_var = INSTANCE_CUSTOM.a;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float alpha = 0.0;
	float center = 0.0;
	float rim = 0.0;
	float stamen = 0.0;
	float seed = floor(v_var * 97.0);
	for (int i = 0; i < 7; i++) {
		float fi = float(i) + seed * 7.0;
		vec2 c = vec2(hash11(fi * 1.7) * 2.0 - 1.0, hash11(fi * 3.1 + 0.4) * 2.0 - 1.0) * 0.58;
		float size = mix(0.22, 0.36, hash11(fi * 5.3));
		float rot = hash11(fi * 9.7) * 6.2831;
		vec2 q = (uv - c) / size;
		float r = length(q);
		float a = atan(q.y, q.x) + rot;
		float lobe = abs(cos(a * 2.5));
		float pr = 0.55 + 0.45 * sqrt(lobe);
		// notch at the petal tip
		pr -= 0.16 * smoothstep(0.92, 1.0, lobe);
		if (r < pr) {
			alpha = 1.0;
			center = max(center, 1.0 - smoothstep(0.05, 0.38, r));
			rim = max(rim, smoothstep(pr - 0.25, pr, r));
			float st = step(0.9, abs(cos(a * 9.0))) * step(r, 0.35) * step(0.12, r);
			stamen = max(stamen, st);
		}
	}
	if (alpha < 0.5) {
		discard;
	}
	vec3 col = mix(petal_color, petal_edge, rim * 0.5);
	col = mix(col, center_color, center * 0.4);
	col = mix(col, vec3(0.95, 0.85, 0.5), stamen * 0.7);
	col *= 0.85 + 0.3 * v_var;
	float snow = smoothstep(0.35, 0.85, v_wnrm.y) * snow_amount * step(0.4, hash11(seed + 3.0));
	col = mix(col, snow_color, snow * 0.7);
	ALBEDO = col;
	ROUGHNESS = 0.55;
	SPECULAR = 0.3;
	// thin petals glow pink when a streetlamp or lantern sits behind them
	BACKLIGHT = mix(petal_color, vec3(1.0, 0.7, 0.8), 0.4) * 0.95;
	RIM = 0.35;
	RIM_TINT = 0.6;
	AO = 0.85 + 0.15 * (1.0 - center);
}
