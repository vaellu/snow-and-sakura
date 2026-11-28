// Single sakura petal: rounded teardrop with a notched tip, pale pink with a
// blush toward the base. With `flutter` > 0 (falling particles) the quad is
// rolled and curled per-instance over time so petals tumble on the wind.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 petal_color : source_color = vec3(1.0, 0.9, 0.93);
uniform vec3 base_color : source_color = vec3(0.93, 0.55, 0.65);
uniform float flutter = 1.0;
uniform float wet = 0.0;

varying float v_seed;

float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }

void vertex() {
	v_seed = hash11(float(INSTANCE_ID) * 0.37 + 0.1);
	if (flutter > 0.0) {
		float ph = TIME * (2.0 + 3.0 * v_seed) + v_seed * 40.0;
		float roll = sin(ph) * 1.4;
		float curl = 0.25 * sin(ph * 0.7);
		vec3 v = VERTEX;
		v.z += curl * v.x * v.x * 8.0;
		float c = cos(roll);
		float s = sin(roll);
		VERTEX = vec3(v.x, v.y * c - v.z * s, v.y * s + v.z * c);
		NORMAL = vec3(NORMAL.x, NORMAL.y * c - NORMAL.z * s, NORMAL.y * s + NORMAL.z * c);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;          // y: -1 base .. +1 tip
	float w = 0.62 * sqrt(max(0.0, 1.0 - p.y * p.y)) * (0.75 + 0.25 * (p.y + 1.0) * 0.5);
	float inside = step(abs(p.x), w);
	float notch = step(0.78 + abs(p.x) * 2.2, p.y);
	if (inside * (1.0 - notch) < 0.5) {
		discard;
	}
	float blush = 1.0 - smoothstep(-1.0, 0.1, p.y);
	vec3 col = mix(petal_color, base_color, blush * 0.6);
	col *= 0.9 + 0.2 * v_seed;
	ALBEDO = col;
	ROUGHNESS = mix(0.5, 0.12, wet);
	SPECULAR = 0.35;
	BACKLIGHT = petal_color * 0.6;
}
