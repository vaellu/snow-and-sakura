## Procedural townscape: rows of machiya (wooden townhouses) and concrete
## storefronts along the railway alleys and the main road, plus background
## blocks. Every building is generated in its own local frame (front face at
## z = 0 facing +Z, body extending to -Z) so object-space shader patterns
## (boards, kawara ribs) align with its walls and roof.
extends RefCounted

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const L := preload("res://scripts/proc/layout.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")
const Terrain := preload("res://scripts/builders/terrain.gd")
const Props := preload("res://scripts/builders/props.gd")
const Lighting := preload("res://scripts/proc/lighting.gd")

const ROOF_PITCH := 0.45   # rad (~26 deg)

const SHOP_NAMES := [
	["喫茶", "珈琲"], ["書店", "本"], ["くすり", "薬局"], ["パン", "ベーカリー"], ["酒", "酒店"],
	["たばこ", "煙草"], ["花", "生花店"], ["和菓子", "菓子"], ["不動産", "賃貸"], ["医院", "内科"],
	["そば", "手打"], ["寿司", "鮨"], ["クリーニング", "洗濯"], ["米", "米穀店"], ["茶", "日本茶"],
	["写真", "写真館"], ["時計", "眼鏡"], ["豆腐", "とうふ"], ["銭湯", "ゆ"], ["文具", "文房具"],
]
const SIGN_COLORS := [Color(1.0, 0.95, 0.85), Color(0.95, 0.35, 0.25), Color(0.35, 0.65, 1.0),
	Color(1.0, 0.75, 0.3), Color(0.4, 0.9, 0.6), Color(0.95, 0.5, 0.8)]
const PLASTER_TINTS := [Color(1, 1, 1), Color(0.96, 0.93, 0.86), Color(0.9, 0.88, 0.84), Color(0.98, 0.95, 0.9)]
const WARM := Color(1.0, 0.62, 0.3)
const WARM2 := Color(1.0, 0.72, 0.45)
const COOL := Color(0.75, 0.85, 1.0)

var root: Node3D
var town: Node3D
var rng := RandomNumberGenerator.new()
var footprints: Array[PackedVector2Array] = []
var reserved: Array[PackedVector2Array] = []
var slat_xforms: Array[Transform3D] = []
var plaster_slat_xforms: Array[Transform3D] = []
var lantern_spots: Array[Dictionary] = []
var shop_index := 0
var building_count := 0
var interior_lights := 0
var rows: Array[Dictionary] = []
var fence_runs := 0
var gap_fills := 0
var blocker_count := 0
var gap_spots: Array[Dictionary] = []

# per-building state
var _b: Node3D
var _door_lo := 0.0
var _door_hi := 0.0
var _mbs: Dictionary = {}
var _win: MB

func build_town(root_node: Node3D, reserved_rects: Array[PackedVector2Array]) -> Node3D:
	root = root_node
	reserved = reserved_rects
	_build_all()
	return town

func _build_all() -> void:
	rng.seed = 2024
	town = Node3D.new()
	town.name = "Town"
	root.add_child(town)
	_rail_rows()
	_road_rows()
	_back_rows()
	_fence_rows()
	_blockers()
	_lattice_multimesh()
	town.set_meta("lantern_spots", lantern_spots)
	town.set_meta("footprints", footprints)
	town.set_meta("rows", rows)
	town.set_meta("gap_spots", gap_spots)
	print("[Town] %d buildings, %d lattice slats, %d kurobei runs, %d fenced service gaps, %d blocker walls" % [building_count, slat_xforms.size() + plaster_slat_xforms.size(), fence_runs, gap_fills, blocker_count])

# ==========================================================================
# Placement
# ==========================================================================
func _fits(xf: Transform3D, w: float, d: float, margin := 0.05) -> bool:
	# negative margins let neighbouring lots sit flush (shared party walls)
	var fp := L.footprint(xf * Transform3D(Basis(), Vector3(0, 0, -d * 0.5)), w, d, margin)
	for p in fp:
		if absf(p.x) < L.STREET_EDGE + 0.15:
			return false
		if absf(L.rail_s(Vector3(p.x, 0, p.y))) < L.ROW_NEAR - 0.02:
			return false
		if maxf(absf(p.x), absf(p.y)) > L.MAP_INNER:
			return false
	for other in footprints:
		if L.rects_overlap(fp, other):
			return false
	for other in reserved:
		if L.rects_overlap(fp, other):
			return false
	footprints.append(L.footprint(xf * Transform3D(Basis(), Vector3(0, 0, -d * 0.5)), w, d, 0.0))
	return true

## Row frames: local +Z faces the street, local X runs along the facade line.
func _rail_row_frame(zs: float) -> Transform3D:
	return L.rail_xform() * Transform3D(Basis(Vector3.UP, PI if zs > 0.0 else 0.0), Vector3(0, 0, zs * L.ROW_NEAR))

func _road_row_frame(sx: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -sx * PI * 0.5), Vector3(sx * (L.STREET_EDGE + 0.2), 0, 0))

## Place a continuous machinami along one facade line. Most lots are flush;
## an occasional narrow service gap is left (and later fenced off).
func _place_row(frame: Transform3D, shop_chance: float, wide: bool) -> void:
	var u := -64.0
	var covered: Array[Vector2] = []
	while u < 64.0:
		var shop := rng.randf() < shop_chance
		var w: float
		if wide:
			w = rng.randf_range(6.5, 10.0) if shop else rng.randf_range(5.5, 7.5)
		else:
			w = rng.randf_range(5.2, 7.6) if not shop else rng.randf_range(6.5, 9.0)
		var d := rng.randf_range(8.5, 10.5) if wide else rng.randf_range(8.0, 9.0)
		var xf := frame * Transform3D(Basis(), Vector3(u + w * 0.5, 0, 0))
		if _fits(xf, w, d, -0.03):
			if shop:
				_concrete(xf, w, d, rng.randi_range(2, 4) if wide else rng.randi_range(2, 3), true)
			else:
				_machiya(xf, w, d, true)
			covered.append(Vector2(u, u + w))
			var gap := 0.0 if rng.randf() < 0.8 else rng.randf_range(0.45, 0.75)
			u += w + gap
		else:
			u += 0.25
	rows.append({"frame": frame, "covered": covered})

func _rail_rows() -> void:
	for zs: float in [-1.0, 1.0]:
		_place_row(_rail_row_frame(zs), 0.35, false)

func _road_rows() -> void:
	for sx: float in [-1.0, 1.0]:
		_place_row(_road_row_frame(sx), 0.7, true)

## Is this world point in the (non-walkable) building zone and not already
## occupied by a building?
func _in_building_zone(w: Vector3) -> bool:
	# fences reach into the boundary wall so no slot is left between them
	return absf(w.x) > L.STREET_EDGE + 0.05 and absf(L.rail_s(w)) > L.ROW_NEAR - 0.02 and maxf(absf(w.x), absf(w.z)) < L.MAP_WALL - 0.2

func _free_building_zone(w: Vector3) -> bool:
	if not _in_building_zone(w):
		return false
	var p := Vector2(w.x, w.z)
	for fp in footprints:
		if Geometry2D.is_point_in_polygon(p, fp):
			return false
	for fp in reserved:
		if Geometry2D.is_point_in_polygon(p, fp):
			return false
	return true

## Fill every uncovered stretch of every facade line with kurobei fencing:
## recessed in narrow service gaps (with clutter in front), flush in wider
## corner wedges, so nobody can squeeze behind the houses.
func _fence_rows() -> void:
	var boards := MB.new()
	var caps := MB.new()
	var base := MB.new()
	var clutter := MB.new()
	var body := StaticBody3D.new()
	body.name = "KurobeiColliders"
	body.set_meta("surface", "snow")
	town.add_child(body)
	for row: Dictionary in rows:
		var frame: Transform3D = row["frame"]
		var covered: Array[Vector2] = row["covered"]
		var sorted: Array[Vector2] = covered.duplicate()
		sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var gaps: Array[Vector2] = []
		var cur := -66.0
		for c: Vector2 in sorted:
			if c.x > cur + 0.02:
				gaps.append(Vector2(cur, c.x))
			cur = maxf(cur, c.y)
		if cur < 66.0:
			gaps.append(Vector2(cur, 66.0))
		for g in gaps:
			var narrow := g.y - g.x < 0.85
			var v := -0.32 if narrow else -0.08
			var run_start := INF
			var t := g.x - 0.05
			while t <= g.y + 0.06:
				var wp := frame * Vector3(t, 0, v)
				var ok := _in_building_zone(wp) if narrow else _free_building_zone(wp)
				var last := t + 0.1 > g.y + 0.06
				if ok and run_start == INF:
					run_start = t
				if (not ok or last) and run_start != INF:
					var run_end := t if not ok else g.y + 0.05
					if run_end - run_start > 0.12:
						_kurobei(frame, run_start, run_end, v, boards, caps, base, body)
						if narrow:
							_gap_clutter(frame, (run_start + run_end) * 0.5, clutter, g.y - g.x)
							gap_fills += 1
							gap_spots.append({"pos": frame * Vector3((run_start + run_end) * 0.5, 0, 0), "normal": frame.basis.z})
						else:
							fence_runs += 1
					run_start = INF
				t += 0.1
	boards.to_instance(town, Mats.surface("wood_siding", {"albedo": Color(0.06, 0.055, 0.05), "albedo_b": Color(0.03, 0.03, 0.03), "pattern": 1, "pattern_size": 0.18}), "KurobeiBoards")
	caps.to_instance(town, Mats.surface("roof_kawara"), "KurobeiCaps")
	base.to_instance(town, Mats.surface("concrete"), "KurobeiBase")
	clutter.to_instance(town, Mats.surface("vertex_paint", {"snow_threshold": 0.6}), "GapClutter")

func _kurobei(frame: Transform3D, a: float, b: float, v: float, boards: MB, caps: MB, base: MB, body: StaticBody3D) -> void:
	var h := 2.1
	var flen := b - a
	var c := (a + b) * 0.5
	var xf := frame * Transform3D(Basis(), Vector3(c, 0, v))
	base.box(xf * Transform3D(Basis(), Vector3(0, 0.12, 0)), Vector3(flen, 0.24, 0.22))
	boards.box(xf * Transform3D(Basis(), Vector3(0, 0.24 + (h - 0.24) * 0.5, 0)), Vector3(flen, h - 0.24, 0.07))
	# battens + posts
	var px := -flen * 0.5
	while px <= flen * 0.5 + 0.01:
		boards.box(xf * Transform3D(Basis(), Vector3(px, h * 0.5 + 0.1, 0.05)), Vector3(0.09, h - 0.1, 0.06))
		px += 1.8 if flen > 1.8 else flen
	boards.box(xf * Transform3D(Basis(), Vector3(0, h - 0.25, 0.05)), Vector3(flen, 0.05, 0.04))
	# miniature kawara coping
	caps.box(xf * Transform3D(Basis(), Vector3(0, h + 0.05, 0)), Vector3(flen + 0.1, 0.1, 0.42))
	caps.box(xf * Transform3D(Basis(), Vector3(0, h + 0.14, 0)), Vector3(flen + 0.1, 0.08, 0.12))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(flen + 0.05, h + 0.2, 0.3)
	cs.shape = bs
	cs.transform = xf * Transform3D(Basis(), Vector3(0, (h + 0.2) * 0.5, 0))
	body.add_child(cs)

func _gap_clutter(frame: Transform3D, u: float, mb: MB, gap_w: float) -> void:
	# whatever goes in must fit the gap between the neighbouring walls
	# stands just proud of the facade line, clear of the recessed fence
	var xf := frame * Transform3D(Basis(), Vector3(u, 0, 0.32))
	var choices: Array[String] = []
	if gap_w >= 0.5:
		choices.append("crates")
	if gap_w >= 0.62:
		choices.append("gas")
	if gap_w >= 0.9:
		choices.append("ac")
	if choices.is_empty():
		return
	var kind: String = choices[rng.randi() % choices.size()]
	var r := 0.24 if kind == "crates" else (0.3 if kind == "gas" else 0.42)
	if not Occ.is_free(xf.origin, r, 0.0, 1.0, 0.03) or _touches_building_zone(xf.origin, r * 0.7):
		return
	Occ.add(xf.origin, r, 0.0, 1.0, "gap_clutter")
	if kind == "crates":
		var cols := [Color(0.85, 0.65, 0.1), Color(0.75, 0.12, 0.08), Color(0.15, 0.3, 0.6)]
		var col: Color = cols[rng.randi() % cols.size()]
		for k in rng.randi_range(2, 3):
			mb.box(xf * Transform3D(Basis(), Vector3(0, 0.15 + k * 0.3, 0.0)), Vector3(minf(0.42, gap_w - 0.08), 0.29, 0.3), col)
	elif kind == "ac":
		Props.ac_unit(mb, xf * Transform3D(Basis(), Vector3(0, 0.05, 0.15)))
	else:
		for k in 2:
			mb.cylinder(xf * Transform3D(Basis(), Vector3(-0.13 + k * 0.26, 0, 0)), 0.11, 0.11, 1.1, 12, Color(0.6, 0.6, 0.58))
			mb.cylinder(xf * Transform3D(Basis(), Vector3(-0.13 + k * 0.26, 1.1, 0)), 0.07, 0.03, 0.12, 8, Color(0.3, 0.3, 0.3))

## Invisible backstop walls just behind every facade line, so even an
## unforeseen crack can never be used to slip behind the houses.
func _blockers() -> void:
	var body := StaticBody3D.new()
	body.name = "FacadeBlockers"
	town.add_child(body)
	var inv := L.rail_xform().affine_inverse()
	for row: Dictionary in rows:
		var frame: Transform3D = row["frame"]
		var t := -66.0
		var run_start := INF
		while t <= 66.1:
			var wp := frame * Vector3(t, 0, -0.7)
			var lp := inv * wp
			var ok := absf(wp.x) > L.STREET_EDGE + 0.25 and absf(L.rail_s(wp)) > L.ROW_NEAR - 0.02 and maxf(absf(wp.x), absf(wp.z)) < L.MAP_WALL - 0.2
			if lp.z < -L.ROW_NEAR + 1.0 and lp.z > -L.ROW_NEAR - 9.0 and lp.x > 3.6 and lp.x < 14.2:
				ok = false     # the izakaya provides its own walls and entrance
			if ok and run_start == INF:
				run_start = t
			if (not ok or t + 0.2 > 66.1) and run_start != INF:
				var blen := t - run_start
				if blen > 0.2:
					var cs := CollisionShape3D.new()
					var bs := BoxShape3D.new()
					bs.size = Vector3(blen, 6.0, 0.4)
					cs.shape = bs
					cs.transform = frame * Transform3D(Basis(), Vector3(run_start + blen * 0.5, 3.0, -0.7))
					body.add_child(cs)
					blocker_count += 1
				run_start = INF
			t += 0.2

func _back_rows() -> void:
	var rx := L.rail_xform()
	# second row behind the alley houses
	for zs: float in [-1.0, 1.0]:
		var x := -66.0
		while x < 66.0:
			var w := rng.randf_range(6.0, 11.0)
			var d := rng.randf_range(8.0, 11.0)
			var local := Transform3D(Basis(Vector3.UP, PI if zs > 0.0 else 0.0), Vector3(x + w * 0.5, 0, zs * (L.ROW_FAR + 1.6)))
			var xf := rx * local
			if _fits(xf, w, d):
				if rng.randf() < 0.55:
					_concrete(xf, w, d, rng.randi_range(3, 5), false)
				else:
					_machiya(xf, w, d, false)
				x += w + rng.randf_range(0.0, 0.3)
			else:
				x += 1.0
	# behind the main-road rows
	for sx: float in [-1.0, 1.0]:
		var z := -64.0
		while z < 64.0:
			var w := rng.randf_range(7.0, 12.0)
			var d := rng.randf_range(8.0, 12.0)
			var xf := Transform3D(Basis(Vector3.UP, -sx * PI * 0.5), Vector3(sx * 18.5, 0, z + w * 0.5))
			if _fits(xf, w, d):
				_concrete(xf, w, d, rng.randi_range(3, 6), false)
				z += w + rng.randf_range(0.0, 0.3)
			else:
				z += 1.0

# ==========================================================================
# Per-building helpers
# ==========================================================================
func _begin(xf: Transform3D, kind: String) -> void:
	_b = Node3D.new()
	_b.name = "%s_%d" % [kind, building_count]
	_b.transform = xf
	town.add_child(_b)
	_mbs = {}
	_win = Props.new_window_mb()
	building_count += 1

func _m(mat: String) -> MB:
	if not _mbs.has(mat):
		_mbs[mat] = MB.new()
	return _mbs[mat]

func _end(w: float, d: float, h: float, collide := true) -> void:
	for mat: String in _mbs:
		var mb: MB = _mbs[mat]
		if mb.is_empty():
			continue
		var material: Material
		if mat.begins_with("@"):
			material = Mats.surface(mat.substr(1).get_slice("|", 0), {"snow_threshold": float(mat.get_slice("|", 1))} if mat.contains("|") else {})
		else:
			material = Mats.surface(mat)
		var mi := mb.to_instance(_b, material, mat)
		# street clutter: no shadow casting and culled once it's small on screen
		if mat.begins_with("@vertex_paint") or mat == "metal_galv" or mat == "metal_dark":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 55.0
			mi.visibility_range_end_margin = 6.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if not _win.is_empty():
		var wmi := _win.to_instance(_b, Props.window_material(), "Windows", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		wmi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	if not collide:
		return
	var sb := StaticBody3D.new()
	sb.set_meta("surface", "snow")
	_b.add_child(sb)
	Terrain.add_box_collider(sb, Transform3D(Basis(), Vector3(0, h * 0.5, -d * 0.5)), Vector3(w, h, d))

func _slat(local: Transform3D, plaster := false) -> void:
	(plaster_slat_xforms if plaster else slat_xforms).append(_b.transform * local)

func _window(center: Vector3, w: float, h: float, light: Color, type: float) -> void:
	_win.panel(center, Vector3.RIGHT, Vector3.UP, w, h, Vector3.BACK, Color(light.r, light.g, light.b, type))

func _light_color() -> Color:
	var r := rng.randf()
	if r < 0.32:
		return Color(0, 0, 0, 0)
	if r < 0.75:
		return WARM * rng.randf_range(0.5, 1.0)
	if r < 0.9:
		return WARM2 * rng.randf_range(0.6, 1.0)
	return COOL * rng.randf_range(0.4, 0.8)

## Gable roof with ridge along X. Returns ridge height.
func _gable_roof(w: float, d: float, wall_h: float, overhang: float, mat := "roof_kawara") -> float:
	var half := d * 0.5 + overhang
	var rise := half * tan(ROOF_PITCH)
	var slope_len := half / cos(ROOF_PITCH)
	var base_y := wall_h - overhang * tan(ROOF_PITCH)
	var ridge_y := base_y + rise
	var roof := _m(mat)
	var snow := _m("snow")
	for side: float in [-1.0, 1.0]:
		# slab centre: halfway between eave and ridge, along the slope
		var cz := -d * 0.5 + side * half * 0.5
		var cy := base_y + rise * 0.5 + 0.06
		var b := Basis(Vector3.RIGHT, side * ROOF_PITCH)
		roof.box(Transform3D(b, Vector3(0, cy, cz)), Vector3(w + 0.5, 0.12, slope_len + 0.02))
		# accumulated snow layer, inset from the eaves, thicker in the middle
		var sn := Transform3D(b, Vector3(0, cy + 0.11 / cos(ROOF_PITCH), cz - side * 0.08))
		snow.box(sn, Vector3(w + 0.3, 0.11, slope_len - 0.3), Color.WHITE, true)
		# eave fascia + gutter
		var ez := -d * 0.5 + side * half
		_m("wood_dark").box(Transform3D(Basis(), Vector3(0, base_y - 0.02, ez)), Vector3(w + 0.5, 0.16, 0.06))
		_m("metal_galv").cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-w * 0.5 - 0.25, base_y - 0.1, ez + side * 0.08)), 0.06, 0.06, w + 0.5, 8, Color.WHITE, true, true)
	# ridge cap and onigawara end tiles
	roof.box(Transform3D(Basis(), Vector3(0, ridge_y + 0.14, -d * 0.5)), Vector3(w + 0.55, 0.26, 0.34))
	snow.box(Transform3D(Basis(), Vector3(0, ridge_y + 0.3, -d * 0.5)), Vector3(w + 0.3, 0.08, 0.3), Color.WHITE, true)
	for ex: float in [-1.0, 1.0]:
		roof.box(Transform3D(Basis(), Vector3(ex * (w * 0.5 + 0.25), ridge_y + 0.2, -d * 0.5)), Vector3(0.16, 0.48, 0.42))
	# gable triangles
	var gable := _m("plaster")
	for ex: float in [-1.0, 1.0]:
		var gx := ex * w * 0.5
		gable.tri(Vector3(gx, wall_h, 0), Vector3(gx, wall_h, -d), Vector3(gx, ridge_y, -d * 0.5), Vector3(ex, 0, 0),
			Vector2(0, 0), Vector2(d, 0), Vector2(d * 0.5, rise), PLASTER_TINTS[building_count % PLASTER_TINTS.size()])
	return ridge_y

## Short pent roof (hisashi) over the ground floor front.
func _hisashi(w: float, y: float, depth := 0.95) -> void:
	var pitch := 0.32
	var sl := depth / cos(pitch)
	var b := Basis(Vector3.RIGHT, pitch)
	var c := Vector3(0, y - depth * tan(pitch) * 0.5 + 0.05, depth * 0.5)
	_m("roof_kawara").box(Transform3D(b, c), Vector3(w + 0.1, 0.09, sl))
	_m("snow").box(Transform3D(b, c + Vector3(0, 0.09, -0.04)), Vector3(w - 0.05, 0.08, sl - 0.2), Color.WHITE, true)
	_m("wood_dark").box(Transform3D(Basis(), Vector3(0, y - depth * tan(pitch) - 0.02, depth)), Vector3(w + 0.1, 0.12, 0.05))
	# rafters/brackets
	var x := -w * 0.5 + 0.2
	while x < w * 0.5:
		_m("wood_dark").box(Transform3D(b, c + Vector3(x, -0.07, 0)), Vector3(0.06, 0.06, sl))
		x += 0.6

# ==========================================================================
# Machiya
# ==========================================================================
func _machiya(xf: Transform3D, w: float, d: float, detailed: bool) -> void:
	_begin(xf, "Machiya")
	var h1 := 3.0
	var h2 := rng.randf_range(2.3, 2.9)
	var wall_h := h1 + h2
	var tint: Color = PLASTER_TINTS[rng.randi() % PLASTER_TINTS.size()]
	var wood := "wood_bengara" if rng.randf() < 0.35 else "wood_dark"
	# main body (plaster), slight inset so the facade sits in front
	_m("plaster").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, 0, -d), Vector3(w * 0.5, wall_h, -0.12), tint)
	# wooden wainscot on the side walls
	for ex: float in [-1.0, 1.0]:
		_m("wood_siding").box_minmax(Transform3D.IDENTITY, Vector3(ex * w * 0.5 - 0.03, 0, -d), Vector3(ex * w * 0.5 + 0.03, 1.0, -0.12))
	# stone plinth
	_m("concrete").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, 0, -0.2), Vector3(w * 0.5, 0.16, 0.06))
	# ground floor facade: posts, beam, lattice, entrance
	var post := 0.14
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, 0, -0.14), Vector3(-w * 0.5 + post, h1, 0.04))
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(w * 0.5 - post, 0, -0.14), Vector3(w * 0.5, h1, 0.04))
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, h1 - 0.25, -0.14), Vector3(w * 0.5, h1 + 0.05, 0.06))
	var door_w := 1.7
	var door_x := rng.randf_range(-w * 0.5 + 1.2, w * 0.5 - 1.2 - door_w * 0.5) if w > 5.0 else 0.0
	var is_shop := rng.randf() < 0.45
	# lattice panels left and right of the door
	var spans := [Vector2(-w * 0.5 + post, door_x - door_w * 0.5), Vector2(door_x + door_w * 0.5, w * 0.5 - post)]
	for sp: Vector2 in spans:
		if sp.y - sp.x < 0.4:
			continue
		_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(sp.x, 0.16, -0.06), Vector3(sp.y, 0.3, 0.06))
		_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(sp.x, 2.15, -0.06), Vector3(sp.y, 2.25, 0.06))
		var lit := _light_color()
		if lit.a == 0.0 and lit.r == 0.0:
			_window(Vector3((sp.x + sp.y) * 0.5, 1.22, -0.08), sp.y - sp.x, 1.85, Color.BLACK, 0.05)
		else:
			_window(Vector3((sp.x + sp.y) * 0.5, 1.22, -0.08), sp.y - sp.x, 1.85, lit, 0.3)
			# warm glow through the shoji onto the street
			var spill := OmniLight3D.new()
			spill.light_color = Lighting.INTERIOR_COLOR
			spill.light_energy = Lighting.SHOJI_SPILL_ENERGY * clampf(lit.get_luminance() * 1.6, 0.4, 1.0)
			spill.omni_range = 3.6
			spill.omni_attenuation = 1.4
			spill.light_volumetric_fog_energy = 0.0
			spill.light_specular = 0.1
			spill.position = Vector3((sp.x + sp.y) * 0.5, 1.2, 0.7)
			_b.add_child(spill)
		# vertical kōshi slats (instanced)
		var sx := sp.x + 0.03
		while sx < sp.y - 0.02:
			_slat(Transform3D(Basis.from_scale(Vector3(1, 1.85, 1)), Vector3(sx, 1.22, 0.02)))
			sx += 0.062
		# transom lattice above
		var tx := sp.x + 0.05
		while tx < sp.y - 0.02:
			_slat(Transform3D(Basis.from_scale(Vector3(1, 0.62, 1)), Vector3(tx, 2.58, 0.0)))
			tx += 0.15
	# entrance
	var dx := door_x
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(dx - door_w * 0.5 - 0.06, 0, -0.1), Vector3(dx - door_w * 0.5, 2.2, 0.06))
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(dx + door_w * 0.5, 0, -0.1), Vector3(dx + door_w * 0.5 + 0.06, 2.2, 0.06))
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(dx - door_w * 0.5 - 0.06, 2.2, -0.1), Vector3(dx + door_w * 0.5 + 0.06, 2.3, 0.06))
	if is_shop:
		# glazed sliding doors, lit interior, noren curtain and a lantern
		var lc := WARM * rng.randf_range(0.8, 1.1)
		_window(Vector3(dx, 1.1, -0.06), door_w, 2.2, lc, 0.6)
		var noren_col := [Color(0.1, 0.13, 0.3), Color(0.45, 0.08, 0.06), Color(0.85, 0.83, 0.78), Color(0.12, 0.25, 0.18)][rng.randi() % 4] as Color
		var nmb := _m("@fabric_dark")
		for i in 3:
			var px := dx - door_w * 0.5 + door_w / 3.0 * (i + 0.5)
			nmb.box(Transform3D(Basis(), Vector3(px, 1.82, 0.12)), Vector3(door_w / 3.0 - 0.03, 0.75, 0.015), noren_col)
		_m(wood).cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(dx - door_w * 0.5 - 0.1, 2.22, 0.12)), 0.02, 0.02, door_w + 0.2, 6)
		var names: Array = SHOP_NAMES[shop_index % SHOP_NAMES.size()]
		shop_index += 1
		Props.label(_b, names[0], Transform3D(Basis(), Vector3(dx, 1.78, 0.135)), 0.32, Color(0.95, 0.93, 0.88) if noren_col.v < 0.5 else Color(0.1, 0.1, 0.15), "mincho")
		lantern_spots.append({"xf": _b.transform * Transform3D(Basis(), Vector3(dx + door_w * 0.5 + 0.45, 2.45, 0.55)), "text": names[1]})
		interior_lights += 1
	else:
		# closed wooden sliding doors with a dim glow through the gap
		_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(dx - door_w * 0.5, 0.05, -0.04), Vector3(dx, 2.2, 0.0))
		_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(dx, 0.05, -0.08), Vector3(dx + door_w * 0.5, 2.2, -0.04))
		var sxx := dx - door_w * 0.5 + 0.05
		while sxx < dx + door_w * 0.5:
			_slat(Transform3D(Basis.from_scale(Vector3(1, 1.4, 1)), Vector3(sxx, 1.35, 0.03)))
			sxx += 0.07
		if rng.randf() < 0.3:
			lantern_spots.append({"xf": _b.transform * Transform3D(Basis(), Vector3(dx - door_w * 0.5 - 0.4, 2.45, 0.5)), "text": ""})
	_hisashi(w, h1 + 0.25)
	# upper floor
	var upper := rng.randf()
	var uy := h1 + 0.3
	if upper < 0.5:
		# mushiko-mado: plaster front with slatted openings
		_m("plaster").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, uy, -0.12), Vector3(w * 0.5, wall_h, 0.02), tint)
		var nwin := maxi(1, int(w / 2.6))
		for i in nwin:
			var cxw := -w * 0.5 + w / nwin * (i + 0.5)
			var ww := minf(1.6, w / nwin - 0.6)
			var wy := uy + h2 * 0.5 - 0.1
			var lc := _light_color()
			_window(Vector3(cxw, wy, 0.025), ww, 0.75, lc, 0.3 if lc.r > 0.0 else 0.05)
			var mx := cxw - ww * 0.5 + 0.06
			while mx < cxw + ww * 0.5 - 0.03:
				_slat(Transform3D(Basis.from_scale(Vector3(2.4, 0.75, 1.5)), Vector3(mx, wy, 0.06)), true)
				mx += 0.16
	else:
		# wooden upper storey with glass windows and a balcony rail
		_m("wood_siding").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, uy, -0.12), Vector3(w * 0.5, wall_h, 0.0))
		var nwin := maxi(1, int(w / 2.2))
		for i in nwin:
			var cxw := -w * 0.5 + w / nwin * (i + 0.5)
			var ww := minf(1.8, w / nwin - 0.4)
			var lc := _light_color()
			var ty := 0.05 if lc.r == 0.0 else (0.3 if rng.randf() < 0.6 else 0.9)
			_window(Vector3(cxw, uy + 1.0, 0.01), ww, 1.2, lc, ty)
			_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(cxw - ww * 0.5 - 0.06, uy + 0.36, -0.02), Vector3(cxw + ww * 0.5 + 0.06, uy + 0.42, 0.06))
		if detailed and rng.randf() < 0.5:
			_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.2, uy + 0.75, 0.3), Vector3(w * 0.5 - 0.2, uy + 0.82, 0.36))
			var bx := -w * 0.5 + 0.2
			while bx < w * 0.5 - 0.2:
				_slat(Transform3D(Basis.from_scale(Vector3(1, 0.8, 1)), Vector3(bx, uy + 0.4, 0.33)))
				bx += 0.12
	var ridge := _gable_roof(w, d, wall_h, 0.75)
	if detailed:
		_door_lo = dx - door_w * 0.5 - 0.1
		_door_hi = dx + door_w * 0.5 + 0.1
		_details(w, d, wall_h, "machiya")
	_end(w, d, ridge)

# ==========================================================================
# Concrete storefront building
# ==========================================================================
func _concrete(xf: Transform3D, w: float, d: float, floors: int, detailed: bool) -> void:
	_begin(xf, "Store")
	var gh := 3.4
	var fh := 2.95
	var top := gh + fh * (floors - 1)
	var tints := [Color(1, 1, 1), Color(0.95, 0.9, 0.82), Color(0.82, 0.84, 0.88), Color(0.9, 0.82, 0.74), Color(0.75, 0.72, 0.68)]
	var tint: Color = tints[rng.randi() % tints.size()]
	var tiled := rng.randf() < 0.4
	var wall := "concrete_tile" if tiled else "concrete"
	_m(wall).box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, 0, -d), Vector3(w * 0.5, top, -0.1), tint)
	# parapet + roof slab + rooftop snow
	_m("concrete").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, top, -d), Vector3(w * 0.5, top + 0.55, -d + 0.15), tint)
	_m("concrete").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, top, -0.25), Vector3(w * 0.5, top + 0.55, -0.1), tint)
	_m("concrete").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, top, -d), Vector3(-w * 0.5 + 0.15, top + 0.55, -0.1), tint)
	_m("concrete").box_minmax(Transform3D.IDENTITY, Vector3(w * 0.5 - 0.15, top, -d), Vector3(w * 0.5, top + 0.55, -0.1), tint)
	_m("snow").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.15, top, -d + 0.15), Vector3(w * 0.5 - 0.15, top + 0.22, -0.25), Color.WHITE, true)
	for ex: float in [-1.0, 1.0]:
		_m("snow").box_minmax(Transform3D.IDENTITY, Vector3(ex * w * 0.5 - 0.09, top + 0.55, -d), Vector3(ex * w * 0.5 + 0.09, top + 0.62, -0.1), Color.WHITE, true)
	_m("snow").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, top + 0.55, -0.27), Vector3(w * 0.5, top + 0.62, -0.08), Color.WHITE, true)
	# ground floor shopfront
	var open := rng.randf() < 0.75
	var sign_col: Color = SIGN_COLORS[rng.randi() % SIGN_COLORS.size()]
	var names: Array = SHOP_NAMES[shop_index % SHOP_NAMES.size()]
	shop_index += 1
	_m("metal_dark").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.25, 0.0, -0.12), Vector3(w * 0.5 - 0.25, 0.12, 0.02))
	if open and detailed:
		var lc: Color = (WARM2 if rng.randf() < 0.6 else Color(0.95, 0.97, 1.0) * 0.55) * rng.randf_range(0.7, 1.0)
		_window(Vector3(0, 1.4, -0.05), w - 0.6, 2.6, lc, 0.6)
		# light spill
		var ol := OmniLight3D.new()
		ol.light_color = lc
		ol.light_energy = Lighting.SHOP_SPILL_ENERGY
		ol.omni_range = 5.5
		ol.omni_attenuation = 1.5
		ol.light_volumetric_fog_energy = 0.0
		ol.light_specular = 0.0     # spill only: no highlight orb on the shop glass
		ol.position = Vector3(0, 2.0, 0.9)
		_b.add_child(ol)
		interior_lights += 1
		# awning
		if rng.randf() < 0.5:
			var awn := Color(0.6, 0.1, 0.08) if rng.randf() < 0.5 else Color(0.12, 0.25, 0.4)
			_m("@vertex_paint|0.6").box(Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, 2.95, 0.55)), Vector3(w - 0.3, 0.04, 1.2), awn)
			_m("snow").box(Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, 3.0, 0.52)), Vector3(w - 0.5, 0.06, 1.0), Color.WHITE, true)
	elif detailed:
		_m("metal_shutter").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.3, 0.1, -0.08), Vector3(w * 0.5 - 0.3, 2.75, -0.02))
		_m("metal_dark").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.25, 2.75, -0.1), Vector3(w * 0.5 - 0.25, 3.0, 0.08))
	else:
		_window(Vector3(0, 1.4, -0.05), w - 0.6, 2.6, _light_color(), 0.6 if rng.randf() < 0.5 else 0.05)
	# illuminated sign band with lettering
	var band_y := 3.05
	var sign_mat_key := "@vertex_paint"
	_m(sign_mat_key).box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.1, band_y, -0.1), Vector3(w * 0.5 - 0.1, band_y + 0.32, 0.12), Color(0.12, 0.12, 0.13))
	if detailed:
		var sign_mb := MB.new()
		sign_mb.box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.2, band_y + 0.03, 0.12), Vector3(w * 0.5 - 0.2, band_y + 0.29, 0.13))
		var smat := Mats.std_emissive("sign_%s" % sign_col.to_html(), sign_col, 1.6 if open else 0.25)
		sign_mb.to_instance(_b, smat, "SignBand", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var txt_col := Color(0.08, 0.06, 0.06) if sign_col.get_luminance() > 0.55 else Color(1, 1, 1)
		Props.label(_b, names[1] if names.size() > 1 else names[0], Transform3D(Basis(), Vector3(0, band_y + 0.16, 0.14)), 0.22, txt_col, "gothic")
		# vertical projecting sign
		if rng.randf() < 0.6:
			var vx := (w * 0.5 - 0.35) * (1.0 if rng.randf() < 0.5 else -1.0)
			var vy := gh + 0.4
			var vs := MB.new()
			var vh := minf(2.6, top - vy - 0.3)
			vs.box(Transform3D(Basis(), Vector3(vx, vy + vh * 0.5, 0.45)), Vector3(0.14, vh, 0.62))
			var vcol: Color = SIGN_COLORS[rng.randi() % SIGN_COLORS.size()]
			vs.to_instance(_b, Mats.std_emissive("vsign_%s" % vcol.to_html(), vcol, 1.8), "VSign", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			var vtext := ""
			for ch in str(names[0]):
				vtext += ch + "\n"
			vtext = vtext.strip_edges()
			var tc := Color(0.05, 0.05, 0.05) if vcol.get_luminance() > 0.5 else Color(1, 1, 1)
			for face: float in [-1.0, 1.0]:
				var lb := Basis(Vector3.UP, face * PI * 0.5)
				var lx := Transform3D(lb, Vector3(vx + face * 0.075, vy + vh * 0.5, 0.45))
				var lab := Props.label(_b, vtext, lx, minf(0.36, vh / maxf(str(names[0]).length(), 1) * 0.75), tc, "gothic")
				lab.line_spacing = 0.0
			_m("metal_dark").box(Transform3D(Basis(), Vector3(vx, vy + vh * 0.5, 0.1)), Vector3(0.06, vh * 0.8, 0.2))
	# upper floors
	for f in range(1, floors):
		var fy := gh + fh * (f - 1)
		var nwin := maxi(1, int(w / 2.6))
		var balcony := detailed and rng.randf() < 0.45
		for i in nwin:
			var cxw := -w * 0.5 + w / nwin * (i + 0.5)
			var ww := minf(1.9, w / nwin - 0.5)
			var lc := _light_color()
			var ty := 0.05 if lc.r == 0.0 else (0.9 if rng.randf() < 0.55 else 0.3)
			_window(Vector3(cxw, fy + 1.45, -0.07), ww, 1.35, lc, ty)
			_reveal(cxw, fy + 1.45, ww, 1.35, tint)
			if detailed and not balcony and rng.randf() < 0.35:
				# outdoor unit on a bracket below the sill, centred under the window
				Props.ac_unit(_m("@vertex_paint|0.6"), Transform3D(Basis(), Vector3(cxw, fy + 0.08, 0.34)))
				_m("metal_dark").box(Transform3D(Basis(), Vector3(cxw, fy + 0.06, 0.17)), Vector3(0.7, 0.03, 0.34))
		if balcony:
			_m("concrete").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.2, fy, -0.1), Vector3(w * 0.5 - 0.2, fy + 0.15, 0.95), tint)
			_m("snow").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.3, fy + 0.15, 0.6), Vector3(w * 0.5 - 0.3, fy + 0.2, 0.93), Color.WHITE, true)
			_m("metal_galv").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.2, fy + 1.0, 0.9), Vector3(w * 0.5 - 0.2, fy + 1.05, 0.95))
			var px := -w * 0.5 + 0.25
			while px < w * 0.5 - 0.2:
				_m("metal_galv").box(Transform3D(Basis(), Vector3(px, fy + 0.6, 0.925)), Vector3(0.025, 0.85, 0.025))
				px += 0.14
			Props.ac_unit(_m("@vertex_paint|0.6"), Transform3D(Basis(), Vector3(w * 0.5 - 0.8, fy + 0.15, 0.7)))
		# floor band
		_m("concrete").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, fy - 0.08, -0.1), Vector3(w * 0.5, fy + 0.04, 0.0), tint * 0.85)
	# rooftop water tank / sign frame
	if rng.randf() < 0.35:
		var tx := rng.randf_range(-w * 0.25, w * 0.25)
		var tz := -d * 0.5
		for lx: float in [-0.5, 0.5]:
			for lz: float in [-0.5, 0.5]:
				_m("metal_dark").box(Transform3D(Basis(), Vector3(tx + lx, top + 0.6, tz + lz)), Vector3(0.08, 1.2, 0.08))
		_m("metal_galv").cylinder(Transform3D(Basis(), Vector3(tx, top + 1.2, tz)), 0.75, 0.75, 1.3, 16)
		_m("snow").cylinder(Transform3D(Basis(), Vector3(tx, top + 2.5, tz)), 0.74, 0.6, 0.1, 16)
	if detailed:
		_door_lo = -0.9
		_door_hi = 0.9
		_details(w, d, top, "concrete")
	_end(w, d, top + 0.6)

# ==========================================================================
## Small street-level details: meters, pipes, plants, bicycles.
## Deep window surround: jambs and lintel stand proud of the wall so the
## glass reads as recessed; a projecting sill catches a strip of snow.
func _reveal(cx: float, cy: float, w: float, h: float, tint: Color) -> void:
	var fr := _m("concrete")
	var t := 0.11
	fr.box_minmax(Transform3D.IDENTITY, Vector3(cx - w * 0.5 - t, cy - h * 0.5, -0.12), Vector3(cx - w * 0.5, cy + h * 0.5 + t, 0.07), tint * 0.95)
	fr.box_minmax(Transform3D.IDENTITY, Vector3(cx + w * 0.5, cy - h * 0.5, -0.12), Vector3(cx + w * 0.5 + t, cy + h * 0.5 + t, 0.07), tint * 0.95)
	fr.box_minmax(Transform3D.IDENTITY, Vector3(cx - w * 0.5 - t, cy + h * 0.5, -0.12), Vector3(cx + w * 0.5 + t, cy + h * 0.5 + t, 0.09), tint * 0.9)
	fr.box_minmax(Transform3D.IDENTITY, Vector3(cx - w * 0.5 - t - 0.04, cy - h * 0.5 - 0.08, -0.12), Vector3(cx + w * 0.5 + t + 0.04, cy - h * 0.5, 0.16), tint * 0.85)
	_m("snow").box_minmax(Transform3D.IDENTITY, Vector3(cx - w * 0.5 - t, cy - h * 0.5, 0.0), Vector3(cx + w * 0.5 + t, cy - h * 0.5 + 0.035, 0.15), Color.WHITE, true)
	# aluminium sash frame inset in the reveal
	_m("metal_galv").box_minmax(Transform3D.IDENTITY, Vector3(cx - w * 0.5, cy - h * 0.5, -0.09), Vector3(cx + w * 0.5, cy - h * 0.5 + 0.04, -0.03))
	_m("metal_galv").box_minmax(Transform3D.IDENTITY, Vector3(cx - 0.02, cy - h * 0.5, -0.09), Vector3(cx + 0.02, cy + h * 0.5, -0.04))

## Height of the walkable surface under a building-local point, so street
## clutter stands on the kerb / sidewalk / pavers instead of sinking into it.
func _ground_local(lp: Vector3) -> float:
	var wp := _b.transform * Vector3(lp.x, 0, lp.z)
	if absf(wp.x) < L.STREET_EDGE + 0.25:
		return Terrain.sidewalk_collision_height(wp.x, wp.z)
	var s_abs := absf(L.rail_s(wp))
	if s_abs > L.ALLEY_Z - L.ALLEY_HALF and s_abs < L.ROW_NEAR + 0.2:
		return 0.035 if s_abs < L.ALLEY_Z + L.ALLEY_HALF else 0.05
	return 0.0

## Street-level clutter flush against the facade: downpipes, meters, potted
## winter shrubs, bonsai shelves, straw-wrapped shrubs, covered bicycles.
## Find a free spot along the facade for a prop footprint made of circles
## (local x offsets, radius). Avoids the entrance, other props and all
## registered street furniture. Returns NAN if nothing fits.
func _spot(w: float, z: float, offsets: Array, r: float, h: float) -> float:
	var half := 0.0
	for o in offsets:
		half = maxf(half, absf(float(o)) + r)
	for attempt in 10:
		var x := rng.randf_range(-w * 0.5 + half + 0.12, w * 0.5 - half - 0.12)
		if x - half < _door_hi + 0.15 and x + half > _door_lo - 0.15:
			continue
		var ok := true
		for o in offsets:
			var wp := _b.transform * Vector3(x + float(o), 0, z)
			if not Occ.is_free(wp, r, 0.0, h, 0.06) or _touches_building_zone(wp, r):
				ok = false
				break
		if ok:
			for o in offsets:
				Occ.add(_b.transform * Vector3(x + float(o), 0, z), r, 0.0, h, _prop_tag)
			return x
	return NAN

var _prop_tag := "prop"

## Wall-mounted fittings near a corner: the street in front of them (and a
## little to either side) must be walkable, otherwise a fence or a
## neighbouring row would cut through them.
func _corner_blocked(lx: float) -> bool:
	for dx: float in [-0.3, 0.0, 0.3]:
		if _in_building_zone(_b.transform * Vector3(lx + dx, 0, 0.35)):
			return true
	return false

## A prop circle must lie entirely on walkable ground (street side of every
## facade line), never in a corner pocket of the neighbouring row.
func _touches_building_zone(wp: Vector3, r: float) -> bool:
	for off in [Vector3.ZERO, Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		if _in_building_zone(wp + (off as Vector3)):
			return true
	return false

## Street-level clutter flush against the facade: downpipes, meters, potted
## winter shrubs, bonsai shelves, straw-wrapped shrubs, covered bicycles.
## Every item claims its footprint so nothing interpenetrates.
func _details(w: float, d: float, h: float, kind := "machiya") -> void:
	var sgn := 1.0 if rng.randf() < 0.5 else -1.0
	if kind == "machiya":
		# downpipe from the pent-roof gutter and meters on the corner post,
		# each only where nothing (pole, vending machine...) stands in front
		for side: float in [sgn, -sgn]:
			var px := (w * 0.5 - 0.15) * side
			var pw := _b.transform * Vector3(px, 0, 0.14)
			if Occ.is_free(pw, 0.1, 0.0, 2.9, 0.04) and not _corner_blocked(px):
				_m("metal_galv").cylinder(Transform3D(Basis(), Vector3(px, 0.0, 0.12)), 0.045, 0.045, 2.85, 8, Color.WHITE, true, false)
				_m("metal_galv").box(Transform3D(Basis(), Vector3(px, 0.08, 0.2)), Vector3(0.1, 0.06, 0.2))
				Occ.add(pw, 0.1, 0.0, 2.9, "downpipe")
				var mx := -(w * 0.5 - 0.2) * side
				var mw := _b.transform * Vector3(mx, 0, 0.14)
				if Occ.is_free(mw, 0.16, 0.0, 1.8, 0.04) and not _corner_blocked(mx):
					_m("@vertex_paint|0.6").box(Transform3D(Basis(), Vector3(mx, 1.6, 0.13)), Vector3(0.22, 0.32, 0.12), Color(0.85, 0.85, 0.82))
					_m("@vertex_paint|0.6").box(Transform3D(Basis(), Vector3(mx, 0.75, 0.14)), Vector3(0.24, 0.3, 0.14), Color(0.75, 0.75, 0.7))
					Occ.add(mw, 0.16, 0.0, 1.8, "meter")
				break
	var r := rng.randf()
	if r < 0.35:
		_prop_tag = "pot"
		for i in rng.randi_range(2, 3):
			var x := _spot(w, 0.36, [0.0], 0.34, 1.0)
			if is_nan(x):
				break
			var lp := Vector3(x, 0.0, 0.36)
			lp.y = _ground_local(lp)
			Props.potted_plant(_m("@vertex_paint|0.5"), _m("@vertex_paint|0.35"), lp, rng)
	elif r < 0.55:
		_prop_tag = "bonsai"
		var x := _spot(w, 0.32, [-0.42, 0.42], 0.3, 1.0)
		if not is_nan(x):
			_bonsai_shelf(Vector3(x, 0, 0.32))
	elif r < 0.7:
		_prop_tag = "straw"
		var x := _spot(w, 0.45, [0.0], 0.36, 1.3)
		if not is_nan(x):
			_straw_shrub(Vector3(x, 0, 0.45))
	if rng.randf() < 0.35:
		_prop_tag = "bike"
		var x := _spot(w, 0.58, [-0.45, 0.0, 0.45], 0.32, 1.2)
		if not is_nan(x):
			_bicycle(Vector3(x, 0, 0.58), rng.randf() < 0.55)

func _bicycle(lp: Vector3, covered: bool) -> void:
	lp.y = _ground_local(lp)
	var bx := lp.x
	var y0 := lp.y
	var z := lp.z
	var bike := _m("metal_dark")
	for wx: float in [-0.5, 0.5]:
		var ring := PackedVector3Array()
		var rr := PackedFloat32Array()
		for k in 17:
			var a := TAU * k / 16.0
			ring.append(Vector3(bx + wx + cos(a) * 0.33, y0 + 0.34 + sin(a) * 0.33, z))
			rr.append(0.018)
		bike.tube(ring, rr, 4)
	if covered:
		# fitted rain/snow cover: draped body + rounded top
		var cc: Color = [Color(0.15, 0.22, 0.4), Color(0.25, 0.27, 0.3), Color(0.35, 0.12, 0.1)][rng.randi() % 3]
		var cov := _m("@vertex_paint|0.45")
		cov.box(Transform3D(Basis(), Vector3(bx, y0 + 0.62, z)), Vector3(1.55, 0.6, 0.42), cc)
		cov.cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(bx - 0.78, y0 + 0.92, z)), 0.21, 0.21, 1.56, 12, cc, true, true)
		cov.box(Transform3D(Basis(), Vector3(bx + 0.42, y0 + 1.08, z)), Vector3(0.55, 0.2, 0.5), cc * 0.9)
	else:
		bike.cylinder_between(Vector3(bx - 0.5, y0 + 0.34, z), Vector3(bx, y0 + 0.6, z), 0.02, 0.02, 4)
		bike.cylinder_between(Vector3(bx, y0 + 0.6, z), Vector3(bx + 0.5, y0 + 0.34, z), 0.02, 0.02, 4)
		bike.cylinder_between(Vector3(bx, y0 + 0.6, z), Vector3(bx + 0.35, y0 + 0.95, z), 0.02, 0.02, 4)
		bike.cylinder_between(Vector3(bx - 0.1, y0 + 0.6, z), Vector3(bx - 0.15, y0 + 0.9, z), 0.02, 0.02, 4)
		bike.box(Transform3D(Basis(), Vector3(bx - 0.15, y0 + 0.92, z)), Vector3(0.22, 0.05, 0.1))
		bike.box(Transform3D(Basis(), Vector3(bx + 0.42, y0 + 0.85, z)), Vector3(0.3, 0.2, 0.25))

func _bonsai_shelf(lp: Vector3) -> void:
	lp.y = _ground_local(lp)
	var wood := _m("wood_dark")
	wood.box(Transform3D(Basis(), lp + Vector3(0, 0.55, 0)), Vector3(1.3, 0.05, 0.32))
	for lx: float in [-0.55, 0.55]:
		wood.box(Transform3D(Basis(), lp + Vector3(lx, 0.27, 0)), Vector3(0.06, 0.55, 0.28))
	var pots := _m("@vertex_paint|0.5")
	var leaves := _m("@vertex_paint|0.3")
	var bark := _m("bark")
	for k in 3:
		var c := lp + Vector3(-0.4 + k * 0.4, 0.58, 0)
		pots.box(Transform3D(Basis(), c + Vector3(0, 0.04, 0)), Vector3(0.26, 0.08, 0.18), Color(0.3, 0.17, 0.12))
		var tp := PackedVector3Array([c + Vector3(0, 0.08, 0), c + Vector3(0.04, 0.17, 0.02), c + Vector3(-0.03, 0.26, -0.01), c + Vector3(0.05, 0.34, 0.0)])
		bark.tube(tp, PackedFloat32Array([0.025, 0.02, 0.015, 0.01]), 5)
		for pad in 3:
			var pc := c + Vector3(rng.randf_range(-0.1, 0.1), 0.24 + pad * 0.06, rng.randf_range(-0.05, 0.05))
			var prof := PackedVector2Array()
			for i in 7:
				var t := float(i) / 6.0
				prof.append(Vector2(sin(t * PI) * 0.08, -cos(t * PI) * 0.03))
			leaves.lathe(Transform3D(Basis(), pc), prof, 9, Color(0.12, 0.25, 0.12))

func _straw_shrub(lp: Vector3) -> void:
	# fuyugakoi: shrub wrapped in a straw cone for winter, tied with rope bands
	lp.y = _ground_local(lp)
	var straw := _m("@straw|0.4")
	var prof := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.32, 0.0), Vector2(0.34, 0.15), Vector2(0.26, 0.6), Vector2(0.12, 1.0), Vector2(0.03, 1.25), Vector2(0.0, 1.3)])
	straw.lathe(Transform3D(Basis(), lp), prof, 14, Color(1, 1, 1))
	# rope bands and the topknot
	var rope := _m("@vertex_paint|0.5")
	for by: float in [0.3, 0.68]:
		var rr := lerpf(0.33, 0.12, by / 1.0) + 0.012
		rope.cylinder(Transform3D(Basis(), lp + Vector3(0, by, 0)), rr, rr - 0.01, 0.035, 14, Color(0.22, 0.15, 0.09), false, false)
	rope.cylinder(Transform3D(Basis(), lp + Vector3(0, 1.22, 0)), 0.05, 0.02, 0.2, 8, Color(0.55, 0.42, 0.22))

# ==========================================================================
func _lattice_multimesh() -> void:
	# one slat mesh, instanced thousands of times across every facade
	for pair in [[slat_xforms, "wood_lattice", Vector3(0.03, 1.0, 0.045), "LatticeSlatsMM"],
			[plaster_slat_xforms, "plaster", Vector3(0.04, 1.0, 0.05), "MushikoSlatsMM"]]:
		var xfs: Array[Transform3D] = pair[0]
		if xfs.is_empty():
			continue
		var smb := MB.new()
		smb.box(Transform3D.IDENTITY, pair[2])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = smb.commit(Mats.surface(pair[1], {"snow_amount": 0.0}))
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = pair[3]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		town.add_child(mmi)
