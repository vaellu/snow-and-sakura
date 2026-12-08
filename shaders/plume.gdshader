// Soft vapour / chimney plume. The mesh is a plain strip (UV.x across, UV.y
// along); the vertex stage sweeps it along a curved centreline (buoyant rise,
// downwind bend, optional horizontal jet from a fan, slow meander) and turns
// it to face the camera around that axis, so it reads as a continuous column
// from any side. Density is domain-warped value noise advected up the plume
// inside a soft gaussian core: it fades in at the source, widens, thins and
// dissolves with height. Soft-particle depth fade hides every intersection
// with roofs and walls; the quad edges always carry zero alpha.
// The instance must have an identity basis (translation only): offsets are
// computed in world orientation.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform float height = 4.0;              // vertical rise (m)
uniform float drift = 2.5;               // downwind travel at the top (m)
uniform vec3 wind_dir = vec3(0.93, 0.0, 0.36);
uniform vec3 push = vec3(0.0);           // initial horizontal jet (fan outlets), m
uniform float width0 = 0.12;             // half-width at the source (m)
uniform float width1 = 1.2;              // half-width at the top (m)
uniform float opacity = 0.35;
uniform float rise_speed = 0.6;          // noise advection along the plume (m/s)
uniform float blob = 0.55;               // size of the turbulent eddies (m)
uniform float seed = 0.0;
uniform float meander = 0.25;            // lateral wander at the top (m)
uniform float fade_start = 0.4;          // fraction of the length where dissolving begins
uniform vec3 color_base : source_color = vec3(0.7, 0.7, 0.75);
uniform vec3 color_top : source_color = vec3(0.6, 0.64, 0.75);
uniform float brightness = 1.0;
uniform float soft_depth = 0.4;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying float v_t;
varying float v_x;
varying float v_w;

const float EDGE = 1.6;   // quad half-width in units of the plume half-width

vec3 centre(float t, float time) {
	float ph = time * 0.31 + seed * 6.2831;
	vec3 wd = normalize(wind_dir + vec3(1e-4, 0.0, 0.0));
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), wd));
	vec3 c = vec3(0.0, height * t, 0.0);
	c += wind_dir * drift * pow(t, 1.6);
	c += push * (1.0 - pow(1.0 - t, 3.0));
	float m = meander * t * t;
	c += side * m * (sin(ph + t * 4.0) * 0.6 + sin(ph * 1.7 + t * 8.0 + 1.3) * 0.4);
	c += wd * m * 0.4 * sin(ph * 1.3 + t * 6.0 + 2.1);
	c.y += m * 0.3 * sin(ph * 0.9 + t * 5.0);
	return c;
}

void vertex() {
	float t = UV.y;
	float time = TIME;
	vec3 c = centre(t, time);
	vec3 tang = centre(min(t + 0.02, 1.0), time) - centre(max(t - 0.02, 0.0), time);
	tang = normalize(tang + vec3(0.0, 1e-5, 0.0));
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz - origin;
	vec3 to_cam = normalize(cam - c);
	vec3 side = cross(tang, to_cam);
	if (length(side) < 1e-3) {
		side = vec3(1.0, 0.0, 0.0);
	}
	side = normalize(side);
	float w = mix(width0, width1, pow(t, 0.8));
	vec3 lp = c + side * (UV.x - 0.5) * 2.0 * w * EDGE;
	v_t = t;
	v_x = (UV.x - 0.5) * 2.0 * EDGE;
	v_w = w;
	vec4 wp = vec4(origin + lp, 1.0);
	VERTEX = (VIEW_MATRIX * wp).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(to_cam, 0.0)).xyz);
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(hash31(i), hash31(i + vec3(1.0, 0.0, 0.0)), f.x);
	float b = mix(hash31(i + vec3(0.0, 1.0, 0.0)), hash31(i + vec3(1.0, 1.0, 0.0)), f.x);
	float c = mix(hash31(i + vec3(0.0, 0.0, 1.0)), hash31(i + vec3(1.0, 0.0, 1.0)), f.x);
	float d = mix(hash31(i + vec3(0.0, 1.0, 1.0)), hash31(i + vec3(1.0, 1.0, 1.0)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

float fbm(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s / 0.9375;
}

void fragment() {
	float t = v_t;
	float x = v_x;
	float len = height + drift * 0.7 + length(push);
	// noise space: across in plume half-widths, along in metres advected upward
	float along = (t * len - TIME * rise_speed) / blob;
	vec3 np = vec3(x * 0.85 + seed * 13.0, along, TIME * 0.13 + seed * 5.0);
	vec3 warp = vec3(fbm(np * 0.6 + vec3(3.1, 0.0, 1.7)), fbm(np * 0.6 + vec3(8.4, 2.2, 0.0)), 0.0) - 0.5;
	vec3 wq = np + warp * vec3(1.4, 1.1, 0.0);
	float n = fbm(wq);
	float n2 = fbm(wq * 2.2 + vec3(5.0, 1.0, 2.0));
	// soft core, its edge eaten away by the turbulence
	float xe = abs(x) * (1.0 + (0.5 - n) * 0.9);
	float core = exp(-xe * xe * 1.35);
	float dens = core * clamp(n * 1.9 - 0.35, 0.0, 1.0) * (0.55 + 0.9 * n2);
	// thins as it spreads (conserves mass), fades in at the source, dissolves
	dens *= pow(clamp(width0 / v_w, 0.0, 1.0), 0.3);
	float fade_in = smoothstep(0.0, 0.07, t);
	float fade_out = 1.0 - smoothstep(fade_start, 1.0, t + (n - 0.5) * 0.35);
	float edge = 1.0 - smoothstep(EDGE - 0.45, EDGE - 0.05, abs(x));
	dens *= fade_in * fade_out * edge;
	// soft-particle fade against opaque geometry + near-camera fade
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vp.xyz /= vp.w;
	float scene_z = -vp.z;
	float frag_z = -VERTEX.z;
	float soft = clamp((scene_z - frag_z) / soft_depth, 0.0, 1.0);
	float near_fade = smoothstep(0.5, 1.8, frag_z);
	vec3 col = mix(color_base, color_top, smoothstep(0.0, 0.55, t));
	// thicker cores read a touch darker (self-shadowed), wisps lighter
	col *= (0.82 + 0.3 * n2) * mix(1.06, 0.9, clamp(dens * 1.5, 0.0, 1.0));
	ALBEDO = col * brightness;
	ALPHA = clamp(dens * opacity * soft * near_fade, 0.0, 1.0);
}
