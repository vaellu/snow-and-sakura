## Map boundary: the diorama is cut off cleanly by a continuous tsuiji-bei
## style wall. It has a dressed-stone base, an ochre earthen-plaster body with
## five white sujibei lines, and a snow-covered kawara coping. Concrete tunnel
## portals with dark interiors let the railway and the main road pass through.
## Nothing is built outside the wall.
extends RefCounted

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const L := preload("res://scripts/proc/layout.gd")
const Terrain := preload("res://scripts/builders/terrain.gd")

const HALF := L.MAP_WALL           # wall centreline
const T_BASE := 1.5                # stone base thickness
const T_WALL := 1.0                # plaster body thickness
const H_BASE := 1.6
const H_WALL := 5.6
const ROAD_GAP := 6.9              # half-width of the road opening
const ROAD_H := 4.8
const RAIL_HALF := 4.8             # half-width (along the wall) of the rail opening
const RAIL_H := L.RAIL_TOP + 6.3
const TUNNEL_DEPTH := 26.0

var stone := MB.new()
var plaster := MB.new()
var lines := MB.new()
var roof := MB.new()
var snow := MB.new()
var concrete := MB.new()
var tunnel := MB.new()
var body: StaticBody3D

func build_boundary(root: Node3D) -> Node3D:
	var node := Node3D.new()
	node.name = "BoundaryWall"
	root.add_child(node)
	body = Terrain.static_body(node, "WallBody", "stone")
	# where the tracks meet the east/west walls (world z)
	var rail_z := HALF * tan(deg_to_rad(-L.TRACK_ANGLE_DEG))
	# four sides: (frame, openings along the local x axis)
	var sides := [
		[Transform3D(Basis(), Vector3(0, 0, -HALF)), [[-ROAD_GAP, ROAD_GAP, "road"]]],
		[Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, HALF)), [[-ROAD_GAP, ROAD_GAP, "road"]]],
		[Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-HALF, 0, 0)), [[rail_z - RAIL_HALF, rail_z + RAIL_HALF, "rail"]]],
		[Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(HALF, 0, 0)), [[rail_z - RAIL_HALF, rail_z + RAIL_HALF, "rail"]]],
	]
	for si in sides.size():
		var sd: Array = sides[si]
		var frame: Transform3D = sd[0]
		var openings: Array = sd[1]
		# The runs overlap at the four corners. Stagger them so no two faces
		# share a plane there (z-fighting): the east/west runs sit 3 mm higher
		# and every run stops a few mm short of the other run's outer face.
		var trim := 0.004 if si < 2 else 0.008
		if si >= 2:
			frame.origin.y += 0.003
		var a := -HALF - T_BASE * 0.5 + trim
		var cuts: Array = []
		for o in openings:
			cuts.append(o)
		cuts.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		for o in cuts:
			var lo: float = minf(o[0], o[1])
			var hi: float = maxf(o[0], o[1])
			_segment(frame, a, lo - 1.2)
			_portal(frame, lo, hi, str(o[2]))
			a = hi + 1.2
		_segment(frame, a, HALF + T_BASE * 0.5 - trim)
	stone.to_instance(node, Mats.surface("stone_wall"), "WallStoneBase")
	plaster.to_instance(node, Mats.surface("earth_plaster"), "WallPlaster")
	lines.to_instance(node, Mats.surface("plaster", {"albedo": Color(0.92, 0.9, 0.84), "albedo_b": Color(0.85, 0.83, 0.78)}), "WallSujiLines")
	roof.to_instance(node, Mats.surface("roof_kawara"), "WallCoping")
	snow.to_instance(node, Mats.surface("snow"), "WallSnow")
	concrete.to_instance(node, Mats.surface("concrete", {"albedo": Color(0.5, 0.5, 0.49), "albedo_b": Color(0.36, 0.36, 0.36)}), "TunnelPortals")
	var tmi := tunnel.to_instance(node, Mats.surface("tunnel_dark"), "TunnelInteriors", GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	tmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return node

## Plain wall run between a and b (local x), facing +Z (inwards).
func _segment(f: Transform3D, a: float, b: float) -> void:
	if b - a < 0.05:
		return
	var c := (a + b) * 0.5
	var l := b - a
	stone.box(f * Transform3D(Basis(), Vector3(c, H_BASE * 0.5 - 0.2, 0)), Vector3(l, H_BASE + 0.4, T_BASE))
	plaster.box(f * Transform3D(Basis(), Vector3(c, (H_BASE + H_WALL) * 0.5, 0)), Vector3(l, H_WALL - H_BASE, T_WALL))
	# five white sujibei lines on the inner face (the mark of a noble wall)
	for k in 5:
		var y := H_WALL - 1.25 + k * 0.17
		lines.box(f * Transform3D(Basis(), Vector3(c, y, T_WALL * 0.5 + 0.012)), Vector3(l, 0.06, 0.025))
	# timber eave beam + kawara coping, both sides, with snow on top
	plaster.box(f * Transform3D(Basis(), Vector3(c, H_WALL + 0.06, 0)), Vector3(l, 0.12, T_WALL + 0.3), Color(0.35, 0.25, 0.18))
	for side: float in [-1.0, 1.0]:
		var rb := Basis(Vector3.RIGHT, side * 0.42)
		roof.box(f * Transform3D(rb, Vector3(c, H_WALL + 0.34, side * 0.48)), Vector3(l + 0.02, 0.1, 1.05))
		snow.box(f * Transform3D(rb, Vector3(c, H_WALL + 0.43, side * 0.46)), Vector3(l, 0.09, 0.85), Color.WHITE, true)
	roof.box(f * Transform3D(Basis(), Vector3(c, H_WALL + 0.62, 0)), Vector3(l + 0.04, 0.2, 0.3))
	snow.box(f * Transform3D(Basis(), Vector3(c, H_WALL + 0.76, 0)), Vector3(l, 0.1, 0.32), Color.WHITE, true)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(l, 9.0, T_BASE)
	cs.shape = bs
	cs.transform = f * Transform3D(Basis(), Vector3(c, 4.5, 0))
	body.add_child(cs)

## Concrete portal + dark tunnel running outwards (-Z local) from the wall.
func _portal(f: Transform3D, lo: float, hi: float, kind: String) -> void:
	var h := ROAD_H if kind == "road" else RAIL_H
	var top := h + 2.0
	var c := (lo + hi) * 0.5
	var w := hi - lo
	var floor_y := -0.3
	# headwall with wing piers
	concrete.box(f * Transform3D(Basis(), Vector3(c, (h + top) * 0.5, 0.1)), Vector3(w + 2.4, top - h, T_BASE + 0.4))
	for e: float in [-1.0, 1.0]:
		var px := c + e * (w * 0.5 + 0.6)
		concrete.box(f * Transform3D(Basis(), Vector3(px, top * 0.5, 0.1)), Vector3(1.2, top, T_BASE + 0.6))
		var pcs := CollisionShape3D.new()
		var pbs := BoxShape3D.new()
		pbs.size = Vector3(1.25, top, T_BASE + 0.6)
		pcs.shape = pbs
		pcs.transform = f * Transform3D(Basis(), Vector3(px, top * 0.5, 0.1))
		body.add_child(pcs)
	concrete.box(f * Transform3D(Basis(), Vector3(c, top + 0.15, 0.1)), Vector3(w + 2.8, 0.3, T_BASE + 0.9))
	snow.box(f * Transform3D(Basis(), Vector3(c, top + 0.35, 0.1)), Vector3(w + 2.6, 0.12, T_BASE + 0.7), Color.WHITE, true)
	# arch ring lip
	concrete.box(f * Transform3D(Basis(), Vector3(c, h + 0.2, T_BASE * 0.5 + 0.35)), Vector3(w + 0.4, 0.4, 0.2))
	# tunnel tube (inward-facing dark box) and an end cap that hides the void
	var d := TUNNEL_DEPTH
	# rail tunnels follow the track's 15-degree skew so the train stays inside
	var skew := Basis(Vector3.UP, deg_to_rad(L.TRACK_ANGLE_DEG)) if kind == "rail" else Basis()
	var tf := f * Transform3D(skew, Vector3(c, 0, -T_BASE * 0.5))
	var tw := w * (cos(deg_to_rad(L.TRACK_ANGLE_DEG)) if kind == "rail" else 1.0)
	tunnel.box(tf * Transform3D(Basis(), Vector3(0, h + 0.3, -d * 0.5)), Vector3(tw + 0.6, 0.6, d))
	tunnel.box(tf * Transform3D(Basis(), Vector3(0, floor_y - 0.3, -d * 0.5)), Vector3(tw + 0.6, 0.6, d))
	for e: float in [-1.0, 1.0]:
		tunnel.box(tf * Transform3D(Basis(), Vector3(e * (tw * 0.5 + 0.3), h * 0.5, -d * 0.5)), Vector3(0.6, h + 1.2, d))
	tunnel.box(tf * Transform3D(Basis(), Vector3(0, h * 0.5, -d - 0.3)), Vector3(tw + 1.2, h + 1.2, 0.6))
	# the player may look in, but not walk in
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, h, 0.4)
	cs.shape = bs
	cs.transform = f * Transform3D(Basis(), Vector3(c, h * 0.5, 0.2))
	body.add_child(cs)
