## Hero building: "桜屋" — a corner ramen izakaya beside the tracks with an
## enterable interior: sliding kōshi-do, noren, wooden counter and stools,
## steaming bowls, tungsten pendant lamps, frosted/fogged windows.
extends RefCounted

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const L := preload("res://scripts/proc/layout.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")
const Terrain := preload("res://scripts/builders/terrain.gd")
const Props := preload("res://scripts/builders/props.gd")
const TownScript := preload("res://scripts/builders/town.gd")
const DoorScript := preload("res://scripts/actors/sliding_door.gd")
const Atmosphere := preload("res://scripts/builders/atmosphere.gd")
const FROST := preload("res://shaders/frost_glass.gdshader")

const W := 10.0
const D := 8.2
const H1 := 3.1
const FLOOR_Y := 0.12
const CEIL_Y := 2.85
const DOOR_X0 := -3.5
const DOOR_X1 := -2.45
const DOOR_H := 2.0
const WIN_X0 := -1.6
const WIN_X1 := 4.3
const WIN_Y0 := 0.95
const WIN_Y1 := 2.15
const TUNGSTEN := Color(1.0, 0.6, 0.3)

## Rail-frame placement of the building's front-centre.
static func local_origin() -> Vector3:
	return Vector3(8.9, 0, -L.ROW_NEAR)

static func world_xform() -> Transform3D:
	return L.rail_xform() * Transform3D(Basis(), local_origin())

static func footprint() -> PackedVector2Array:
	return L.footprint(world_xform() * Transform3D(Basis(), Vector3(0, 0, -D * 0.5)), W, D, 0.3)

static func build(root: Node3D) -> Dictionary:
	var t: RefCounted = TownScript.new()
	t.set("town", root)
	t.call("_begin", world_xform(), "Izakaya")
	var b: Node3D = t.get("_b")
	b.name = "Izakaya_Sakuraya"
	var m := func(mat: String) -> MB: return t.call("_m", mat)
	var plaster := Color(0.97, 0.93, 0.86)
	var wall_h := H1 + 2.5

	# ---------------- shell ----------------
	# back + side walls (side wall facing the road has a frosted window)
	m.call("plaster").box_minmax(Transform3D.IDENTITY, Vector3(-W * 0.5, 0, -D), Vector3(W * 0.5, wall_h, -D + 0.15), plaster)
	m.call("plaster").box_minmax(Transform3D.IDENTITY, Vector3(W * 0.5 - 0.15, 0, -D), Vector3(W * 0.5, wall_h, 0), plaster)
	var sw_z0 := -6.0
	var sw_z1 := -3.6
	var west := -W * 0.5
	m.call("plaster").box_minmax(Transform3D.IDENTITY, Vector3(west, 0, -D), Vector3(west + 0.15, wall_h, sw_z0), plaster)
	m.call("plaster").box_minmax(Transform3D.IDENTITY, Vector3(west, 0, sw_z1), Vector3(west + 0.15, wall_h, 0), plaster)
	m.call("plaster").box_minmax(Transform3D.IDENTITY, Vector3(west, 0, sw_z0), Vector3(west + 0.15, WIN_Y0, sw_z1), plaster)
	m.call("plaster").box_minmax(Transform3D.IDENTITY, Vector3(west, WIN_Y1, sw_z0), Vector3(west + 0.15, wall_h, sw_z1), plaster)
	# front wall pieces around the door and the long window
	var fw := "wood_dark"
	m.call(fw).box_minmax(Transform3D.IDENTITY, Vector3(-W * 0.5, 0, -0.15), Vector3(DOOR_X0, H1, 0))
	m.call(fw).box_minmax(Transform3D.IDENTITY, Vector3(DOOR_X0, DOOR_H, -0.15), Vector3(DOOR_X1, H1, 0))
	m.call(fw).box_minmax(Transform3D.IDENTITY, Vector3(DOOR_X1, 0, -0.15), Vector3(WIN_X0, H1, 0))
	m.call("wood_siding").box_minmax(Transform3D.IDENTITY, Vector3(WIN_X0, 0, -0.15), Vector3(WIN_X1, WIN_Y0, 0))
	m.call(fw).box_minmax(Transform3D.IDENTITY, Vector3(WIN_X0, WIN_Y1, -0.15), Vector3(WIN_X1, H1, 0))
	m.call(fw).box_minmax(Transform3D.IDENTITY, Vector3(WIN_X1, 0, -0.15), Vector3(W * 0.5, H1, 0))
	# window mullions and sill
	var nseg := 3
	for i in nseg + 1:
		var mx := lerpf(WIN_X0, WIN_X1, float(i) / nseg)
		m.call("wood_dark").box(Transform3D(Basis(), Vector3(mx, (WIN_Y0 + WIN_Y1) * 0.5, -0.07)), Vector3(0.09, WIN_Y1 - WIN_Y0, 0.16))
	m.call("wood_dark").box_minmax(Transform3D.IDENTITY, Vector3(WIN_X0 - 0.05, WIN_Y0 - 0.06, -0.18), Vector3(WIN_X1 + 0.05, WIN_Y0, 0.08))
	# upper storey
	m.call("plaster").box_minmax(Transform3D.IDENTITY, Vector3(-W * 0.5, H1, -0.15), Vector3(W * 0.5, wall_h, 0.0), plaster)
	for i in 3:
		var cx := -W * 0.5 + W / 3.0 * (i + 0.5)
		t.call("_window", Vector3(cx, H1 + 1.25, 0.01), 1.7, 0.9, TownScript.WARM * 0.9, 0.3)
		var mx2 := cx - 0.8
		while mx2 < cx + 0.85:
			t.call("_slat", Transform3D(Basis.from_scale(Vector3(2.4, 0.9, 1.5)), Vector3(mx2, H1 + 1.25, 0.05)), true)
			mx2 += 0.16
	t.call("_hisashi", W, H1 + 0.22)
	t.call("_gable_roof", W, D, wall_h, 0.75)

	# ---------------- interior ----------------
	var fl := MB.new()
	fl.box_minmax(Transform3D.IDENTITY, Vector3(-W * 0.5 + 0.15, 0, -D + 0.15), Vector3(W * 0.5 - 0.15, FLOOR_Y, -0.15))
	fl.box_minmax(Transform3D.IDENTITY, Vector3(DOOR_X0, 0, -0.15), Vector3(DOOR_X1, FLOOR_Y - 0.03, 0.12))
	var floor_mesh: ArrayMesh = fl.commit(Mats.surface("wood_floor"))
	var fmi := MeshInstance3D.new()
	fmi.mesh = floor_mesh
	fmi.name = "Floorboards"
	b.add_child(fmi)
	var fbody := StaticBody3D.new()
	fbody.set_meta("surface", "wood")
	b.add_child(fbody)
	Terrain.add_trimesh(fbody, floor_mesh)
	var ramp := ConvexPolygonShape3D.new()
	var rx0 := DOOR_X0 - 0.1
	var rx1 := DOOR_X1 + 0.1
	ramp.points = PackedVector3Array([
		Vector3(rx0, 0.0, 0.7), Vector3(rx1, 0.0, 0.7), Vector3(rx0, 0.0, -0.4), Vector3(rx1, 0.0, -0.4),
		Vector3(rx0, 0.035, 0.7), Vector3(rx1, 0.035, 0.7), Vector3(rx0, FLOOR_Y, -0.4), Vector3(rx1, FLOOR_Y, -0.4)])
	var rcs := CollisionShape3D.new()
	rcs.shape = ramp
	fbody.add_child(rcs)
	# ceiling boards + beams
	m.call("wood_light").box_minmax(Transform3D.IDENTITY, Vector3(-W * 0.5 + 0.15, CEIL_Y, -D + 0.15), Vector3(W * 0.5 - 0.15, CEIL_Y + 0.06, -0.15))
	for i in 5:
		var bz := lerpf(-D + 0.8, -0.8, i / 4.0)
		m.call("wood_dark").box(Transform3D(Basis(), Vector3(0, CEIL_Y - 0.08, bz)), Vector3(W - 0.3, 0.16, 0.14))
	# interior wall finish: wainscot + warm plaster
	m.call("wood_light").box_minmax(Transform3D.IDENTITY, Vector3(-W * 0.5 + 0.15, FLOOR_Y, -D + 0.15), Vector3(W * 0.5 - 0.15, 1.0, -D + 0.18))
	# kitchen back counter, stove, pots
	var kz := -D + 0.15
	m.call("steel_interior").box_minmax(Transform3D.IDENTITY, Vector3(-3.0, FLOOR_Y, kz), Vector3(4.6, 0.95, kz + 0.75))
	m.call("ceramic_black").box_minmax(Transform3D.IDENTITY, Vector3(-1.0, 0.95, kz + 0.05), Vector3(1.6, 1.0, kz + 0.7))
	var pots := MB.new()
	for px: float in [-0.4, 0.8]:
		var prof := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.24, 0.0), Vector2(0.26, 0.05), Vector2(0.26, 0.42), Vector2(0.28, 0.44), Vector2(0.27, 0.46), Vector2(0.24, 0.44), Vector2(0.24, 0.2)])
		pots.lathe(Transform3D(Basis(), Vector3(px, 1.0, kz + 0.38)), prof, 20)
	pots.to_instance(b, Mats.surface("steel_interior"), "StockPots")
	# shelves with sake bottles + stacked bowls
	for sy: float in [1.55, 2.05]:
		m.call("wood_counter").box_minmax(Transform3D.IDENTITY, Vector3(-3.0, sy, kz), Vector3(4.6, sy + 0.04, kz + 0.3))
	var bottles := MB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var bx := -2.8
	while bx < 4.4:
		var bc := [Color(0.05, 0.25, 0.1), Color(0.25, 0.12, 0.03), Color(0.06, 0.08, 0.25), Color(0.75, 0.75, 0.7)][rng.randi() % 4] as Color
		var by := 1.59 if rng.randf() < 0.5 else 2.09
		var bh := rng.randf_range(0.28, 0.36)
		var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.045, 0), Vector2(0.045, bh * 0.65), Vector2(0.016, bh * 0.85), Vector2(0.016, bh), Vector2(0, bh)])
		bottles.lathe(Transform3D(Basis(), Vector3(bx, by, kz + 0.15)), prof, 10, bc)
		bx += rng.randf_range(0.14, 0.3)
	bottles.to_instance(b, Mats.surface("vertex_paint", {"roughness": 0.08, "snow_amount": 0.0, "wetness": 0.0, "grime": 0.0, "normal_strength": 0.0}), "SakeBottles")
	# menu tags (vertical wooden strips with brushed text)
	var menu := ["醤油らーめん", "味噌らーめん", "塩らーめん", "餃子", "焼鳥", "熱燗", "生ビール", "おでん"]
	var tags := MB.new()
	for i in menu.size():
		var mx := -2.9 + i * 0.6
		tags.box(Transform3D(Basis(), Vector3(mx, 2.42, kz + 0.04)), Vector3(0.22, 0.62, 0.015), Color(0.92, 0.85, 0.7))
		var vt := ""
		for ch in str(menu[i]):
			vt += ch + "\n"
		var lab := Props.label(b, vt.strip_edges(), Transform3D(Basis(), Vector3(mx, 2.42, kz + 0.05)), minf(0.1, 0.56 / str(menu[i]).length()), Color(0.08, 0.05, 0.04), "mincho")
		lab.line_spacing = 0.0
	tags.to_instance(b, Mats.surface("vertex_paint", {"snow_amount": 0.0, "wetness": 0.0, "grime": 0.0, "roughness": 0.8}), "MenuTags")

	# main counter (customer side towards the door)
	var cz0 := -4.75
	var cz1 := -4.0
	m.call("wood_dark").box_minmax(Transform3D.IDENTITY, Vector3(-3.3, FLOOR_Y, cz0 + 0.1), Vector3(4.0, 1.02, cz1 - 0.08))
	m.call("wood_counter").box_minmax(Transform3D.IDENTITY, Vector3(-3.4, 1.02, cz0), Vector3(4.1, 1.09, cz1))
	m.call("wood_counter").box_minmax(Transform3D.IDENTITY, Vector3(-3.3, 1.09, cz0), Vector3(4.0, 1.32, cz0 + 0.08))
	var cbody := StaticBody3D.new()
	cbody.set_meta("surface", "wood")
	b.add_child(cbody)
	Terrain.add_box_collider(cbody, Transform3D(Basis(), Vector3(0.35, 0.6, (cz0 + cz1) * 0.5)), Vector3(7.5, 1.2, cz1 - cz0))
	Terrain.add_box_collider(cbody, Transform3D(Basis(), Vector3(0.8, 0.5, kz + 0.4)), Vector3(7.6, 1.0, 0.8))
	# stools
	var stools := MB.new()
	var stool_xs: Array[float] = []
	var sx := -2.6
	while sx < 3.7:
		stool_xs.append(sx)
		stools.cylinder(Transform3D(Basis(), Vector3(sx, FLOOR_Y, -3.45)), 0.2, 0.2, 0.03, 16, Color(0.15, 0.15, 0.15), true, false)
		stools.cylinder(Transform3D(Basis(), Vector3(sx, FLOOR_Y + 0.03, -3.45)), 0.035, 0.035, 0.6, 8, Color(0.6, 0.6, 0.62), false, false)
		var seat := PackedVector2Array([Vector2(0, 0.62), Vector2(0.19, 0.62), Vector2(0.2, 0.67), Vector2(0.18, 0.71), Vector2(0, 0.72)])
		stools.lathe(Transform3D(Basis(), Vector3(sx, FLOOR_Y, -3.45)), seat, 18, Color(0.55, 0.08, 0.06))
		Terrain.add_box_collider(cbody, Transform3D(Basis(), Vector3(sx, 0.4, -3.45)), Vector3(0.3, 0.8, 0.3))
		sx += 1.05
	stools.to_instance(b, Mats.surface("vertex_paint", {"roughness": 0.35, "snow_amount": 0.0, "wetness": 0.0, "grime": 0.0}), "Stools")

	# steaming ramen bowls on the counter
	var bowls_out := MB.new()
	var broth := MB.new()
	var tops := MB.new()
	var steam_points: Array[Vector3] = []
	for i in stool_xs.size():
		if i % 2 == 1 and i != 3:
			continue
		var px: float = stool_xs[i]
		var p := Vector3(px, 1.09, (cz0 + cz1) * 0.5 + 0.1)
		var outer := PackedVector2Array([Vector2(0, 0), Vector2(0.06, 0), Vector2(0.065, 0.02), Vector2(0.13, 0.07), Vector2(0.15, 0.12), Vector2(0.14, 0.12), Vector2(0.12, 0.075), Vector2(0.0, 0.03)])
		bowls_out.lathe(Transform3D(Basis(), p), outer, 22, Color(0.06, 0.05, 0.05))
		broth.cylinder(Transform3D(Basis(), p + Vector3(0, 0.095, 0)), 0.128, 0.128, 0.005, 22, Color(0.85, 0.55, 0.25), true, false)
		# toppings: chashu, egg, nori, negi
		tops.cylinder(Transform3D(Basis(), p + Vector3(0.04, 0.1, 0.03)), 0.045, 0.045, 0.012, 14, Color(0.75, 0.45, 0.38))
		tops.cylinder(Transform3D(Basis(), p + Vector3(-0.05, 0.1, 0.02)), 0.03, 0.03, 0.014, 12, Color(0.95, 0.92, 0.85))
		tops.cylinder(Transform3D(Basis(), p + Vector3(-0.05, 0.112, 0.02)), 0.014, 0.014, 0.004, 10, Color(0.98, 0.6, 0.1))
		tops.box(Transform3D(Basis(Vector3.RIGHT, -1.2), p + Vector3(0.0, 0.14, -0.08)), Vector3(0.09, 0.11, 0.004), Color(0.03, 0.05, 0.03))
		tops.box(Transform3D(Basis(), p + Vector3(-0.01, 0.103, -0.03)), Vector3(0.05, 0.006, 0.04), Color(0.3, 0.6, 0.2))
		# chopsticks
		tops.box(Transform3D(Basis(Vector3.UP, 0.1), p + Vector3(0.0, 0.0, 0.2)), Vector3(0.22, 0.008, 0.008), Color(0.7, 0.55, 0.35))
		tops.box(Transform3D(Basis(Vector3.UP, 0.13), p + Vector3(0.0, 0.0, 0.215)), Vector3(0.22, 0.008, 0.008), Color(0.7, 0.55, 0.35))
		steam_points.append(world_xform() * (p + Vector3(0, 0.12, 0)))
	bowls_out.to_instance(b, Mats.surface("vertex_paint", {"roughness": 0.12, "snow_amount": 0.0, "wetness": 0.0, "grime": 0.0, "normal_strength": 0.0}), "Bowls")
	broth.to_instance(b, Mats.surface("vertex_paint", {"roughness": 0.05, "snow_amount": 0.0, "wetness": 0.0, "grime": 0.0, "normal_strength": 0.0, "emission_color": Color(1.0, 0.6, 0.25), "emission_energy": 0.08}), "Broth")
	tops.to_instance(b, Mats.surface("vertex_paint", {"roughness": 0.45, "snow_amount": 0.0, "wetness": 0.0, "grime": 0.0, "normal_strength": 0.0}), "Toppings")

	# pendant tungsten lamps
	var shades := MB.new()
	for i in 3:
		var lx := lerpf(-2.2, 3.0, i / 2.0)
		var lp := Vector3(lx, 2.05, (cz0 + cz1) * 0.5)
		shades.cylinder(Transform3D(Basis(), lp + Vector3(0, 0.25, 0)), 0.005, 0.005, CEIL_Y - lp.y - 0.25, 4, Color(0.05, 0.05, 0.05))
		var sh := PackedVector2Array([Vector2(0.03, 0.25), Vector2(0.06, 0.22), Vector2(0.2, 0.02), Vector2(0.22, 0.0), Vector2(0.2, 0.0), Vector2(0.18, 0.02), Vector2(0.05, 0.2), Vector2(0.03, 0.22)])
		shades.lathe(Transform3D(Basis(), lp), sh, 22, Color(0.12, 0.2, 0.15))
		var bulb := MB.new()
		var bp := PackedVector2Array()
		for k in 9:
			var a := PI * float(k) / 8.0
			bp.append(Vector2(sin(a) * 0.045, -cos(a) * 0.06))
		bulb.lathe(Transform3D(Basis(), lp + Vector3(0, 0.07, 0)), bp, 12)
		var bmi := bulb.to_instance(b, Mats.std_emissive("tungsten_bulb", Color(1.0, 0.7, 0.4), 14.0), "Bulb", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		bmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var ol := OmniLight3D.new()
		ol.light_color = TUNGSTEN
		ol.light_energy = 2.6
		ol.light_indirect_energy = 1.5
		ol.light_volumetric_fog_energy = 0.15
		ol.omni_range = 9.0
		ol.omni_attenuation = 1.2
		ol.light_size = 0.06
		ol.shadow_enabled = i == 1     # one shadowed pendant is enough to ground the scene
		ol.shadow_bias = 0.05
		ol.position = lp + Vector3(0, 0.02, 0)
		b.add_child(ol)
	shades.to_instance(b, Mats.surface("vertex_paint", {"metallic": 0.6, "roughness": 0.35, "snow_amount": 0.0, "wetness": 0.0}), "PendantShades")
	# warm fill light in the kitchen
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.7, 0.45)
	fill.light_energy = 1.0
	fill.omni_range = 5.0
	fill.position = Vector3(0.8, 2.4, kz + 0.9)
	b.add_child(fill)

	# ---------------- frosted glass ----------------
	var frost := ShaderMaterial.new()
	frost.shader = FROST
	frost.set_shader_parameter("detail_tex", Mats.detail())
	frost.set_shader_parameter("cell_tex", Mats.cell_detail())
	frost.set_shader_parameter("normal_tex", Mats.fine_normal())
	var glass := Props.new_window_mb()
	for i in nseg:
		var x0 := lerpf(WIN_X0, WIN_X1, float(i) / nseg) + 0.045
		var x1 := lerpf(WIN_X0, WIN_X1, float(i + 1) / nseg) - 0.045
		glass.panel(Vector3((x0 + x1) * 0.5, (WIN_Y0 + WIN_Y1) * 0.5, -0.07), Vector3.RIGHT, Vector3.UP, x1 - x0, WIN_Y1 - WIN_Y0, Vector3.BACK)
	glass.panel(Vector3(west + 0.07, (WIN_Y0 + WIN_Y1) * 0.5, (sw_z0 + sw_z1) * 0.5), Vector3.BACK, Vector3.UP, sw_z1 - sw_z0, WIN_Y1 - WIN_Y0, Vector3.LEFT)
	var gmi := glass.to_instance(b, frost, "FrostedGlass", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	gmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	gmi.layers = Atmosphere.SCREEN_READ_LAYER
	var gbody := StaticBody3D.new()
	b.add_child(gbody)
	Terrain.add_box_collider(gbody, Transform3D(Basis(), Vector3((WIN_X0 + WIN_X1) * 0.5, (WIN_Y0 + WIN_Y1) * 0.5, -0.07)), Vector3(WIN_X1 - WIN_X0, WIN_Y1 - WIN_Y0, 0.1))
	Terrain.add_box_collider(gbody, Transform3D(Basis(), Vector3(west + 0.07, (WIN_Y0 + WIN_Y1) * 0.5, (sw_z0 + sw_z1) * 0.5)), Vector3(0.1, WIN_Y1 - WIN_Y0, sw_z1 - sw_z0))

	# ---------------- sliding lattice door ----------------
	var door := Node3D.new()
	door.set_script(DoorScript)
	door.name = "KoshiDo"
	b.add_child(door)
	var panel := AnimatableBody3D.new()
	panel.name = "DoorPanel"
	panel.set_meta("surface", "wood")
	var dw := DOOR_X1 - DOOR_X0 + 0.06
	panel.position = Vector3((DOOR_X0 + DOOR_X1) * 0.5, 0.0, 0.05)
	door.add_child(panel)
	var dmb := MB.new()
	dmb.box_minmax(Transform3D.IDENTITY, Vector3(-dw * 0.5, 0.02, -0.03), Vector3(-dw * 0.5 + 0.06, DOOR_H, 0.03))
	dmb.box_minmax(Transform3D.IDENTITY, Vector3(dw * 0.5 - 0.06, 0.02, -0.03), Vector3(dw * 0.5, DOOR_H, 0.03))
	dmb.box_minmax(Transform3D.IDENTITY, Vector3(-dw * 0.5, 0.02, -0.03), Vector3(dw * 0.5, 0.12, 0.03))
	dmb.box_minmax(Transform3D.IDENTITY, Vector3(-dw * 0.5, DOOR_H - 0.08, -0.03), Vector3(dw * 0.5, DOOR_H, 0.03))
	dmb.box_minmax(Transform3D.IDENTITY, Vector3(-dw * 0.5, 0.95, -0.02), Vector3(dw * 0.5, 1.0, 0.02))
	var lx := -dw * 0.5 + 0.1
	while lx < dw * 0.5 - 0.06:
		dmb.box(Transform3D(Basis(), Vector3(lx, (0.12 + DOOR_H - 0.08) * 0.5, 0.012)), Vector3(0.022, DOOR_H - 0.2, 0.025))
		lx += 0.055
	var dmi := dmb.to_instance(panel, Mats.surface("wood_lattice", {"snow_amount": 0.0}), "DoorFrame")
	dmi.name = "DoorFrame"
	var dglass := Props.new_window_mb()
	dglass.panel(Vector3(0, (0.12 + DOOR_H - 0.08) * 0.5, -0.012), Vector3.RIGHT, Vector3.UP, dw - 0.12, DOOR_H - 0.2, Vector3.BACK)
	var dgmi := dglass.to_instance(panel, frost, "DoorGlass", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	dgmi.layers = Atmosphere.SCREEN_READ_LAYER
	dgmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var pcs := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(dw, DOOR_H, 0.06)
	pcs.shape = pbox
	pcs.position = Vector3(0, DOOR_H * 0.5, 0)
	panel.add_child(pcs)
	var area := Area3D.new()
	area.name = "ProximitySensor"
	area.position = Vector3((DOOR_X0 + DOOR_X1) * 0.5, 1.0, 0.0)
	var acs := CollisionShape3D.new()
	var abox := BoxShape3D.new()
	abox.size = Vector3(2.2, 2.0, 3.6)
	acs.shape = abox
	area.add_child(acs)
	door.add_child(area)
	door.set("slide_distance", dw - 0.05)
	door.call("setup", panel, area)
	# door track rail
	m.call("metal_dark").box_minmax(Transform3D.IDENTITY, Vector3(DOOR_X0 - 1.1, 0.0, 0.01), Vector3(DOOR_X1 + 0.05, 0.02, 0.09))

	# ---------------- frontage: noren, sign, lanterns ----------------
	var nmb := MB.new()
	var nor_w := (DOOR_X1 - DOOR_X0 + 0.3) / 3.0
	for i in 3:
		var px := DOOR_X0 - 0.15 + nor_w * (i + 0.5)
		nmb.box(Transform3D(Basis(), Vector3(px, DOOR_H - 0.3, 0.32)), Vector3(nor_w - 0.025, 0.65, 0.012), Color(0.07, 0.1, 0.24))
	nmb.cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(DOOR_X0 - 0.25, DOOR_H + 0.04, 0.32)), 0.018, 0.018, DOOR_X1 - DOOR_X0 + 0.5, 6, Color(0.4, 0.3, 0.2))
	for sy: float in [-1.0, 1.0]:
		nmb.box(Transform3D(Basis(), Vector3(DOOR_X0 - 0.2 if sy < 0.0 else DOOR_X1 + 0.2, DOOR_H + 0.15, 0.2)), Vector3(0.04, 0.25, 0.25), Color(0.3, 0.2, 0.12))
	nmb.to_instance(b, Mats.surface("vertex_paint", {"roughness": 0.95, "snow_amount": 0.0, "grime": 0.0}), "Noren")
	var nor_lab := Props.label(b, "ら ー め ん", Transform3D(Basis(), Vector3((DOOR_X0 + DOOR_X1) * 0.5, DOOR_H - 0.25, 0.33)), 0.2, Color(0.95, 0.94, 0.9), "mincho")
	nor_lab.name = "NorenText"
	var nor_back := Props.label(b, "ら ー め ん", Transform3D(Basis(Vector3.UP, PI), Vector3((DOOR_X0 + DOOR_X1) * 0.5, DOOR_H - 0.25, 0.31)), 0.2, Color(0.95, 0.94, 0.9), "mincho")
	nor_back.name = "NorenTextBack"
	# carved wooden kanban above the hisashi
	var kb := MB.new()
	kb.box(Transform3D(Basis(), Vector3(0.0, H1 + 0.62, 0.95)), Vector3(3.2, 0.62, 0.08), Color(0.16, 0.09, 0.05))
	kb.to_instance(b, Mats.surface("wood_dark"), "Kanban")
	Props.label(b, "桜 屋", Transform3D(Basis(), Vector3(0.0, H1 + 0.62, 1.0)), 0.48, Color(0.95, 0.78, 0.4), "mincho")
	var kl := SpotLight3D.new()
	kl.light_color = Color(1.0, 0.75, 0.5)
	kl.light_energy = 4.0
	kl.spot_range = 3.0
	kl.spot_angle = 40.0
	kl.position = Vector3(0, H1 + 1.4, 1.6)
	kl.rotation = Vector3(-1.1, 0, 0)
	b.add_child(kl)
	# red lanterns either side of the entrance
	Props.lantern(b, Vector3(DOOR_X0 - 0.55, 2.35, 0.55), Color(0.95, 0.15, 0.08), true, "らーめん", 1.25, 1.3)
	Props.lantern(b, Vector3(DOOR_X1 + 0.6, 2.35, 0.55), Color(0.95, 0.15, 0.08), true, "居酒屋", 1.25, 1.3)
	# A-frame menu board
	var ab := MB.new()
	ab.box(Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(WIN_X0 + 0.9, 0.5, 0.75)), Vector3(0.6, 0.95, 0.04), Color(0.1, 0.1, 0.1))
	ab.box(Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(WIN_X0 + 0.9, 0.5, 0.45)), Vector3(0.6, 0.95, 0.04), Color(0.1, 0.1, 0.1))
	ab.to_instance(b, Mats.surface("vertex_paint", {"roughness": 0.9}), "MenuBoard")
	Props.label(b, "本日の\nおすすめ\n\n味噌\nらーめん\n¥850", Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(WIN_X0 + 0.9, 0.52, 0.775)), 0.07, Color(0.95, 0.95, 0.9), "gothic")

	# stacked beer crates and empties by the side of the shop
	var crates := MB.new()
	for k in 3:
		var cx := WIN_X1 + 0.35 + (k % 2) * 0.46
		var cz := 0.35 + (k / 2) * 0.36
		var layers := 3 - k
		for l in layers:
			var cp := Vector3(cx, 0.035 + 0.15 + l * 0.29, cz)
			crates.box(Transform3D(Basis(Vector3.UP, (k - 1) * 0.06), cp), Vector3(0.44, 0.28, 0.34), Color(0.88, 0.68, 0.08))
			for bi in 6:
				var bp := cp + Vector3(-0.15 + (bi % 3) * 0.15, 0.14, -0.08 + (bi / 3) * 0.16)
				crates.cylinder(Transform3D(Basis(), bp), 0.03, 0.012, 0.09, 6, Color(0.25, 0.12, 0.04))
	crates.to_instance(b, Mats.surface("vertex_paint", {"snow_threshold": 0.55, "roughness": 0.4}), "BeerCrates")
	Occ.add(world_xform() * Vector3(WIN_X1 + 0.58, 0, 0.53), 0.58, 0.0, 0.95, "beer_crates")
	Occ.add(world_xform() * Vector3(WIN_X0 + 0.9, 0, 0.6), 0.4, 0.0, 1.0, "menu_board")
	Occ.add(world_xform() * Vector3((DOOR_X0 + DOOR_X1) * 0.5, 0, 0.6), 0.75, 0.0, 2.1, "izakaya_entrance")
	var ccb := StaticBody3D.new()
	b.add_child(ccb)
	Terrain.add_box_collider(ccb, Transform3D(Basis(), Vector3(WIN_X1 + 0.58, 0.45, 0.53)), Vector3(0.95, 0.9, 0.75))
	t.call("_end", W, D, wall_h, false)

	# ---------------- light spill + probes ----------------
	var spill := SpotLight3D.new()
	spill.light_color = TUNGSTEN
	spill.light_energy = 1.2
	spill.spot_range = 9.0
	spill.spot_angle = 60.0
	spill.light_volumetric_fog_energy = 1.5
	spill.position = Vector3(1.4, 1.6, -0.5)
	spill.rotation = Vector3(-0.3, PI, 0)
	b.add_child(spill)
	Atmosphere.add_reflection_probe(b, Vector3(0.4, 1.5, -D * 0.5), Vector3(W - 0.3, 2.9, D - 0.3), true, 1.0)

	return {"node": b, "steam_points": steam_points, "door": door}
