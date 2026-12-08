## Procedural material library. Every texture is generated at runtime from
## FastNoiseLite (no external image assets). Materials are cached by name.
extends RefCounted

const SURFACE := preload("res://shaders/surface.gdshader")
const ASPHALT := preload("res://shaders/asphalt.gdshader")
const BALLAST := preload("res://shaders/ballast.gdshader")
const L := preload("res://scripts/proc/layout.gd")

static var _tex: Dictionary = {}
static var _mat: Dictionary = {}

# --------------------------------------------------------------------------
# Noise textures
# --------------------------------------------------------------------------
static func noise_tex(key: String, type: int, freq: float, octaves: int, as_normal: bool,
		bump := 8.0, size := 512, seed := 1, cellular_return := FastNoiseLite.RETURN_DISTANCE) -> NoiseTexture2D:
	var k := "%s_%s" % [key, "n" if as_normal else "d"]
	if _tex.has(k):
		return _tex[k]
	var n := FastNoiseLite.new()
	n.noise_type = type
	n.seed = seed
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = octaves
	n.fractal_lacunarity = 2.0
	n.fractal_gain = 0.5
	if type == FastNoiseLite.TYPE_CELLULAR:
		n.cellular_return_type = cellular_return
		n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		n.cellular_jitter = 1.0
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.seamless_blend_skirt = 0.15
	t.noise = n
	t.normalize = true
	t.generate_mipmaps = true
	if as_normal:
		t.as_normal_map = true
		t.bump_strength = bump
	_tex[k] = t
	return t

static func detail() -> NoiseTexture2D:
	return noise_tex("detail", FastNoiseLite.TYPE_PERLIN, 0.012, 6, false, 0.0, 1024, 7)

static func detail_normal() -> NoiseTexture2D:
	return noise_tex("detailn", FastNoiseLite.TYPE_PERLIN, 0.012, 6, true, 6.0, 1024, 7)

static func fine_normal() -> NoiseTexture2D:
	return noise_tex("fine", FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.1, 4, true, 4.0, 512, 3)

static func cell_detail() -> NoiseTexture2D:
	return noise_tex("cell", FastNoiseLite.TYPE_CELLULAR, 0.09, 1, false, 0.0, 512, 11)

static func cell_normal() -> NoiseTexture2D:
	return noise_tex("cell", FastNoiseLite.TYPE_CELLULAR, 0.09, 1, true, 14.0, 512, 11)

## High-frequency layered grain (aggregate, wood rings, snow granules).
static func micro() -> NoiseTexture2D:
	return noise_tex("micro", FastNoiseLite.TYPE_SIMPLEX, 0.09, 4, false, 0.0, 1024, 23)

static func micro_normal() -> NoiseTexture2D:
	return noise_tex("micro", FastNoiseLite.TYPE_SIMPLEX, 0.09, 4, true, 5.0, 1024, 23)

## Cellular edge distance (F2 - F1): thin dark lines = hairline cracks.
static func cracks() -> NoiseTexture2D:
	return noise_tex("cracks", FastNoiseLite.TYPE_CELLULAR, 0.04, 1, false, 0.0, 512, 31, FastNoiseLite.RETURN_DISTANCE2_SUB)

# --------------------------------------------------------------------------
# Surface presets (surface.gdshader)
# --------------------------------------------------------------------------
const PRESETS := {
	"plaster": {"albedo": Color(0.86, 0.84, 0.79), "albedo_b": Color(0.74, 0.71, 0.66), "roughness": 0.9, "pattern": 8, "grime": 0.4, "normal_strength": 0.1, "detail_contrast": 0.3, "tex_scale": 0.8, "micro_normal_strength": 0.3, "micro_scale": 5.0, "wall_cracks": 0.8},
	"plaster_dark": {"albedo": Color(0.22, 0.22, 0.23), "albedo_b": Color(0.13, 0.13, 0.14), "roughness": 0.85, "grime": 0.3},
	"wood_dark": {"albedo": Color(0.24, 0.14, 0.08), "albedo_b": Color(0.10, 0.06, 0.035), "roughness": 0.72, "pattern": 1, "pattern_size": 0.21, "grime": 0.25, "normal_strength": 0.35, "parallax_depth": 0.008, "knots": 0.18},
	"wood_bengara": {"albedo": Color(0.36, 0.13, 0.07), "albedo_b": Color(0.17, 0.06, 0.035), "roughness": 0.7, "pattern": 1, "pattern_size": 0.19, "grime": 0.3, "parallax_depth": 0.008, "knots": 0.15},
	"wood_lattice": {"albedo": Color(0.27, 0.16, 0.09), "albedo_b": Color(0.12, 0.07, 0.04), "roughness": 0.65, "pattern": 1, "pattern_size": 0.045, "grime": 0.1, "closeup": 0.15},
	"wood_siding": {"albedo": Color(0.2, 0.13, 0.09), "albedo_b": Color(0.08, 0.05, 0.035), "roughness": 0.78, "pattern": 2, "pattern_size": 0.2, "grime": 0.2, "parallax_depth": 0.02},
	"wood_light": {"albedo": Color(0.74, 0.55, 0.35), "albedo_b": Color(0.52, 0.35, 0.2), "roughness": 0.42, "pattern": 1, "pattern_size": 0.3, "grime": 0.0, "snow_amount": 0.0, "wetness": 0.0, "normal_strength": 0.15},
	"wood_floor": {"albedo": Color(0.42, 0.27, 0.15), "albedo_b": Color(0.24, 0.14, 0.07), "roughness": 0.58, "pattern": 1, "pattern_size": 0.16, "grime": 0.0, "snow_amount": 0.0, "wetness": 0.0, "normal_strength": 0.1},
	"wood_counter": {"albedo": Color(0.62, 0.44, 0.26), "albedo_b": Color(0.42, 0.27, 0.14), "roughness": 0.28, "pattern": 1, "pattern_size": 0.6, "grime": 0.0, "snow_amount": 0.0, "wetness": 0.0, "normal_strength": 0.05},
	"roof_kawara": {"albedo": Color(0.30, 0.32, 0.36), "albedo_b": Color(0.11, 0.12, 0.14), "roughness": 0.55, "metallic": 0.05, "pattern": 3, "pattern_size": 0.27, "grime": 0.0, "snow_threshold": 0.45, "micro_normal_strength": 0.15, "parallax_depth": 0.05, "moss": 0.35},
	"roof_metal": {"albedo": Color(0.25, 0.3, 0.34), "albedo_b": Color(0.18, 0.2, 0.22), "roughness": 0.4, "metallic": 0.6, "pattern": 6, "pattern_size": 0.4, "snow_threshold": 0.45},
	"concrete": {"albedo": Color(0.58, 0.58, 0.56), "albedo_b": Color(0.45, 0.45, 0.44), "roughness": 0.9, "grime": 0.6, "normal_strength": 0.15, "detail_contrast": 0.4, "tex_scale": 0.8, "grain_amount": 0.5, "micro_normal_strength": 0.3, "formwork": 1.0, "wall_cracks": 0.5},
	"concrete_tile": {"albedo": Color(0.66, 0.64, 0.6), "albedo_b": Color(0.5, 0.48, 0.45), "roughness": 0.85, "pattern": 4, "pattern_size": 0.9, "grime": 0.5, "parallax_depth": 0.01, "wall_cracks": 0.35},
	"tile_white": {"albedo": Color(0.8, 0.8, 0.78), "albedo_b": Color(0.7, 0.7, 0.68), "roughness": 0.25, "pattern": 4, "pattern_size": 0.15, "grime": 0.0, "snow_amount": 0.0, "wetness": 0.0, "normal_strength": 0.05},
	"sidewalk": {"albedo": Color(0.5, 0.5, 0.48), "albedo_b": Color(0.36, 0.36, 0.35), "roughness": 0.8, "pattern": 4, "pattern_size": 0.4, "snow_patchiness": 0.52, "wetness": 0.75, "snow_edge_mode": 1, "snow_edges": Vector2(4.2, 6.4), "tenji": 1.0, "crack_amount": 0.9, "grain_amount": 0.7, "micro_normal_strength": 0.35, "parallax_depth": 0.012, "covers": 1.0},
	"curb": {"albedo": Color(0.62, 0.62, 0.6), "albedo_b": Color(0.44, 0.44, 0.43), "roughness": 0.85, "snow_patchiness": 0.55, "wetness": 0.7, "snow_edge_mode": 1, "snow_edges": Vector2(4.1, 6.4), "grain_amount": 0.6, "micro_normal_strength": 0.3},
	"pavers": {"albedo": Color(0.44, 0.44, 0.46), "albedo_b": Color(0.26, 0.26, 0.28), "roughness": 0.7, "pattern": 5, "pattern_size": 0.36, "snow_patchiness": 0.58, "wetness": 0.85, "normal_strength": 0.4, "snow_edge_mode": 2, "snow_edges": Vector2(9.1, 13.0), "grain_amount": 0.4, "parallax_depth": 0.03, "moss": 0.35},
	"metal_dark": {"albedo": Color(0.13, 0.13, 0.14), "albedo_b": Color(0.08, 0.08, 0.09), "roughness": 0.45, "metallic": 0.7, "grime": 0.2, "rust": 0.2},
	"metal_galv": {"albedo": Color(0.55, 0.57, 0.6), "albedo_b": Color(0.4, 0.42, 0.44), "roughness": 0.45, "metallic": 0.8, "grime": 0.3, "rust": 0.35},
	"metal_shutter": {"albedo": Color(0.52, 0.54, 0.56), "albedo_b": Color(0.38, 0.4, 0.42), "roughness": 0.45, "metallic": 0.55, "pattern": 6, "pattern_size": 0.07, "grime": 0.5},
	"fence_green": {"albedo": Color(0.18, 0.3, 0.24), "albedo_b": Color(0.12, 0.2, 0.16), "roughness": 0.55, "metallic": 0.3, "rust": 0.3},
	"paint_white": {"albedo": Color(0.85, 0.85, 0.83), "albedo_b": Color(0.75, 0.75, 0.73), "roughness": 0.5, "grime": 0.3},
	"paint_red": {"albedo": Color(0.65, 0.07, 0.05), "albedo_b": Color(0.5, 0.05, 0.04), "roughness": 0.45},
	"ballast": {"albedo": Color(0.5, 0.47, 0.43), "albedo_b": Color(0.2, 0.19, 0.18), "roughness": 0.9, "pattern": 7, "snow_patchiness": 0.5, "wetness": 0.5, "normal_strength": 0.9, "tex_scale": 0.6, "parallax_depth": 0.04},
	"sleeper": {"albedo": Color(0.3, 0.25, 0.2), "albedo_b": Color(0.13, 0.1, 0.08), "roughness": 0.85, "normal_strength": 0.8, "tex_scale": 1.2, "grime": 0.0, "snow_threshold": 0.6},
	"bark": {"albedo": Color(0.26, 0.2, 0.18), "albedo_b": Color(0.1, 0.08, 0.075), "roughness": 0.92, "normal_strength": 1.1, "tex_scale": 2.2, "grime": 0.0, "snow_threshold": 0.74, "wetness": 0.55, "pattern": 14},
	"stone_wall": {"albedo": Color(0.42, 0.42, 0.42), "albedo_b": Color(0.24, 0.24, 0.25), "roughness": 0.85, "pattern": 4, "pattern_size": 0.62, "normal_strength": 0.8, "grain_amount": 0.6, "grime": 0.5, "snow_threshold": 0.6, "parallax_depth": 0.05, "moss": 0.8},
	"earth_plaster": {"albedo": Color(0.7, 0.55, 0.36), "albedo_b": Color(0.55, 0.41, 0.25), "roughness": 0.9, "grime": 0.55, "normal_strength": 0.15, "detail_contrast": 0.4, "micro_normal_strength": 0.5, "micro_scale": 4.0, "wall_cracks": 0.6},
	"straw": {"albedo": Color(0.78, 0.64, 0.38), "albedo_b": Color(0.5, 0.38, 0.2), "roughness": 0.97, "pattern": 1, "pattern_size": 0.025, "normal_strength": 0.9, "grime": 0.15, "wetness": 0.2, "parallax_depth": 0.006},
	"shikkui_warm": {"albedo": Color(0.84, 0.79, 0.69), "albedo_b": Color(0.72, 0.66, 0.56), "roughness": 0.9, "pattern": 8, "grime": 0.45, "normal_strength": 0.1, "micro_normal_strength": 0.3, "micro_scale": 5.0, "wall_cracks": 0.6},
	"tsuchikabe": {"albedo": Color(0.6, 0.46, 0.29), "albedo_b": Color(0.46, 0.34, 0.2), "roughness": 0.96, "pattern": 9, "grime": 0.35, "normal_strength": 0.2, "micro_normal_strength": 0.4, "micro_scale": 6.0, "wall_cracks": 0.5},
	"half_timber": {"albedo": Color(0.86, 0.84, 0.78), "albedo_b": Color(0.74, 0.71, 0.65), "roughness": 0.9, "pattern": 10, "grime": 0.35, "normal_strength": 0.1, "micro_normal_strength": 0.3, "micro_scale": 5.0, "wall_cracks": 0.4},
	"half_timber_ochre": {"albedo": Color(0.72, 0.6, 0.43), "albedo_b": Color(0.6, 0.48, 0.33), "roughness": 0.92, "pattern": 10, "grime": 0.35, "normal_strength": 0.1, "micro_normal_strength": 0.35, "micro_scale": 5.0, "wall_cracks": 0.4},
	"namako": {"albedo": Color(0.1, 0.1, 0.11), "albedo_b": Color(0.05, 0.05, 0.06), "roughness": 0.4, "pattern": 11, "grime": 0.2, "normal_strength": 0.1, "micro_normal_strength": 0.15},
	"mosaic_brown": {"albedo": Color(0.46, 0.3, 0.2), "albedo_b": Color(0.3, 0.19, 0.12), "roughness": 0.3, "pattern": 12, "grime": 0.35, "normal_strength": 0.05, "micro_normal_strength": 0.05},
	"mosaic_beige": {"albedo": Color(0.78, 0.7, 0.56), "albedo_b": Color(0.62, 0.54, 0.4), "roughness": 0.3, "pattern": 12, "grime": 0.35, "normal_strength": 0.05, "micro_normal_strength": 0.05},
	"mosaic_green": {"albedo": Color(0.36, 0.46, 0.4), "albedo_b": Color(0.22, 0.32, 0.27), "roughness": 0.3, "pattern": 12, "grime": 0.35, "normal_strength": 0.05, "micro_normal_strength": 0.05},
	"mortar": {"albedo": Color(0.72, 0.7, 0.64), "albedo_b": Color(0.56, 0.54, 0.49), "roughness": 0.93, "pattern": 13, "grime": 0.55, "normal_strength": 0.15, "micro_normal_strength": 0.55, "micro_scale": 6.0, "wall_cracks": 0.6},
	"jurakukabe": {"albedo": Color(0.74, 0.62, 0.46), "albedo_b": Color(0.64, 0.52, 0.37), "roughness": 0.95, "pattern": 9, "grime": 0.05, "snow_amount": 0.0, "wetness": 0.0, "normal_strength": 0.1, "micro_normal_strength": 0.3, "micro_scale": 7.0, "closeup": 0.4},
	"hinoki_panel": {"albedo": Color(0.8, 0.64, 0.44), "albedo_b": Color(0.62, 0.46, 0.29), "roughness": 0.5, "pattern": 1, "pattern_size": 0.11, "grime": 0.0, "snow_amount": 0.0, "wetness": 0.0, "normal_strength": 0.08, "knots": 0.08, "closeup": 0.3},
	"doma": {"albedo": Color(0.34, 0.33, 0.31), "albedo_b": Color(0.22, 0.21, 0.2), "roughness": 0.7, "pattern": 5, "pattern_size": 0.32, "snow_amount": 0.0, "wetness": 0.0, "grime": 0.0, "normal_strength": 0.4, "parallax_depth": 0.012, "closeup": 0.4},
	"tatami": {"albedo": Color(0.66, 0.6, 0.38), "albedo_b": Color(0.52, 0.46, 0.27), "roughness": 0.85, "pattern": 1, "pattern_size": 0.014, "snow_amount": 0.0, "wetness": 0.0, "grime": 0.0, "normal_strength": 0.2, "closeup": 0.3},
	"yakisugi": {"albedo": Color(0.07, 0.065, 0.06), "albedo_b": Color(0.025, 0.022, 0.02), "roughness": 0.85, "pattern": 1, "pattern_size": 0.17, "normal_strength": 0.9, "grime": 0.1, "knots": 0.12, "parallax_depth": 0.008, "charred": 1.0},
	"tunnel_dark": {"albedo": Color(0.035, 0.035, 0.04), "albedo_b": Color(0.02, 0.02, 0.025), "roughness": 0.95, "snow_amount": 0.0, "wetness": 0.6, "grime": 0.0},
	"snow": {"albedo": Color(0.9, 0.92, 0.97), "albedo_b": Color(0.8, 0.83, 0.9), "roughness": 0.6, "snow_threshold": -2.0, "normal_strength": 0.3, "tex_scale": 0.3, "closeup": 0.15},
	"snow_dirty": {"albedo": Color(0.5, 0.5, 0.52), "albedo_b": Color(0.3, 0.3, 0.32), "roughness": 0.5, "snow_threshold": 0.35, "normal_strength": 0.6, "tex_scale": 0.6, "wetness": 0.6},
	"mountain": {"albedo": Color(0.12, 0.14, 0.18), "albedo_b": Color(0.06, 0.07, 0.09), "roughness": 0.9, "snow_threshold": 0.45, "tex_scale": 0.004, "snow_patchiness": 0.2, "wetness": 0.0},
	"rubber": {"albedo": Color(0.05, 0.05, 0.05), "albedo_b": Color(0.03, 0.03, 0.03), "roughness": 0.6},
	"fabric_dark": {"albedo": Color(0.08, 0.09, 0.16), "albedo_b": Color(0.05, 0.05, 0.1), "roughness": 0.95, "snow_amount": 0.0, "wetness": 0.0},
	"ceramic_black": {"albedo": Color(0.04, 0.035, 0.035), "albedo_b": Color(0.02, 0.02, 0.02), "roughness": 0.15, "snow_amount": 0.0, "wetness": 0.0, "normal_strength": 0.0},
	"ceramic_white": {"albedo": Color(0.9, 0.88, 0.84), "albedo_b": Color(0.85, 0.83, 0.8), "roughness": 0.12, "snow_amount": 0.0, "wetness": 0.0, "normal_strength": 0.0},
	"steel_interior": {"albedo": Color(0.6, 0.6, 0.62), "albedo_b": Color(0.5, 0.5, 0.52), "roughness": 0.25, "metallic": 0.9, "snow_amount": 0.0, "wetness": 0.0},
	"vertex_paint": {"albedo": Color(1, 1, 1), "albedo_b": Color(0.9, 0.9, 0.9), "roughness": 0.5, "grime": 0.15, "normal_strength": 0.1},
}

static func surface(name: String, overrides := {}) -> ShaderMaterial:
	var key := name
	if not overrides.is_empty():
		key = name + str(overrides)
	if _mat.has(key):
		return _mat[key]
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	var is_gravel: bool = name == "ballast"
	m.set_shader_parameter("detail_tex", cell_detail() if is_gravel else detail())
	m.set_shader_parameter("normal_tex", cell_normal() if is_gravel else detail_normal())
	m.set_shader_parameter("micro_tex", micro())
	m.set_shader_parameter("micro_normal_tex", micro_normal())
	m.set_shader_parameter("crack_tex", cracks())
	m.set_shader_parameter("track_n2", Vector2(L.track_normal().x, L.track_normal().z))
	var p: Dictionary = PRESETS.get(name, {}).duplicate()
	p.merge(overrides, true)
	for k in p:
		m.set_shader_parameter(k, p[k])
	_mat[key] = m
	return m

static func asphalt() -> ShaderMaterial:
	if _mat.has("__asphalt"):
		return _mat["__asphalt"]
	var m := ShaderMaterial.new()
	m.shader = ASPHALT
	m.set_shader_parameter("detail_tex", detail())
	m.set_shader_parameter("normal_tex", fine_normal())
	m.set_shader_parameter("micro_tex", micro())
	m.set_shader_parameter("crack_tex", cracks())
	var n := L.track_normal()
	var d := L.track_dir()
	m.set_shader_parameter("track_n", Vector2(n.x, n.z))
	m.set_shader_parameter("track_d", Vector2(d.x, d.z))
	m.set_shader_parameter("road_half", L.ROAD_HALF)
	m.set_shader_parameter("crossing_half", L.CROSSING_HALF)
	m.set_shader_parameter("track_c", absf(L.TRACK_CENTERS[0]))
	m.set_shader_parameter("gauge", L.GAUGE)
	_mat["__asphalt"] = m
	return m

## Track ballast: procedural Voronoi stones, tinted by vertex colour.
static func ballast() -> ShaderMaterial:
	return shader_mat("__ballast", BALLAST, {"detail_tex": detail(), "micro_tex": micro()})

## Generic shader-material factory for the special-purpose shaders.
static func shader_mat(key: String, shader: Shader, params := {}) -> ShaderMaterial:
	if _mat.has(key):
		return _mat[key]
	var m := ShaderMaterial.new()
	m.shader = shader
	for k in params:
		m.set_shader_parameter(k, params[k])
	_mat[key] = m
	return m

static func std_emissive(key: String, col: Color, energy: float, unshaded := false) -> StandardMaterial3D:
	if _mat.has(key):
		return _mat[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat[key] = m
	return m

static func clear_cache() -> void:
	_tex.clear()
	_mat.clear()
