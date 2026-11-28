// Blossom cluster card sampling the pre-baked flower atlas (see
// blossom_bake.gdshader). INSTANCE_CUSTOM.a picks the variant and tint.
// Up-facing clusters catch a dusting of snow; thin petals glow when backlit.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform vec3 petal_color : source_color = vec3(1.0, 0.93, 0.95);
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
	float idx = floor(v_var * 15.999);
	vec2 cell = vec2(mod(idx, 4.0), floor(idx / 4.0));
	vec4 t = texture(atlas, (cell + UV) * 0.25);
	vec3 col = t.rgb / max(t.a, 0.001);
	col *= 0.85 + 0.3 * v_var;
	float snow = smoothstep(0.35, 0.85, v_wnrm.y) * snow_amount * step(0.4, hash11(idx + 3.0));
	col = mix(col, snow_color, snow * 0.7);
	ALBEDO = col;
	ALPHA = clamp(t.a * 1.7, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.55;
	SPECULAR = 0.3;
	BACKLIGHT = mix(petal_color, vec3(1.0, 0.7, 0.8), 0.4) * 0.95;
	RIM = 0.35;
	RIM_TINT = 0.6;
}
