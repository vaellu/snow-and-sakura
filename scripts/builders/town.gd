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
## Set by world before build: the hero izakaya's transform and size.
var hero_xf := Transform3D.IDENTITY
var hero_w := 0.0
var hero_d := 0.0
var fence_runs := 0
var gap_fills := 0
var blocker_count := 0
var gap_spots: Array[Dictionary] = []

# per-building state
var _b: Node3D
var _wall_mat := "plaster"
var _door_lo := 0.0
var _door_hi := 0.0
var _mbs: Dictionary = {}
var _win: MB
var _tiles: Array[Transform3D] = []   # building-local kawara eave tile ends
static var _tile_mesh: ArrayMesh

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
	if hero_w > 0.0:
		_hero_annex()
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
## Along-row intervals occupied by reserved buildings that sit on this
## facade line (so neighbours can be snapped flush against them).
func _reserved_intervals(frame: Transform3D) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var inv := frame.affine_inverse()
	for fp in reserved:
		var lo := INF
		var hi := -INF
		var on_line := false
		for p in fp:
			var lp := inv * Vector3(p.x, 0, p.y)
			lo = minf(lo, lp.x)
			hi = maxf(hi, lp.x)
			if absf(lp.z) < 0.6:
				on_line = true
		if on_line:
			out.append(Vector2(lo, hi))
	return out

func _place_row(frame: Transform3D, shop_chance: float, wide: bool) -> void:
	var u := -64.0
	var covered: Array[Vector2] = []
	var held := _reserved_intervals(frame)
	for r in held:
		covered.append(r)
	while u < 64.0:
		var shop := rng.randf() < shop_chance
		var w: float
		if wide:
			w = rng.randf_range(6.5, 10.0) if shop else rng.randf_range(5.5, 7.5)
		else:
			w = rng.randf_range(5.2, 7.6) if not shop else rng.randf_range(6.5, 9.0)
		var d := rng.randf_range(8.5, 10.5) if wide else rng.randf_range(8.0, 9.0)
		# a reserved building ahead: end this lot flush against it, or jump to
		# its far wall so the next lot starts flush on the other side
		var jumped := false
		for r in held:
			if u < r.y and u + w > r.x:
				if r.x - u >= 4.6:
					w = r.x - u
				else:
					u = r.y
					jumped = true
				break
		if jumped:
			continue
		var xf := frame * Transform3D(Basis(), Vector3(u + w * 0.5, 0, 0))
		if _fits(xf, w, d, -0.03):
			if shop:
				_concrete(xf, w, d, rng.randi_range(2, 4) if wide else rng.randi_range(2, 3), true)
			else:
				_machiya(xf, w, d, true)
			covered.append(Vector2(u, u + w))
			# continuous machinami: every lot shares a party wall with the next
			u += w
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
	var infill := MB.new()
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
			var v := -0.02 if narrow else -0.08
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
						if narrow:
							# a sliver between two houses: close it with a flush plaster
							# infill wall (reads as a shared party wall), not a fence
							_infill(frame, run_start, run_end, v, infill, caps, body)
							gap_fills += 1
							gap_spots.append({"pos": frame * Vector3((run_start + run_end) * 0.5, 0, 0), "normal": frame.basis.z})
						else:
							_kurobei(frame, run_start, run_end, v, boards, caps, base, body)
							fence_runs += 1
					run_start = INF
				t += 0.1
	boards.to_instance(town, Mats.surface("wood_siding", {"albedo": Color(0.06, 0.055, 0.05), "albedo_b": Color(0.03, 0.03, 0.03), "pattern": 1, "pattern_size": 0.18}), "KurobeiBoards")
	caps.to_instance(town, Mats.surface("roof_kawara"), "KurobeiCaps")
	base.to_instance(town, Mats.surface("concrete"), "KurobeiBase")
	clutter.to_instance(town, Mats.surface("vertex_paint", {"snow_threshold": 0.6}), "GapClutter")
	infill.to_instance(town, Mats.surface("plaster"), "PartyWallInfill")

func _infill(frame: Transform3D, a: float, b: float, v: float, mb: MB, caps: MB, body: StaticBody3D) -> void:
	var h := 3.1
	var flen := b - a + 0.08
	var xf := frame * Transform3D(Basis(), Vector3((a + b) * 0.5, 0, v - 0.2))
	mb.box(xf * Transform3D(Basis(), Vector3(0, h * 0.5, 0)), Vector3(flen, h, 0.4))
	caps.box(xf * Transform3D(Basis(), Vector3(0, h + 0.05, 0.02)), Vector3(flen + 0.04, 0.1, 0.5))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(flen, h, 0.4)
	cs.shape = bs
	cs.transform = xf * Transform3D(Basis(), Vector3(0, h * 0.5, 0))
	body.add_child(cs)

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
	MB.layer_xform = xf
	_b = Node3D.new()
	_b.name = "%s_%d" % [kind, building_count]
	_b.transform = xf
	town.add_child(_b)
	_mbs = {}
	_tiles = []
	_win = Props.new_window_mb()
	building_count += 1

func _m(mat: String) -> MB:
	if not _mbs.has(mat):
		_mbs[mat] = MB.new()
	return _mbs[mat]

func _end(w: float, d: float, h: float, collide := true) -> void:
	MB.layer_xform = Transform3D.IDENTITY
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
	if not _tiles.is_empty():
		var tmm := MultiMesh.new()
		tmm.transform_format = MultiMesh.TRANSFORM_3D
		tmm.mesh = _kawara_tile_mesh()
		tmm.instance_count = _tiles.size()
		for i in _tiles.size():
			tmm.set_instance_transform(i, _tiles[i])
		var tmi := MultiMeshInstance3D.new()
		tmi.name = "KawaraEaveTiles"
		tmi.multimesh = tmm
		tmi.material_override = Mats.surface("roof_kawara", {"pattern": 0})
		tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tmi.visibility_range_end = 75.0
		tmi.visibility_range_end_margin = 8.0
		tmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		_b.add_child(tmi)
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
## One kawara eave unit, local frame: x along the eave, y = roof normal,
## z = down-slope (outwards), origin on the slab top at the eave edge.
## A concave pan (hira-gawara) with its decorated front lip, the convex cover
## roll (maru-gawara) over the joint and its round end disc (tomoe).
static func _kawara_tile_mesh() -> ArrayMesh:
	if _tile_mesh:
		return _tile_mesh
	var mb := MB.new()
	mb.zbias = false
	var c := Color(1, 1, 1)
	mb.box_minmax(Transform3D.IDENTITY, Vector3(-0.125, 0.004, -0.36), Vector3(0.125, 0.024, 0.0), c)
	mb.box_minmax(Transform3D.IDENTITY, Vector3(-0.125, -0.03, 0.0), Vector3(0.125, 0.035, 0.022), c * 0.92)
	var along := Basis(Vector3.RIGHT, PI * 0.5)    # cylinder axis +Y -> +Z
	mb.cylinder(Transform3D(along, Vector3(0.135, 0.03, -0.36)), 0.056, 0.056, 0.36, 8, c, false, false)
	mb.cylinder(Transform3D(along, Vector3(0.135, 0.03, 0.0)), 0.07, 0.07, 0.026, 12, c * 0.95, true, false)
	mb.cylinder(Transform3D(along, Vector3(0.135, 0.03, 0.026)), 0.03, 0.022, 0.012, 8, c * 0.85, true, false)
	_tile_mesh = mb.commit()
	return _tile_mesh

## Row of eave tile ends along a slab edge. `slab` is the slab's building-local
## transform, `top` its half thickness, `edge` the local z of the eave edge.
func _eave_tiles(slab: Transform3D, top: float, edge: float, x0: float, x1: float) -> void:
	var flip := edge < 0.0
	var tb := slab.basis * (Basis(Vector3.UP, PI) if flip else Basis())
	var pitch := 0.27
	var n := maxi(1, int((x1 - x0) / pitch))
	var start := (x0 + x1) * 0.5 - (n - 1) * pitch * 0.5
	for k in n:
		var x := start + k * pitch
		_tiles.append(Transform3D(tb, slab * Vector3(x, top, edge)))

## Japanese-style UHF Yagi aerial on a guyed mast (base = mast foot).
func _antenna(base: Vector3, yaw: float) -> void:
	var m := _m("metal_galv")
	var mast_h := 2.1
	m.cylinder(Transform3D(Basis(), base), 0.022, 0.02, mast_h, 6)
	m.cylinder(Transform3D(Basis(), base - Vector3(0, 0.02, 0)), 0.09, 0.09, 0.03, 8)
	var yb := Basis(Vector3.UP, yaw)
	var dir := yb * Vector3(1, 0, 0)
	var side := yb * Vector3(0, 0, 1)
	for level: float in [mast_h - 0.08, mast_h - 0.55]:
		var c := base + Vector3(0, level, 0)
		var boom := 1.3 if level > mast_h - 0.3 else 0.9
		m.cylinder_between(c - dir * 0.25, c + dir * boom, 0.012, 0.012, 4)
		var n_el := 9 if boom > 1.0 else 6
		for e in n_el:
			var t := float(e) / float(n_el - 1)
			var p := c - dir * 0.2 + dir * (boom + 0.15) * t
			var half := lerpf(0.26, 0.14, t)
			m.cylinder_between(p - side * half, p + side * half, 0.0045, 0.0045, 3)
	# reflector screen behind the boom
	var rc := base + Vector3(0, mast_h - 0.08, 0) - dir * 0.28
	for e in 4:
		var oy := -0.15 + e * 0.1
		m.cylinder_between(rc + Vector3(0, oy, 0) - side * 0.22, rc + Vector3(0, oy, 0) + side * 0.22, 0.004, 0.004, 3)
	# three guy wires to the roof
	for g in 3:
		var a := yaw + TAU * g / 3.0 + 0.5
		var foot := base + Vector3(cos(a) * 0.9, -0.15, sin(a) * 0.9)
		_m("metal_dark").cylinder_between(base + Vector3(0, mast_h * 0.7, 0), foot, 0.003, 0.003, 3)

## Snow lying on a roof slab: a height-field in the slab's frame (y = slab
## normal) between x0..x1 / z0..z1, `t` thick at most, wind-rippled, easing
## to a 4 mm film at its borders so it never ends in a hard box edge.
func _roof_snow(slab: Transform3D, top: float, x0: float, x1: float, z0: float, z1: float, t: float) -> void:
	var seed_off := float(building_count) * 7.31
	var fn := func(x: float, z: float) -> float:
		var e := minf(minf(x - x0, x1 - x), minf(z - z0, z1 - z))
		var edge := smoothstep(0.0, 0.4, e)
		var ripple := Terrain.n2(x * 9.0 + seed_off * 10.0, z * 22.0) * 0.45 + Terrain.n2(x * 30.0, z * 40.0 + seed_off * 10.0) * 0.2
		return top + 0.004 + t * edge * clampf(0.75 + ripple, 0.35, 1.2)
	var nx := maxi(6, int((x1 - x0) / 0.35))
	var nz := maxi(4, int((z1 - z0) / 0.3))
	_m("snow").grid(slab, x0, z0, x1, z1, nx, nz, fn, Color.WHITE)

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
		var slab := Transform3D(b, Vector3(0, cy, cz))
		roof.box(slab, Vector3(w + 0.5, 0.12, slope_len + 0.02))
		# accumulated snow: a soft drift surface, thickest mid-slope, thinning
		# to nothing at its edges and stopping short of the tiled eave
		var hl := (slope_len + 0.02) * 0.5
		var za := -hl if side > 0.0 else -hl + 0.2
		var zb := hl - 0.2 if side > 0.0 else hl
		_roof_snow(slab, 0.06, -w * 0.5 - 0.16, w * 0.5 + 0.16, za, zb, 0.15)
		# real tile ends along the eave
		_eave_tiles(slab, 0.06, side * (slope_len + 0.02) * 0.5, -w * 0.5 - 0.12, w * 0.5 + 0.12)
		# verge rolls (sode-gawara) finishing both gable edges
		for ex: float in [-1.0, 1.0]:
			roof.cylinder(slab * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(ex * (w * 0.5 + 0.19), 0.075, -(slope_len + 0.02) * 0.5)), 0.068, 0.068, slope_len + 0.02, 8, Color.WHITE, true, true)
		# eave fascia + gutter
		var ez := -d * 0.5 + side * half
		_m("wood_dark").box(Transform3D(Basis(), Vector3(0, base_y - 0.02, ez)), Vector3(w + 0.5, 0.16, 0.06))
		_m("metal_galv").cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-w * 0.5 - 0.25, base_y - 0.1, ez + side * 0.08)), 0.06, 0.06, w + 0.5, 8, Color.WHITE, true, true)
	# ridge: stacked noshi-gawara courses under a round kanmuri cap
	for k in 3:
		roof.box(Transform3D(Basis(), Vector3(0, ridge_y + 0.035 + k * 0.065, -d * 0.5)), Vector3(w + 0.5 - k * 0.03, 0.06, 0.44 - k * 0.07), Color(1, 1, 1) * (1.0 - k * 0.04))
	var cap_y := ridge_y + 0.035 + 2.0 * 0.065 + 0.03 + 0.06
	roof.cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-(w + 0.44) * 0.5, cap_y, -d * 0.5)), 0.088, 0.088, w + 0.44, 10, Color.WHITE, true, true)
	snow.box(Transform3D(Basis(), Vector3(0, cap_y + 0.09, -d * 0.5)), Vector3(w + 0.25, 0.07, 0.2), Color.WHITE, true)
	# onigawara: arched ridge-end tiles with a raised crest disc
	var oni := PackedVector2Array([Vector2(-0.3, 0.0), Vector2(0.3, 0.0), Vector2(0.31, 0.14), Vector2(0.26, 0.32),
		Vector2(0.15, 0.46), Vector2(0.0, 0.52), Vector2(-0.15, 0.46), Vector2(-0.26, 0.32), Vector2(-0.31, 0.14)])
	for ex: float in [-1.0, 1.0]:
		var xa := ex * (w * 0.5 + 0.22)
		var xb := ex * (w * 0.5 + 0.3)
		roof.extrude(Transform3D(Basis(), Vector3(0, ridge_y - 0.02, -d * 0.5)), oni, minf(xa, xb), maxf(xa, xb), Color(0.9, 0.9, 0.92), true)
		roof.cylinder(Transform3D(Basis(Vector3.FORWARD, ex * PI * 0.5), Vector3(xb, ridge_y + 0.26, -d * 0.5)), 0.085, 0.07, 0.03, 12, Color(0.8, 0.8, 0.82), true, false)
	# gable triangles
	var gable := _m(_wall_mat)
	for ex: float in [-1.0, 1.0]:
		var gx := ex * w * 0.5
		gable.tri(Vector3(gx, wall_h, 0), Vector3(gx, wall_h, -d), Vector3(gx, ridge_y, -d * 0.5), Vector3(ex, 0, 0),
			Vector2(0, 0), Vector2(d, 0), Vector2(d * 0.5, rise), PLASTER_TINTS[building_count % PLASTER_TINTS.size()])
	return ridge_y

## Short pent roof (hisashi) over the ground floor front. Where a street
## pole (or anything registered in the occupancy map) stands inside its
## projection, the roof is notched around it instead of being pierced.
func _hisashi(w: float, y: float, depth := 0.95) -> void:
	var lo := -w * 0.5 - 0.05
	var hi := w * 0.5 + 0.05
	var spans: Array[Vector2] = []
	var start := lo
	var x := lo
	var step := 0.1
	var in_free := true
	while x <= hi + 0.001:
		var wp := _b.transform * Vector3(x, 0, depth * 0.5)
		var free := Occ.is_free_of(wp, depth * 0.5 + 0.06, y - 0.6, y + 0.3, ["pole", "mast"])
		if in_free and not free:
			if x - 0.12 - start > 0.4:
				spans.append(Vector2(start, x - 0.12))
			in_free = false
		elif not in_free and free:
			start = x + 0.12
			in_free = true
		x += step
	if in_free and hi - start > 0.4:
		spans.append(Vector2(start, hi))
	for sp in spans:
		_hisashi_span(sp.x, sp.y, y, depth, absf(sp.x - lo) < 0.01 and absf(sp.y - hi) < 0.01)

func _hisashi_span(x0: float, x1: float, y: float, depth: float, whole: bool) -> void:
	var pitch := 0.32
	var sl := depth / cos(pitch)
	var b := Basis(Vector3.RIGHT, pitch)
	var cx := (x0 + x1) * 0.5
	var sw := x1 - x0
	var c := Vector3(cx, y - depth * tan(pitch) * 0.5 + 0.05, depth * 0.5)
	_m("roof_kawara").box(Transform3D(b, c), Vector3(sw, 0.09, sl))
	_roof_snow(Transform3D(b, c), 0.045, -sw * 0.5 + 0.07, sw * 0.5 - 0.07, -sl * 0.5, sl * 0.5 - 0.15, 0.1)
	# tile ends along the front edge (kept inside this house's width, so the
	# rows of neighbouring houses at the same height never overlap)
	var t0 := -sw * 0.5 + (0.08 if whole else 0.05)
	var t1 := sw * 0.5 - (0.08 if whole else 0.05)
	_eave_tiles(Transform3D(b, c), 0.045, sl * 0.5, t0, t1)
	_m("wood_dark").box(Transform3D(Basis(), Vector3(cx, y - depth * tan(pitch) - 0.02, depth)), Vector3(sw, 0.12, 0.05))
	# rafters/brackets
	var rx := x0 + 0.15
	while rx < x1 - 0.05:
		_m("wood_dark").box(Transform3D(b, c + Vector3(rx - cx, -0.07, 0)), Vector3(0.06, 0.06, sl))
		rx += 0.6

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
	# wall finish variety: lime plaster, clay with straw, half-timbering
	_wall_mat = ["plaster", "shikkui_warm", "tsuchikabe", "half_timber", "half_timber_ochre"][rng.randi() % 5]
	if _wall_mat == "tsuchikabe" or _wall_mat == "half_timber_ochre":
		tint = Color.WHITE
	_m(_wall_mat).box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, 0, -d), Vector3(w * 0.5, wall_h, -0.12), tint)
	# wooden wainscot on the side walls
	var base_mat: String = ["wood_siding", "yakisugi", "namako", "wood_siding"][rng.randi() % 4]
	var base_h := 1.25 if base_mat == "namako" else 1.0
	for ex: float in [-1.0, 1.0]:
		_m(base_mat).box_minmax(Transform3D.IDENTITY, Vector3(ex * w * 0.5 - 0.03, 0, -d), Vector3(ex * w * 0.5 + 0.03, base_h, -0.12))
	# stone plinth
	# (inset 6 mm at the ends and 5 mm proud of the jambs so no faces coincide)
	_m("concrete").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.006, 0, -0.2), Vector3(w * 0.5 - 0.006, 0.16, 0.065))
	# ground floor facade: posts, beam, lattice, entrance
	var post := 0.14
	# corner posts of neighbouring houses meet flush: stagger their faces
	var pz := 0.04 + 0.004 * float(_b.get_index() % 3)
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, 0, -0.14), Vector3(-w * 0.5 + post, h1, pz))
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(w * 0.5 - post, 0, -0.14), Vector3(w * 0.5, h1, pz))
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, h1 - 0.25, -0.135), Vector3(w * 0.5, h1 + 0.05, 0.057))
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
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(dx - door_w * 0.5 - 0.07, 2.2, -0.1), Vector3(dx + door_w * 0.5 + 0.07, 2.3, 0.07))
	# granite threshold stone and a timber sill rail in the doorway
	var thr_y := _ground_local(Vector3(dx, 0, 0.3))
	_m("concrete").box_minmax(Transform3D.IDENTITY, Vector3(dx - door_w * 0.5 - 0.05, thr_y - 0.02, 0.07), Vector3(dx + door_w * 0.5 + 0.05, thr_y + 0.045, 0.42), Color(0.72, 0.72, 0.74))
	_m(wood).box_minmax(Transform3D.IDENTITY, Vector3(dx - door_w * 0.5, 0.0, -0.12), Vector3(dx + door_w * 0.5, 0.05, 0.07))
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
		_m(_wall_mat).box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5, uy, -0.12), Vector3(w * 0.5, wall_h, 0.02), tint)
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
	# TV aerials on roughly every third house, strapped to the gable end
	if (building_count * 37 + 11) % 7 < 3:
		var ax := (w * 0.5 - 0.35) * (1.0 if building_count % 2 == 0 else -1.0)
		_antenna(Vector3(ax, ridge + 0.02, -d * 0.5 - 0.3), 0.3 + float(building_count % 5) * 0.25)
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
	# facade finish variety: cast concrete, sprayed mortar, glazed mosaic tile
	var wall: String = ["concrete", "mortar", "mosaic_brown", "mosaic_beige", "mosaic_green", "concrete_tile", "mortar"][rng.randi() % 7]
	if wall.begins_with("mosaic"):
		tint = Color.WHITE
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
		# closed for the night, but still a shopfront: dim display window with
		# its shelves visible, the shutter rolled up into its box, a door frame
		var dim := Color(1.0, 0.9, 0.75) * rng.randf_range(0.16, 0.26)
		_window(Vector3(0, 1.4, -0.05), w - 0.6, 2.6, dim, 0.6)
		_m("metal_dark").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.25, 2.72, -0.1), Vector3(w * 0.5 - 0.25, 2.98, 0.1))
		_m("metal_shutter").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.3, 2.55, -0.06), Vector3(w * 0.5 - 0.3, 2.72, -0.03))
		for gx: float in [-w * 0.5 + 0.3, w * 0.5 - 0.3]:
			_m("metal_dark").box_minmax(Transform3D.IDENTITY, Vector3(gx - 0.035, 0.1, -0.09), Vector3(gx + 0.035, 2.72, 0.0))
	else:
		# every ground floor reads as a shop: lit, or dimmed after hours, but
		# never a black slab (the old dark-glass / unlit variants looked shut)
		var glc := _light_color()
		var after_hours := rng.randf() >= 0.5
		if glc.r + glc.g + glc.b < 0.3 or after_hours:
			glc = Color(1.0, 0.9, 0.75) * rng.randf_range(0.16, 0.28)
		_window(Vector3(0, 1.4, -0.05), w - 0.6, 2.6, glc, 0.6)
		_m("metal_dark").box_minmax(Transform3D.IDENTITY, Vector3(-w * 0.5 + 0.25, 2.72, -0.1), Vector3(w * 0.5 - 0.25, 2.98, 0.1))
		for gx: float in [-w * 0.5 + 0.3, w * 0.5 - 0.3]:
			_m("metal_dark").box_minmax(Transform3D.IDENTITY, Vector3(gx - 0.035, 0.1, -0.09), Vector3(gx + 0.035, 2.72, 0.0))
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
		# a balcony projects 0.95 m: skip its geometry where a street pole (or
		# anything else registered) stands in that space. The random draw is
		# kept as it was so the rest of the town stays identical.
		var balcony_clear := balcony
		if balcony:
			var bx := -w * 0.5 + 0.4
			while bx <= w * 0.5 - 0.4:
				if not Occ.is_free(_b.transform * Vector3(bx, 0, 0.45), 0.5, fy - 0.1, fy + 1.15, 0.02):
					balcony_clear = false
					break
				bx += 0.4
		if balcony_clear:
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
	# rooftop plant: condenser units on plinths and an aerial (hash-chosen so
	# the town's random layout sequence is untouched)
	var hsh := (building_count * 53 + 7) % 11
	for k in 1 + hsh % 3:
		var ux := -w * 0.5 + 1.0 + float(k) * 1.15
		if ux > w * 0.5 - 0.8:
			break
		var uz := -d + 1.2 + float((hsh + k) % 3) * 0.4
		_m("concrete").box_minmax(Transform3D.IDENTITY, Vector3(ux - 0.5, top, uz - 0.3), Vector3(ux + 0.5, top + 0.12, uz + 0.3), tint * 0.9)
		Props.ac_unit(_m("@vertex_paint|0.6"), Transform3D(Basis(Vector3.UP, PI), Vector3(ux, top + 0.12, uz)))
		_m("snow").box_minmax(Transform3D.IDENTITY, Vector3(ux - 0.4, top + 0.72, uz - 0.06), Vector3(ux + 0.4, top + 0.78, uz + 0.24), Color.WHITE, true)
	if hsh < 7:
		_antenna(Vector3(w * 0.5 - 0.9, top + 0.22, -d + 0.9), float(hsh) * 0.4)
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
	var cw := _b.transform * Vector3(lx, 0, 0.2)
	if absf(cw.x) < L.STREET_EDGE + 1.5 and absf(L.rail_s(cw)) < L.ROW_NEAR + 1.5:
		return true      # street corners: kurobei and two facade lines meet here
	for dx: float in [-0.6, -0.3, 0.0, 0.3, 0.6]:
		for dz: float in [0.12, 0.35]:
			if _in_building_zone(_b.transform * Vector3(lx + dx, 0, dz)):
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
			if Occ.is_free(pw, 0.1, 0.0, 2.9, 0.04) and not _corner_blocked(px) and not _touches_building_zone(pw + _b.transform.basis.z * 0.1, 0.16):
				_m("metal_galv").cylinder(Transform3D(Basis(), Vector3(px, 0.0, 0.12)), 0.045, 0.045, 2.85, 8, Color.WHITE, true, false)
				_m("metal_galv").box(Transform3D(Basis(), Vector3(px, 0.08, 0.2)), Vector3(0.1, 0.06, 0.2))
				# wall clamps with their stand-off straps, and the hopper head
				for cy: float in [0.55, 1.35, 2.15]:
					_m("metal_galv").cylinder(Transform3D(Basis(), Vector3(px, cy, 0.12)), 0.054, 0.054, 0.035, 8, Color(0.9, 0.9, 0.9), true, true)
					_m("metal_dark").box_minmax(Transform3D.IDENTITY, Vector3(px - 0.012, cy + 0.005, 0.0), Vector3(px + 0.012, cy + 0.03, 0.075))
				_m("metal_galv").box_minmax(Transform3D.IDENTITY, Vector3(px - 0.09, 2.78, 0.06), Vector3(px + 0.09, 2.95, 0.22))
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

# ==========================================================================
## The izakaya is aligned to the alley, the road houses to the road, which
## leaves a wedge at the corner. Instead of a fence, a low wooden lean-to
## storehouse (with the vending machines in front) fills it exactly: its
## street wall continues the road facade, its side shares the izakaya wall.
func _hero_annex() -> void:
	var a := hero_xf * Vector3(-hero_w * 0.5, 0, 0)            # front-west corner
	var b := hero_xf * Vector3(-hero_w * 0.5, 0, -hero_d)      # back-west corner
	var sgn := signf(a.x)
	var x0 := sgn * (L.STREET_EDGE + 0.2)
	var dir := hero_xf.basis.x
	var c := a + dir * ((x0 - a.x) / dir.x)                   # road line meets the alley facade
	# which road-row lot is the nearest neighbour beyond the izakaya?
	var road_row: Dictionary = {}
	for r: Dictionary in rows:
		var f: Transform3D = r["frame"]
		if absf(f.origin.x - x0) < 0.01:
			road_row = r
	var zs := signf(b.z - a.z)                                 # direction away from the alley
	var z_end := b.z
	if not road_row.is_empty():
		var best := INF
		var f: Transform3D = road_row["frame"]
		for iv: Vector2 in road_row["covered"]:
			for e in [iv.x, iv.y]:
				var wz := (f * Vector3(float(e), 0, 0)).z
				if (wz - c.z) * zs > 0.5 and absf(wz - c.z) < best and absf(wz - c.z) < 14.0:
					best = absf(wz - c.z)
					z_end = wz
	# polygon (world XZ): c -> a -> (izakaya wall, clipped) -> road line
	var poly := PackedVector3Array([c, a])
	if (z_end - b.z) * zs > 0.05:
		poly.append(b)
		poly.append(Vector3(b.x, 0, z_end))
	else:
		var t := (z_end - a.z) / (b.z - a.z)
		poly.append(a.lerp(b, clampf(t, 0.0, 1.0)))
	poly.append(Vector3(x0, 0, z_end))
	var fp := PackedVector2Array()
	for v in poly:
		fp.append(Vector2(v.x, v.z))
	footprints.append(fp)
	# register coverage so no fence or blocker is generated across it
	var rf: Transform3D = road_row["frame"] if not road_row.is_empty() else Transform3D.IDENTITY
	if not road_row.is_empty():
		var u0 := (rf.affine_inverse() * c).x
		var u1 := (rf.affine_inverse() * Vector3(x0, 0, z_end)).x
		(road_row["covered"] as Array[Vector2]).append(Vector2(minf(u0, u1), maxf(u0, u1)))
	for r: Dictionary in rows:
		var f: Transform3D = r["frame"]
		var lc := f.affine_inverse() * c
		var la := f.affine_inverse() * a
		if absf(lc.z) < 0.3 and absf(la.z) < 0.3:
			(r["covered"] as Array[Vector2]).append(Vector2(minf(lc.x, la.x) - 0.05, maxf(lc.x, la.x) + 0.05))
	_build_annex(poly, x0, sgn, c, z_end)

func _build_annex(poly: PackedVector3Array, x0: float, sgn: float, c: Vector3, z_end: float) -> void:
	var node := Node3D.new()
	node.name = "IzakayaAnnex"
	town.add_child(node)
	var boards := MB.new()
	var plaster := MB.new()
	var roofm := MB.new()
	var snow := MB.new()
	var trim := MB.new()
	var h_lo := 2.45        # eave at the street
	var h_hi := 3.0         # against the izakaya wall
	var xmax := -INF
	var xmin := INF
	for v in poly:
		xmax = maxf(xmax, absf(v.x))
		xmin = minf(xmin, absf(v.x))
	var height := func(p: Vector3) -> float:
		return lerpf(h_lo, h_hi, clampf((absf(p.x) - xmin) / maxf(xmax - xmin, 0.01), 0.0, 1.0))
	var n := poly.size()
	var cen := Vector3.ZERO
	for v in poly:
		cen += v
	cen /= n
	# walls on every edge except the one shared with the izakaya
	for i in n:
		var p0 := poly[i]
		var p1 := poly[(i + 1) % n]
		if i == 1:
			continue          # a -> b runs along the izakaya's west wall
		var outward := (Vector3(p0.x + p1.x, 0, p0.z + p1.z) * 0.5 - cen)
		var street := absf(p0.x - x0) < 0.01 and absf(p1.x - x0) < 0.01
		var mb := boards if street else plaster
		var h0: float = height.call(p0)
		var h1: float = height.call(p1)
		mb.quad_auto(p0, p1, p1 + Vector3(0, h1, 0), p0 + Vector3(0, h0, 0), outward)
		# stone plinth
		trim.quad_auto(p0 + outward.normalized() * 0.03, p1 + outward.normalized() * 0.03, p1 + outward.normalized() * 0.03 + Vector3(0, 0.25, 0), p0 + outward.normalized() * 0.03 + Vector3(0, 0.25, 0), outward)
	# roof: the polygon raised to the lean-to heights, overhanging the street
	var over := Vector3(-sgn * 0.45, 0, 0)
	var top := PackedVector3Array()
	for v in poly:
		var q: Vector3 = v + (over if absf(v.x - x0) < 0.01 else Vector3.ZERO)
		q.y = height.call(v) + 0.06 - (0.12 if absf(v.x - x0) < 0.01 else 0.0)
		top.append(q)
	for i in range(1, n - 1):
		roofm.tri(top[0], top[i], top[i + 1], Vector3.UP)
		roofm.tri(top[0] - Vector3(0, 0.08, 0), top[i] - Vector3(0, 0.08, 0), top[i + 1] - Vector3(0, 0.08, 0), Vector3.DOWN)
		snow.tri(top[0] + Vector3(0, 0.1, 0), top[i] + Vector3(0, 0.1, 0), top[i + 1] + Vector3(0, 0.1, 0), Vector3.UP)
	for i in n:
		var t0 := top[i]
		var t1 := top[(i + 1) % n]
		roofm.quad_auto(t0, t1, t1 - Vector3(0, 0.08, 0), t0 - Vector3(0, 0.08, 0), Vector3((t0.x + t1.x) * 0.5, 0, (t0.z + t1.z) * 0.5) - cen)
		snow.quad_auto(t0 + Vector3(0, 0.1, 0), t1 + Vector3(0, 0.1, 0), t1, t0, Vector3((t0.x + t1.x) * 0.5, 0, (t0.z + t1.z) * 0.5) - cen)
	# street wall details: storehouse door, barred window, eave fascia
	var zl := absf(z_end - c.z)
	var zdir := signf(z_end - c.z)
	var face := Vector3(-sgn, 0, 0)
	var basis := Basis.looking_at(-face, Vector3.UP)
	if zl > 2.6:
		var dz := c.z + zdir * minf(1.4, zl * 0.3)
		trim.box(Transform3D(basis, Vector3(x0 - sgn * 0.04, 1.0, dz)), Vector3(1.1, 2.0, 0.06), Color(0.32, 0.22, 0.14))
		trim.box(Transform3D(basis, Vector3(x0 - sgn * 0.05, 2.05, dz)), Vector3(1.3, 0.1, 0.1), Color(0.2, 0.14, 0.09))
	if zl > 4.8:
		var wz := c.z + zdir * (zl - 1.3)
		trim.box(Transform3D(basis, Vector3(x0 - sgn * 0.03, 1.75, wz)), Vector3(0.9, 0.6, 0.04), Color(0.05, 0.05, 0.05))
		for k in 6:
			trim.box(Transform3D(basis, Vector3(x0 - sgn * 0.06, 1.75, wz - 0.375 + k * 0.15)), Vector3(0.03, 0.62, 0.03), Color(0.35, 0.25, 0.16))
	boards.to_instance(node, Mats.surface("yakisugi"), "AnnexBoards")
	plaster.to_instance(node, Mats.surface("plaster"), "AnnexPlaster")
	roofm.to_instance(node, Mats.surface("roof_kawara"), "AnnexRoof")
	snow.to_instance(node, Mats.surface("snow"), "AnnexSnow")
	trim.to_instance(node, Mats.surface("vertex_paint", {"pattern": 1, "pattern_size": 0.12, "roughness": 0.8}), "AnnexTrim")
	var body := StaticBody3D.new()
	body.set_meta("surface", "snow")
	node.add_child(body)
	var pts := PackedVector3Array()
	for v in poly:
		pts.append(v)
		pts.append(v + Vector3(0, h_hi, 0))
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	cs.shape = shape
	body.add_child(cs)
	# vending machines on the sidewalk in front of the street wall
	var placed := 0
	var z := c.z + zdir * 0.9
	while placed < 2 and absf(z - c.z) < zl - 0.6:
		var y := Terrain.sidewalk_collision_height(x0 - sgn * 0.95, z)
		var vxf2 := Transform3D(Basis(Vector3.UP, -sgn * PI * 0.5), Vector3(sgn * (L.STREET_EDGE - 0.75), y, z))
		var ok := true
		for ox: float in [-0.25, 0.25]:
			if not Occ.is_free(vxf2 * Vector3(ox, 0, -0.37), 0.4, 0.0, 1.9, 0.03):
				ok = false
		if ok:
			Props.vending_machine(town, vxf2, 2 + placed, float(placed + 7))
			for ox: float in [-0.25, 0.25]:
				Occ.add(vxf2 * Vector3(ox, 0, -0.37), 0.4, 0.0, 1.9, "vending")
			placed += 1
			z += zdir * 1.05
		else:
			z += zdir * 0.25
	print("[Town] izakaya annex: %.1f m street frontage, %d vending machines" % [zl, placed])
