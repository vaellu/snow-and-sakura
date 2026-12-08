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
	return L.footprint(world_xform() * Transform3D(Basis(), Vector3(0, 0, -D * 0.5)), W, D, 0.02)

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
	# west wall is shared with the storehouse annex: solid
	m.call("plaster").box_minmax(Transform3D.IDENTITY, Vector3(west, 0, -D), Vector3(west + 0.15, wall_h, 0), plaster)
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
	var ix0 := -W * 0.5 + 0.15
	var ix1 := W * 0.5 - 0.15
	var iz0 := -D + 0.15
	var iz1 := -0.15
	var noint := {"snow_amount": 0.0, "wetness": 0.0, "grime": 0.0}
	# floor: stone doma at the entrance, worn floorboards elsewhere
	var fl := MB.new()
	var doma_x1 := -1.9
	var doma_z0 := -2.4
	fl.box_minmax(Transform3D.IDENTITY, Vector3(doma_x1, 0, iz0), Vector3(ix1, FLOOR_Y, iz1))
	fl.box_minmax(Transform3D.IDENTITY, Vector3(ix0, 0, iz0), Vector3(doma_x1, FLOOR_Y, doma_z0))
	var floor_mesh: ArrayMesh = fl.commit(Mats.surface("wood_floor"))
	var dm := MB.new()
	dm.box_minmax(Transform3D.IDENTITY, Vector3(ix0, 0, doma_z0), Vector3(doma_x1, FLOOR_Y, iz1))
	dm.box_minmax(Transform3D.IDENTITY, Vector3(DOOR_X0, 0, -0.15), Vector3(DOOR_X1, FLOOR_Y - 0.03, 0.12))
	var doma_mesh: ArrayMesh = dm.commit(Mats.surface("doma"))
	for pair in [[floor_mesh, "Floorboards"], [doma_mesh, "DomaStoneFloor"]]:
		var fmi := MeshInstance3D.new()
		fmi.mesh = pair[0]
		fmi.name = pair[1]
		b.add_child(fmi)
	var fbody := StaticBody3D.new()
	fbody.set_meta("surface", "wood")
	b.add_child(fbody)
	Terrain.add_trimesh(fbody, floor_mesh)
	Terrain.add_trimesh(fbody, doma_mesh)
	var ramp := ConvexPolygonShape3D.new()
	var rx0 := DOOR_X0 - 0.1
	var rx1 := DOOR_X1 + 0.1
	ramp.points = PackedVector3Array([
		Vector3(rx0, 0.0, 0.7), Vector3(rx1, 0.0, 0.7), Vector3(rx0, 0.0, -0.4), Vector3(rx1, 0.0, -0.4),
		Vector3(rx0, 0.035, 0.7), Vector3(rx1, 0.035, 0.7), Vector3(rx0, FLOOR_Y, -0.4), Vector3(rx1, FLOOR_Y, -0.4)])
	var rcs := CollisionShape3D.new()
	rcs.shape = ramp
	fbody.add_child(rcs)
	var cbody := StaticBody3D.new()
	cbody.set_meta("surface", "wood")
	b.add_child(cbody)

	# ceiling: boards, beams, and a dropped soffit over the kitchen
	m.call("wood_light").box_minmax(Transform3D.IDENTITY, Vector3(ix0, CEIL_Y, iz0), Vector3(ix1, CEIL_Y + 0.06, iz1))
	for i in 5:
		var bz := lerpf(-D + 0.8, -0.8, i / 4.0)
		m.call("wood_dark").box(Transform3D(Basis(), Vector3(0, CEIL_Y - 0.08, bz)), Vector3(W - 0.3, 0.16, 0.14))
	m.call("wood_dark").box_minmax(Transform3D.IDENTITY, Vector3(ix0, CEIL_Y - 0.22, -4.95), Vector3(ix1, CEIL_Y - 0.02, -4.8))

	# walls: hinoki wainscot with a cap rail, clay (juraku) plaster above,
	# exposed posts and a head rail (nageshi)
	var lining := 0.025
	for side: float in [-1.0, 1.0]:
		var wx := (ix1 if side > 0.0 else ix0) - side * lining
		m.call("hinoki_panel").box_minmax(Transform3D.IDENTITY, Vector3(minf(wx, wx - side * 0.02), FLOOR_Y, iz0), Vector3(maxf(wx, wx - side * 0.02), 1.0, iz1))
		m.call("wood_dark").box_minmax(Transform3D.IDENTITY, Vector3(minf(wx, wx - side * 0.06), 0.98, iz0), Vector3(maxf(wx, wx - side * 0.06), 1.04, iz1))
		m.call("jurakukabe").box_minmax(Transform3D.IDENTITY, Vector3(minf(wx, wx - side * 0.015), 1.04, iz0), Vector3(maxf(wx, wx - side * 0.015), CEIL_Y, iz1))
		m.call("wood_dark").box_minmax(Transform3D.IDENTITY, Vector3(minf(wx, wx - side * 0.05), 2.12, iz0), Vector3(maxf(wx, wx - side * 0.05), 2.2, iz1))
		var pz := iz0 + 0.06
		while pz < iz1:
			m.call("wood_dark").box(Transform3D(Basis(), Vector3(wx - side * 0.04, (FLOOR_Y + CEIL_Y) * 0.5, pz)), Vector3(0.08, CEIL_Y - FLOOR_Y, 0.12))
			pz += 1.62
	m.call("jurakukabe").box_minmax(Transform3D.IDENTITY, Vector3(ix0, 1.9, iz0), Vector3(ix1, CEIL_Y, iz0 + 0.03))
	m.call("hinoki_panel").box_minmax(Transform3D.IDENTITY, Vector3(2.7, FLOOR_Y, iz0), Vector3(ix1, 1.9, iz0 + 0.03))

	# ---- kitchen along the back wall
	var kz := iz0
	var kx0 := ix0 + 0.05
	var kx1 := 2.5
	m.call("steel_interior").box_minmax(Transform3D.IDENTITY, Vector3(kx0, FLOOR_Y, kz), Vector3(kx1, 0.92, kz + 0.7))
	m.call("steel_interior").box_minmax(Transform3D.IDENTITY, Vector3(kx0 - 0.02, 0.92, kz), Vector3(kx1 + 0.02, 0.95, kz + 0.72))
	m.call("tile_white").box_minmax(Transform3D.IDENTITY, Vector3(kx0, 0.95, kz), Vector3(kx1, 1.9, kz + 0.025))
	Terrain.add_box_collider(cbody, Transform3D(Basis(), Vector3((kx0 + kx1) * 0.5, 0.5, kz + 0.36)), Vector3(kx1 - kx0, 1.0, 0.72))
	var kit := MB.new()
	var steel := MB.new()
	# three-burner range with stock pot, noodle boiler and a wok
	kit.box_minmax(Transform3D.IDENTITY, Vector3(-1.2, 0.95, kz + 0.05), Vector3(1.3, 1.0, kz + 0.67), Color(0.05, 0.05, 0.05))
	for bxp: float in [-0.75, 0.05, 0.85]:
		kit.cylinder(Transform3D(Basis(), Vector3(bxp, 1.0, kz + 0.36)), 0.13, 0.13, 0.015, 16, Color(0.12, 0.12, 0.12))
	var pot := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.24, 0.0), Vector2(0.26, 0.05), Vector2(0.26, 0.46), Vector2(0.28, 0.48), Vector2(0.27, 0.5), Vector2(0.24, 0.48), Vector2(0.24, 0.2)])
	steel.lathe(Transform3D(Basis(), Vector3(-0.75, 1.015, kz + 0.36)), pot, 22)
	steel.box_minmax(Transform3D.IDENTITY, Vector3(-0.25, 1.015, kz + 0.1), Vector3(0.38, 1.38, kz + 0.62))
	for k in 4:
		var hx := -0.18 + (k % 2) * 0.32
		var hz := kz + 0.22 + (k / 2) * 0.26
		steel.cylinder(Transform3D(Basis(), Vector3(hx, 1.38, hz)), 0.08, 0.08, 0.02, 12)
		kit.cylinder(Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(hx, 1.4, hz + 0.05)), 0.01, 0.01, 0.35, 5, Color(0.25, 0.15, 0.08))
	var wok := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.12, 0.01), Vector2(0.2, 0.05), Vector2(0.23, 0.1), Vector2(0.22, 0.1), Vector2(0.19, 0.06), Vector2(0.0, 0.02)])
	kit.lathe(Transform3D(Basis(), Vector3(0.85, 1.02, kz + 0.36)), wok, 20, Color(0.06, 0.06, 0.06))
	kit.cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(1.08, 1.1, kz + 0.36)), 0.015, 0.015, 0.3, 6, Color(0.2, 0.15, 0.1))
	# sink with tap, cutting board and knife, rice cooker
	kit.box_minmax(Transform3D.IDENTITY, Vector3(-3.9, 0.9, kz + 0.12), Vector3(-3.0, 0.951, kz + 0.6), Color(0.02, 0.02, 0.02))
	steel.cylinder(Transform3D(Basis(), Vector3(-3.45, 0.95, kz + 0.06)), 0.018, 0.018, 0.32, 8)
	steel.cylinder_between(Vector3(-3.45, 1.27, kz + 0.06), Vector3(-3.45, 1.27, kz + 0.3), 0.016, 0.014, 8)
	kit.box(Transform3D(Basis(Vector3.UP, 0.1), Vector3(-2.3, 0.97, kz + 0.38)), Vector3(0.5, 0.03, 0.32), Color(0.85, 0.78, 0.62))
	steel.box(Transform3D(Basis(Vector3.UP, 0.3), Vector3(-2.25, 0.99, kz + 0.42)), Vector3(0.24, 0.006, 0.04))
	kit.cylinder(Transform3D(Basis(), Vector3(1.85, 0.95, kz + 0.36)), 0.17, 0.16, 0.26, 18, Color(0.9, 0.9, 0.88))
	kit.cylinder(Transform3D(Basis(), Vector3(1.85, 1.21, kz + 0.36)), 0.15, 0.08, 0.05, 18, Color(0.85, 0.85, 0.83))
	# exhaust hood over the range
	steel.box_minmax(Transform3D.IDENTITY, Vector3(-1.35, 2.1, kz), Vector3(1.45, 2.18, kz + 0.85))
	steel.box_minmax(Transform3D.IDENTITY, Vector3(-1.1, 2.18, kz), Vector3(1.2, 2.45, kz + 0.6))
	steel.box_minmax(Transform3D.IDENTITY, Vector3(-0.4, 2.45, kz), Vector3(0.5, CEIL_Y, kz + 0.35))
	# open shelves with stacked bowls, sake bottles and jars
	var bottles := MB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	for shelf in [[kx0 + 0.05, -1.5], [1.6, kx1]]:
		var sx0: float = shelf[0]
		var sx1: float = shelf[1]
		for sy: float in [1.5, 1.95]:
			m.call("wood_counter").box_minmax(Transform3D.IDENTITY, Vector3(sx0, sy, kz), Vector3(sx1, sy + 0.035, kz + 0.3))
			var bx := sx0 + 0.15
			while bx < sx1 - 0.12:
				if rng.randf() < 0.45:
					# stack of ramen bowls
					for k in rng.randi_range(2, 4):
						var bowl := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.06, 0.0), Vector2(0.13, 0.06), Vector2(0.14, 0.09), Vector2(0.12, 0.08), Vector2(0.0, 0.02)])
						bottles.lathe(Transform3D(Basis(), Vector3(bx + 0.06, sy + 0.035 + k * 0.045, kz + 0.16)), bowl, 14, Color(0.85, 0.82, 0.76) if (k % 2 == 0) else Color(0.55, 0.12, 0.08))
					bx += 0.34
				else:
					var bc := [Color(0.05, 0.25, 0.1), Color(0.25, 0.12, 0.03), Color(0.06, 0.08, 0.25), Color(0.75, 0.75, 0.7)][rng.randi() % 4] as Color
					var bh := rng.randf_range(0.28, 0.36)
					var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.045, 0), Vector2(0.045, bh * 0.65), Vector2(0.016, bh * 0.85), Vector2(0.016, bh), Vector2(0, bh)])
					bottles.lathe(Transform3D(Basis(), Vector3(bx, sy + 0.035, kz + 0.15)), prof, 10, bc)
					bx += rng.randf_range(0.13, 0.2)
	bottles.to_instance(b, Mats.surface("vertex_paint", {"roughness": 0.12, "snow_amount": 0.0, "wetness": 0.0, "grime": 0.0, "normal_strength": 0.0}), "ShelfWare")
	kit.to_instance(b, Mats.surface("vertex_paint", {"roughness": 0.45, "snow_amount": 0.0, "wetness": 0.0, "grime": 0.0}), "KitchenWare")
	steel.to_instance(b, Mats.surface("steel_interior"), "KitchenSteel")

	# ---- menu tags hang from a lintel board above the counter
	var menu := ["醤油らーめん", "味噌らーめん", "塩らーめん", "餃子", "焼鳥", "熱燗", "生ビール", "おでん", "枝豆"]
	var tags := MB.new()
	m.call("wood_dark").box_minmax(Transform3D.IDENTITY, Vector3(-3.55, 2.62, -4.93), Vector3(2.15, 2.7, -4.82))
	for i in menu.size():
		var mx := -3.3 + i * 0.62
		tags.box(Transform3D(Basis(), Vector3(mx, 2.3, -4.8)), Vector3(0.22, 0.62, 0.015), Color(0.93, 0.87, 0.72))
		var vt := ""
		for ch in str(menu[i]):
			vt += ch + "\n"
		var lab := Props.label(b, vt.strip_edges(), Transform3D(Basis(), Vector3(mx, 2.3, -4.79)), minf(0.1, 0.56 / str(menu[i]).length()), Color(0.08, 0.05, 0.04), "mincho")
		lab.line_spacing = 0.0
	tags.to_instance(b, Mats.surface("vertex_paint", noint.merged({"roughness": 0.8})), "MenuTags")

	# ---- main counter: board-faced front, kick plate, thick hinoki top
	var cx0 := -3.6
	var cx1 := 2.2
	var cz0 := -4.75
	var cz1 := -4.0
	m.call("wood_dark").box_minmax(Transform3D.IDENTITY, Vector3(cx0 + 0.05, FLOOR_Y, cz0 + 0.1), Vector3(cx1 - 0.05, 1.02, cz1 - 0.08))
	m.call("wood_bengara").box_minmax(Transform3D.IDENTITY, Vector3(cx0 + 0.05, FLOOR_Y, cz1 - 0.1), Vector3(cx1 - 0.05, 0.22, cz1 - 0.06))
	m.call("wood_counter").box_minmax(Transform3D.IDENTITY, Vector3(cx0 - 0.05, 1.02, cz0), Vector3(cx1 + 0.05, 1.1, cz1 + 0.06))
	m.call("wood_counter").box_minmax(Transform3D.IDENTITY, Vector3(cx0, 1.1, cz0), Vector3(cx1, 1.33, cz0 + 0.1))
	m.call("wood_counter").box_minmax(Transform3D.IDENTITY, Vector3(cx0, 1.33, cz0 - 0.05), Vector3(cx1, 1.37, cz0 + 0.18))
	Terrain.add_box_collider(cbody, Transform3D(Basis(), Vector3((cx0 + cx1) * 0.5, 0.6, (cz0 + cz1) * 0.5)), Vector3(cx1 - cx0, 1.2, cz1 - cz0))

	# stools: bentwood seats on chrome posts
	var stools := MB.new()
	var stool_xs: Array[float] = []
	var sx := -3.05
	while sx < cx1 - 0.3:
		stool_xs.append(sx)
		stools.cylinder(Transform3D(Basis(), Vector3(sx, FLOOR_Y, -3.45)), 0.2, 0.2, 0.03, 16, Color(0.15, 0.15, 0.15), true, false)
		stools.cylinder(Transform3D(Basis(), Vector3(sx, FLOOR_Y + 0.03, -3.45)), 0.035, 0.035, 0.6, 8, Color(0.6, 0.6, 0.62), false, false)
		stools.cylinder(Transform3D(Basis(), Vector3(sx, FLOOR_Y + 0.28, -3.45)), 0.16, 0.16, 0.02, 14, Color(0.55, 0.56, 0.58), false, false)
		var seat := PackedVector2Array([Vector2(0, 0.62), Vector2(0.19, 0.62), Vector2(0.2, 0.67), Vector2(0.18, 0.71), Vector2(0, 0.72)])
		stools.lathe(Transform3D(Basis(), Vector3(sx, FLOOR_Y, -3.45)), seat, 18, Color(0.55, 0.08, 0.06))
		Terrain.add_box_collider(cbody, Transform3D(Basis(), Vector3(sx, 0.4, -3.45)), Vector3(0.3, 0.8, 0.3))
		sx += 1.05
	stools.to_instance(b, Mats.surface("vertex_paint", noint.merged({"roughness": 0.35})), "Stools")

	# counter settings: bowls with toppings, condiment trays, cups, chopstick boxes
	var bowls_out := MB.new()
	var broth := MB.new()
	var tops := MB.new()
	var ware := MB.new()
	var steam_points: Array[Vector3] = []
	var top_y := 1.1
	for i in stool_xs.size():
		var px: float = stool_xs[i]
		var p := Vector3(px, top_y, cz1 - 0.28)
		if i % 2 == 0:
			var outer := PackedVector2Array([Vector2(0, 0), Vector2(0.06, 0), Vector2(0.065, 0.02), Vector2(0.13, 0.07), Vector2(0.15, 0.12), Vector2(0.14, 0.12), Vector2(0.12, 0.075), Vector2(0.0, 0.03)])
			bowls_out.lathe(Transform3D(Basis(), p), outer, 22, Color(0.06, 0.05, 0.05))
			broth.cylinder(Transform3D(Basis(), p + Vector3(0, 0.095, 0)), 0.128, 0.128, 0.005, 22, Color(0.85, 0.55, 0.25), true, false)
			tops.cylinder(Transform3D(Basis(), p + Vector3(0.04, 0.1, 0.03)), 0.045, 0.045, 0.012, 14, Color(0.75, 0.45, 0.38))
			tops.cylinder(Transform3D(Basis(), p + Vector3(-0.05, 0.1, 0.02)), 0.03, 0.03, 0.014, 12, Color(0.95, 0.92, 0.85))
			tops.cylinder(Transform3D(Basis(), p + Vector3(-0.05, 0.112, 0.02)), 0.014, 0.014, 0.004, 10, Color(0.98, 0.6, 0.1))
			tops.box(Transform3D(Basis(Vector3.RIGHT, -1.2), p + Vector3(0.0, 0.14, -0.08)), Vector3(0.09, 0.11, 0.004), Color(0.03, 0.05, 0.03))
			tops.box(Transform3D(Basis(), p + Vector3(-0.01, 0.103, -0.03)), Vector3(0.05, 0.006, 0.04), Color(0.3, 0.6, 0.2))
			tops.box(Transform3D(Basis(Vector3.UP, 0.1), p + Vector3(0.0, 0.0, 0.2)), Vector3(0.22, 0.008, 0.008), Color(0.7, 0.55, 0.35))
			tops.box(Transform3D(Basis(Vector3.UP, 0.13), p + Vector3(0.0, 0.0, 0.215)), Vector3(0.22, 0.008, 0.008), Color(0.7, 0.55, 0.35))
			steam_points.append(world_xform() * (p + Vector3(0, 0.12, 0)))
		else:
			# condiment tray: soy sauce, chilli oil, pepper, toothpicks
			var c := p + Vector3(0, 0, -0.12)
			ware.box(Transform3D(Basis(), c + Vector3(0, 0.008, 0)), Vector3(0.26, 0.016, 0.12), Color(0.08, 0.05, 0.04))
			var cruet := PackedVector2Array([Vector2(0, 0), Vector2(0.03, 0), Vector2(0.032, 0.06), Vector2(0.018, 0.09), Vector2(0.006, 0.12), Vector2(0, 0.12)])
			ware.lathe(Transform3D(Basis(), c + Vector3(-0.08, 0.016, 0)), cruet, 10, Color(0.12, 0.04, 0.02))
			ware.cylinder(Transform3D(Basis(), c + Vector3(0.0, 0.016, 0)), 0.025, 0.025, 0.07, 10, Color(0.75, 0.15, 0.06))
			ware.cylinder(Transform3D(Basis(), c + Vector3(0.08, 0.016, 0)), 0.018, 0.018, 0.08, 8, Color(0.85, 0.85, 0.82))
			# chopstick box and a water cup
			ware.box(Transform3D(Basis(), p + Vector3(0.05, 0.05, -0.25)), Vector3(0.2, 0.1, 0.08), Color(0.35, 0.22, 0.12))
			ware.cylinder(Transform3D(Basis(), p + Vector3(-0.1, 0.0, 0.12)), 0.035, 0.04, 0.1, 12, Color(0.6, 0.72, 0.75))
	bowls_out.to_instance(b, Mats.surface("vertex_paint", noint.merged({"roughness": 0.25, "normal_strength": 0.0})), "Bowls")
	broth.to_instance(b, Mats.surface("vertex_paint", noint.merged({"roughness": 0.1, "normal_strength": 0.0, "emission_color": Color(1.0, 0.6, 0.25), "emission_energy": 0.06})), "Broth")
	tops.to_instance(b, Mats.surface("vertex_paint", noint.merged({"roughness": 0.5, "normal_strength": 0.0})), "Toppings")
	ware.to_instance(b, Mats.surface("vertex_paint", noint.merged({"roughness": 0.3, "normal_strength": 0.0})), "CounterWare")

	# ---- raised tatami room (koagari) at the east end
	var kg_x0 := 2.75
	var kg_z0 := iz0 + 0.95
	var kg_z1 := -0.75
	var kg_y := FLOOR_Y + 0.33
	m.call("wood_dark").box_minmax(Transform3D.IDENTITY, Vector3(kg_x0, FLOOR_Y, kg_z0), Vector3(ix1, kg_y - 0.05, kg_z1))
	m.call("wood_counter").box_minmax(Transform3D.IDENTITY, Vector3(kg_x0 - 0.04, kg_y - 0.07, kg_z0), Vector3(kg_x0 + 0.08, kg_y + 0.01, kg_z1))
	var tat := MB.new()
	var heri := MB.new()
	var mz := kg_z0
	while mz < kg_z1 - 0.1:
		var mz1 := minf(mz + 1.82, kg_z1)
		tat.box_minmax(Transform3D.IDENTITY, Vector3(kg_x0 + 0.08, kg_y - 0.05, mz), Vector3(ix1, kg_y, mz1))
		heri.box_minmax(Transform3D.IDENTITY, Vector3(kg_x0 + 0.08, kg_y, mz), Vector3(ix1, kg_y + 0.003, mz + 0.035))
		heri.box_minmax(Transform3D.IDENTITY, Vector3(kg_x0 + 0.08, kg_y, mz1 - 0.035), Vector3(ix1, kg_y + 0.003, mz1))
		mz = mz1
	tat.to_instance(b, Mats.surface("tatami"), "Tatami")
	heri.to_instance(b, Mats.surface("vertex_paint", noint.merged({"albedo": Color(0.08, 0.1, 0.14), "roughness": 0.7})), "TatamiBorders")
	Terrain.add_box_collider(cbody, Transform3D(Basis(), Vector3((kg_x0 + ix1) * 0.5, (FLOOR_Y + kg_y) * 0.5, (kg_z0 + kg_z1) * 0.5)), Vector3(ix1 - kg_x0, kg_y - FLOOR_Y, kg_z1 - kg_z0))
	# low tables and zabuton cushions
	var low := MB.new()
	for tzc: float in [kg_z0 + 1.6, kg_z1 - 1.5]:
		var tc := Vector3((kg_x0 + ix1) * 0.5 + 0.05, kg_y, tzc)
		low.box(Transform3D(Basis(), tc + Vector3(0, 0.31, 0)), Vector3(0.8, 0.04, 1.0), Color(0.3, 0.16, 0.08))
		for lx: float in [-0.33, 0.33]:
			for lz: float in [-0.43, 0.43]:
				low.box(Transform3D(Basis(), tc + Vector3(lx, 0.15, lz)), Vector3(0.06, 0.3, 0.06), Color(0.22, 0.12, 0.06))
		for cz: float in [-0.75, 0.75]:
			low.box(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.1, 0.1)), tc + Vector3(0, 0.035, cz)), Vector3(0.55, 0.07, 0.55), Color(0.55, 0.12, 0.12))
		low.cylinder(Transform3D(Basis(), tc + Vector3(-0.15, 0.33, 0.1)), 0.04, 0.035, 0.12, 10, Color(0.85, 0.82, 0.75))
		low.cylinder(Transform3D(Basis(), tc + Vector3(0.15, 0.33, -0.1)), 0.035, 0.03, 0.09, 10, Color(0.85, 0.82, 0.75))
	# hanging scroll and ikebana at the back of the tatami room
	low.box(Transform3D(Basis(), Vector3(ix1 - 0.03, 1.55, kg_z0 + 0.6)), Vector3(0.015, 1.1, 0.42), Color(0.88, 0.85, 0.76))
	low.box(Transform3D(Basis(), Vector3(ix1 - 0.035, 2.12, kg_z0 + 0.6)), Vector3(0.02, 0.03, 0.48), Color(0.2, 0.12, 0.06))
	low.box(Transform3D(Basis(), Vector3(ix1 - 0.035, 0.99, kg_z0 + 0.6)), Vector3(0.025, 0.03, 0.48), Color(0.2, 0.12, 0.06))
	var vase := PackedVector2Array([Vector2(0, 0), Vector2(0.06, 0), Vector2(0.08, 0.06), Vector2(0.05, 0.18), Vector2(0.03, 0.22), Vector2(0, 0.22)])
	low.lathe(Transform3D(Basis(), Vector3(ix1 - 0.3, kg_y, kg_z0 + 0.25)), vase, 12, Color(0.15, 0.2, 0.28))
	for k in 3:
		low.cylinder_between(Vector3(ix1 - 0.3, kg_y + 0.2, kg_z0 + 0.25), Vector3(ix1 - 0.3 + (k - 1) * 0.12, kg_y + 0.55 + k * 0.06, kg_z0 + 0.25 + (k - 1) * 0.06), 0.006, 0.004, 4, Color(0.25, 0.15, 0.1))
		low.box(Transform3D(Basis(), Vector3(ix1 - 0.3 + (k - 1) * 0.12, kg_y + 0.56 + k * 0.06, kg_z0 + 0.25 + (k - 1) * 0.06)), Vector3(0.05, 0.05, 0.05), Color(0.95, 0.75, 0.8))
	Props.label(b, "一期一会", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(ix1 - 0.045, 1.6, kg_z0 + 0.6)), 0.12, Color(0.08, 0.06, 0.05), "mincho").line_spacing = -40.0
	low.to_instance(b, Mats.surface("vertex_paint", noint.merged({"roughness": 0.55})), "TatamiFurnishings")

	# ---- west wall: kamidana shrine shelf, maneki-neko, sake barrels, calendar
	var dec := MB.new()
	var wxi := ix0 + 0.03
	dec.box(Transform3D(Basis(), Vector3(wxi + 0.18, 2.32, -5.6)), Vector3(0.36, 0.03, 0.9), Color(0.75, 0.6, 0.4))
	dec.box(Transform3D(Basis(), Vector3(wxi + 0.18, 2.47, -5.6)), Vector3(0.22, 0.27, 0.3), Color(0.8, 0.66, 0.46))
	dec.box(Transform3D(Basis(), Vector3(wxi + 0.18, 2.63, -5.6)), Vector3(0.28, 0.05, 0.38), Color(0.25, 0.2, 0.15))
	for vz: float in [-5.95, -5.25]:
		dec.cylinder(Transform3D(Basis(), Vector3(wxi + 0.18, 2.335, vz)), 0.03, 0.025, 0.1, 10, Color(0.9, 0.9, 0.88))
		dec.box(Transform3D(Basis(), Vector3(wxi + 0.18, 2.48, vz)), Vector3(0.08, 0.14, 0.08), Color(0.15, 0.35, 0.15))
	dec.cylinder_between(Vector3(wxi + 0.02, 2.75, -6.15), Vector3(wxi + 0.02, 2.75, -5.05), 0.02, 0.02, 6, Color(0.85, 0.78, 0.55))
	# maneki-neko beckoning cat on a corner shelf by the door
	var cat_p := Vector3(wxi + 0.22, 1.32, -1.05)
	dec.box(Transform3D(Basis(), cat_p + Vector3(0, -0.02, 0)), Vector3(0.4, 0.03, 0.4), Color(0.3, 0.18, 0.1))
	var cat_body := PackedVector2Array([Vector2(0, 0), Vector2(0.08, 0), Vector2(0.09, 0.05), Vector2(0.075, 0.13), Vector2(0.04, 0.16), Vector2(0, 0.16)])
	dec.lathe(Transform3D(Basis(), cat_p), cat_body, 14, Color(0.95, 0.93, 0.9))
	var cat_head := PackedVector2Array()
	for k in 9:
		var a := PI * float(k) / 8.0
		cat_head.append(Vector2(sin(a) * 0.075, -cos(a) * 0.065))
	dec.lathe(Transform3D(Basis(), cat_p + Vector3(0, 0.22, 0)), cat_head, 14, Color(0.95, 0.93, 0.9))
	dec.cylinder(Transform3D(Basis(Vector3.FORWARD, 0.3), cat_p + Vector3(0, 0.27, 0.045)), 0.025, 0.0, 0.05, 6, Color(0.95, 0.93, 0.9))
	dec.cylinder(Transform3D(Basis(Vector3.FORWARD, -0.3), cat_p + Vector3(0, 0.27, -0.045)), 0.025, 0.0, 0.05, 6, Color(0.95, 0.93, 0.9))
	dec.cylinder_between(cat_p + Vector3(0.03, 0.12, 0.06), cat_p + Vector3(0.05, 0.27, 0.1), 0.022, 0.02, 8, Color(0.95, 0.93, 0.9))
	dec.cylinder(Transform3D(Basis(), cat_p + Vector3(0, 0.145, 0)), 0.07, 0.07, 0.015, 14, Color(0.8, 0.1, 0.08))
	dec.cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), cat_p + Vector3(0.075, 0.12, 0)), 0.02, 0.02, 0.01, 10, Color(0.95, 0.75, 0.2))
	# komodaru straw-wrapped sake barrels on a rack
	var rack_p := Vector3(wxi + 0.38, FLOOR_Y, -3.1)
	dec.box(Transform3D(Basis(), rack_p + Vector3(0, 0.08, 0)), Vector3(0.62, 0.16, 1.32), Color(0.25, 0.15, 0.08))
	var barrel := PackedVector2Array([Vector2(0, 0), Vector2(0.27, 0), Vector2(0.3, 0.1), Vector2(0.31, 0.25), Vector2(0.3, 0.4), Vector2(0.27, 0.5), Vector2(0, 0.5)])
	for bz2: float in [-0.33, 0.33]:
		dec.lathe(Transform3D(Basis(), rack_p + Vector3(0, 0.16, bz2)), barrel, 18, Color(0.82, 0.72, 0.5))
		dec.cylinder(Transform3D(Basis(), rack_p + Vector3(0, 0.36, bz2)), 0.315, 0.315, 0.1, 18, Color(0.75, 0.15, 0.1), false, false)
	dec.lathe(Transform3D(Basis(), rack_p + Vector3(0, 0.66, 0)), barrel, 18, Color(0.82, 0.72, 0.5))
	dec.cylinder(Transform3D(Basis(), rack_p + Vector3(0, 0.86, 0)), 0.315, 0.315, 0.1, 18, Color(0.1, 0.25, 0.5), false, false)
	Terrain.add_box_collider(cbody, Transform3D(Basis(), rack_p + Vector3(0, 0.6, 0)), Vector3(0.62, 1.2, 1.32))
	# paper calendar and a framed poster
	dec.box(Transform3D(Basis(), Vector3(wxi + 0.01, 1.75, -7.0)), Vector3(0.01, 0.6, 0.42), Color(0.95, 0.94, 0.9))
	dec.box(Transform3D(Basis(), Vector3(wxi + 0.012, 1.95, -7.0)), Vector3(0.01, 0.16, 0.42), Color(0.75, 0.1, 0.08))
	dec.to_instance(b, Mats.surface("vertex_paint", noint.merged({"roughness": 0.5, "normal_strength": 0.0})), "Decor")
	Props.label(b, "十二月", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(wxi + 0.02, 1.95, -7.0)), 0.07, Color(1, 1, 1), "mincho")
	Props.label(b, "2026", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(wxi + 0.02, 1.68, -7.0)), 0.1, Color(0.15, 0.12, 0.1), "gothic")
	# red lanterns inside: over the doma and over the tatami room
	Props.lantern(b, Vector3(-3.6, 2.35, -1.3), Color(0.92, 0.18, 0.1), true, "", 0.8, 0.5, 0.25)
	Props.lantern(b, Vector3((kg_x0 + ix1) * 0.5, 2.3, (kg_z0 + kg_z1) * 0.5), Color(1.0, 0.9, 0.78), true, "", 0.9, 0.45, 0.3)

	# pendant tungsten lamps over the counter
	var shades := MB.new()
	for i in 3:
		var lx := lerpf(cx0 + 0.9, cx1 - 0.7, i / 2.0)
		var lp := Vector3(lx, 2.05, (cz0 + cz1) * 0.5 + 0.1)
		shades.cylinder(Transform3D(Basis(), lp + Vector3(0, 0.25, 0)), 0.005, 0.005, CEIL_Y - lp.y - 0.25, 4, Color(0.05, 0.05, 0.05))
		var sh := PackedVector2Array([Vector2(0.03, 0.25), Vector2(0.06, 0.22), Vector2(0.2, 0.02), Vector2(0.22, 0.0), Vector2(0.2, 0.0), Vector2(0.18, 0.02), Vector2(0.05, 0.2), Vector2(0.03, 0.22)])
		shades.lathe(Transform3D(Basis(), lp), sh, 22, Color(0.12, 0.2, 0.15))
		var bulb := MB.new()
		var bp := PackedVector2Array()
		for k in 9:
			var a := PI * float(k) / 8.0
			bp.append(Vector2(sin(a) * 0.045, -cos(a) * 0.06))
		bulb.lathe(Transform3D(Basis(), lp + Vector3(0, 0.1, 0)), bp, 12)
		var bmi := bulb.to_instance(b, Mats.std_emissive("tungsten_bulb", Color(1.0, 0.7, 0.4), 5.0), "Bulb", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		bmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var ol := OmniLight3D.new()
		ol.light_color = TUNGSTEN
		ol.light_energy = 2.4
		ol.light_indirect_energy = 1.5
		ol.light_volumetric_fog_energy = 0.1
		ol.light_specular = 0.25
		ol.omni_range = 8.0
		ol.omni_attenuation = 1.2
		ol.shadow_enabled = i == 1     # one shadowed pendant is enough to ground the scene
		ol.shadow_bias = 0.05
		ol.position = lp + Vector3(0, 0.02, 0)
		b.add_child(ol)
	shades.to_instance(b, Mats.surface("vertex_paint", noint.merged({"metallic": 0.6, "roughness": 0.35})), "PendantShades")
	# warm fill under the hood
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.75, 0.5)
	fill.light_energy = 0.8
	fill.omni_range = 4.0
	fill.light_specular = 0.2
	fill.position = Vector3(0.1, 2.0, kz + 0.45)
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

	var gmi := glass.to_instance(b, frost, "FrostedGlass", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	gmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	gmi.layers = Atmosphere.SCREEN_READ_LAYER
	var gbody := StaticBody3D.new()
	b.add_child(gbody)
	Terrain.add_box_collider(gbody, Transform3D(Basis(), Vector3((WIN_X0 + WIN_X1) * 0.5, (WIN_Y0 + WIN_Y1) * 0.5, -0.07)), Vector3(WIN_X1 - WIN_X0, WIN_Y1 - WIN_Y0, 0.1))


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
	var plume_sources := _exhaust(m, wall_h, kz)
	t.call("_end", W, D, wall_h, false)
	# the interior shares exterior materials: mark the room volume as indoors
	# so the surface shader skips snow drifts, salt lines and damp bands there
	for c in b.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var sm := mi.mesh.surface_get_material(0) as ShaderMaterial
		if sm == null or sm.shader == null or not sm.shader.resource_path.ends_with("surface.gdshader"):
			continue
		mi.set_instance_shader_parameter("indoor_rect", Vector4(-W * 0.5 + 0.05, -D + 0.05, W * 0.5 - 0.05, -0.05))
		mi.set_instance_shader_parameter("indoor_ceiling", CEIL_Y + 0.1)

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
	Atmosphere.add_reflection_probe(b, Vector3(0.4, 1.5, -D * 0.5), Vector3(W - 0.3, 2.9, D - 0.3), true, 0.7)

	# vapour sources (world space) for the weather builder's plumes
	b.set_meta("plume_sources", plume_sources)
	return {"node": b, "steam_points": steam_points, "door": door, "plume_sources": plume_sources}

## Kitchen ventilation: a galvanised spiral-duct exhaust stack rising through
## the rear roof slope above the range (flashing boot, joint bands, clamp band
## with three stays, Chinese-hat rain cap on straps) and a small stainless
## extractor-fan weather hood on the west gable wall above the annex roof.
## Returns world-space vapour sources: the stack outlet, the fan outlet and
## the two pots on the range.
static func _exhaust(m: Callable, wall_h: float, kz: float) -> Array[Dictionary]:
	var pitch: float = TownScript.ROOF_PITCH
	var tp := tan(pitch)
	var ridge_y := wall_h + D * 0.5 * tp
	var galv: MB = m.call("metal_galv")
	var snow: MB = m.call("snow")
	var xf := world_xform()
	# ---- exhaust stack, 2.2 m behind the ridge, above the hood duct
	var dx := 0.05
	var back := 2.2
	var dz := -D * 0.5 - back
	var mid := ridge_y - back * tp + 0.06          # roof slab mid-plane at the duct
	var snow_top := mid + 0.17 / cos(pitch)
	var r := 0.16
	var top := ridge_y + 1.05
	var dark := Color(0.62, 0.62, 0.64)
	galv.cylinder(Transform3D(Basis(), Vector3(dx, mid - 0.1, dz)), r, r, top - mid + 0.1, 18, Color.WHITE, false, false)
	# soot-darkened lip and the inside of the outlet
	galv.cylinder(Transform3D(Basis(), Vector3(dx, top - 0.12, dz)), r + 0.004, r + 0.004, 0.12, 18, dark, false, false)
	galv.cylinder(Transform3D(Basis(), Vector3(dx, top - 0.25, dz)), r - 0.01, r - 0.01, 0.24, 18, Color(0.08, 0.08, 0.08), true, false)
	# flashing boot sealed into the snow-covered kawara + storm collar
	galv.cylinder(Transform3D(Basis(), Vector3(dx, mid - 0.18, dz)), 0.38, r + 0.03, snow_top - mid + 0.4, 18)
	galv.cylinder(Transform3D(Basis(), Vector3(dx, snow_top + 0.16, dz)), r + 0.045, r + 0.045, 0.05, 18, dark)
	snow.cylinder(Transform3D(Basis(), Vector3(dx, snow_top + 0.2, dz)), r + 0.05, r + 0.02, 0.035, 18)
	# spiral-duct joint bands
	var jy := snow_top + 0.75
	while jy < top - 0.3:
		galv.cylinder(Transform3D(Basis(), Vector3(dx, jy, dz)), r + 0.012, r + 0.012, 0.05, 18, Color(0.9, 0.9, 0.92))
		jy += 0.7
	# clamp band with three stays down to the roof (two across, one uphill)
	var cy := ridge_y + 0.15
	galv.cylinder(Transform3D(Basis(), Vector3(dx, cy, dz)), r + 0.02, r + 0.02, 0.07, 18, dark)
	for st: Vector3 in [Vector3(-1.0, 0, 0), Vector3(1.0, 0, 0), Vector3(0, 0, 1.0)]:
		var foot_z := dz + st.z * 1.0
		var foot := Vector3(dx + st.x * 1.0, ridge_y - (-D * 0.5 - foot_z) * tp + 0.06 + 0.15, foot_z)
		var hand := Vector3(dx, cy + 0.035, dz) + st * (r + 0.02)
		galv.cylinder_between(hand, foot, 0.012, 0.012, 6, dark)
		galv.cylinder_between(foot - Vector3(0, 0.06, 0), foot + Vector3(0, 0.02, 0), 0.04, 0.04, 8, dark)
	# Chinese-hat rain cap on four straps
	var cap_y := top + 0.13
	for k in 4:
		var a := TAU * (float(k) + 0.5) / 4.0
		var d := Vector3(cos(a), 0, sin(a))
		galv.cylinder_between(Vector3(dx, top - 0.14, dz) + d * (r + 0.006), Vector3(dx, cap_y + 0.02, dz) + d * 0.27, 0.008, 0.008, 4, dark)
	galv.cylinder(Transform3D(Basis(), Vector3(dx, cap_y - 0.07, dz)), 0.05, 0.36, 0.07, 18, dark, false, false)
	galv.cylinder(Transform3D(Basis(), Vector3(dx, cap_y, dz)), 0.36, 0.03, 0.2, 18, Color.WHITE, true, false)
	snow.cylinder(Transform3D(Basis(), Vector3(dx, cap_y + 0.035, dz)), 0.31, 0.03, 0.19, 18)
	# ---- extractor-fan weather hood on the west gable above the annex roof
	var fx := -W * 0.5
	var fy := 3.8
	var fz := -6.7
	galv.box_minmax(Transform3D.IDENTITY, Vector3(fx - 0.03, fy - 0.21, fz - 0.21), Vector3(fx + 0.012, fy + 0.21, fz + 0.21), Color(0.85, 0.86, 0.88))
	galv.box_minmax(Transform3D.IDENTITY, Vector3(fx - 0.2, fy - 0.13, fz - 0.165), Vector3(fx - 0.022, fy + 0.15, fz + 0.165), Color(0.95, 0.95, 0.97))
	# sloped drip cap so snow slides off
	galv.box(Transform3D(Basis(Vector3.FORWARD, -0.35), Vector3(fx - 0.105, fy + 0.175, fz)), Vector3(0.24, 0.018, 0.36), Color(0.95, 0.95, 0.97))
	snow.box(Transform3D(Basis(Vector3.FORWARD, -0.35), Vector3(fx - 0.1, fy + 0.2, fz)), Vector3(0.2, 0.03, 0.31))
	# louvres on the outer face
	var ly := fy - 0.09
	while ly < fy + 0.12:
		galv.box(Transform3D(Basis(Vector3.FORWARD, 0.5), Vector3(fx - 0.205, ly, fz)), Vector3(0.035, 0.012, 0.3), Color(0.35, 0.36, 0.38))
		ly += 0.045
	var out: Array[Dictionary] = []
	out.append({"kind": "stack", "pos": xf * Vector3(dx, top + 0.02, dz), "width": r * 1.6})
	out.append({"kind": "fan", "pos": xf * Vector3(fx - 0.21, fy - 0.12, fz), "push": xf.basis * Vector3(-0.4, 0, 0)})
	# pots on the range: the stock pot and the noodle boiler under the hood
	out.append({"kind": "stove", "pos": xf * Vector3(-0.75, 1.53, kz + 0.36), "width": 0.16})
	out.append({"kind": "stove", "pos": xf * Vector3(0.06, 1.4, kz + 0.36), "width": 0.2})
	return out
