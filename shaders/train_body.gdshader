// Stainless-steel commuter EMU car body (original livery: sky-blue band with a
// thin sakura-pink pinstripe). Object space: x along the car (-L/2..L/2),
// y up from the body floor (0..2.95), z across (+-1.45).
// Lit passenger windows with seat-backs, grab rails and hanging straps, doors,
// corrugated lower panels, snow collecting on the roof.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float car_length = 19.8;
uniform vec3 band_color : source_color = vec3(0.1, 0.55, 0.85);
uniform vec3 pin_color : source_color = vec3(0.95, 0.55, 0.7);
uniform vec3 interior_light : source_color = vec3(1.0, 0.97, 0.9);
uniform float interior_energy = 1.5;
uniform float seed = 0.0;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 v_opos;
varying vec3 v_onrm;
varying vec3 v_wnrm;

float hash21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }

void vertex() {
	v_opos = VERTEX;
	v_onrm = NORMAL;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = v_opos;
	vec3 n = normalize(v_onrm + vec3(0.0, 1e-5, 0.0));
	float d = texture(detail_tex, p.xy * vec2(0.15, 0.5) + p.z).r;
	vec3 steel = vec3(0.62, 0.64, 0.67) * (0.92 + 0.12 * d);
	vec3 alb = steel;
	float metal = 0.85;
	float rough = 0.32;
	vec3 emis = vec3(0.0);
	bool side = abs(n.z) > 0.8 && abs(n.x) < 0.5;
	bool end_face = abs(n.x) > 0.8;
	float half_l = car_length * 0.5;

	if (side) {
		// corrugated lower skirt
		if (p.y < 0.9) {
			float rib = sin(p.x * 31.4);
			alb *= 0.9 + 0.1 * rib;
		}
		// livery band + pinstripe
		float band = step(0.72, p.y) * step(p.y, 0.95);
		float pin = step(0.98, p.y) * step(p.y, 1.02);
		alb = mix(alb, band_color, band);
		alb = mix(alb, pin_color, pin);
		metal = mix(metal, 0.2, max(band, pin));
		rough = mix(rough, 0.35, max(band, pin));
		// doors: 4 per side
		float door = 0.0;
		float dwin = 0.0;
		for (int i = 0; i < 4; i++) {
			float dc = (-0.75 + 0.5 * float(i)) * (car_length - 2.0) * 0.5 * 1.0;
			dc = mix(-half_l + 2.4, half_l - 2.4, float(i) / 3.0);
			float dx = abs(p.x - dc);
			float in_door = step(dx, 0.65) * step(0.05, p.y) * step(p.y, 2.05);
			door = max(door, in_door);
			// door windows: two panes, split by the door seam
			float dw = step(dx, 0.58) * step(0.06, dx) * step(1.05, p.y) * step(p.y, 1.95);
			dwin = max(dwin, dw);
			// door outline
			float edge = (1.0 - step(0.03, abs(dx - 0.65))) * in_door + (1.0 - step(0.015, dx)) * in_door;
			alb *= 1.0 - edge * 0.6;
		}
		// passenger windows between the doors
		float pwin = 0.0;
		float seg = mod(p.x + half_l, (car_length - 4.8) / 3.0);
		float win_x = step(1.0, seg) * step(seg, (car_length - 4.8) / 3.0 - 1.0);
		pwin = win_x * step(1.08, p.y) * step(p.y, 2.0) * (1.0 - door) * step(abs(p.x), half_l - 0.9);
		float win = max(pwin, dwin);
		if (win > 0.5) {
			// interior: ceiling strip lights, seat backs, standing passengers
			float h = (p.y - 1.05) / 0.95;
			vec3 inside = interior_light * (0.55 + 0.45 * smoothstep(0.6, 1.0, h));
			float seatback = step(h, 0.28) * (0.6 + 0.4 * step(0.5, fract(p.x * 1.1)));
			inside *= 1.0 - seatback * 0.45;
			// overhead grab rail with hanging strap handles (tsurikawa)
			float rail = step(abs(h - 0.86), 0.012);
			float sx = fract(p.x * 2.2 + seed);
			float strap = step(abs(sx - 0.5), 0.015) * step(0.7, h) * step(h, 0.86);
			float ring = step(abs(length(vec2((sx - 0.5) * 0.45, h - 0.68)) - 0.03), 0.008);
			inside *= 1.0 - max(rail, max(strap, ring)) * 0.55;
			// window pillars / frame
			float frame = step(abs(fract(p.x / 1.55) - 0.5), 0.02) * pwin;
			inside *= 1.0 - frame;
			emis = inside * interior_energy;
			alb = vec3(0.02);
			metal = 0.0;
			rough = 0.05;
		}
	} else if (end_face) {
		// gangway end / cab front handled by separate meshes; plain steel here
		alb *= 0.85;
	} else if (n.y > 0.3) {
		// roof: darker grey-painted, collects snow
		alb = vec3(0.35, 0.36, 0.38) * (0.85 + 0.2 * d);
		metal = 0.3;
		rough = 0.6;
		float snow = smoothstep(0.5, 0.8, n.y + (d - 0.5) * 0.5);
		alb = mix(alb, vec3(0.86, 0.89, 0.95), snow);
		rough = mix(rough, 0.65, snow);
		metal = mix(metal, 0.0, snow);
	} else if (n.y < -0.3) {
		alb = vec3(0.06);
		metal = 0.2;
		rough = 0.7;
	}
	ALBEDO = alb;
	METALLIC = metal;
	ROUGHNESS = rough;
	EMISSION = emis;
	SPECULAR = 0.5;
}
