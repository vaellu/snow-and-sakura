## Street furniture: concrete utility poles with crossarms, insulators and
## transformers, sagging power/telecom lines and service drops, streetlights,
## strings of hanami lanterns along the tracks, vending machines.
extends RefCounted

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const L := preload("res://scripts/proc/layout.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")
const Terrain := preload("res://scripts/builders/terrain.gd")
const Props := preload("res://scripts/builders/props.gd")
const STRIPES := preload("res://shaders/stripes.gdshader")
const Lighting := preload("res://scripts/proc/lighting.gd")
const Izakaya := preload("res://scripts/builders/izakaya.gd")

const POLE_H := 10.5
const XFMR_Y := 7.3      # transformer tank bottom above the pole base

var root: Node3D
var node: Node3D
var poles := MB.new()
var hardware := MB.new()
var ceramic := MB.new()
var guards := MB.new()
var wires := MB.new()
var lamps := MB.new()
var tank := MB.new()
var leads := MB.new()
var bolt_xforms: Array[Transform3D] = []
var pole_lines: Array = []
var rng := RandomNumberGenerator.new()
var pole_body: StaticBody3D
var lamp_count := 0

func build_streets(root_node: Node3D) -> Node3D:
	root = root_node
	rng.seed = 4321
	node = Node3D.new()
	node.name = "Streets"
	root.add_child(node)
	pole_body = Terrain.static_body(node, "PoleBodies", "asphalt")
	# fixed items first; poles then slide along their line to stay clear
	_vending()
	_signs()
	_road_lines()
	_alley_lines()
	_hanami_lanterns()
	_commit()
	return node

func add_entrance_lanterns(town: Node3D) -> void:
	_entrance_lanterns(town)
	_late_transformers(town)

## Pole radius at height h above its base (tapered spun-concrete pole).
static func pole_r(h: float) -> float:
	return 0.17 - 0.05 * h / POLE_H

## Flat steel strap (arm tie) from a to b, `w` wide across `wdir`, `t` thick.
func _strap(mb: MB, a: Vector3, b: Vector3, w: float, t: float, wdir: Vector3) -> void:
	var y := (b - a).normalized()
	var x := (wdir - y * wdir.dot(y)).normalized()
	var z := x.cross(y).normalized()
	mb.box(Transform3D(Basis(x, y, z), (a + b) * 0.5), Vector3(w, a.distance_to(b), t))

## Clamp band round the pole at height h (and a bolt lug sticking out on `side`).
func _band(c: Vector3, h: float, side: Vector3) -> void:
	var r := pole_r(h) + 0.01
	hardware.cylinder(Transform3D(Basis(), c + Vector3(0, -0.025, 0)), r, r, 0.05, 14, Color.WHITE, false, false)
	hardware.box(Transform3D(Basis.looking_at(side, Vector3.UP), c + side * (r + 0.02)), Vector3(0.05, 0.05, 0.05))

## Porcelain pin insulator (two sheds and a wire groove) standing on `base`;
## returns the centre of the conductor lying in its top groove.
func _pin_insulator(base: Vector3, s: float) -> Vector3:
	hardware.cylinder(Transform3D(Basis(), base), 0.014 * s, 0.012 * s, 0.05 * s, 6)
	var prof := PackedVector2Array([Vector2(0.02, 0.035), Vector2(0.07, 0.066), Vector2(0.072, 0.074),
		Vector2(0.04, 0.083), Vector2(0.034, 0.1), Vector2(0.06, 0.114), Vector2(0.062, 0.12),
		Vector2(0.034, 0.128), Vector2(0.031, 0.146), Vector2(0.042, 0.152), Vector2(0.042, 0.158),
		Vector2(0.03, 0.161), Vector2(0.03, 0.168), Vector2(0.02, 0.176), Vector2(0.0, 0.178)])
	for i in prof.size():
		prof[i] *= s
	ceramic.lathe(Transform3D(Basis(), base), prof, 10)
	return base + Vector3(0, 0.172 * s, 0)

## Porcelain bushing with sheds, standing on `base` along `up`; returns its terminal top.
func _bushing(base: Vector3, up: Vector3, h: float) -> Vector3:
	var y := up.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var b := Basis(x, y, x.cross(y).normalized())
	var prof := PackedVector2Array([Vector2(0.028, 0.0)])
	var n := 3
	for k in n:
		var y0 := h * (0.1 + 0.8 * float(k) / n)
		prof.append(Vector2(0.026, y0))
		prof.append(Vector2(0.05, y0 + h * 0.06))
		prof.append(Vector2(0.026, y0 + h * 0.12))
	prof.append(Vector2(0.02, h))
	prof.append(Vector2(0.0, h + 0.004))
	ceramic.lathe(Transform3D(b, base), prof, 10)
	hardware.cylinder(Transform3D(b, base + y * h), 0.01, 0.008, 0.04, 6)
	return base + y * (h + 0.04)

# --------------------------------------------------------------------------
func _pole(base: Vector3, line_dir: Vector3, street_dir: Vector3, transformer := false,
		lamp_h := 0.0) -> Dictionary:
	poles.cylinder(Transform3D(Basis(), base), 0.17, 0.12, POLE_H, 14)
	poles.cylinder(Transform3D(Basis(), base + Vector3(0, POLE_H, 0)), 0.122, 0.045, 0.08, 14)
	guards.cylinder(Transform3D(Basis(), base + Vector3(0, 0.0, 0)), 0.185, 0.18, 1.9, 14)
	var cross := line_dir.cross(Vector3.UP).normalized()
	# the poles stand half a metre off the facades, so the arms are hung
	# asymmetrically: a short stub on the building side, the long end out
	# over the street, where the conductors run
	var sdir := street_dir.normalized()
	var arm_b := Basis(sdir, Vector3.UP, sdir.cross(Vector3.UP))
	var tips: Array[Vector3] = []
	for k in 2:
		var hh := POLE_H - 0.45 - k * 0.8
		var c := base + Vector3(0, hh, 0)
		var a0 := -0.28
		var a1 := 1.5 if k == 0 else 1.15
		var off := line_dir * (pole_r(hh) + 0.04)
		var ac := c + off + sdir * (a0 + a1) * 0.5
		hardware.box(Transform3D(arm_b, ac + Vector3(0, 0.036, 0) + line_dir * 0.0335), Vector3(a1 - a0, 0.007, 0.075))
		hardware.box(Transform3D(arm_b, ac), Vector3(a1 - a0, 0.075, 0.007))
		_band(c, hh, -line_dir)
		for sd: float in [-1.0, 1.0]:
			# bolts through the arm into the band
			hardware.cylinder_between(c + off * 0.5 + sdir * sd * 0.07, c + off + line_dir * 0.03 + sdir * sd * 0.07, 0.009, 0.009, 6)
		# flat arm ties: a long one under the street end, a short one inboard
		var low := c + Vector3(0, -0.6, 0) + line_dir * (pole_r(hh - 0.6) + 0.015)
		_strap(hardware, c + off + sdir * (a1 - 0.45) - Vector3(0, 0.03, 0) - line_dir * 0.006, low + sdir * 0.03, 0.032, 0.006, sdir)
		_strap(hardware, c + off + sdir * (a0 + 0.06) - Vector3(0, 0.03, 0) - line_dir * 0.006, low - sdir * 0.03 + Vector3(0, 0.25, 0) + line_dir * 0.002, 0.032, 0.006, sdir)
		_band(c + Vector3(0, -0.6, 0), hh - 0.6, -line_dir)
		_band(c + Vector3(0, -0.35, 0), hh - 0.35, -line_dir)
		var offs := [0.4, 0.88, 1.36] if k == 0 else [0.46, 0.98]
		for o: float in offs:
			var ip := c + off + sdir * o + Vector3(0, 0.04, 0) + line_dir * 0.03
			tips.append(_pin_insulator(ip, 1.0 if k == 0 else 0.8))
	# telecom cable: suspension clamp on a short bracket toward the street
	var tel_h := 6.4
	var tb := base + Vector3(0, tel_h, 0)
	_band(tb, tel_h, sdir)
	var tel := tb + sdir * 0.34
	_strap(hardware, tb + sdir * (pole_r(tel_h) + 0.01), tel - sdir * 0.02, 0.05, 0.008, line_dir)
	hardware.box(Transform3D(arm_b, tel + Vector3(0, -0.01, 0)), Vector3(0.07, 0.07, 0.12))
	tips.append(tel + Vector3(0, -0.035, 0))
	# step bolts (instanced)
	var h := 2.4
	var side := 1.0
	while h < POLE_H - 1.2:
		var dirb := (cross * side).normalized()
		var bx := Transform3D(Basis(dirb, Vector3.UP, dirb.cross(Vector3.UP)), base + Vector3(0, h, 0) + dirb * 0.14)
		bolt_xforms.append(bx)
		h += 0.45
		side = -side
	# name plate
	hardware.box(Transform3D(arm_b, base + Vector3(0, 2.6, 0) + sdir * (pole_r(2.6) + 0.012)), Vector3(0.02, 0.4, 0.18), Color(0.9, 0.9, 0.85))
	if lamp_h > 0.0:
		_streetlight(base, street_dir, lamp_h)
	Terrain.add_box_collider(pole_body, Transform3D(Basis(), base + Vector3(0, 1.5, 0)), Vector3(0.34, 3.0, 0.34))
	var d := {"tips": tips, "base": base, "line_dir": line_dir, "cross": cross, "street_dir": sdir, "want_xfmr": transformer}
	return d

## Pole-mounted transformer on the side away from the crossarms: hanger
## bands, finned tank, lid, HV bushings fed through drop-out fuse cutouts from
## the HV conductors, LV bushings and a secondary lead to the LV arm.
func _transformer(d: Dictionary) -> void:
	var base: Vector3 = d["base"]
	var line_dir: Vector3 = d["line_dir"]
	var sdir: Vector3 = d["street_dir"]
	var tips: Array[Vector3] = d["tips"]
	var y0 := XFMR_Y
	var th := 0.85
	var rr := 0.26
	var away := -line_dir
	var tc := _xfmr_centre(d)
	for hb: float in [y0 + 0.2, y0 + 0.65]:
		_band(base + Vector3(0, hb, 0), hb, away)
	# hanger channel between the bands and the tank
	hardware.box(Transform3D(Basis(sdir, Vector3.UP, sdir.cross(Vector3.UP)), base + away * (pole_r(y0 + 0.4) + 0.045) + Vector3(0, y0 + 0.42, 0)),
		Vector3(0.14, 0.62, 0.06))
	tank.cylinder(Transform3D(Basis(), tc), rr, rr, th, 20, Color.WHITE, false, true)
	tank.cylinder(Transform3D(Basis(), tc + Vector3(0, th, 0)), rr + 0.02, rr + 0.02, 0.035, 20)
	tank.cylinder(Transform3D(Basis(), tc + Vector3(0, th + 0.035, 0)), rr + 0.01, rr * 0.55, 0.07, 20)
	tank.cylinder(Transform3D(Basis(), tc + Vector3(0, -0.03, 0)), rr + 0.012, rr + 0.012, 0.04, 20, Color.WHITE, true, true)
	# cooling fins round the side away from the pole
	for k in 9:
		var a := lerpf(-1.0, 1.0, float(k) / 8.0)
		var fd := (away * cos(a) + sdir * sin(a)).normalized()
		tank.box(Transform3D(Basis(fd.cross(Vector3.UP).normalized(), Vector3.UP, fd), tc + fd * (rr + 0.024) + Vector3(0, th * 0.48, 0)),
			Vector3(0.008, th * 0.72, 0.05))
	# lifting lugs on the lid rim
	for sd: float in [-1.0, 1.0]:
		var lp := tc + sdir.cross(Vector3.UP) * sd * (rr + 0.01) + Vector3(0, th + 0.035, 0)
		tank.box(Transform3D(Basis(sdir, Vector3.UP, sdir.cross(Vector3.UP)), lp + Vector3(0, 0.03, 0)), Vector3(0.012, 0.06, 0.04))
	# HV bushings on the lid, fed from two HV conductors via fuse cutouts
	var cut_h := y0 + 1.5
	var feeds := [[-0.1, 0.22, 0], [0.1, 0.62, 2]]
	for f: Array in feeds:
		var bt := _bushing(tc + Vector3(0, th + 0.07, 0) + sdir * float(f[0]), Vector3.UP, 0.15)
		var cut := base + away * (pole_r(cut_h) + 0.17) + sdir * float(f[1]) + Vector3(0, cut_h, 0)
		ceramic.cylinder(Transform3D(Basis(), cut - Vector3(0, 0.13, 0)), 0.03, 0.03, 0.26, 8)
		hardware.cylinder(Transform3D(Basis(), cut + Vector3(0, 0.13, 0)), 0.018, 0.01, 0.05, 6)
		hardware.cylinder(Transform3D(Basis(), cut - Vector3(0, 0.17, 0)), 0.01, 0.018, 0.04, 6)
		# cutout bracket back to the pole
		_strap(hardware, cut - away * 0.03, base + away * pole_r(cut_h) + Vector3(0, cut_h, 0) + sdir * 0.05, 0.04, 0.008, Vector3.UP)
		var hv: Vector3 = tips[int(f[2])]
		_lead(bt, cut - Vector3(0, 0.17, 0), 0.05)
		_lead(cut + Vector3(0, 0.18, 0), hv - Vector3(0, 0.004, 0), 0.12)
	_band(base + Vector3(0, cut_h, 0), cut_h, away)
	# LV bushings on the street side of the tank and the secondary lead
	var lv_dir := (away * 0.35 + sdir).normalized()
	var lv_tops: Array[Vector3] = []
	for k in 3:
		var lb := tc + lv_dir * (rr - 0.01) + Vector3(0, th - 0.12, 0) + (lv_dir.cross(Vector3.UP)) * (float(k) - 1.0) * 0.08
		lv_tops.append(_bushing(lb, lv_dir + Vector3(0, 0.6, 0), 0.07))
	_lead(lv_tops[1], tips[4] - Vector3(0, 0.004, 0), 0.25, 0.012)

func _xfmr_centre(d: Dictionary) -> Vector3:
	var base: Vector3 = d["base"]
	var line_dir: Vector3 = d["line_dir"]
	return base - line_dir * (pole_r(XFMR_Y + 0.4) + 0.075 + 0.26) + Vector3(0, XFMR_Y, 0)

## Distance from a point to a convex polygon outline (0 inside).
static func _poly_dist(q: Vector2, poly: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(q, poly):
		return 0.0
	var best := INF
	for i in poly.size():
		var c := Geometry2D.get_closest_point_to_segment(q, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, q.distance_to(c))
	return best

## Hang transformers on roughly every third pole, once the town exists: only
## where the tank keeps clear of every building and its balconies.
func _late_transformers(town: Node3D) -> void:
	var fps: Array = []
	if town and town.has_meta("footprints"):
		fps = (town.get_meta("footprints") as Array).duplicate()
	fps.append(Izakaya.footprint())
	hardware = MB.new()
	ceramic = MB.new()
	tank = MB.new()
	leads = MB.new()
	var n := 0
	var spots: Array[Vector3] = []
	for line: Array in pole_lines:
		var since := 2
		for d: Dictionary in line:
			since += 1
			if since < 3:
				continue
			var c := _xfmr_centre(d)
			var q := Vector2(c.x, c.z)
			var clear := absf(c.x) < L.MAP_INNER - 1.0 and absf(c.z) < L.MAP_INNER - 1.0
			for fp: PackedVector2Array in fps:
				if _poly_dist(q, fp) < 0.36 + 1.05:
					clear = false
					break
			if not clear:
				continue
			_transformer(d)
			spots.append(d["base"])
			since = 0
			n += 1
	hardware.to_instance(node, Mats.surface("metal_galv", {"snow_threshold": 0.6}), "TransformerHardware")
	ceramic.to_instance(node, Mats.surface("ceramic_white", {"snow_amount": 1.0, "snow_threshold": 0.8}), "TransformerBushings", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_commit_tank()
	node.set_meta("transformer_poles", spots)
	print("[Streets] %d pole transformers" % n)

## Insulated jumper / lead with a slight droop.
func _lead(a: Vector3, b: Vector3, sag: float, r := 0.007) -> void:
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	for k in 9:
		var t := float(k) / 8.0
		pts.append(a.lerp(b, t) - Vector3(0, 4.0 * t * (1.0 - t) * sag, 0))
		rad.append(r)
	leads.tube(pts, rad, 5, Color.WHITE, false)

## Steel cable riser from the ground up the pole (underground feed where the
## line stops short of the railway, or the transformer secondary), with stand-off
## clamps, a weather head and the cable continuing up to the LV arm.
func _riser(d: Dictionary) -> void:
	var base: Vector3 = d["base"]
	var line_dir: Vector3 = d["line_dir"]
	var sdir: Vector3 = d["street_dir"]
	var tips: Array[Vector3] = d["tips"]
	var side := (-line_dir * 0.6 + sdir * 0.8).normalized()
	var off := 0.185 + 0.032 + 0.006
	var top := 3.6
	hardware.cylinder(Transform3D(Basis(), base + side * off + Vector3(0, -0.05, 0)), 0.032, 0.032, top + 0.05, 10)
	for hc: float in [2.3, 3.2]:
		_band(base + Vector3(0, hc, 0), hc, side)
		_strap(hardware, base + side * (pole_r(hc) + 0.012) + Vector3(0, hc, 0), base + side * (off - 0.03) + Vector3(0, hc, 0), 0.03, 0.006, Vector3.UP)
	# weather head: a short gooseneck
	var wh := base + side * off + Vector3(0, top, 0)
	hardware.cylinder_between(wh, wh + Vector3(0, 0.08, 0) - side * 0.02, 0.034, 0.03, 10)
	# cable up the pole, strapped every metre, into the LV arm
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	var cside := (-line_dir + sdir).normalized()
	pts.append(wh + Vector3(0, 0.06, 0) - side * 0.01)
	var hh := top + 0.4
	while hh < POLE_H - 1.6:
		pts.append(base + cside * (pole_r(hh) + 0.02) + Vector3(0, hh, 0))
		if fmod(hh, 1.0) < 0.5:
			hardware.cylinder(Transform3D(Basis(), base + Vector3(0, hh - 0.02, 0)), pole_r(hh) + 0.006, pole_r(hh) + 0.006, 0.04, 14, Color.WHITE, false, false)
		hh += 0.5
	var end: Vector3 = tips[3] - Vector3(0, 0.004, 0)
	var last := pts[pts.size() - 1]
	pts.append(last.lerp(end, 0.5) + Vector3(0, 0.12, 0))
	pts.append(end)
	rad.resize(pts.size())
	rad.fill(0.016)
	leads.tube(pts, rad, 6, Color.WHITE, false)

func _streetlight(base: Vector3, street_dir: Vector3, h: float) -> void:
	var start := base + Vector3(0, h, 0)
	var mid := start + street_dir * 0.9 + Vector3(0, 0.35, 0)
	var end := start + street_dir * 1.7 + Vector3(0, 0.4, 0)
	hardware.cylinder_between(start, mid, 0.035, 0.03, 6)
	hardware.cylinder_between(mid, end, 0.03, 0.03, 6)
	var head_b := Basis.looking_at(street_dir, Vector3.UP)
	hardware.box(Transform3D(head_b, end + Vector3(0, -0.02, 0) + street_dir * 0.2), Vector3(0.28, 0.1, 0.55))
	lamps.box(Transform3D(head_b, end + Vector3(0, -0.08, 0) + street_dir * 0.2), Vector3(0.22, 0.02, 0.45))
	var sl := SpotLight3D.new()
	sl.light_color = Lighting.STREET_COLOR
	sl.light_energy = Lighting.street_energy(h + 0.3)
	sl.light_indirect_energy = 1.2
	sl.light_volumetric_fog_energy = Lighting.STREET_FOG
	sl.spot_range = (h + 0.3) * 1.75
	sl.spot_angle = 58.0
	sl.spot_angle_attenuation = 0.9
	sl.light_size = 0.0
	sl.light_specular = 0.15   # no hot specular "orb" in shop glass / puddles
	sl.shadow_enabled = lamp_count % 2 == 0
	sl.shadow_bias = 0.05
	sl.position = end + Vector3(0, -0.12, 0) + street_dir * 0.2
	sl.rotation = Vector3(-PI * 0.5, 0, 0)
	node.add_child(sl)
	lamp_count += 1

## Conductor hanging in a catenary between two attachment points.
func _span(a: Vector3, b: Vector3, sag: float, radius: float, segs := 14) -> void:
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	for k in segs + 1:
		var t := float(k) / segs
		pts.append(_catenary(a, b, sag, t))
		rad.append(radius)
	wires.tube(pts, rad, 5, Color.WHITE, false)

func _connect(pa: Dictionary, pb: Dictionary) -> void:
	var ta: Array[Vector3] = pa["tips"]
	var tb: Array[Vector3] = pb["tips"]
	var dist := ta[0].distance_to(tb[0])
	for i in mini(ta.size(), tb.size()):
		var r := 0.028 if i == ta.size() - 1 else 0.012
		_span(ta[i], tb[i], 0.012 * dist + rng.randf_range(0.05, 0.25), r)

func _road_lines() -> void:
	var lines: Array = []
	for sx: float in [-1.0, 1.0]:
		var line: Array[Dictionary] = []
		lines.append(line)
		pole_lines.append(line)
		var z := -60.0 + (8.0 if sx > 0.0 else 0.0)
		while z <= 58.0:
			var p := Vector3(sx * (L.STREET_EDGE - 0.35), 0, z)
			var s := L.rail_s(p)
			if absf(s) < 8.5 or absf(absf(s) - L.ALLEY_Z) < 3.0:
				z += 3.0
				continue
			if not Occ.is_free(p, 0.3, 0.0, 10.0, 0.1):
				z += 0.7
				continue
			p.y = L.road_surface(p.x, z) + L.CURB_H * L.curb_factor(p.x, z)
			Occ.add(p, 0.26, 0.0, POLE_H, "pole")
			var d := _pole(p, Vector3(0, 0, 1), Vector3(-sx, 0, 0), line.size() % 3 == 1, 6.8)
			line.append(d)
			z += rng.randf_range(24.0, 30.0)
		for i in line.size() - 1:
			var za: float = (line[i]["base"] as Vector3).z
			var zb: float = (line[i + 1]["base"] as Vector3).z
			# don't string power lines across the railway: they drop into
			# risers and go underground there
			if signf(L.rail_s(Vector3(0, 0, za))) != signf(L.rail_s(Vector3(0, 0, zb))):
				_riser(line[i])
				_riser(line[i + 1])
				continue
			_connect(line[i], line[i + 1])
	# occasional telecom cable across the road, clamp to clamp between poles
	var west: Array[Dictionary] = lines[0]
	var east: Array[Dictionary] = lines[1]
	for i in west.size():
		if i % 2 != 0:
			continue
		var a: Vector3 = (west[i]["tips"] as Array[Vector3])[5]
		var best: Dictionary = {}
		for d: Dictionary in east:
			var bz: float = (d["base"] as Vector3).z
			if absf(bz - a.z) < 14.0 and signf(L.rail_s(a)) == signf(L.rail_s(d["base"])):
				if best.is_empty() or absf(bz - a.z) < absf((best["base"] as Vector3).z - a.z):
					best = d
		if not best.is_empty():
			_span(a, (best["tips"] as Array[Vector3])[5], 0.35, 0.02)

func _alley_lines() -> void:
	var rx := L.rail_xform()
	for zs: float in [-1.0, 1.0]:
		var zr := zs * (L.ALLEY_Z + L.ALLEY_HALF + 0.22)
		for dir: float in [-1.0, 1.0]:
			var line: Array[Dictionary] = []
			pole_lines.append(line)
			var xr := dir * 12.0
			while absf(xr) < 56.0:
				var wp := rx * Vector3(xr, 0, zr)
				if absf(wp.x) < L.STREET_EDGE + 1.5 or (zs < 0.0 and xr > 3.0 and xr < 15.0):
					xr += dir * 2.0
					continue
				if not Occ.is_free(wp, 0.3, 0.0, 10.0, 0.1):
					xr += dir * 0.7
					continue
				Occ.add(wp, 0.26, 0.0, POLE_H, "pole")
				var line_dir := rx.basis.x
				var street_dir := rx.basis.z * -zs
				var d := _pole(wp + Vector3(0, 0.035, 0), line_dir, street_dir, line.size() % 3 == 2, 4.6)
				if line.is_empty():
					_riser(d)    # fed underground from the main road
				line.append(d)
				# service drops to the facades behind
				for k in 2:
					# both drops lead off along +line, away from where transformers hang
					var along := rng.randf_range(1.6, 2.6) if k == 0 else rng.randf_range(3.2, 4.6)
					var tgt := rx * Vector3(xr + along, 5.2 + rng.randf_range(-0.4, 0.4), zs * (L.ROW_NEAR + 0.1))
					_span((d["tips"] as Array[Vector3])[3 + (k % 2)], tgt, 0.25, 0.008, 6)
				xr += dir * rng.randf_range(20.0, 26.0)
			for i in line.size() - 1:
				_connect(line[i], line[i + 1])

## Strings of bonbori lanterns along the trackside walk, batched in a MultiMesh.
func _hanami_lanterns() -> void:
	var rx := L.rail_xform()
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var posts := MB.new()
	var footing := MB.new()
	var iron := MB.new()
	var rope := MB.new()
	var light_i := 0
	for zs: float in [-1.0, 1.0]:
		var zr := zs * 8.4
		for seg in [Vector2(-56.0, -9.5), Vector2(9.5, 56.0)]:
			var s: Vector2 = seg
			var gx0 := L.rail_x_at_world_x(-L.STREET_EDGE - 1.0, zr)
			var gx1 := L.rail_x_at_world_x(L.STREET_EDGE + 1.0, zr)
			var a := s.x if s.x < 0.0 else maxf(s.x, maxf(gx0, gx1))
			var b := s.y if s.y > 0.0 else minf(s.y, minf(gx0, gx1))
			var px := a
			var post_pts: Array[Vector3] = []
			while px <= b + 0.01:
				var base := rx * Vector3(px, 0, zr)
				_hanami_post(base, rx.basis, posts, footing, iron, rope)
				Occ.add(base, 0.14, 0.0, 3.3, "lantern_post")
				post_pts.append(base + Vector3(0, 3.0, 0))
				px += 6.0
			for i in post_pts.size() - 1:
				var p0 := post_pts[i]
				var p1 := post_pts[i + 1]
				# hemp rope in a true catenary between the posts' eye bolts
				var sag := 0.3
				var rp := PackedVector3Array()
				var rr := PackedFloat32Array()
				for k in 17:
					var t := float(k) / 16.0
					rp.append(_catenary(p0, p1, sag, t))
					rr.append(0.0085)
				rope.tube(rp, rr, 6, Color(0.42, 0.33, 0.22), false)
				for k in 4:
					var t := (k + 0.5) / 4.0
					var hang := _catenary(p0, p1, sag, t)
					# each lantern hangs on a short cord from a wire hook
					var cord_len := 0.12 + 0.03 * float(k % 2)
					var p := hang + Vector3(0, -cord_len - 0.19, 0)
					rope.tube(PackedVector3Array([hang + Vector3(0, 0.012, 0), hang - Vector3(0, cord_len, 0)]), PackedFloat32Array([0.0035, 0.0035]), 4, Color(0.08, 0.07, 0.06), false)
					iron.cylinder(Transform3D(Basis(), hang - Vector3(0, cord_len + 0.012, 0)), 0.012, 0.012, 0.012, 6, Color(0.1, 0.1, 0.1))
					xforms.append(Transform3D(rx.basis.rotated(Vector3.UP, rng.randf_range(-0.2, 0.2)).scaled(Vector3.ONE * 0.62), p))
					var c := Color(1.0, 0.5, 0.6) if (k + i) % 2 == 0 else Color(1.0, 0.78, 0.52)
					colors.append(c)
					if light_i % 4 == 0:
						var l := OmniLight3D.new()
						l.light_color = Color(1.0, 0.7, 0.62)
						l.light_energy = 0.9
						l.omni_range = 5.0
						l.omni_attenuation = 1.4
						l.light_volumetric_fog_energy = 0.3
						l.light_specular = 0.08
						l.position = p
						node.add_child(l)
					light_i += 1
	posts.to_instance(node, Mats.surface("wood_dark", {"snow_threshold": 0.7}), "LanternPosts")
	footing.to_instance(node, Mats.surface("concrete"), "LanternFootings")
	iron.to_instance(node, Mats.surface("metal_dark", {"snow_threshold": 0.65}), "LanternIron", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var rmi := rope.to_instance(node, Mats.surface("vertex_paint", {"roughness": 0.9, "snow_threshold": 0.6}), "LanternRope", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if rmi:
		rmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Props.lantern_mesh()
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "HanamiLanternsMM"
	mmi.multimesh = mm
	mmi.material_override = Props.lantern_material("bonbori", 1.25)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mmi)

## Point on a hanging rope between a and b (parameter t), sagging `sag` m.
func _catenary(a: Vector3, b: Vector3, sag: float, t: float) -> Vector3:
	# cosh-shaped sag, normalised so the midpoint drops exactly `sag`
	var c := 2.2
	var u := (t - 0.5) * 2.0
	var drop := sag * (cosh(c) - cosh(c * u)) / (cosh(c) - 1.0)
	return a.lerp(b, t) - Vector3(0, drop, 0)

## Timber hanami post: concrete footing, octagonal tapered cedar shaft with two
## iron bands, a small pitched cap, a short cross-arm and eye bolts for the rope.
func _hanami_post(base: Vector3, b: Basis, posts: MB, footing: MB, iron: MB, rope: MB) -> void:
	var tint := Color(0.42, 0.3, 0.2).lerp(Color(0.34, 0.24, 0.16), rng.randf())
	footing.cylinder(Transform3D(Basis(), base - Vector3(0, 0.05, 0)), 0.16, 0.13, 0.24, 8, Color(0.8, 0.8, 0.78))
	var shaft := Transform3D(b.rotated(Vector3.UP, PI / 8.0), base + Vector3(0, 0.15, 0))
	posts.cylinder(shaft, 0.068, 0.058, 3.0, 8, tint)
	# pitched cap (kasagi) keeps rain out of the end grain
	posts.cylinder(Transform3D(b.rotated(Vector3.UP, PI / 4.0), base + Vector3(0, 3.15, 0)), 0.1, 0.1, 0.03, 4, tint * 0.8)
	posts.cylinder(Transform3D(b.rotated(Vector3.UP, PI / 4.0), base + Vector3(0, 3.18, 0)), 0.1, 0.005, 0.08, 4, tint * 0.8)
	for y: float in [0.45, 2.85]:
		iron.cylinder(Transform3D(Basis(), base + Vector3(0, y, 0)), 0.071 - y * 0.003, 0.071 - y * 0.003, 0.035, 10, Color(0.12, 0.12, 0.12))
	# cross-arm along the rope line, with a brace
	var ax := b.x.normalized()
	posts.box(Transform3D(b, base + Vector3(0, 3.0, 0)), Vector3(0.62, 0.07, 0.06), tint * 0.9)
	posts.tube(PackedVector3Array([base + Vector3(0, 2.62, 0), base + ax * 0.22 + Vector3(0, 2.96, 0)]), PackedFloat32Array([0.018, 0.016]), 5, tint * 0.9, false)
	posts.tube(PackedVector3Array([base + Vector3(0, 2.62, 0), base - ax * 0.22 + Vector3(0, 2.96, 0)]), PackedFloat32Array([0.018, 0.016]), 5, tint * 0.9, false)
	# rope wrapped round the post head
	rope.cylinder(Transform3D(Basis(), base + Vector3(0, 2.97, 0)), 0.064, 0.064, 0.05, 10, Color(0.42, 0.33, 0.22))
	iron.cylinder(Transform3D(Basis(), base + Vector3(0, 3.035, 0)), 0.012, 0.012, 0.03, 6, Color(0.1, 0.1, 0.1))

func _entrance_lanterns(town: Node3D) -> void:
	if town == null or not town.has_meta("lantern_spots"):
		return
	var spots: Array = town.get_meta("lantern_spots")
	var i := 0
	for sp: Dictionary in spots:
		var xf: Transform3D = sp["xf"]
		if not Occ.is_free(xf.origin, 0.25, xf.origin.y - 0.4, xf.origin.y + 0.4):
			continue
		Occ.add(xf.origin, 0.25, xf.origin.y - 0.4, xf.origin.y + 0.4, "lantern")
		var red := i % 3 != 2
		var col := Color(0.95, 0.16, 0.08) if red else Color(1.0, 0.92, 0.8)
		var ln := Props.lantern(node, xf.origin, col, i % 2 == 0, str(sp["text"]), 1.0, 0.8)
		ln.basis = xf.basis
		i += 1

func _vending() -> void:
	var izx := L.rail_xform() * Transform3D(Basis(), Vector3(8.9, 0, -L.ROW_NEAR))
	var spots: Array[Transform3D] = []   # the izakaya-corner pair is placed by the annex (town.gd)
	# a pair on each main-road sidewalk, backs against the building fronts
	for zz: float in [26.0, -31.0]:
		var sx := -1.0 if zz > 0.0 else 1.0
		for k in 2:
			var z := zz + k * 1.05
			var y := L.road_surface(sx * 5.6, z) + L.CURB_H * L.curb_factor(sx * 5.6, z)
			spots.append(Transform3D(Basis(Vector3.UP, -sx * PI * 0.5), Vector3(sx * 5.65, y, z)))
	var bins := MB.new()
	for i in spots.size():
		Props.vending_machine(node, spots[i], i, float(i))
		# two circles approximate the 1.0 x 0.74 m cabinet
		for ox: float in [-0.25, 0.25]:
			Occ.add(spots[i] * Vector3(ox, 0, -0.37), 0.4, 0.0, 1.9, "vending")
		if i % 2 == 1:
			Props.recycle_bin(bins, spots[i] * Transform3D(Basis(), Vector3(0.75, 0, 0)))
	bins.to_instance(node, Mats.surface("vertex_paint", {"snow_threshold": 0.7}), "RecycleBins")

# --------------------------------------------------------------------------
func _commit_tank() -> void:
	tank.to_instance(node, Mats.surface("metal_galv", {"albedo": Color(0.6, 0.62, 0.63), "albedo_b": Color(0.5, 0.52, 0.53),
		"metallic": 0.35, "roughness": 0.45, "rust": 0.25, "snow_threshold": 0.7}), "PoleTransformers")
	var lmi := leads.to_instance(node, Mats.surface("metal_dark", {"albedo": Color(0.05, 0.05, 0.055), "snow_threshold": 0.6, "metallic": 0.1, "roughness": 0.6}), "PoleLeads", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if lmi:
		lmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

func _commit() -> void:
	poles.to_instance(node, Mats.surface("concrete", {"albedo": Color(0.62, 0.62, 0.6), "grime": 0.5, "snow_threshold": 0.8}), "UtilityPoles")
	hardware.to_instance(node, Mats.surface("metal_galv", {"snow_threshold": 0.6}), "PoleHardware")
	ceramic.to_instance(node, Mats.surface("ceramic_white", {"snow_amount": 1.0, "snow_threshold": 0.8}), "Insulators", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var gm := ShaderMaterial.new()
	gm.shader = STRIPES
	gm.set_shader_parameter("axis", Vector3(0, 1, 0))
	gm.set_shader_parameter("skew", Vector3(0.5, 0, 0.5))
	gm.set_shader_parameter("stripe_width", 0.14)
	gm.set_shader_parameter("detail_tex", Mats.detail())
	guards.to_instance(node, gm, "PoleGuards")
	_commit_tank()
	var wmi := wires.to_instance(node, Mats.surface("metal_dark", {"albedo": Color(0.05, 0.05, 0.055), "snow_threshold": 0.55, "metallic": 0.2}), "PowerLines", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	wmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	lamps.to_instance(node, Mats.std_emissive("streetlamp_lens", Color(1.0, 0.85, 0.65), 3.0), "LampLenses", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var bolt := MB.new()
	bolt.cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO), 0.012, 0.012, 0.2, 5)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bolt.commit(Mats.surface("metal_dark"))
	mm.instance_count = bolt_xforms.size()
	for i in bolt_xforms.size():
		mm.set_instance_transform(i, bolt_xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "StepBoltsMM"
	mmi.multimesh = mm
	node.add_child(mmi)

## Road signs: 踏切あり (level crossing ahead) diamonds on the approaches and
## inverted-triangle 止まれ (stop) at each stop line.
func _signs() -> void:
	var plates := MB.new()
	for cfg in [[-1.0, 24.0, "diamond"], [1.0, -24.0, "diamond"], [-1.0, 9.6, "stop"], [1.0, -9.6, "stop"]]:
		var sx: float = cfg[0]
		var z: float = cfg[1]
		var kind: String = cfg[2]
		var x := sx * (L.ROAD_HALF + 0.45)
		var y0 := Terrain.sidewalk_collision_height(x, z)
		var base := Vector3(x, y0, z)
		Occ.add(base, 0.3, 0.0, 2.7, "sign")
		hardware.cylinder(Transform3D(Basis(), base), 0.035, 0.035, 2.7, 8)
		var face := Vector3(0, 0, signf(z))    # face oncoming traffic
		var b := Basis.looking_at(-face, Vector3.UP)
		var c := base + Vector3(0, 2.35, 0) + face * 0.05
		if kind == "diamond":
			plates.box(Transform3D(b * Basis(Vector3.FORWARD, PI * 0.25), c), Vector3(0.5, 0.5, 0.02), Color(1.0, 0.78, 0.05))
			Props.label(node, "踏切\nあり", Transform3D(b, c + face * 0.015), 0.11, Color(0.05, 0.05, 0.05), "gothic")
		else:
			var tri := MB.new()
			var p0 := c + Vector3(0, -0.32, 0)
			var right := b.x
			tri.tri(p0, c + Vector3(0, 0.22, 0) + right * 0.32, c + Vector3(0, 0.22, 0) - right * 0.32, face, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color(0.85, 0.08, 0.06))
			tri.tri(p0 - face * 0.02, c + Vector3(0, 0.22, 0) - right * 0.32 - face * 0.02, c + Vector3(0, 0.22, 0) + right * 0.32 - face * 0.02, -face, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color(0.5, 0.5, 0.5))
			tri.to_instance(node, Mats.surface("vertex_paint", {"snow_amount": 0.0, "roughness": 0.4}), "StopSign")
			Props.label(node, "止まれ", Transform3D(b, c + Vector3(0, 0.08, 0) + face * 0.015), 0.11, Color(1, 1, 1), "gothic")
		Terrain.add_box_collider(pole_body, Transform3D(Basis(), base + Vector3(0, 1.2, 0)), Vector3(0.1, 2.4, 0.1))
	plates.to_instance(node, Mats.surface("vertex_paint", {"snow_threshold": 0.7, "roughness": 0.35}), "SignPlates")
