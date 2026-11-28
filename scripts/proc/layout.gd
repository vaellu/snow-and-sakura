## World layout constants and coordinate helpers.
## The railway runs through the origin along the local X axis of the "rail
## frame", which is rotated TRACK_ANGLE_DEG around Y. The main road runs along
## world Z. Positive rail-frame Z ("s") is the south side of the tracks.
extends RefCounted

const TRACK_ANGLE_DEG := -15.0
const TRACK_CENTERS := [-1.9, 1.9]      # rail-frame z of the two track centrelines
const GAUGE := 1.067                    # Japanese narrow gauge
const RAIL_TOP := 0.42                  # world height of the rail head
const RAIL_H := 0.153
const SLEEPER_H := 0.14
const BALLAST_TOP := RAIL_TOP - RAIL_H - SLEEPER_H
const BALLAST_TOP_HALF := 3.4
const BALLAST_BOTTOM_HALF := 4.7
const CROSSING_HALF := 5.0              # half width (rail frame z) of the level-crossing deck
const FENCE_Z := 6.6
const ALLEY_Z := 11.0
const ALLEY_HALF := 1.9
const ROW_NEAR := 13.4
const ROW_FAR := 22.5
const ROAD_HALF := 4.0
const SIDEWALK_W := 2.4
const CURB_H := 0.15
const STREET_EDGE := ROAD_HALF + SIDEWALK_W   # world |x| where buildings may start
const RAIL_EXTENT := 92.0               # tracks run into the boundary tunnels
const MAP_WALL := 64.0                  # boundary wall centreline (|x|, |z|)
const MAP_INNER := 62.6                 # nothing may be built beyond this
const TRAIN_SPEED := 15.0

static func rail_basis() -> Basis:
	return Basis(Vector3.UP, deg_to_rad(TRACK_ANGLE_DEG))

static func rail_xform() -> Transform3D:
	return Transform3D(rail_basis(), Vector3.ZERO)

static func track_dir() -> Vector3:
	return rail_basis().x

static func track_normal() -> Vector3:
	return rail_basis().z

## Signed distance from the railway centreline.
static func rail_s(p: Vector3) -> float:
	return p.dot(track_normal())

static func rail_t(p: Vector3) -> float:
	return p.dot(track_dir())

## Rail-frame (x, z) -> world position on the ground.
static func rail_to_world(xr: float, zr: float, y := 0.0) -> Vector3:
	return rail_basis() * Vector3(xr, y, zr)

## For a rail-frame z, the rail-frame x at which world x equals wx.
static func rail_x_at_world_x(wx: float, zr: float) -> float:
	var b := rail_basis()
	# world.x = b.x.x * xr + b.z.x * zr
	return (wx - b.z.x * zr) / b.x.x

## Height of the road deck: it climbs gently to rail-head height over the crossing.
static func road_height(x: float, z: float) -> float:
	var s := absf(Vector3(x, 0, z).dot(track_normal()))
	return RAIL_TOP * (1.0 - smoothstep(CROSSING_HALF + 0.2, 12.5, s))

## Actual walking-surface height of the road: sits a few cm above the ground
## plane, and just below the rail head on the crossing deck so rails show.
static func road_surface(x: float, z: float) -> float:
	var s := absf(Vector3(x, 0, z).dot(track_normal()))
	return road_height(x, z) + lerpf(-0.004, 0.03, smoothstep(CROSSING_HALF, CROSSING_HALF + 1.0, s))

static func curb_factor(x: float, z: float) -> float:
	var s := absf(Vector3(x, 0, z).dot(track_normal()))
	return smoothstep(CROSSING_HALF + 0.3, CROSSING_HALF + 3.0, s)

## 2D oriented-rectangle overlap test (separating axis), rects as 4 corners (Vector2).
static func rects_overlap(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for poly in [a, b]:
		var pp: PackedVector2Array = poly
		for i in 4:
			var e := pp[(i + 1) % 4] - pp[i]
			var axis := Vector2(-e.y, e.x).normalized()
			var amin := INF; var amax := -INF; var bmin := INF; var bmax := -INF
			for p in a:
				var d := p.dot(axis); amin = minf(amin, d); amax = maxf(amax, d)
			for p in b:
				var d := p.dot(axis); bmin = minf(bmin, d); bmax = maxf(bmax, d)
			if amax < bmin or bmax < amin:
				return false
	return true

## Footprint corners (world XZ) of a box of size (sx, sz) centred at local origin of xf.
static func footprint(xf: Transform3D, sx: float, sz: float, margin := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var hx := sx * 0.5 + margin
	var hz := sz * 0.5 + margin
	for c in [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]:
		var w: Vector3 = xf * (c as Vector3)
		out.append(Vector2(w.x, w.z))
	return out
