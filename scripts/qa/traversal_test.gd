## Automated navigation QC (run from --verify).
## 1. Traversal: drives the real player controller along scripted routes that
##    cross kerbs (both directions), the chamfered sidewalk edges, the level
##    crossing deck and rails, the stone alleys and the izakaya threshold.
##    Any frame sequence where the player makes < 35 % of expected progress
##    for 10+ frames counts as a stall (snagged on a height step).
## 2. Facade gaps: casts rays from every walkable street point into the
##    building rows; a ray that passes the facade line unobstructed means a
##    gap the player could slip into.
extends Node

const L := preload("res://scripts/proc/layout.gd")
const Izakaya := preload("res://scripts/builders/izakaya.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")

const STALL_RATIO := 0.35
const STALL_FRAMES := 10
const SETTLE_FRAMES := 25

var world: Node3D
var player: CharacterBody3D
var routes: Array = []
var done := false
var report := {}

var _r := 0
var _p := 0
var _leg_frames := 0
var _leg_limit := 0
var _stall_run := 0
var _prev := Vector3.ZERO
var _stalls: Array = []
var _timeouts: Array = []
var _legs := 0
var _distance := 0.0
var _steps0 := 0
var _inside_ok := false

func start(w: Node3D, p: CharacterBody3D) -> void:
	world = w
	player = p
	var iz := Izakaya.world_xform()
	routes = [
		{"name": "road-kerb-crossing-crosswalk-alley-izakaya", "start": Vector3(1.6, 0.6, 22.5), "points": [
			Vector3(-5.3, 0, 22.5),                 # road -> west sidewalk (kerb up)
			Vector3(-5.3, 0, -11.39),               # north along sidewalk over the tracks
			Vector3(5.2, 0, -11.39),                # crosswalk: kerb down, road, kerb up
			L.rail_to_world(9.0, -11.0),            # chamfered sidewalk edge -> alley pavers
			L.rail_to_world(30.0, -11.0),           # along the north alley
			iz * Vector3(-2.97, 0, 1.3),            # back to the izakaya door
			iz * Vector3(-2.97, 0, -2.8),           # over the threshold, inside
		]},
		{"name": "south-alley-sidewalk-road-over-rails", "start": L.rail_to_world(-40.0, 11.0, 0.6), "points": [
			L.rail_to_world(-12.0, 11.0),
			Vector3(-5.3, 0, 10.0),                 # alley -> sidewalk (chamfer up)
			Vector3(-1.6, 0, 10.0),                 # kerb down onto the road
			Vector3(-1.6, 0, -14.0),                # over the crossing hump, deck and rails
			Vector3(5.3, 0, -14.0),                 # kerb up east
		]},
		{"name": "east-sidewalk-southbound-over-rails", "start": Vector3(5.3, 0.6, -14.0), "points": [
			Vector3(5.3, 0, 20.0),
			Vector3(1.4, 0, 20.0),                  # kerb down
			Vector3(1.4, 0, 30.0),
		]},
	]
	_begin_route()

func _begin_route() -> void:
	var r: Dictionary = routes[_r]
	player.global_position = r["start"]
	player.velocity = Vector3.ZERO
	_p = 0
	_begin_leg()

func _begin_leg() -> void:
	_leg_frames = 0
	_stall_run = 0
	_prev = player.global_position
	var tgt: Vector3 = (routes[_r]["points"] as Array)[_p]
	var dist := Vector2(tgt.x - _prev.x, tgt.z - _prev.z).length()
	_leg_limit = int((dist / (player.get("WALK_SPEED") as float * 0.6) + 3.0) * 60.0)
	_legs += 1

func _physics_process(delta: float) -> void:
	if done or player == null:
		return
	var pts: Array = routes[_r]["points"]
	var tgt: Vector3 = pts[_p]
	var pos := player.global_position
	var to := Vector3(tgt.x - pos.x, 0, tgt.z - pos.z)
	var moved := Vector2(pos.x - _prev.x, pos.z - _prev.z).length()
	_distance += moved
	_prev = pos
	if to.length() < 0.35:
		_next_leg()
		return
	player.set("auto_move", to.normalized())
	_leg_frames += 1
	var expected: float = (player.get("WALK_SPEED") as float) * delta
	if _leg_frames > SETTLE_FRAMES and moved < expected * STALL_RATIO:
		_stall_run += 1
		if _stall_run == STALL_FRAMES:
			_stalls.append({"route": routes[_r]["name"], "leg": _p, "at": pos})
	else:
		_stall_run = 0
	if _leg_frames > _leg_limit:
		_timeouts.append({"route": routes[_r]["name"], "leg": _p, "at": pos})
		player.global_position = tgt + Vector3(0, 0.6, 0)
		_next_leg()

func _next_leg() -> void:
	_p += 1
	var pts: Array = routes[_r]["points"]
	if _p >= pts.size():
		if _r == 0:
			var lp := Izakaya.world_xform().affine_inverse() * player.global_position
			_inside_ok = lp.z < -1.5 and absf(lp.x + 2.97) < 0.8
		_r += 1
		if _r >= routes.size():
			_finish()
			return
		_begin_route()
		return
	_begin_leg()

func _finish() -> void:
	player.set("auto_move", Vector3.ZERO)
	var iz_local := Izakaya.world_xform().affine_inverse() * player.global_position
	report = {
		"legs": _legs,
		"distance_m": snappedf(_distance, 0.1),
		"stalls": _stalls,
		"timeouts": _timeouts,
		"kerb_steps": int(player.get("steps_taken")),
		"facade_gaps": _facade_gap_test(),
		"clip": _clip_audit(),
	}
	report["entered_izakaya"] = _inside_ok
	done = true

func _in_building_zone(w: Vector3) -> bool:
	return absf(w.x) > L.STREET_EDGE + 0.05 and absf(L.rail_s(w)) > L.ROW_NEAR - 0.02 and maxf(absf(w.x), absf(w.z)) < L.MAP_WALL - 0.8

func _facade_gap_test() -> Dictionary:
	var town := world.get("town") as Node3D
	var rows: Array = town.get_meta("rows", [])
	var space := world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	var rays := 0
	var gaps: Array = []
	var inv := L.rail_xform().affine_inverse()
	for row: Dictionary in rows:
		var frame: Transform3D = row["frame"]
		var u := -66.0
		while u <= 66.0:
			var behind := frame * Vector3(u, 0, -0.6)
			var front := frame * Vector3(u, 0, 1.0)
			var lp := inv * behind
			var hero := lp.z < -L.ROW_NEAR + 1.0 and lp.z > -L.ROW_NEAR - 9.0 and lp.x > 3.6 and lp.x < 14.2
			if _in_building_zone(behind) and not _in_building_zone(front) and not hero:
				for y: float in [0.7, 1.5]:
					q.from = frame * Vector3(u, y + 0.2, 1.0)
					q.to = frame * Vector3(u, y + 0.2, -1.6)
					rays += 1
					if space.intersect_ray(q).is_empty():
						gaps.append(q.from)
			u += 0.5
	return {"rays": rays, "open": gaps.size(), "first": gaps.slice(0, 5)}

## Clip audit: (1) no two registered footprints may interpenetrate (except
## parts of the same assembly); (2) every free-standing prop is tested with a
## physics overlap query against buildings, fences, poles, machines and walls.
const PHYS_TAGS := ["pot", "bonsai", "straw", "bike", "gap_clutter", "beer_crates", "menu_board", "trunk", "downpipe", "meter", "lantern_post"]

func _clip_audit() -> Dictionary:
	var pairs: Array = []
	for o in Occ.overlaps():
		var ta: String = o[0]
		var tb: String = o[1]
		if ta == tb and (ta == "bike" or ta == "bonsai" or ta == "vending"):
			continue      # circles of one assembly
		if (ta == "crossing_post" and tb == "gate_machine") or (tb == "crossing_post" and ta == "gate_machine"):
			continue      # the gate machine is bolted to its post
		pairs.append(o)
	var space := world.get_world_3d().direct_space_state
	var hits: Array = []
	var tested := 0
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	for it in Occ.items:
		if not (str(it["tag"]) in PHYS_TAGS):
			continue
		var p2: Vector2 = it["p"]
		ray.from = Vector3(p2.x, 3.5, p2.y)
		ray.to = Vector3(p2.x, -1.0, p2.y)
		ray.exclude = []
		var g := space.intersect_ray(ray)
		var gy: float = (g["position"] as Vector3).y if not g.is_empty() else 0.0
		var h := maxf(float(it["y1"]) - float(it["y0"]) - 0.2, 0.2)
		var cyl := CylinderShape3D.new()
		cyl.radius = float(it["r"]) * 0.8
		cyl.height = h
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cyl
		q.collision_mask = 1
		q.transform = Transform3D(Basis(), Vector3(p2.x, gy + 0.12 + h * 0.5, p2.y))
		tested += 1
		for r in space.intersect_shape(q, 4):
			var c: Node = r["collider"]
			if c and c.has_meta("surface") and str(c.get_meta("surface")) in ["asphalt", "stone", "gravel", "wood"] and c.name in ["RoadBody", "SidewalkBody", "AlleyBody", "BallastBody", "EmbankmentBody"]:
				continue
			if c and c.name == "GroundBody":
				continue
			hits.append([it["tag"], p2, c.name if c else "?"])
	return {"footprints": Occ.items.size(), "pair_overlaps": pairs.size(), "pairs": pairs.slice(0, 6), "phys_tested": tested, "phys_hits": hits.size(), "hits": hits.slice(0, 8)}
