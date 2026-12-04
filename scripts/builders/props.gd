## Shared street-furniture helpers: paper lanterns, vending machines, signs,
## AC units, potted plants. Used by town/streets/izakaya builders.
extends RefCounted

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const LANTERN := preload("res://shaders/lantern.gdshader")
const VENDING := preload("res://shaders/vending.gdshader")
const WINDOW := preload("res://shaders/window.gdshader")

static var _lantern_mesh: ArrayMesh
static var _fonts: Dictionary = {}

static func font(kind := "gothic") -> SystemFont:
	if _fonts.has(kind):
		return _fonts[kind]
	var f := SystemFont.new()
	if kind == "mincho":
		f.font_names = PackedStringArray(["Yu Mincho", "YuMincho", "MS Mincho", "Noto Serif CJK JP", "Noto Serif JP", "serif"])
		f.font_weight = 600
	else:
		f.font_names = PackedStringArray(["Yu Gothic", "YuGothic", "Meiryo", "MS Gothic", "Noto Sans CJK JP", "Noto Sans JP", "sans-serif"])
		f.font_weight = 700
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.multichannel_signed_distance_field = false
	f.oversampling = 2.0
	_fonts[kind] = f
	return f

static func label(parent: Node3D, text: String, xf: Transform3D, size: float, col: Color,
		kind := "gothic", outline := Color(0, 0, 0, 0), emissive := false) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font(kind)
	l.font_size = 96
	l.pixel_size = size / 96.0
	l.modulate = col
	l.outline_size = 0 if outline.a <= 0.0 else 10
	l.outline_modulate = outline
	l.transform = xf
	l.shaded = not emissive
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.line_spacing = -8.0
	parent.add_child(l)
	return l

static func window_material() -> ShaderMaterial:
	return Mats.shader_mat("__window", WINDOW, {"detail_tex": Mats.detail(), "emission_scale": 1.1})

static func new_window_mb() -> MB:
	var mb := MB.new()
	mb.use_uv2 = true
	return mb

# --------------------------------------------------------------------------
static func lantern_mesh() -> ArrayMesh:
	if _lantern_mesh:
		return _lantern_mesh
	var mb := MB.new()
	# chōchin: a swollen washi body between lacquered rims (hiro) with a lip,
	# and a small hanging loop on top
	var prof := PackedVector2Array()
	var h := 0.6
	var y0 := -h * 0.5
	prof.append(Vector2(0.0, y0))
	prof.append(Vector2(0.115, y0))
	prof.append(Vector2(0.128, y0 + 0.012))
	prof.append(Vector2(0.128, y0 + 0.034))
	prof.append(Vector2(0.112, y0 + 0.042))
	for i in 21:
		var t := 0.08 + 0.84 * float(i) / 20.0
		var y := y0 + t * h
		var r := maxf(0.112, 0.232 * pow(sin(t * PI), 0.75))
		prof.append(Vector2(r, y))
	prof.append(Vector2(0.112, -y0 - 0.042))
	prof.append(Vector2(0.128, -y0 - 0.034))
	prof.append(Vector2(0.128, -y0 - 0.012))
	prof.append(Vector2(0.115, -y0))
	prof.append(Vector2(0.0, -y0))
	mb.lathe(Transform3D.IDENTITY, prof, 24)
	mb.tube(PackedVector3Array([Vector3(-0.03, -y0, 0), Vector3(-0.02, -y0 + 0.03, 0), Vector3(0.02, -y0 + 0.03, 0), Vector3(0.03, -y0, 0)]), PackedFloat32Array([0.005, 0.005, 0.005, 0.005]), 4, Color(0.05, 0.05, 0.05), false)
	_lantern_mesh = mb.commit()
	return _lantern_mesh

static func lantern_material(key: String, glow := 5.0) -> ShaderMaterial:
	return Mats.shader_mat("__lantern_" + key, LANTERN, {"height": 0.6, "glow": glow, "detail_tex": Mats.detail()})

## A hanging paper lantern with optional light and text.
static func lantern(parent: Node3D, pos: Vector3, paper: Color, with_light := true, text := "",
		scale := 1.0, light_energy := 0.9, cord := 0.35) -> Node3D:
	var n := Node3D.new()
	n.name = "Chochin"
	n.position = pos
	parent.add_child(n)
	var mi := MeshInstance3D.new()
	var mb := MB.new()
	# recolour via vertex colour: bake a coloured copy per paper colour
	mi.mesh = _coloured_lantern(paper)
	mi.material_override = lantern_material("std")
	mi.scale = Vector3.ONE * scale
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	if cord > 0.0:
		mb.cylinder(Transform3D(Basis(), Vector3(0, 0.3 * scale, 0)), 0.006, 0.006, cord, 4, Color(0.05, 0.05, 0.05))
		mb.to_instance(n, Mats.surface("metal_dark"), "Cord", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if text != "":
		for face: float in [1.0, -1.0]:
			var xf := Transform3D(Basis(Vector3.UP, 0.0 if face > 0.0 else PI), Vector3(0, 0, 0.232 * scale * face))
			label(n, text, xf, 0.14 * scale, Color(0.08, 0.02, 0.02), "mincho")
	if with_light:
		var l := OmniLight3D.new()
		l.light_color = paper.lerp(Color(1.0, 0.65, 0.35), 0.5)
		l.light_energy = light_energy
		l.omni_range = 5.5
		l.omni_attenuation = 1.3
		l.light_volumetric_fog_energy = 0.35
		l.light_size = 0.0
		l.light_specular = 0.12
		l.position = Vector3(0, -0.05, 0)
		n.add_child(l)
	return n

static var _lantern_cache: Dictionary = {}
static func _coloured_lantern(c: Color) -> ArrayMesh:
	var key := c.to_html()
	if _lantern_cache.has(key):
		return _lantern_cache[key]
	var base := lantern_mesh()
	var arrays := base.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols := PackedColorArray()
	cols.resize(verts.size())
	cols.fill(c)
	arrays[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_lantern_cache[key] = m
	return m

# --------------------------------------------------------------------------
const VENDING_COLORS := [Color(0.85, 0.08, 0.08), Color(0.92, 0.92, 0.92), Color(0.1, 0.25, 0.7),
	Color(0.15, 0.55, 0.3), Color(0.95, 0.55, 0.1), Color(0.1, 0.1, 0.12)]

## Vending machine with front at local +Z, base centred at xf.origin.
static func vending_machine(parent: Node3D, xf: Transform3D, color_index: int, seed: float) -> Node3D:
	var n := Node3D.new()
	n.name = "VendingMachine"
	n.transform = xf
	parent.add_child(n)
	var body_col: Color = VENDING_COLORS[color_index % VENDING_COLORS.size()]
	var body := MB.new()
	body.box(Transform3D(Basis(), Vector3(0, 0.915, -0.37)), Vector3(1.0, 1.83, 0.74), body_col)
	body.box(Transform3D(Basis(), Vector3(0, 1.86, -0.3)), Vector3(1.06, 0.06, 0.86), body_col * 0.8)
	body.box(Transform3D(Basis(), Vector3(0, 0.04, -0.37)), Vector3(0.98, 0.08, 0.72), Color(0.1, 0.1, 0.1))
	body.to_instance(n, Mats.surface("vertex_paint", {"snow_threshold": 0.7}), "Body")
	var front := new_window_mb()
	front.panel(Vector3(0, 0.915, 0.002), Vector3.RIGHT, Vector3.UP, 1.0, 1.83, Vector3.BACK, body_col)
	var fm := front.to_instance(n, Mats.shader_mat("__vending%d" % (int(seed) % 4), VENDING, {"glow": 0.9, "seed": float(int(seed) % 4) * 3.7, "detail_tex": Mats.detail()}), "Front")
	# mesh UV is metres from bottom-left (0..1 x 0..1.83): matches the shader layout
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The display's glow is cast as a wide, forward-facing spot that sits flush
	# with the panel: it lights the snow and pavement in front, but has no fog
	# halo, no specular highlight and no area size, so no glowing "ball" can
	# appear in the machine or behind it.
	var l := SpotLight3D.new()
	l.name = "DisplaySpill"
	l.light_color = Color(0.78, 0.88, 1.0)
	l.light_energy = 0.9
	l.spot_range = 4.5
	l.spot_angle = 72.0
	l.spot_angle_attenuation = 1.6
	l.light_volumetric_fog_energy = 0.0
	l.light_size = 0.0
	l.light_specular = 0.0
	l.position = Vector3(0, 1.25, 0.08)
	l.rotation = Vector3(-0.55, PI, 0)
	n.add_child(l)
	var sb := StaticBody3D.new()
	sb.set_meta("surface", "asphalt")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.0, 1.85, 0.74)
	cs.shape = bs
	cs.position = Vector3(0, 0.925, -0.37)
	sb.add_child(cs)
	n.add_child(sb)
	return n

## Recycling bin next to a vending machine.
static func recycle_bin(mb: MB, xf: Transform3D) -> void:
	mb.box(xf * Transform3D(Basis(), Vector3(0, 0.4, -0.2)), Vector3(0.42, 0.8, 0.4), Color(0.2, 0.35, 0.65))
	mb.box(xf * Transform3D(Basis(), Vector3(0, 0.82, -0.2)), Vector3(0.45, 0.05, 0.43), Color(0.9, 0.9, 0.9))

## Outdoor AC unit (front at +Z).
static func ac_unit(mb: MB, xf: Transform3D) -> void:
	mb.box(xf * Transform3D(Basis(), Vector3(0, 0.3, -0.15)), Vector3(0.8, 0.6, 0.3), Color(0.82, 0.82, 0.8))
	mb.cylinder(xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.1, 0.3, 0.0)), 0.22, 0.22, 0.012, 16, Color(0.15, 0.15, 0.15))

## Potted plant (pot + clipped shrub ball).
static func potted_plant(pot: MB, leaves: MB, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var r := rng.randf_range(0.16, 0.26)
	pot.cylinder(Transform3D(Basis(), pos), r * 0.8, r, r * 1.6, 12, Color(0.45, 0.25, 0.15), true, false)
	var prof := PackedVector2Array()
	for i in 9:
		var t := float(i) / 8.0
		prof.append(Vector2(sin(t * PI) * r * 1.3, -cos(t * PI) * r * 1.2))
	leaves.lathe(Transform3D(Basis(), pos + Vector3(0, r * 1.6 + r * 1.0, 0)), prof, 10)

static func clear_cache() -> void:
	_fonts.clear()
	_lantern_cache.clear()
	_lantern_mesh = null
