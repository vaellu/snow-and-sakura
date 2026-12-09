## Fallen sakura petals that settle the way real ones do. The wind sweeps the
## open ground fairly clean and drops petals where it stalls: in drifts along
## the kerb faces and the feet of snow banks, against building fronts, fences
## and walls, in rings around posts, poles and trunks, deeper in inside
## corners, and in floating rafts on the puddles that collect near the gutters.
##
## Every drift is found with physics feelers (horizontal rays at ankle height)
## rather than assumed, so petals pile against whatever really stands there.
## Every petal is then dropped onto the visual surface: physics rays where the
## collider matches the mesh (road, alley paving, ballast, embankments, snow
## banks), the exact visual height where it does not (chamfered kerb collision,
## the ground plane, gutters, tree snow mounds). Nothing lands on or inside
## buildings, props or fences.
##
## Rendering: a few spatially chunked MultiMeshes with per-instance colour
## (fresh pink -> white -> browned) and custom data (wetness, cupping, LOD
## seed), drawn with a small ground-petal shader built here. Far away the
## shader thins petals stochastically and enlarges the survivors, so a drift
## keeps its pink density at range instead of aliasing into sparkle.
extends RefCounted

const L := preload("res://scripts/proc/layout.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")

const WIND := Vector3(0.9, 0.0, 0.35)          # weather.gd's prevailing wind
const BUDGET := 24000
const CELL := 32.0                              # MultiMesh chunk size (m)
const VIS_END := 70.0
const TERRAIN := ["RoadBody", "AlleyBody", "BallastBody", "EmbankmentBody", "SnowBankDetail"]
const RING_TAGS := ["pole", "lantern_post", "crossing_post", "gate_machine", "mast", "sign",
	"trunk", "downpipe", "meter", "vending", "menu_board", "beer_crates", "pot", "bonsai"]

var space: PhysicsDirectSpaceState3D
var trees: Array[Vector3] = []
var canopy: Array[Vector3] = []
var root_footprints: Array[PackedVector2Array] = []
var rng := RandomNumberGenerator.new()
var n_patch := FastNoiseLite.new()
var n_fine := FastNoiseLite.new()
var xfs: Array[Transform3D] = []
var cols := PackedColorArray()
var cus := PackedColorArray()
var stats := {}
var petal_total := 0

var _down := PhysicsRayQueryParameters3D.new()
var _feel := PhysicsRayQueryParameters3D.new()
var _sy := 0.0
var _sn := Vector3.UP
var _skind := ""
var _wind_n := WIND.normalized()
# CPU copy of the asphalt shader's detail noise, so puddles are found exactly
var _det := PackedByteArray()
var _det_w := 0

static var _shader: Shader

func build(p_space: PhysicsDirectSpaceState3D, host: Node3D, tree_bases: Array[Vector3], canopy_points: Array[Vector3]) -> int:
	space = p_space
	trees = tree_bases
	canopy = canopy_points
	var t_start := Time.get_ticks_msec()
	rng.seed = 90417
	n_patch.seed = 517
	n_patch.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_patch.frequency = 0.34
	n_patch.fractal_octaves = 2
	n_fine.seed = 9183
	n_fine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_fine.frequency = 1.3
	n_fine.fractal_octaves = 2
	_setup_rays(host)
	_kerb_drifts()
	_frontage_drifts()
	_fence_drifts()
	_alley_drifts()
	_ring_drifts()
	_puddle_rafts()
	_scatter()
	_flush()
	_trim()
	_emit(host)
	var parts := PackedStringArray()
	for k in stats:
		parts.append("%s %d" % [k, stats[k]])
	print("[Sakura] petal drifts (%d ms, %d instances, %d petals): %s" % [Time.get_ticks_msec() - t_start, xfs.size(), petal_total, ", ".join(parts)])
	return xfs.size()

# ---------------------------------------------------------------------------
# rays and surfaces

func _setup_rays(host: Node3D) -> void:
	var ex: Array[RID] = []
	# collision that does not match what is drawn: the chamfered kerb/sidewalk
	# collider and the infinite ground plane (drawn 2 cm lower)
	for nm in ["SidewalkBody", "GroundBody"]:
		var b := host.find_child(nm, true, false) as CollisionObject3D
		if b:
			ex.append(b.get_rid())
	for b in host.find_children("*", "CharacterBody3D", true, false):
		ex.append((b as CollisionObject3D).get_rid())
	_down.collision_mask = 1 | 2
	_down.collide_with_areas = false
	_down.exclude = ex
	_feel.collision_mask = 1 | 2
	_feel.collide_with_areas = false
	_feel.exclude = ex

## Bilinear sample of a height function on the same grid the mesh was built on.
static func _grid_y(fn: Callable, x: float, z: float, x0: float, x1: float, nx: int, z0: float, z1: float, nz: int) -> float:
	var fx := clampf((x - x0) / (x1 - x0) * nx, 0.0, nx)
	var fz := clampf((z - z0) / (z1 - z0) * nz, 0.0, nz)
	var i := mini(int(fx), nx - 1)
	var j := mini(int(fz), nz - 1)
	var tx := fx - i
	var tz := fz - j
	var xa := lerpf(x0, x1, float(i) / nx)
	var xb := lerpf(x0, x1, float(i + 1) / nx)
	var za := lerpf(z0, z1, float(j) / nz)
	var zb := lerpf(z0, z1, float(j + 1) / nz)
	var a: float = fn.call(xa, za)
	var b: float = fn.call(xb, za)
	var c: float = fn.call(xa, zb)
	var d: float = fn.call(xb, zb)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)

static func _walk_h(x: float, z: float) -> float:
	return L.road_surface(x, z) + L.CURB_H * L.curb_factor(x, z)

## Visual height of the surfaces whose collider differs from the mesh (or
## that have none): road deck, kerb + sidewalk slabs, gutters, the snow
## ground and the snow mounds at the tree feet.
func _visual_y(x: float, z: float) -> float:
	var ax := absf(x)
	var sg := signf(x) if x != 0.0 else 1.0
	if ax <= L.ROAD_HALF:
		return _grid_y(func(gx: float, gz: float) -> float: return L.road_surface(gx, gz), x, z, -L.ROAD_HALF, L.ROAD_HALF, 16, -72.0, 72.0, 288)
	if ax <= L.STREET_EDGE:
		var fn := func(gx: float, gz: float) -> float: return _walk_h(gx * sg, gz)
		if ax <= L.ROAD_HALF + 0.2:
			return _grid_y(fn, ax, z, L.ROAD_HALF, L.ROAD_HALF + 0.2, 1, -72.0, 72.0, 280)
		return _grid_y(fn, ax, z, L.ROAD_HALF + 0.2, L.STREET_EDGE, 4, -72.0, 72.0, 280)
	var y := -0.02
	var s := absf(L.rail_s(Vector3(x, 0, z)))
	var g0 := L.ALLEY_Z + L.ALLEY_HALF
	if s > g0 + 0.003 and s < g0 + 0.397:
		y = 0.05                              # concrete gutter strip
	for tb in trees:
		var r := Vector2(x - tb.x, z - tb.z).length()
		if r < 1.1:
			y = maxf(y, tb.y + 0.09 * pow(1.0 - pow(r / 1.1, 2.0), 1.2) - 0.03)
	return y

## Find the top visual surface at (x, z). Sets _sy, _sn, _skind; false when
## the spot is covered (building, prop, fence, roof, steep face).
func _surface(x: float, z: float) -> bool:
	if maxf(absf(x), absf(z)) > L.MAP_INNER - 0.4:
		return false
	var a := _visual_y(x, z)
	_sy = a
	_sn = Vector3.UP
	_skind = "walk" if absf(x) <= L.STREET_EDGE and absf(x) > L.ROAD_HALF else ("road" if absf(x) <= L.ROAD_HALF else "ground")
	# from above every roof: spots under eaves, awnings or inside open shop
	# fronts are covered and stay clean
	_down.from = Vector3(x, 30.0, z)
	_down.to = Vector3(x, -0.6, z)
	var hit := space.intersect_ray(_down)
	if hit.is_empty():
		return true
	var hy: float = (hit["position"] as Vector3).y
	if hy < a - 0.004:
		return true
	var col := hit["collider"] as Node
	if col and String(col.name) in TERRAIN:
		var n: Vector3 = hit["normal"]
		if n.y < 0.5:
			return false
		_sy = hy
		_sn = n
		_skind = "bank" if col.name == "SnowBankDetail" else String(col.name)
		return true
	return hy <= a + 0.012

## Floor height for feeler origins (covered spots fall back to the visual height).
func _floor_y(x: float, z: float) -> float:
	return _sy if _surface(x, z) else _visual_y(x, z)

## Horizontal feeler: distance to the first obstacle, or -1 (_probe_name is
## the collider that was hit).
var _probe_name := ""
func _probe(o: Vector3, d: Vector3, length: float) -> float:
	_feel.from = o
	_feel.to = o + d * length
	var hit := space.intersect_ray(_feel)
	_probe_name = ""
	if hit.is_empty():
		return -1.0
	var col := hit["collider"] as Node
	_probe_name = String(col.name) if col else ""
	return o.distance_to(hit["position"])

# ---------------------------------------------------------------------------
# density fields

## Supply of petals: strong under the crowns, a long downwind tail carries
## some all the way into the streets.
func _supply(p: Vector3) -> float:
	var best := INF
	var best_w := INF
	for tb in trees:
		best = minf(best, Vector2(p.x - tb.x, p.z - tb.z).length())
		var dw := tb + _wind_n * 5.0
		best_w = minf(best_w, Vector2(p.x - dw.x, p.z - dw.z).length())
	return pow(clampf(exp(-best / 6.5) + 0.32 * exp(-best_w / 20.0), 0.0, 1.2), 0.75)

## Clustered drift noise in [0, 1]: patchy, with real gaps between drifts.
func _cluster(p: Vector3) -> float:
	var a := n_patch.get_noise_2d(p.x, p.z)
	var b := n_fine.get_noise_2d(p.x, p.z)
	var c := smoothstep(-0.2, 0.5, a)
	return c * c * (0.3 + 0.7 * smoothstep(-0.3, 0.5, b))

# ---------------------------------------------------------------------------
# seeds: every drift spot is collected first with a relative weight. Each
# category then gets its share of the instance budget: a seed's petal count
# sets its patch size (lone petals where the drift is thin, overlapping
# patches of up to 16 in its heart), so dense drifts cost few instances.

const SHARE := {"kerb": 5400, "frontage": 2600, "fence": 2700, "alley": 3200, "ring": 2300,
	"trunk": 4300, "puddle": 2000, "crowns": 1400, "street": 600}
var _seeds := {}

func _seed(tag: String, sd: Dictionary) -> void:
	if not _seeds.has(tag):
		_seeds[tag] = []
	(_seeds[tag] as Array).append(sd)

## Mean petals per instance for a seed that wants `p` petals.
static func _patch_mean(mode: String, p: float) -> float:
	if mode == "open":
		return clampf(p * 0.35, 1.0, 3.0)
	if mode == "float":
		return clampf(p * 0.6, 1.0, 10.0)
	return clampf(p * 0.7, 1.0, 16.0)

func _instances_for(list: Array, f: float) -> float:
	var total := 0.0
	for sd: Dictionary in list:
		var p := float(sd["lam"]) * f
		total += p / _patch_mean(sd["mode"], p)
	return total

func _flush() -> void:
	for tag: String in _seeds:
		var list: Array = _seeds[tag]
		var budget := float(SHARE.get(tag, 1000))
		# petals-per-weight factor that spends exactly the instance budget
		var lo := 0.0
		var hi := 1.0
		while _instances_for(list, hi) < budget and hi < 1e9:
			hi *= 4.0
		for it in 24:
			var mid := (lo + hi) * 0.5
			if _instances_for(list, mid) < budget:
				lo = mid
			else:
				hi = mid
		for sd: Dictionary in list:
			var p := float(sd["lam"]) * lo
			var m := _patch_mean(sd["mode"], p)
			var n := int(p / m + rng.randf())
			if n > 0:
				_emit_seed(tag, sd, n, m, p)

func _emit_seed(tag: String, sd: Dictionary, n: int, m: float, petals: float) -> void:
	var mode: String = sd["mode"]
	var w: Vector3 = sd["w"]
	# how heavy the drift is here: wider, higher piles, older petals at depth
	var dens := clampf(petals / 24.0, 0.0, 1.0)
	var wet: float = sd.get("wet", 0.4)
	if mode == "wall":
		# a drift against a wall at w (towards-wall direction d, tangent t):
		# thickest and highest against the face, thinning out away from it
		var d: Vector3 = sd["d"]
		var t: Vector3 = sd["t"]
		var width: float = float(sd["width"]) * (0.6 + 1.0 * dens)
		var span: float = sd["span"]
		for i in n:
			var clump := _clump_n(m)
			var off := 0.008 + 0.0092 * _quad_factor(clump) + width * -log(maxf(rng.randf(), 0.002))
			var p := w - d * off + t * (rng.randf() - 0.5) * span
			var pile := 0.012 * dens * exp(-off / maxf(width, 0.01)) * rng.randf()
			_put(p.x, p.z, pile, 0.08 + 0.35 * dens * rng.randf(), 0.3 + 0.5 * dens, wet, tag, clump)
	elif mode == "band":
		# under a see-through fence: a band on both sides, more downwind
		var nrm: Vector3 = sd["d"]
		var t: Vector3 = sd["t"]
		for i in n:
			var clump := _clump_n(m)
			var side := 1.0 if rng.randf() < 0.5 + 0.25 * signf(nrm.dot(_wind_n)) else -1.0
			var off := 0.05 + 0.05 * (0.5 + dens) * -log(maxf(rng.randf(), 0.002))
			var p := w + nrm * side * off + t * (rng.randf() - 0.5) * float(sd["span"])
			_put(p.x, p.z, 0.009 * dens * rng.randf() * exp(-off / 0.12), 0.1 + 0.3 * dens, 0.35 + 0.4 * dens, wet, tag, clump)
	elif mode == "float":
		var span: float = sd["span"]
		for i in n:
			var qx := w.x + (rng.randf() - 0.5) * span
			var qz := w.z + (rng.randf() - 0.5) * span
			if _puddle_v(qx, qz) < 0.69:
				continue
			if not _surface(qx, qz) or not (_skind == "RoadBody" or _skind == "road"):
				continue
			# floating: flat on the water, 3 mm above the asphalt
			var cl := _clump_n(m)
			_place(Vector3(qx, _sy + 0.003, qz), _sn, _sn, rng.randf_range(0.02, 0.027) * _quad_factor(cl), 0.55, 1.0, cl, 0.25, tag)
	else:
		# open ground: a loose clump of petals
		var span: float = sd["span"]
		for i in n:
			var a := rng.randf() * TAU
			var r := span * sqrt(rng.randf())
			_put(w.x + cos(a) * r, w.z + sin(a) * r, 0.0, 0.2, 0.25, wet, tag, _clump_n(m))

## Petals in one instance, scattered around the seed's mean patch size.
func _clump_n(mean: float) -> int:
	return clampi(int(round(mean * rng.randf_range(0.55, 1.45))), 1, 16)

## Quad size of an instance in petal lengths (must match the shader).
static func _quad_factor(clump: int) -> float:
	return 1.0 if clump == 1 else maxf(1.7, 0.75 * sqrt(float(clump)))

# ---------------------------------------------------------------------------
# petal emission

## Petal look: fresh pink -> white, older ones browned; wet ones darker.
func _petal_color(age_bias: float, wet: float) -> Color:
	var fresh := Color(1.0, 0.8, 0.87)
	var white := Color(1.0, 0.9, 0.93)
	var deep := Color(0.97, 0.66, 0.79)
	var old := Color(0.84, 0.69, 0.6)
	var brown := Color(0.62, 0.47, 0.4)
	var t := rng.randf()
	var c := fresh.lerp(white, rng.randf()) if t < 0.45 else fresh.lerp(deep, rng.randf())
	var age := pow(rng.randf(), 4.0 - 2.0 * age_bias) + wet * 0.06
	if age > 0.65:
		c = c.lerp(old, smoothstep(0.65, 0.9, age))
	if age > 0.93:
		c = c.lerp(brown, clampf((age - 0.93) * 8.0, 0.0, 1.0))
	c = c * (0.93 + 0.1 * rng.randf())
	c.a = 1.0
	return c.srgb_to_linear()

## Add one petal instance resting on the surface at (x, z).
## lift: extra stacking height (drift piles); tilt: max tilt off the surface.
func _put(x: float, z: float, lift: float, tilt: float, age_bias: float, wet: float, tag: String, clump := 1) -> bool:
	if not _surface(x, z):
		return false
	var n := _sn
	if _skind == "road" or _skind == "RoadBody":
		wet = maxf(wet, 0.6)
	elif _skind == "bank" or _skind == "ground":
		wet = minf(wet, 0.3)
	# clumps lie flatter than lone petals; every instance gets a little tilt so
	# overlapping petals intersect instead of z-fighting
	var tl := maxf(0.03, tilt * (0.25 if clump > 1 else 1.0))
	var zx := n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized()
	zx = zx.rotated(n, rng.randf() * TAU)
	var nn := n.rotated(zx, rng.randf_range(-tl, tl)).normalized()
	var sc := rng.randf_range(0.019, 0.027) * _quad_factor(clump)
	# exact surfaces get 3 mm, grid-approximated ones 4 mm; tilted petals rise
	# by their tilt so no edge dips below the ground
	var off := 0.003 if _skind != "walk" and _skind != "road" else 0.004
	var sin_t := sqrt(maxf(0.0, 1.0 - nn.dot(n) * nn.dot(n)))
	off += sc * 0.5 * sin_t * (0.55 if clump > 1 else 0.7) + rng.randf() * 0.0012
	_place(Vector3(x, _sy, z) + n * (off + lift), n, nn, sc, age_bias, wet, clump, rng.randf_range(0.15, 1.0), tag, zx)
	return true

func _place(pos: Vector3, n: Vector3, nn: Vector3, sc: float, age_bias: float, wet: float, clump: int, cup: float, tag: String, zx := Vector3.ZERO) -> void:
	if zx == Vector3.ZERO:
		zx = n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized().rotated(n, rng.randf() * TAU)
	var yy := nn.cross(zx).normalized()
	zx = yy.cross(nn).normalized()
	xfs.append(Transform3D(Basis(zx * sc, yy * sc, nn * sc), pos))
	cols.append(_petal_color(age_bias, wet))
	# custom: wetness, cupping, petals in this instance, LOD/variation seed
	cus.append(Color(wet, cup * (0.2 if clump > 1 else 1.0), float(clump) / 32.0, rng.randf()))
	stats[tag] = int(stats.get(tag, 0)) + 1
	petal_total += clump

## Inside-corner boost: feel sideways along the wall just in front of it.
func _corner(w: Vector3, d: Vector3, t: Vector3, y: float) -> float:
	var o := Vector3(w.x, y, w.z) - d * 0.12
	var boost := 1.0
	for sgn in [-1.0, 1.0]:
		var k := _probe(o, t * float(sgn), 0.9)
		if k >= 0.0:
			boost += 2.5 * exp(-k / 0.3)
	return boost

## Generic sweep: walk origins along a line, feel towards the wall, seed a
## drift wherever the wind would stall against something.
func _sweep(origins: Array[Vector3], d: Vector3, length: float, weight: float, step: float,
		width: float, tag: String, wet: float, wall_fn := Callable(), plinth := 0.0) -> void:
	var t := d.cross(Vector3.UP).normalized()
	for o in origins:
		var k := _probe(o, d, length)
		if wall_fn.is_valid():
			k = float(wall_fn.call(o, k))
		if k < 0.0:
			continue
		# house colliders sit on the facade plane; the stone plinth stands proud
		if _probe_name != "SnowBankDetail":
			k -= plinth
		var w := o + d * k
		var lam := weight * step * _supply(w) * _cluster(w)
		if lam < 0.0005:
			continue
		# the wind cannot reach spots under eaves or inside open shop fronts
		if not _surface(w.x - d.x * 0.06, w.z - d.z * 0.06):
			continue
		lam *= _corner(w, d, t, o.y)
		_seed(tag, {"mode": "wall", "w": w, "d": d, "t": t, "lam": lam, "width": width, "span": step * 1.3, "wet": wet})

## Road side of both kerbs: petals collect against the kerb face, or against
## the foot of the plowed snow banks that line it.
func _kerb_drifts() -> void:
	for sg: float in [-1.0, 1.0]:
		var d := Vector3(sg, 0, 0)
		var origins: Array[Vector3] = []
		var z := -61.0
		while z < 61.0:
			var x := sg * (L.ROAD_HALF - 0.9)
			origins.append(Vector3(x, L.road_surface(x, z) + 0.06, z))
			z += 0.1
		var windward := 1.0 if sg > 0.0 else 0.7
		_sweep(origins, d, 0.92, windward, 0.1, 0.05, "kerb", 0.7, func(o: Vector3, k: float) -> float:
			var kerb_h := L.CURB_H * L.curb_factor(sg * L.ROAD_HALF, o.z)
			if k >= 0.0 and k < 0.895:
				return k                          # snow bank or prop in the gutter
			return 0.9 if kerb_h > 0.045 else -1.0)

## Sidewalk side of the building fronts (and the snow banks heaped there).
func _frontage_drifts() -> void:
	for sg: float in [-1.0, 1.0]:
		var d := Vector3(sg, 0, 0)
		var origins: Array[Vector3] = []
		var z := -61.0
		while z < 61.0:
			var x := sg * (L.ROAD_HALF + 0.8)
			origins.append(Vector3(x, _walk_h(x, z) + 0.07, z))
			z += 0.12
		_sweep(origins, d, 2.0, 1.0, 0.12, 0.07, "frontage", 0.4, Callable(), 0.07)

## Both sides of the trackside fences (the chain-link lets petals through
## underneath, so they pile in a band centred on the fence line).
func _fence_drifts() -> void:
	var rx := L.rail_basis()
	for sg: float in [-1.0, 1.0]:
		var nrm := rx.z * sg                       # away from the tracks
		var xr := -62.0
		while xr < 62.0:
			var c := L.rail_to_world(xr, sg * L.FENCE_Z)
			xr += 0.12
			if absf(c.x) < L.STREET_EDGE + 1.0 or maxf(absf(c.x), absf(c.z)) > L.MAP_INNER - 1.0:
				continue
			var o := c + nrm * 0.9 + Vector3(0, 0.1, 0)
			if _probe(o, -nrm, 1.2) < 0.0:
				continue                           # no fence here
			var lam := 0.12 * _supply(c) * _cluster(c)
			if lam > 0.0005:
				_seed("fence", {"mode": "band", "w": c, "d": nrm, "t": rx.x, "lam": lam, "span": 0.16, "wet": 0.25})

## Alleys: against the building fronts / kurobei walls and in the gutters.
func _alley_drifts() -> void:
	var rx := L.rail_basis()
	for sg: float in [-1.0, 1.0]:
		var d := rx.z * sg
		var origins: Array[Vector3] = []
		var xr := -62.0
		while xr < 62.0:
			var o := L.rail_to_world(xr, sg * (L.ALLEY_Z + 0.4))
			xr += 0.12
			if absf(o.x) < L.STREET_EDGE + 0.3 or maxf(absf(o.x), absf(o.z)) > L.MAP_INNER - 1.0:
				continue
			o.y = _floor_y(o.x, o.z) + 0.07
			origins.append(o)
		_sweep(origins, d, 2.8, 1.0, 0.12, 0.08, "alley", 0.45, Callable(), 0.07)

## Rings around posts, poles, trunks and street furniture: thickest in the
## lee eddy behind them, a smaller pile on the windward face.
func _ring_drifts() -> void:
	for it: Dictionary in Occ.items:
		var tag: String = it["tag"]
		if not (tag in RING_TAGS) or float(it["y0"]) > 0.3:
			continue
		var c2: Vector2 = it["p"]
		var c := Vector3(c2.x, 0, c2.y)
		var r: float = it["r"]
		var trunk := tag == "trunk"
		var supply := _supply(c)
		var steps := 48 if trunk else 28
		var flare := _flare_profile(c) if trunk else PackedFloat32Array()
		for k in steps:
			var a := TAU * (float(k) + rng.randf() * 0.6) / steps
			var dir := Vector3(cos(a), 0, sin(a))
			var rr := r * 0.75
			if trunk:
				# against the buttress roots where they rise out of the snow
				rr = _profile_at(flare, a) if flare.size() > 0 else 0.6
			else:
				var o := c + dir * (r + 0.7)
				o.y = _floor_y(o.x, o.z) + 0.06
				var k2 := _probe(o, -dir, r + 0.7)
				if k2 >= 0.0:
					rr = (r + 0.7) - k2
			var lee := maxf(0.0, dir.dot(_wind_n))
			var wnd := maxf(0.0, -dir.dot(_wind_n))
			var wgt := 0.3 + 1.1 * pow(lee, 1.5) + 0.35 * wnd
			var w := c + dir * rr
			var arc := TAU * maxf(rr, 0.12) / steps
			var lam := supply * wgt * (0.3 + 0.7 * _cluster(w)) * arc
			_seed("trunk" if trunk else "ring", {"mode": "wall", "w": w, "d": -dir, "t": dir.cross(Vector3.UP), "lam": lam,
				"width": 0.04 + 0.07 * lee + (0.07 if trunk else 0.0), "span": arc, "wet": 0.35})

## Root-flare outline of the tree standing at c, as 72 radii by angle.
func _flare_profile(c: Vector3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var best := -1
	var bd := INF
	for i in trees.size():
		var d := Vector2(trees[i].x - c.x, trees[i].z - c.z).length()
		if d < bd:
			bd = d
			best = i
	if best < 0 or bd > 0.3 or best >= root_footprints.size():
		return out
	var pts: PackedVector2Array = root_footprints[best]
	out.resize(72)
	out.fill(0.0)
	for q in pts:
		var v := q - Vector2(c.x, c.z)
		var bin := posmod(int(round(fposmod(atan2(v.y, v.x), TAU) / TAU * 72.0)), 72)
		out[bin] = maxf(out[bin], v.length())
	# fill empty bins from their neighbours (outline points are sparser)
	for pass_i in 6:
		for i in 72:
			if out[i] == 0.0:
				var a := out[(i + 71) % 72]
				var b := out[(i + 1) % 72]
				if a > 0.0 or b > 0.0:
					out[i] = maxf(a, b) if a == 0.0 or b == 0.0 else (a + b) * 0.5
	return out

func _profile_at(prof: PackedFloat32Array, a: float) -> float:
	var f := fposmod(a, TAU) / TAU * 72.0
	var i := int(f) % 72
	return maxf(lerpf(prof[i], prof[(i + 1) % 72], f - floorf(f)), 0.3) + 0.01

# ---------------------------------------------------------------------------
# puddles: replicate the asphalt shader's standing-water mask on the CPU

func _load_detail() -> bool:
	var tex := Mats.detail()
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		img = (tex.noise as Noise).get_seamless_image(tex.width, tex.height, false, false, tex.seamless_blend_skirt, true)
	if img == null or img.is_empty():
		return false
	img = img.duplicate()
	if img.has_mipmaps():
		img.clear_mipmaps()
	if img.get_format() != Image.FORMAT_L8:
		img.convert(Image.FORMAT_L8)
	_det = img.get_data()
	_det_w = img.get_width()
	return _det.size() == _det_w * img.get_height()

func _tex(u: float, v: float) -> float:
	var w := _det_w
	var fx := (u - floorf(u)) * w - 0.5
	var fy := (v - floorf(v)) * w - 0.5
	var x0 := floori(fx)
	var y0 := floori(fy)
	var tx := fx - x0
	var ty := fy - y0
	var xa := posmod(x0, w); var xb := posmod(x0 + 1, w)
	var ya := posmod(y0, w); var yb := posmod(y0 + 1, w)
	var a := float(_det[ya * w + xa]); var b := float(_det[ya * w + xb])
	var c := float(_det[yb * w + xa]); var d := float(_det[yb * w + xb])
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty) / 255.0

func _puddle_v(x: float, z: float) -> float:
	var ax := absf(x)
	var s := absf(L.rail_s(Vector3(x, 0, z)))
	var edge := smoothstep(L.ROAD_HALF - 1.3, L.ROAD_HALF - 0.05, ax)
	var r1 := (ax - 1.15) / 0.32
	var r2 := (ax - 2.85) / 0.32
	var rut := exp(-r1 * r1) + exp(-r2 * r2)
	var pn := _tex(x * 0.085 + 3.1, z * 0.085 + 1.7)
	var pn2 := _tex(x * 0.4 + 1.1, z * 0.4 + 5.7)
	var deck := 1.0 - smoothstep(L.CROSSING_HALF - 0.02, L.CROSSING_HALF, s)
	return pn * 0.85 + edge * 0.34 + rut * 0.16 + (pn2 - 0.5) * 0.15 - deck * 0.25

func _puddle_rafts() -> void:
	if not _load_detail():
		return
	var step := 0.2
	var x := -L.ROAD_HALF + 0.05
	while x < L.ROAD_HALF - 0.05:
		var z := -61.0
		while z < 61.0:
			var px := x + (rng.randf() - 0.5) * step
			var pz := z + (rng.randf() - 0.5) * step
			z += step
			var v := _puddle_v(px, pz)
			if v < 0.69:
				continue
			# kerb grates and manholes stay clear (the shader dries them)
			var gz := fposmod(pz + 4.0, 15.0) - 7.5
			if absf(absf(px) - (L.ROAD_HALF - 0.28)) < 0.24 and absf(gz) < 0.45:
				continue
			var manhole := false
			for mc: Vector2 in [Vector2(-2, 21), Vector2(2, 21), Vector2(-2, -32), Vector2(2, -29)]:
				if Vector2(px, pz).distance_to(mc) < 0.4:
					manhole = true
			if manhole:
				continue
			var p := Vector3(px, 0, pz)
			# rafts gather at the rim of the water, on the downwind side
			var rim := 1.0 - smoothstep(0.71, 0.82, v)
			var lee := clampf(0.5 + 4.0 * (_puddle_v(px - _wind_n.x * 0.3, pz - _wind_n.z * 0.3) - v), 0.0, 1.0)
			var lam := step * step * _supply(p) * (0.25 + 0.75 * _cluster(p)) * (0.3 + 0.9 * rim + 0.6 * lee)
			_seed("puddle", {"mode": "float", "w": p, "lam": lam, "span": step})
		x += step

# ---------------------------------------------------------------------------
# open-ground scatter: a thin, clumpy layer under the crowns and downwind

func _scatter() -> void:
	for cw in canopy:
		for i in 700:
			var r := 8.5 * sqrt(rng.randf())
			var a := rng.randf() * TAU
			var p := cw + Vector3(cos(a) * r, 0, sin(a) * r) + _wind_n * rng.randf() * 2.5
			var lam := (0.15 + pow(_cluster(p), 1.5)) * exp(-r / 5.0)
			_seed("crowns", {"mode": "open", "w": p, "lam": lam, "span": 0.25, "wet": 0.3})
	# the street: sparse, clumped by the wind
	for i in 6000:
		var p := Vector3(rng.randf_range(-L.STREET_EDGE, L.STREET_EDGE), 0, rng.randf_range(-60.0, 60.0))
		var lam := _supply(p) * pow(_cluster(p), 2.0)
		_seed("street", {"mode": "open", "w": p, "lam": lam, "span": 0.2, "wet": 0.5})

# ---------------------------------------------------------------------------

func _trim() -> void:
	if xfs.size() <= BUDGET:
		return
	var idx := range(xfs.size())
	for i in range(idx.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = idx[i]; idx[i] = idx[j]; idx[j] = tmp
	idx = idx.slice(0, BUDGET)
	idx.sort()
	var nx: Array[Transform3D] = []
	var nc := PackedColorArray()
	var nu := PackedColorArray()
	for i: int in idx:
		nx.append(xfs[i]); nc.append(cols[i]); nu.append(cus[i])
	xfs = nx; cols = nc; cus = nu

func _emit(host: Node3D) -> void:
	var node := Node3D.new()
	node.name = "FallenPetals"
	host.add_child(node)
	var mat := ShaderMaterial.new()
	mat.shader = ground_shader()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.subdivide_width = 1          # centre crease: petals cup along the midrib
	var cells := {}
	for i in xfs.size():
		var o := xfs[i].origin
		var key := Vector2i(floori(o.x / CELL), floori(o.z / CELL))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(i)
	for key: Vector2i in cells:
		var ids: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = q
		mm.instance_count = ids.size()
		for k in ids.size():
			var i: int = ids[k]
			mm.set_instance_transform(k, xfs[i])
			mm.set_instance_color(k, cols[i])
			mm.set_instance_custom_data(k, cus[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Petals_%d_%d" % [key.x, key.y]
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visibility_range_end = VIS_END
		mmi.visibility_range_end_margin = 4.0
		node.add_child(mmi)

static func ground_shader() -> Shader:
	if _shader:
		return _shader
	_shader = Shader.new()
	_shader.code = GROUND_PETAL_CODE
	return _shader

const GROUND_PETAL_CODE := """
// Fallen sakura petals (MultiMesh). Instance COLOR = albedo (fresh pink ..
// browned); INSTANCE_CUSTOM = (wetness, cupping, petals/32, seed). The quad's
// local +Z is the surface normal. A lone petal fills its quad and cups upward
// along the midrib (never below the surface); a patch quad draws up to 16
// overlapping petals. Far away a growing share of instances is dropped and the
// survivors grow, so a drift keeps its density on screen without sparkle.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float lod_near = 9.0;
uniform float lod_far = 62.0;
uniform float max_grow = 3.0;

varying vec3 v_col;
varying float v_wet;
varying float v_n;
varying float v_seed;

float hash1(float n) { return fract(sin(n) * 43758.5453); }

// rounded teardrop with a notched tip; p.y: -1 base .. +1 tip
float petal_mask(vec2 p) {
	float w = 0.62 * sqrt(max(0.0, 1.0 - p.y * p.y)) * (0.75 + 0.25 * (p.y + 1.0) * 0.5);
	float inside = step(abs(p.x), w) * step(abs(p.y), 1.0);
	float notch = step(0.78 + abs(p.x) * 2.2, p.y);
	return inside * (1.0 - notch);
}

void vertex() {
	v_col = COLOR.rgb;
	v_wet = INSTANCE_CUSTOM.r;
	v_n = floor(INSTANCE_CUSTOM.b * 32.0 + 0.5);
	v_seed = INSTANCE_CUSTOM.a;
	float cup = INSTANCE_CUSTOM.g;
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float d = distance(c, CAMERA_POSITION_WORLD);
	float keep = clamp(lod_near / max(d, 0.01), 0.0, 1.0);
	float grow = min(1.0 / keep, max_grow);
	float alive = step(v_seed, 1.0 / (grow * grow)) * (1.0 - smoothstep(lod_far - 8.0, lod_far, d));
	vec3 v = VERTEX;
	v.z += cup * (abs(v.x) * 0.22 + max(v.y, 0.0) * 0.12);
	v.xy *= grow;
	VERTEX = v * alive;
	NORMAL = normalize(NORMAL + vec3(-sign(v.x) * cup * 0.3, 0.0, 0.0));
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	q.y = -q.y;
	vec2 p = q;
	float shade = 1.0;
	float aged = 0.0;
	if (v_n > 1.5) {
		bool hit = false;
		// the quad is max(1.7, 0.75 sqrt(n)) petal lengths wide
		float k0 = 1.0 / max(1.7, 0.75 * sqrt(v_n));
		for (int i = 0; i < 16; i++) {
			if (float(i) >= v_n) {
				break;
			}
			float s0 = v_seed * 91.7 + float(i) * 13.13;
			float k = k0 * (0.85 + 0.25 * hash1(s0 + 5.3));
			float ca = hash1(s0) * 6.2832;
			vec2 c = vec2(cos(ca), sin(ca)) * sqrt(hash1(s0 + 1.7)) * (1.0 - k);
			float a = hash1(s0 + 3.1) * 6.2832;
			vec2 dd = q - c;
			dd = vec2(cos(a) * dd.x - sin(a) * dd.y, sin(a) * dd.x + cos(a) * dd.y) / k;
			if (petal_mask(dd) > 0.5) {
				p = dd;
				shade = (0.86 + 0.24 * hash1(s0 + 7.7)) * (1.0 - 0.025 * float(i));
				aged = step(0.82, hash1(s0 + 9.1));
				hit = true;
				break;
			}
		}
		if (!hit) {
			discard;
		}
	} else if (petal_mask(p) < 0.5) {
		discard;
	}
	vec3 col = v_col * shade;
	col = mix(col, col * vec3(0.86, 0.74, 0.66), aged * 0.6);
	float blush = 1.0 - smoothstep(-1.0, 0.0, p.y);
	col = mix(col, col * vec3(0.95, 0.62, 0.72), blush * 0.4);
	// faint veins fanning from the base
	float vein = 1.0 - smoothstep(0.0, 0.05, abs(fract(atan(p.x, p.y + 1.2) * 7.0) - 0.5) * 0.6);
	col *= 1.0 - 0.05 * vein;
	// wet petals: darker, more saturated, glossy and more translucent
	col = mix(col, col * mix(vec3(1.0), col, 0.6), v_wet * 0.3);
	ALBEDO = col;
	ROUGHNESS = mix(0.58, 0.14, v_wet);
	SPECULAR = mix(0.3, 0.5, v_wet);
	BACKLIGHT = col * mix(0.35, 0.6, v_wet);
}
"""
