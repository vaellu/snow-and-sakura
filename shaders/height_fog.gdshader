// Ground mist with exponential height falloff and slow drifting density noise.
shader_type fog;

uniform float base_density = 0.035;
uniform float falloff = 0.32;
uniform vec3 albedo : source_color = vec3(0.78, 0.82, 0.95);
uniform vec3 emission : source_color = vec3(0.012, 0.014, 0.03);

float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vnoise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fog() {
	float h = max(WORLD_POSITION.y, 0.0);
	float d = base_density * exp(-h * falloff);
	vec3 p = WORLD_POSITION * 0.06 + vec3(TIME * 0.015, 0.0, TIME * 0.01);
	float n = vnoise(p) * 0.6 + vnoise(p * 2.7) * 0.4;
	d *= 0.45 + 1.1 * n;
	// soften the box edges
	vec3 e = clamp((1.0 - abs(UVW * 2.0 - 1.0)) * 6.0, 0.0, 1.0);
	d *= e.x * e.z * e.y;
	DENSITY = d;
	ALBEDO = albedo;
	EMISSION = emission;
}
