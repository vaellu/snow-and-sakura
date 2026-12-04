// Paper lantern (chōchin / bonbori): glowing washi stretched over bamboo ribs,
// lacquered black caps. Vertex colour = paper colour; object-space y used for
// ribs (lantern mesh spans y in [-0.5, 0.5] * height).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float height = 0.6;
uniform float glow = 5.0;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 v_opos;

void vertex() {
	v_opos = VERTEX;
}

void fragment() {
	float y = v_opos.y / height + 0.5;
	float cap = clamp(1.0 - smoothstep(0.066, 0.074, y) + smoothstep(0.926, 0.934, y), 0.0, 1.0);
	float ribs = smoothstep(0.75, 1.0, abs(sin(y * 3.14159 * 18.0)));
	float d = texture(detail_tex, v_opos.xz * 2.0 + vec2(v_opos.y)).r;
	float center = sin(clamp(y, 0.0, 1.0) * 3.14159);
	vec3 paper = COLOR.rgb;
	// lit from inside: the body glows most where we look through it face-on,
	// the silhouette (grazing, more paper layers) reads darker and warmer
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 warm = mix(paper * vec3(1.0, 0.78, 0.6), paper, pow(facing, 0.7));
	vec3 e = warm * glow * (0.45 + 0.55 * center) * mix(0.55, 1.0, pow(facing, 0.6)) * (1.0 - ribs * 0.45) * (0.9 + 0.2 * d);
	ALBEDO = mix(paper * 0.6, vec3(0.02), cap);
	EMISSION = e * (1.0 - cap);
	ROUGHNESS = mix(0.8, 0.25, cap);
	BACKLIGHT = paper * 0.5 * (1.0 - cap);
}
