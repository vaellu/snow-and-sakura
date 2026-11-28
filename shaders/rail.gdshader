// Steel rails: polished, anisotropic running surface on the head, rusty
// brown web/foot. The polished band is derived from object-space position.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 rust_a : source_color = vec3(0.24, 0.12, 0.07);
uniform vec3 rust_b : source_color = vec3(0.12, 0.07, 0.05);
uniform vec3 steel : source_color = vec3(0.78, 0.78, 0.8);

uniform float head_y = 0.15;

varying vec3 v_opos;
varying vec3 v_onrm;

void vertex() {
	v_opos = VERTEX;
	v_onrm = NORMAL;
}

void fragment() {
	float n = texture(detail_tex, UV * vec2(0.08, 1.5)).r;
	float n2 = texture(detail_tex, UV * vec2(0.9, 4.0) + 0.3).r;
	// polished running band: top of the head and the gauge-side face of the head
	float polished = smoothstep(0.8, 0.95, v_onrm.y) * step(head_y, v_opos.y);
	polished = max(polished, step(0.115, v_opos.y) * step(0.7, abs(v_onrm.z)) * 0.6);
	vec3 rust = mix(rust_b, rust_a, n) * (0.7 + 0.6 * n2);
	ALBEDO = mix(rust, steel * (0.9 + 0.1 * n2), polished);
	METALLIC = mix(0.35, 1.0, polished);
	ROUGHNESS = mix(0.8, 0.16 + 0.08 * n2, polished);
	// brushed along the rail: anisotropy follows the UV.x (length) tangent
	ANISOTROPY = 0.85 * polished;
	ANISOTROPY_FLOW = vec2(1.0, 0.0);
	// thin film of snow on the rusty foot, none on the polished head
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float snow = smoothstep(0.75, 0.9, up) * (1.0 - polished) * smoothstep(0.35, 0.6, n);
	ALBEDO = mix(ALBEDO, vec3(0.86, 0.89, 0.95), snow);
	ROUGHNESS = mix(ROUGHNESS, 0.65, snow);
	METALLIC = mix(METALLIC, 0.0, snow);
}
