## Ground, road network, sidewalks, stone alleys, snow banks, distant mountains.
extends RefCounted

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const L := preload("res://scripts/proc/layout.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")

static var _noise: FastNoiseLite

static func n2(x: float, z: float) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 42
		_noise.frequency = 0.08
		_noise.fractal_octaves = 3
	return _noise.get_noise_2d(x, z)

static func static_body(parent: Node, name: String, surface: String) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = name
	sb.set_meta("surface", surface)
	parent.add_child(sb)
	return sb

static func add_trimesh(body: StaticBody3D, mesh: ArrayMesh, xf := Transform3D.IDENTITY) -> void:
	if mesh == null:
		return
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	cs.transform = xf
	body.add_child(cs)

static func add_box_collider(body: StaticBody3D, xf: Transform3D, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	body.add_child(cs)

static func build(root: Node3D) -> void:
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	root.add_child(terrain)
	_ground(terrain)
	_mountains(terrain)
	_road(terrain)
	_sidewalks(terrain)
	_alleys(terrain)
	_embankments(terrain)
	# snow banks are built later (build_snowbanks) so they can avoid furniture
	# the map edge is the boundary wall (boundary.gd)

# --------------------------------------------------------------------------
static func ground_height(x: float, z: float) -> float:
	var r := maxf(absf(x), absf(z))
	var t := smoothstep(70.0, 140.0, r)
	return t * (1.5 + n2(x * 0.15, z * 0.15) * 2.5) - 0.02 * (1.0 - t)

static func _ground(parent: Node3D) -> void:
	var mb := MB.new()
	# ground only exists inside the boundary wall (flat; snow detail is in the shader)
	var e := L.MAP_WALL + 1.0
	mb.grid(Transform3D.IDENTITY, -e, -e, e, e, 12, 12, func(_x: float, _z: float) -> float: return -0.02)
	var mi := mb.to_instance(parent, Mats.surface("snow"), "SnowGround")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var body := static_body(parent, "GroundBody", "snow")
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)

static func mountain_height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	if r < 260.0:
		return -6.0
	var ang := atan2(z, x)
	var ridge := 1.0 - absf(n2(cos(ang) * 9.0, sin(ang) * 9.0 + r * 0.004))
	var ridge2 := 1.0 - absf(n2(x * 0.012 + 50.0, z * 0.012))
	var h := smoothstep(420.0, 1300.0, r) * (40.0 + 190.0 * ridge * ridge + 60.0 * ridge2)
	h += smoothstep(260.0, 420.0, r) * (6.0 + n2(x * 0.05, z * 0.05) * 6.0)
	return h

static func _mountains(parent: Node3D) -> void:
	var mb := MB.new()
	mb.grid(Transform3D.IDENTITY, -1800, -1800, 1800, 1800, 72, 72, func(x: float, z: float) -> float: return mountain_height(x, z))
	var mi := mb.to_instance(parent, Mats.surface("mountain"), "Mountains")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

# --------------------------------------------------------------------------
static func _road(parent: Node3D) -> void:
	var mb := MB.new()
	var h := L.ROAD_HALF
	mb.grid(Transform3D.IDENTITY, -h, -72, h, 72, 16, 288, func(x: float, z: float) -> float: return L.road_surface(x, z))
	var mesh := mb.commit(Mats.asphalt())
	var mi := MeshInstance3D.new()
	mi.name = "MainRoad"
	mi.mesh = mesh
	parent.add_child(mi)
	var body := static_body(parent, "RoadBody", "asphalt")
	add_trimesh(body, mesh)

static func _sidewalks(parent: Node3D) -> void:
	var top := MB.new()
	var curb := MB.new()
	var body := static_body(parent, "SidewalkBody", "asphalt")
	var x0 := L.ROAD_HALF
	var xc := L.ROAD_HALF + 0.2
	var x1 := L.STREET_EDGE
	var nz := 280
	for side: float in [-1.0, 1.0]:
		var sg: float = side
		var hfn := func(x: float, z: float) -> float:
			var ax := absf(x)
			return L.road_surface(ax * sg, z) + L.CURB_H * L.curb_factor(ax * sg, z)
		# curb stone top and sidewalk slabs (built on +x then mirrored by sign)
		var xf := Transform3D(Basis.from_scale(Vector3(sg, 1, 1)), Vector3.ZERO)
		curb.grid(xf, x0, -72, xc, 72, 1, nz, hfn)
		top.grid(xf, xc, -72, x1, 72, 4, nz, hfn)
		# vertical curb face and outer face
		for j in nz:
			var za := lerpf(-72, 72, float(j) / nz)
			var zb := lerpf(-72, 72, float(j + 1) / nz)
			var ra := L.road_surface(x0 * sg, za)
			var rb := L.road_surface(x0 * sg, zb)
			var ta: float = hfn.call(x0 * sg, za)
			var tb: float = hfn.call(x0 * sg, zb)
			if ta - ra > 0.002 or tb - rb > 0.002:
				curb.quad_auto(Vector3(x0 * sg, ra, za), Vector3(x0 * sg, rb, zb), Vector3(x0 * sg, tb, zb), Vector3(x0 * sg, ta, za), Vector3(-sg, 0, 0))
			var oa: float = hfn.call(x1 * sg, za)
			var ob: float = hfn.call(x1 * sg, zb)
			curb.quad_auto(Vector3(x1 * sg, -0.05, za), Vector3(x1 * sg, -0.05, zb), Vector3(x1 * sg, ob, zb), Vector3(x1 * sg, oa, za), Vector3(sg, 0, 0))
	var m1 := top.commit(Mats.surface("sidewalk"))
	var m2 := curb.commit(Mats.surface("curb"))
	for m in [m1, m2]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		parent.add_child(mi)
	# Collision is a separate, chamfered surface: 45-degree ramps replace the
	# vertical kerb faces on both edges so nothing snags the player's feet.
	add_trimesh(body, _sidewalk_collision())

## Stone-paved pedestrian alleys parallel to the railway (rail frame).
static func _alleys(parent: Node3D) -> void:
	var mb := MB.new()
	var gutter := MB.new()
	var rx := L.rail_xform()
	var far := 90.0
	for zc: float in [-L.ALLEY_Z, L.ALLEY_Z]:
		var z0: float = zc - L.ALLEY_HALF
		var z1: float = zc + L.ALLEY_HALF
		for side: float in [-1.0, 1.0]:
			var edge := L.STREET_EDGE * side
			var xa0 := L.rail_x_at_world_x(edge, z0)
			var xa1 := L.rail_x_at_world_x(edge, z1)
			var xf0 := far * side
			# Paving from the street edge outwards. Near the crossing the sidewalk
			# is raised well above the alley, so the pavers start flush with the
			# sidewalk top and ramp down to alley level: no kerb face, no step.
			var ds := [0.0, 0.3, 0.65, 1.05, 1.5, 2.0, 2.6, 3.4, far]
			var nzs := 8
			for iz in nzs:
				var za := lerpf(z0, z1, float(iz) / nzs)
				var zb := lerpf(z0, z1, float(iz + 1) / nzs)
				var ea := L.rail_x_at_world_x(edge, za)
				var eb := L.rail_x_at_world_x(edge, zb)
				for ix in ds.size() - 1:
					var d0: float = ds[ix]
					var d1: float = minf(ds[ix + 1], absf(xf0 - ea))
					var pa := Vector3(ea + side * d0, 0, za)
					var pb := Vector3(ea + side * d1, 0, za)
					var pc := Vector3(eb + side * d1, 0, zb)
					var pd := Vector3(eb + side * d0, 0, zb)
					pa.y = _alley_height(rx * pa, d0, side)
					pb.y = _alley_height(rx * pb, d1, side)
					pc.y = _alley_height(rx * pc, d1, side)
					pd.y = _alley_height(rx * pd, d0, side)
					mb.quad_auto(pa, pb, pc, pd, Vector3.UP)
			# edge kerbs and gutter on the building side
			var gz0: float = z1 if zc > 0 else z0 - 0.4
			var gz1: float = gz0 + 0.4
			var gx0 := L.rail_x_at_world_x(edge, gz0)
			var gx1 := L.rail_x_at_world_x(edge, gz1)
			gutter.quad_auto(Vector3(gx0, 0.05, gz0), Vector3(xf0, 0.05, gz0), Vector3(xf0, 0.05, gz1), Vector3(gx1, 0.05, gz1), Vector3.UP)
	var alley_mesh := mb.commit(Mats.surface("pavers"))
	var mi := MeshInstance3D.new()
	mi.name = "Alleys"
	mi.mesh = alley_mesh
	mi.transform = rx
	parent.add_child(mi)
	gutter.to_instance(parent, Mats.surface("concrete_tile", {"pattern_size": 0.5}), "Gutters").transform = rx
	var body := static_body(parent, "AlleyBody", "stone")
	add_trimesh(body, alley_mesh, rx)

## Alley paving height at a world point `d` metres beyond the street edge:
## flush with the sidewalk top at the edge, easing down to 3.5 cm by ~2.2 m.
static func _alley_height(wp: Vector3, d: float, side: float) -> float:
	var ex := L.STREET_EDGE * side
	var top := L.road_surface(ex, wp.z) + L.CURB_H * L.curb_factor(ex, wp.z) - 0.004
	return lerpf(maxf(top, 0.035), 0.035, smoothstep(0.0, 2.2, d))

## Plowed, slushy snow banks along the kerbs and sidewalk edges.
static func build_snowbanks(parent: Node3D) -> void:
	_snowbanks(parent)

static func _bank_clear(x: float, z: float, hw: float) -> bool:
	return Occ.is_free(Vector3(x, 0, z), hw, 0.0, 1.0, 0.12)

static func _snowbanks(parent: Node3D) -> void:
	var mb := MB.new()
	var clean := MB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for side: float in [-1.0, 1.0]:
		var sg: float = side
		for lane in [[3.72 * sg, 0.55, mb, Vector2(0.22, 0.42)], [(L.STREET_EDGE - 0.35) * sg, 0.7, clean, Vector2(0.25, 0.5)]]:
			var bx: float = lane[0]
			var width: float = lane[1]
			var target: MB = lane[2]
			var hr: Vector2 = lane[3]
			# walk the kerb line; a bank runs only where nothing stands
			var z := -61.5
			var run_start := INF
			while z <= 61.6:
				var s := absf(L.rail_s(Vector3(bx, 0, z)))
				var ok := s >= 13.0 and absf(s - L.ALLEY_Z) >= 3.2 and _bank_clear(bx, z, width * 0.5) and z < 61.5
				if ok and run_start == INF:
					run_start = z
				if not ok and run_start != INF:
					var a := run_start
					while z - a > 1.4:
						var b := minf(a + rng.randf_range(4.0, 10.0), z - 0.2)
						if b - a > 1.2:
							_bank(target, Vector3(bx, 0, 0), a, b, width, rng.randf_range(hr.x, hr.y), sg, rng.randi())
						a = b + rng.randf_range(0.6, 2.5)
					run_start = INF
				z += 0.25
	var a := mb.to_instance(parent, Mats.surface("snow_dirty"), "RoadSnowBanks")
	var b := clean.to_instance(parent, Mats.surface("snow", {"snow_threshold": 0.1}), "SidewalkSnowBanks")
	var body := static_body(parent, "SnowBankDetail", "snow")
	body.collision_layer = 2
	body.collision_mask = 0
	if a:
		add_trimesh(body, a.mesh)
	if b:
		add_trimesh(body, b.mesh)

static func _bank(mb: MB, base: Vector3, z0: float, z1: float, width: float, height: float, sg: float, seed: int) -> void:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = 0.6
	var segs := maxi(8, int((z1 - z0) * 4.0))
	var hw := width * 0.5
	var fn := func(x: float, z: float) -> float:
		# long, soft tapers at both ends (shovelled snow slumps; it never stops
		# in a vertical wall)
		var ramp := minf(1.4, (z1 - z0) * 0.4)
		var endf := smoothstep(0.0, ramp, z - z0) * smoothstep(0.0, ramp, z1 - z)
		var across := 1.0 - pow(absf(x) / hw, 2.0)
		var hh := height * (0.75 + 0.5 * n.get_noise_2d(z * 1.0, x * 2.0)) * endf
		var bump := n.get_noise_2d(z * 4.0 + 10.0, x * 6.0) * 0.04
		var gy := L.road_surface(base.x, z) + (L.CURB_H * L.curb_factor(base.x, z) if absf(base.x) > L.ROAD_HALF else 0.0)
		return gy - 0.03 + maxf(0.0, pow(maxf(across, 0.0), 0.6) * hh + bump * across)
	mb.grid(Transform3D(Basis(), Vector3(base.x, 0, 0)), -hw, z0, hw, z1, 6, segs, fn)

static func _bounds(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "WorldBounds"
	parent.add_child(body)
	var e := 64.0
	for xf in [Transform3D(Basis(), Vector3(e, 5, 0)), Transform3D(Basis(), Vector3(-e, 5, 0))]:
		add_box_collider(body, xf, Vector3(1, 10, 2 * e))
	for xf in [Transform3D(Basis(), Vector3(0, 5, e)), Transform3D(Basis(), Vector3(0, 5, -e))]:
		add_box_collider(body, xf, Vector3(2 * e, 10, 1))

## Snowy gravel embankment where the raised crossing deck meets the ground.
static func _embankments(parent: Node3D) -> void:
	var mb := MB.new()
	var w := 2.2
	for side: float in [-1.0, 1.0]:
		var sg: float = side
		var fn := func(x: float, z: float) -> float:
			var t := clampf((x - L.STREET_EDGE) / w, 0.0, 1.0)
			var top := L.road_surface(L.STREET_EDGE * sg, z) + L.CURB_H * L.curb_factor(L.STREET_EDGE * sg, z)
			var bump := n2(x * 2.0, z * 2.0) * 0.03
			var h := lerpf(top - 0.01, -0.06, smoothstep(0.0, 1.0, t)) + bump * t * (1.0 - t)
			# where the paved alleys cross, the snow slope tucks under the
			# paving instead of lying over it as a sheet with a hard edge
			var wp := Vector3(x * sg, 0, z)
			var s_r := absf(wp.dot(L.track_normal()))
			var inside := smoothstep(L.ALLEY_Z - L.ALLEY_HALF - 0.6, L.ALLEY_Z - L.ALLEY_HALF, s_r) * (1.0 - smoothstep(L.ALLEY_Z + L.ALLEY_HALF, L.ALLEY_Z + L.ALLEY_HALF + 0.6, s_r))
			h = lerpf(h, minf(h, 0.0), inside)
			# and it melts into the ground at its ends instead of stopping dead
			var fade := 1.0 - smoothstep(10.0, 12.5, absf(z))
			return lerpf(-0.06, h, fade)
		var xf := Transform3D(Basis.from_scale(Vector3(sg, 1, 1)), Vector3.ZERO)
		mb.grid(xf, L.STREET_EDGE, -12.5, L.STREET_EDGE + w, 12.5, 6, 60, fn)
	var mi := mb.to_instance(parent, Mats.surface("snow", {"snow_patchiness": 0.3}), "CrossingEmbankment")
	var body := static_body(parent, "EmbankmentBody", "gravel")
	add_trimesh(body, mi.mesh)

const CHAMFER := 0.16

static func sidewalk_collision_height(x: float, z: float) -> float:
	var ax := absf(x)
	var road := L.road_surface(x, z)
	var top := road + L.CURB_H * L.curb_factor(x, z)
	if ax <= L.ROAD_HALF - CHAMFER:
		return road
	if ax <= L.ROAD_HALF:
		return lerpf(road, top, (ax - (L.ROAD_HALF - CHAMFER)) / CHAMFER)
	if ax <= L.STREET_EDGE:
		return top
	return lerpf(top, minf(top, 0.03), clampf((ax - L.STREET_EDGE) / 0.22, 0.0, 1.0))

static func _sidewalk_collision() -> ArrayMesh:
	var mb := MB.new()
	var nz := 280
	for side: float in [-1.0, 1.0]:
		var sg: float = side
		var fn := func(x: float, z: float) -> float: return sidewalk_collision_height(x * sg, z)
		var xf := Transform3D(Basis.from_scale(Vector3(sg, 1, 1)), Vector3.ZERO)
		mb.grid(xf, L.ROAD_HALF - CHAMFER - 0.05, -72, L.ROAD_HALF - CHAMFER, 72, 1, nz, fn)
		mb.grid(xf, L.ROAD_HALF - CHAMFER, -72, L.ROAD_HALF, 72, 1, nz, fn)
		mb.grid(xf, L.ROAD_HALF, -72, L.STREET_EDGE, 72, 4, nz, fn)
		mb.grid(xf, L.STREET_EDGE, -72, L.STREET_EDGE + 0.22, 72, 1, nz, fn)
	return mb.commit()
