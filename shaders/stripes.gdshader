// Diagonal yellow/black safety stripes (crossing gate arms, posts, signs).
// Stripes follow an object-space axis; vertex colour alpha < 0.5 disables them
// (plain dark paint) so one material serves the whole crossing machine.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 color_a : source_color = vec3(0.95, 0.72, 0.05);
uniform vec3 color_b : source_color = vec3(0.025, 0.025, 0.025);
uniform float stripe_width = 0.22;
uniform vec3 axis = vec3(1.0, 0.0, 0.0);
uniform vec3 skew = vec3(0.0, 1.0, 0.0);
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 v_opos;
varying vec3 v_onrm;
varying vec3 v_wnrm;

void vertex() {
	v_opos = VERTEX;
	v_onrm = NORMAL;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float c = dot(v_opos, axis) + dot(v_opos, skew);
	float f = fract(c / (stripe_width * 2.0));
	float s = smoothstep(0.48, 0.52, f) - smoothstep(0.98, 1.0, f) + (1.0 - smoothstep(0.0, 0.02, f));
	vec3 base = mix(color_a, color_b, clamp(s, 0.0, 1.0));
	vec3 col = COLOR.rgb;
	base = mix(col, base, step(0.5, COLOR.a));
	float d = texture(detail_tex, v_opos.xy * 0.7 + v_opos.zx * 0.7).r;
	base *= 0.85 + 0.3 * d;
	float snow = smoothstep(0.8, 0.95, v_wnrm.y + (d - 0.5) * 0.3);
	ALBEDO = mix(base, vec3(0.86, 0.89, 0.95), snow);
	ROUGHNESS = mix(0.38 + 0.2 * d, 0.65, snow);
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
