// Frosted, fogged-up shop window between the warm interior and the freezing
// street: ice crystals creeping in from the frame, a condensation haze with
// droplets, and a mip-blurred refraction of whatever lies behind the glass.
// UV = metres across the pane, UV2 = pane size.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D cell_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 haze_color : source_color = vec3(1.0, 0.82, 0.62);
uniform float haze_glow = 0.25;
uniform float frost_amount = 1.0;

void fragment() {
	vec2 uv = UV;
	vec2 sz = max(UV2, vec2(0.05));
	vec2 n01 = uv / sz;
	float edge = min(min(uv.x, sz.x - uv.x), min(uv.y, sz.y - uv.y));
	float n = texture(detail_tex, uv * 0.7).r;
	float n2 = texture(detail_tex, uv * 3.1 + 0.4).r;
	// fern-like frost crystals growing from the frame, denser at the bottom
	float reach = 0.16 + 0.12 * (1.0 - n01.y) + (n - 0.5) * 0.25 + (n2 - 0.5) * 0.1;
	float frost = (1.0 - smoothstep(reach - 0.05, reach + 0.02, edge)) * frost_amount;
	// condensation haze, wiped clearer in the middle
	float haze = 0.35 + 0.35 * smoothstep(0.6, 0.0, n01.y) + 0.25 * n;
	// droplets
	float c = texture(cell_tex, uv * 1.6).r;
	float drop = (1.0 - smoothstep(0.06, 0.14, c)) * (1.0 - frost) * step(0.45, n2);
	vec3 tn = texture(normal_tex, uv * 1.5).xyz * 2.0 - 1.0;
	vec2 refr = tn.xy * (0.004 + 0.01 * haze) + vec2(drop * (c - 0.1) * 0.08);
	float lod = mix(1.5, 5.5, clamp(haze * 0.8 + frost, 0.0, 1.0)) * (1.0 - drop * 0.8);
	vec3 bg = textureLod(screen_tex, clamp(SCREEN_UV + refr, vec2(0.001), vec2(0.999)), lod).rgb;
	if (any(isnan(bg)) || any(isinf(bg))) {
		bg = vec3(0.0);
	}
	bg = clamp(bg, vec3(0.0), vec3(64.0));
	vec3 glass = bg * mix(0.92, 0.75, haze);
	glass += haze_color * haze * haze_glow * (1.0 - frost);
	EMISSION = glass * (1.0 - frost * 0.85);
	ALBEDO = mix(vec3(0.03), vec3(0.88, 0.92, 0.97), frost * (0.7 + 0.3 * n2));
	ROUGHNESS = mix(0.05, 0.75, max(frost, haze * 0.3));
	SPECULAR = 0.6;
	ALPHA = 1.0;
}
