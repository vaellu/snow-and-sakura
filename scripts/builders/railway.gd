## Double-track narrow-gauge railway: stained gravel ballast bed, creosoted
## timber sleepers with Pandrol-style baseplates and e-clips (chunked
## MultiMeshes with a distance LOD), weathered steel rails with fishplated
## joints, a panelled level-crossing deck, line-side fences and overhead
## catenary for the EMU's pantograph.
extends RefCounted

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const L := preload("res://scripts/proc/layout.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")
const Terrain := preload("res://scripts/builders/terrain.gd")
const RAIL_SHADER := preload("res://shaders/rail.gdshader")
const SLEEPER_SHADER := preload("res://shaders/sleeper.gdshader")

const SLEEPER_SPACING := 0.6
const JOINT_SLEEPERS := 42            # one fishplated joint every 25.2 m
const CHUNK_LEN := 15.0               # sleeper / fastening MultiMesh chunk length
const HW_NEAR := 38.0                 # detailed fastenings drawn up to here
const HW_FAR := 130.0                 # simple baseplates beyond, up to here
const MAST_SPACING := 38.0
const MAST_END := 58.0       # last masts just inside the boundary wall
const FENCE_END := 60.0
const PLATE_TOP := L.SLEEPER_H + 0.014  # sleeper-local height of the baseplate top
const RAIL_SEAT := L.SLEEPER_H + 0.02   # sleeper-local height of the rail foot

static func build(root: Node3D) -> Node3D:
	var rail := Node3D.new()
	rail.name = "Railway"
	rail.transform = L.rail_xform()
	root.add_child(rail)
	_ballast(rail)
	_sleepers(rail)
	_rails(rail)
	_joints(rail)
	_crossing_deck(rail)
	_fences(rail)
	_catenary(rail)
	_signals(rail)
	return rail

## Rail-frame x-range covered by the road (plus margin) at rail-frame z.
static func road_gap(zr: float, margin := 0.4) -> Vector2:
	var a := L.rail_x_at_world_x(-L.STREET_EDGE - margin, zr)
	var b := L.rail_x_at_world_x(L.STREET_EDGE + margin, zr)
	return Vector2(minf(a, b), maxf(a, b))

# --------------------------------------------------------------------------
# Ballast
# --------------------------------------------------------------------------
## Per-vertex tint of the ballast top: rust-brown staining under the rails,
## brake dust in the four-foot, paler clean stone on the shoulders.
static func _ballast_tint(x: float, z: float) -> Color:
	var t := Color(1, 1, 1)
	var nf := Terrain.n2(x * 1.3, z * 1.3 + 40.0)
	var nl := Terrain.n2(x * 0.11, z * 0.2 + 7.0)
	for zc: float in L.TRACK_CENTERS:
		var dc := absf(z - zc)
		if dc < L.GAUGE * 0.5 + 0.2:
			t = t * lerpf(0.74, 0.92, clampf(dc / (L.GAUGE * 0.5 + 0.2), 0.0, 1.0))
		for sd: float in [-1.0, 1.0]:
			var d := absf(z - (zc + sd * L.GAUGE * 0.5))
			var rust := exp(-d * d / (2.0 * 0.16 * 0.16)) * clampf(0.7 + nf * 0.9 + nl * 0.7, 0.0, 1.0)
			t = t.lerp(Color(0.9, 0.55, 0.34), rust * 0.85)
	var sh := smoothstep(2.6, 3.35, absf(z))
	t = t.lerp(Color(1.0, 0.99, 0.97), sh * 0.7)
	t.a = 1.0
	return t

static func _ballast_y(x: float, z: float) -> float:
	var fade := 1.0 - smoothstep(L.BALLAST_TOP_HALF - 0.3, L.BALLAST_TOP_HALF, absf(z))
	return L.BALLAST_TOP + Terrain.n2(x * 7.0, z * 7.0) * 0.014 * fade

## Triangle with per-vertex colours (MB.tri_n takes one colour per triangle).
static func _tri_vc(mb: MB, a: Array, b: Array, c: Array, n: Vector3) -> void:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var pc: Vector3 = c[0]
	var face := (pb - pa).cross(pc - pa)
	var order := [a, c, b] if face.dot(n) > 0.0 else [a, b, c]
	for v: Array in order:
		var p: Vector3 = v[0]
		mb._vert(p, n, Vector2(p.x, p.z), v[1])

static func _ballast(rail: Node3D) -> void:
	var mb := MB.new()
	var e := L.RAIL_EXTENT
	var th := L.BALLAST_TOP_HALF
	var nx := int(e * 2.0)
	var zs := PackedFloat32Array()
	var z := -th
	while z < th - 0.04:
		zs.append(z)
		z += 0.1
	zs.append(th)
	var grid: Array = []
	for i in nx + 1:
		var x := -e + 2.0 * e * float(i) / nx
		var col: Array = []
		for zz in zs:
			col.append([Vector3(x, _ballast_y(x, zz), zz), _ballast_tint(x, zz)])
		grid.append(col)
	for i in nx:
		for j in zs.size() - 1:
			var a: Array = grid[i][j]
			var b: Array = grid[i + 1][j]
			var c: Array = grid[i + 1][j + 1]
			var d: Array = grid[i][j + 1]
			_tri_vc(mb, a, b, c, Vector3.UP)
			_tri_vc(mb, a, c, d, Vector3.UP)
	# shoulders slope down to the formation
	for sg: float in [-1.0, 1.0]:
		var p0 := Vector3(-e, L.BALLAST_TOP, sg * th)
		var p1 := Vector3(e, L.BALLAST_TOP, sg * th)
		var p2 := Vector3(e, -0.05, sg * L.BALLAST_BOTTOM_HALF)
		var p3 := Vector3(-e, -0.05, sg * L.BALLAST_BOTTOM_HALF)
		var n := (p1 - p0).cross(p3 - p0).normalized()
		if n.y < 0.0:
			n = -n
		var cs := Color(1.0, 0.99, 0.97)
		_tri_vc(mb, [p0, cs], [p1, cs], [p2, cs], n)
		_tri_vc(mb, [p0, cs], [p2, cs], [p3, cs], n)
	var mesh := mb.commit(Mats.ballast())
	var mi := MeshInstance3D.new()
	mi.name = "Ballast"
	mi.mesh = mesh
	rail.add_child(mi)
	var body := Terrain.static_body(rail, "BallastBody", "gravel")
	Terrain.add_trimesh(body, mesh)

# --------------------------------------------------------------------------
# Sleepers and fastenings
# --------------------------------------------------------------------------
static func _sleeper_material() -> ShaderMaterial:
	return Mats.shader_mat("__sleeper", SLEEPER_SHADER, {
		"detail_tex": Mats.detail(), "micro_tex": Mats.micro(), "crack_tex": Mats.cracks(),
		"rail_z": L.GAUGE * 0.5})

## Timber sleeper, 200 x 140 x 2100 mm with chamfered top arrises.
static func _sleeper_mesh() -> ArrayMesh:
	var mb := MB.new()
	var hw := 0.1
	var h := L.SLEEPER_H
	var c := 0.016
	var prof := PackedVector2Array([Vector2(-hw, 0.0), Vector2(-hw, h - c), Vector2(-hw + c, h),
		Vector2(hw - c, h), Vector2(hw, h - c), Vector2(hw, 0.0)])
	# extrude along local X, turned onto the sleeper's long axis (rail-frame z)
	var xf := Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3.ZERO)
	mb.extrude(xf, prof, -1.05, 1.05, Color.WHITE, true)
	return mb.commit(_sleeper_material())

## Pandrol-style e-clip on the +z side of a rail seat at (0, PLATE_TOP, zr).
static func _eclip(mb: MB, zr: float, sd: float, col: Color) -> void:
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	for p: Vector3 in [Vector3(0.042, 0.022, 0.085), Vector3(-0.03, 0.022, 0.085), Vector3(-0.047, 0.029, 0.08),
			Vector3(-0.05, 0.036, 0.065), Vector3(-0.038, 0.037, 0.053), Vector3(-0.012, 0.034, 0.048),
			Vector3(0.014, 0.0295, 0.05)]:
		pts.append(Vector3(p.x, PLATE_TOP + p.y, zr + sd * p.z))
		rad.append(0.0078)
	mb.tube(pts, rad, 5, col, true)

static func _fastening_mesh(detailed: bool) -> ArrayMesh:
	var mb := MB.new()
	var plate_c := Color(0.85, 0.8, 0.76)
	var pad_c := Color(0.25, 0.25, 0.25)
	var clip_c := Color(0.62, 0.6, 0.58)
	for zr: float in [-L.GAUGE * 0.5, L.GAUGE * 0.5]:
		# cast baseplate and the rubber rail pad on it
		mb.box(Transform3D(Basis(), Vector3(0, L.SLEEPER_H + 0.007, zr)), Vector3(0.17, 0.014, 0.34), plate_c, true)
		for sd: float in [-1.0, 1.0]:
			# cast shoulders that house the clips
			mb.box(Transform3D(Basis(), Vector3(0, PLATE_TOP + 0.018, zr + sd * 0.085)), Vector3(0.06, 0.036, 0.03), plate_c, true)
		if not detailed:
			continue
		mb.box(Transform3D(Basis(), Vector3(0, PLATE_TOP + 0.003, zr)), Vector3(0.15, 0.006, 0.128), pad_c, true)
		for sd: float in [-1.0, 1.0]:
			_eclip(mb, zr, sd, clip_c)
			# coach screws with spring washers, one each end on the diagonal
			var sp := Vector3(0.05 * sd, PLATE_TOP, zr + sd * 0.135)
			mb.cylinder(Transform3D(Basis(), sp), 0.024, 0.024, 0.006, 8, clip_c)
			mb.cylinder(Transform3D(Basis(), sp + Vector3(0, 0.006, 0)), 0.017, 0.017, 0.012, 6, clip_c)
			mb.cylinder(Transform3D(Basis(), sp + Vector3(0, 0.018, 0)), 0.008, 0.006, 0.01, 6, clip_c)
	return mb.commit(Mats.surface("metal_dark", {"albedo": Color(0.2, 0.16, 0.13), "albedo_b": Color(0.1, 0.08, 0.07),
		"rust": 0.8, "roughness": 0.7, "metallic": 0.45, "snow_threshold": 0.88, "snow_patchiness": 0.62, "wetness": 0.6, "grime": 0.0}))

static func _mm_instance(parent: Node3D, name: String, mesh: Mesh, xforms: Array[Transform3D],
		colors: Array[Color] = [], shadows := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if not colors.is_empty():
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name
	mmi.multimesh = mm
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi

## x positions of the sleepers (shared by both tracks so the joints line up).
static func sleeper_xs() -> PackedFloat32Array:
	var xs := PackedFloat32Array()
	var e := L.RAIL_EXTENT - 1.0
	var x := -e
	while x < e:
		xs.append(x)
		x += SLEEPER_SPACING
	return xs

static func _sleepers(rail: Node3D) -> void:
	var sleeper_mesh := _sleeper_mesh()
	var near_mesh := _fastening_mesh(true)
	var far_mesh := _fastening_mesh(false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var xs := sleeper_xs()
	var e := L.RAIL_EXTENT - 1.0
	var n_chunks := int(ceil(2.0 * e / CHUNK_LEN))
	var s_x: Array = []
	var s_c: Array = []
	var f_x: Array = []
	for k in n_chunks:
		var a0: Array[Transform3D] = []
		var a1: Array[Color] = []
		var a2: Array[Transform3D] = []
		s_x.append(a0)
		s_c.append(a1)
		f_x.append(a2)
	for zc: float in L.TRACK_CENTERS:
		for i in xs.size():
			var x := xs[i] + rng.randf_range(-0.018, 0.018)
			var yaw := rng.randf_range(-0.012, 0.012)
			var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(x, L.BALLAST_TOP - 0.02, zc))
			var k := clampi(int((x + e) / CHUNK_LEN), 0, n_chunks - 1)
			# sleepers wholly under the crossing deck are never seen
			var g_a := road_gap(zc - 1.05, -0.3)
			var g_b := road_gap(zc + 1.05, -0.3)
			if x > maxf(g_a.x, g_b.x) and x < minf(g_a.y, g_b.y):
				continue
			(s_x[k] as Array[Transform3D]).append(xf)
			# creosote tone per sleeper; alpha carries a random seed for the shader
			var tone := rng.randf_range(0.75, 1.15)
			var warm := rng.randf_range(-0.06, 0.06)
			(s_c[k] as Array[Color]).append(Color(tone + warm, tone, tone - warm, rng.randf()))
			var gr := road_gap(zc, 0.2)
			if x > gr.x and x < gr.y:
				continue
			(f_x[k] as Array[Transform3D]).append(xf)
	for k in n_chunks:
		var sx: Array[Transform3D] = s_x[k]
		if sx.is_empty():
			continue
		var sc: Array[Color] = s_c[k]
		_mm_instance(rail, "SleepersMM_%d" % k, sleeper_mesh, sx, sc)
		var fx: Array[Transform3D] = f_x[k]
		if fx.is_empty():
			continue
		var near := _mm_instance(rail, "FasteningsMM_%d" % k, near_mesh, fx, [], false)
		near.visibility_range_end = HW_NEAR
		near.visibility_range_end_margin = 2.0
		var far := _mm_instance(rail, "BaseplatesMM_%d" % k, far_mesh, fx, [], false)
		far.visibility_range_begin = HW_NEAR
		far.visibility_range_begin_margin = 2.0
		far.visibility_range_end = HW_FAR

# --------------------------------------------------------------------------
# Rails and joints
# --------------------------------------------------------------------------
## 50N-style flat-bottom rail profile (z, y) with a rounded, crowned head.
static func rail_profile() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-0.0635, 0.0), Vector2(-0.0635, 0.011), Vector2(-0.012, 0.026), Vector2(-0.0085, 0.036),
		Vector2(-0.0085, 0.096), Vector2(-0.012, 0.103), Vector2(-0.0325, 0.11), Vector2(-0.0325, 0.142),
		Vector2(-0.0306, 0.1485), Vector2(-0.026, 0.1515), Vector2(-0.018, 0.153),
		Vector2(0.018, 0.153), Vector2(0.026, 0.1515), Vector2(0.0306, 0.1485),
		Vector2(0.0325, 0.142), Vector2(0.0325, 0.11), Vector2(0.012, 0.103), Vector2(0.0085, 0.096),
		Vector2(0.0085, 0.036), Vector2(0.012, 0.026), Vector2(0.0635, 0.011), Vector2(0.0635, 0.0)])

static func joint_xs() -> PackedFloat32Array:
	var xs := sleeper_xs()
	var out := PackedFloat32Array()
	var i := JOINT_SLEEPERS / 2
	while i < xs.size() - 1:
		out.append(xs[i] + SLEEPER_SPACING * 0.5)
		i += JOINT_SLEEPERS
	return out

static func _rails(rail: Node3D) -> void:
	var e := L.RAIL_EXTENT
	var j := joint_xs()
	for gs: float in [-1.0, 1.0]:
		var mat := ShaderMaterial.new()
		mat.shader = RAIL_SHADER
		mat.set_shader_parameter("detail_tex", Mats.detail())
		mat.set_shader_parameter("micro_tex", Mats.micro())
		mat.set_shader_parameter("head_y", L.RAIL_H)
		mat.set_shader_parameter("gauge_sign", gs)
		mat.set_shader_parameter("joint_spacing", SLEEPER_SPACING * JOINT_SLEEPERS)
		mat.set_shader_parameter("joint_offset", j[0] if j.size() > 0 else 0.0)
		var mb := MB.new()
		mb.extrude(Transform3D.IDENTITY, rail_profile(), -e, e, Color.WHITE, true)
		var mesh := mb.commit(mat)
		var y := L.RAIL_TOP - L.RAIL_H
		for zc: float in L.TRACK_CENTERS:
			# the gauge face of each rail looks toward its own track centre
			var side := -gs
			var mi := MeshInstance3D.new()
			mi.name = "Rail"
			mi.mesh = mesh
			mi.position = Vector3(0, y, zc + side * L.GAUGE * 0.5)
			rail.add_child(mi)

## Fishplated rail joints: a joint bar each side of the web and four
## bolts with nuts, between two sleepers.
static func _joints(rail: Node3D) -> void:
	var mb := MB.new()
	var y0 := L.RAIL_TOP - L.RAIL_H
	var col := Color(0.8, 0.76, 0.72)
	for x0 in joint_xs():
		var g := road_gap(0.0, 0.5)
		if x0 > g.x - 2.0 and x0 < g.y + 2.0:
			continue
		for zc: float in L.TRACK_CENTERS:
			for side: float in [-1.0, 1.0]:
				var zr: float = zc + side * L.GAUGE * 0.5
				for f: float in [-1.0, 1.0]:
					mb.box(Transform3D(Basis(), Vector3(x0, y0 + 0.066, zr + f * 0.0205)), Vector3(0.56, 0.056, 0.02), col)
					for bx: float in [-0.19, -0.065, 0.065, 0.19]:
						var o := Vector3(x0 + bx, y0 + 0.066, zr + f * 0.0305)
						var bb := Basis(Vector3.RIGHT, PI * 0.5 * f)
						if (bx > 0.0) == (f > 0.0):
							# hex nut and protruding thread
							mb.cylinder(Transform3D(bb, o), 0.017, 0.017, 0.014, 6, col)
							mb.cylinder(Transform3D(bb, o + Vector3(0, 0, f * 0.014)), 0.009, 0.008, 0.012, 6, col)
						else:
							# cup-head bolt
							mb.cylinder(Transform3D(bb, o), 0.017, 0.012, 0.012, 8, col)
	mb.to_instance(rail, Mats.surface("metal_dark", {"albedo": Color(0.22, 0.15, 0.1), "albedo_b": Color(0.11, 0.08, 0.06),
		"rust": 0.9, "roughness": 0.75, "metallic": 0.4, "snow_amount": 0.0, "wetness": 0.6}), "RailJoints", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

# --------------------------------------------------------------------------
# Level-crossing deck
# --------------------------------------------------------------------------
## Clip a convex polygon (rail-frame xz as Vector2(x, z)) to world |x| <= ext.
static func _clip_road(poly: PackedVector2Array, ext: float) -> PackedVector2Array:
	var b := L.rail_basis()
	var out := poly
	for sg: float in [1.0, -1.0]:
		var inp := out
		out = PackedVector2Array()
		var n := inp.size()
		for i in n:
			var p := inp[i]
			var q := inp[(i + 1) % n]
			var dp := ext - sg * (b.x.x * p.x + b.z.x * p.y)
			var dq := ext - sg * (b.x.x * q.x + b.z.x * q.y)
			if dp >= 0.0:
				out.append(p)
			if (dp >= 0.0) != (dq >= 0.0):
				out.append(p.lerp(q, dp / (dp - dq)))
	return out

## Solid slab under a convex outline, top at y1.
static func _slab(mb: MB, poly: PackedVector2Array, y0: float, y1: float, col: Color) -> void:
	var n := poly.size()
	if n < 3:
		return
	var cen := Vector3.ZERO
	for p in poly:
		cen += Vector3(p.x, 0, p.y)
	cen /= n
	for i in range(1, n - 1):
		mb.tri(Vector3(poly[0].x, y1, poly[0].y), Vector3(poly[i].x, y1, poly[i].y), Vector3(poly[i + 1].x, y1, poly[i + 1].y),
			Vector3.UP, poly[0], poly[i], poly[i + 1], col)
	for i in n:
		var p := poly[i]
		var q := poly[(i + 1) % n]
		if p.distance_to(q) < 0.002:
			continue
		var mid := Vector3((p.x + q.x) * 0.5, 0, (p.y + q.y) * 0.5)
		mb.quad_auto(Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y), mid - cen, col)

## Rubber and concrete crossing panels flush with the rail heads, with open
## flangeways beside every rail, steel edge angles and anchor bolts.
static func _crossing_deck(rail: Node3D) -> void:
	var conc := MB.new()
	var rub := MB.new()
	var steel := MB.new()
	var top := L.RAIL_TOP + 0.001
	var bot := L.RAIL_TOP - 0.05
	var g := L.GAUGE * 0.5
	var head := 0.0325
	var flange := 0.065
	var field := 0.012
	var c0: float = absf(L.TRACK_CENTERS[0])
	var strips: Array = []
	for zc: float in L.TRACK_CENTERS:
		strips.append([zc - g + head + flange, zc + g - head - flange, "gauge"])
	var mid := c0 - g - head - field
	strips.append([-mid, -0.005, "rubber"])
	strips.append([0.005, mid, "rubber"])
	var outer := c0 + g + head + field
	strips.append([-outer - 0.78, -outer, "rubber"])
	strips.append([outer, outer + 0.78, "rubber"])
	var ext := L.STREET_EDGE - 0.02
	for st: Array in strips:
		var s0: float = st[0]
		var s1: float = st[1]
		var kind: String = st[2]
		var mb := conc if kind == "gauge" else rub
		var p0 := s0 + (0.045 if kind == "gauge" else 0.0)
		var p1 := s1 - (0.045 if kind == "gauge" else 0.0)
		var seg := 1.0 if kind == "rubber" else 2.0
		var xa := minf(L.rail_x_at_world_x(-ext, s0), L.rail_x_at_world_x(-ext, s1))
		var xb := maxf(L.rail_x_at_world_x(ext, s0), L.rail_x_at_world_x(ext, s1))
		var u := floorf(xa / seg) * seg
		var idx := 0
		while u < xb:
			var poly := _clip_road(PackedVector2Array([Vector2(u + 0.004, p0), Vector2(u + seg - 0.004, p0),
				Vector2(u + seg - 0.004, p1), Vector2(u + 0.004, p1)]), ext)
			if poly.size() >= 3:
				var area := 0.0
				for i in poly.size():
					area += poly[i].cross(poly[(i + 1) % poly.size()])
				if absf(area) * 0.5 > 0.02:
					var tone := 0.92 + 0.16 * fposmod(sin(float(idx) * 12.9898 + s0 * 78.233) * 43758.5453, 1.0)
					_slab(mb, poly, bot, top, Color(tone, tone, tone))
					if kind == "rubber":
						# anchor bolts near the panel corners
						var pc := Vector2.ZERO
						for p in poly:
							pc += p
						pc /= poly.size()
						for p in poly:
							var bp := p.lerp(pc, 0.28)
							steel.cylinder(Transform3D(Basis(), Vector3(bp.x, top, bp.y)), 0.019, 0.016, 0.007, 6)
			u += seg
			idx += 1
		if kind == "gauge":
			# steel edge angles armouring both flangeway edges of the gauge panel
			for es: float in [s0, s1]:
				var sd := 1.0 if es == s0 else -1.0
				var x0 := maxf(L.rail_x_at_world_x(-ext, es), L.rail_x_at_world_x(-ext, es + sd * 0.05)) + 0.03
				var x1 := minf(L.rail_x_at_world_x(ext, es), L.rail_x_at_world_x(ext, es + sd * 0.05)) - 0.03
				steel.box_minmax(Transform3D.IDENTITY, Vector3(x0, top - 0.045, minf(es, es + sd * 0.045)),
					Vector3(x1, top, maxf(es, es + sd * 0.045)))
	conc.to_instance(rail, Mats.surface("concrete", {"albedo": Color(0.5, 0.5, 0.48), "albedo_b": Color(0.36, 0.36, 0.35),
		"snow_patchiness": 0.72, "wetness": 0.75, "grime": 0.6, "grain_amount": 0.7}), "CrossingPanelsConcrete")
	# moulded rubber panels: a 9 cm grid of tread blocks
	rub.to_instance(rail, Mats.surface("rubber", {"albedo": Color(0.1, 0.1, 0.105), "albedo_b": Color(0.05, 0.05, 0.055),
		"pattern": 4, "pattern_size": 0.09, "roughness": 0.8, "snow_patchiness": 0.75, "wetness": 0.8,
		"normal_strength": 0.3, "parallax_depth": 0.006}), "CrossingPanelsRubber")
	steel.to_instance(rail, Mats.surface("metal_galv", {"albedo": Color(0.42, 0.42, 0.43), "rust": 0.5,
		"snow_patchiness": 0.7, "wetness": 0.8}), "CrossingPanelSteel", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

static func _fences(rail: Node3D) -> void:
	var posts := MB.new()
	var mat := Mats.surface("fence_green")
	for zf: float in [-L.FENCE_Z, L.FENCE_Z]:
		var gap := road_gap(zf, 0.6)
		for seg in [Vector2(-FENCE_END, gap.x), Vector2(gap.y, FENCE_END)]:
			var s: Vector2 = seg
			if s.y - s.x < 1.0:
				continue
			var x := s.x
			while x <= s.y + 0.01:
				posts.box(Transform3D(Basis(), Vector3(x, 0.6, zf)), Vector3(0.06, 1.2, 0.06))
				x += 2.5
			for h: float in [0.35, 0.75, 1.15]:
				posts.box_minmax(Transform3D.IDENTITY, Vector3(s.x, h - 0.02, zf - 0.02), Vector3(s.y, h + 0.02, zf + 0.02))
			# chain-link-ish mesh panel (thin vertical wires)
			var wx := s.x
			while wx < s.y:
				posts.box(Transform3D(Basis(), Vector3(wx, 0.75, zf)), Vector3(0.008, 0.8, 0.008))
				wx += 0.25
	posts.to_instance(rail, mat, "Fences")
	var body := Terrain.static_body(rail, "FenceBody", "snow")
	for zf: float in [-L.FENCE_Z, L.FENCE_Z]:
		var gap := road_gap(zf, 0.6)
		var a := (-FENCE_END + gap.x) * 0.5
		var b := (gap.y + FENCE_END) * 0.5
		Terrain.add_box_collider(body, Transform3D(Basis(), Vector3(a, 0.8, zf)), Vector3(gap.x + FENCE_END, 1.6, 0.1))
		Terrain.add_box_collider(body, Transform3D(Basis(), Vector3(b, 0.8, zf)), Vector3(FENCE_END - gap.y, 1.6, 0.1))

static func _catenary(rail: Node3D) -> void:
	var steel := MB.new()
	var wires := MB.new()
	var mast_z := 5.3
	var beam_h := L.RAIL_TOP + 6.7
	var contact_h := L.RAIL_TOP + 5.1
	var messenger_h := L.RAIL_TOP + 6.1
	var xs: Array[float] = []
	var x := -MAST_END
	var g1 := road_gap(-mast_z, 1.5)
	var g2 := road_gap(mast_z, 1.5)
	while x <= MAST_END:
		var xx := x
		if xx > minf(g1.x, g2.x) and xx < maxf(g1.y, g2.y):
			xx = maxf(g1.y, g2.y) + 0.5
			x = xx
		xs.append(xx)
		x += MAST_SPACING
	for mx in xs:
		for side: float in [-1.0, 1.0]:
			Occ.add(L.rail_to_world(mx, mast_z * side), 0.4, 0.0, beam_h + 0.3, "mast")
			# H-section steel mast
			steel.box(Transform3D(Basis(), Vector3(mx, beam_h * 0.5, mast_z * side)), Vector3(0.22, beam_h + 0.2, 0.16))
			steel.box(Transform3D(Basis(), Vector3(mx, 0.2, mast_z * side)), Vector3(0.6, 0.4, 0.6))
		# lattice cross beam
		steel.box(Transform3D(Basis(), Vector3(mx, beam_h, 0)), Vector3(0.12, 0.12, mast_z * 2.0 + 0.4))
		steel.box(Transform3D(Basis(), Vector3(mx, beam_h - 0.5, 0)), Vector3(0.1, 0.1, mast_z * 2.0 + 0.4))
		var zz := -mast_z
		var up := true
		while zz < mast_z - 0.01:
			var a := Vector3(mx, beam_h - (0.5 if up else 0.0), zz)
			var b := Vector3(mx, beam_h - (0.0 if up else 0.5), zz + 0.6)
			steel.cylinder_between(a, b, 0.025, 0.025, 4)
			zz += 0.6
			up = not up
		for zc: float in L.TRACK_CENTERS:
			# drop tube + insulator
			steel.cylinder_between(Vector3(mx, beam_h - 0.5, zc), Vector3(mx, messenger_h - 0.05, zc), 0.03, 0.03, 6)
			steel.cylinder_between(Vector3(mx, messenger_h, zc), Vector3(mx, contact_h, zc + 0.2), 0.02, 0.02, 4)
	# wires (messenger with sag, contact wire zig-zag, droppers)
	for i in xs.size() - 1:
		var x0 := xs[i]
		var x1 := xs[i + 1]
		for zc: float in L.TRACK_CENTERS:
			var stagger0 := 0.2 if i % 2 == 0 else -0.2
			var stagger1 := -stagger0
			var mpts := PackedVector3Array()
			var mrad := PackedFloat32Array()
			var cpts := PackedVector3Array()
			var crad := PackedFloat32Array()
			var segs := 10
			for k in segs + 1:
				var t := float(k) / segs
				var px := lerpf(x0, x1, t)
				var sag := 4.0 * t * (1.0 - t) * 0.55
				mpts.append(Vector3(px, messenger_h - sag, zc + lerpf(stagger0, stagger1, t) * 0.3))
				mrad.append(0.011)
				cpts.append(Vector3(px, contact_h, zc + lerpf(stagger0, stagger1, t)))
				crad.append(0.013)
				if k > 0 and k < segs:
					wires.cylinder_between(cpts[k], mpts[k], 0.004, 0.004, 3, Color.WHITE, false)
			wires.tube(mpts, mrad, 5)
			wires.tube(cpts, crad, 5)
	steel.to_instance(rail, Mats.surface("metal_galv", {"snow_threshold": 0.7}), "CatenaryMasts")
	var wmi := wires.to_instance(rail, Mats.surface("metal_dark", {"snow_threshold": 0.85, "metallic": 0.9, "roughness": 0.35}), "CatenaryWires")
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Three-aspect block signals guarding the crossing, one per running direction.
static func _signals(rail: Node3D) -> void:
	var post := MB.new()
	var head := MB.new()
	var lens_cols := [Color(1.0, 0.1, 0.05), Color(1.0, 0.65, 0.05), Color(0.1, 1.0, 0.55)]
	var lit_index := 2
	for cfg in [[-56.0, -1.9, -1.0], [56.0, 1.9, 1.0]]:
		var sx: float = cfg[0]
		var zc: float = cfg[1]
		var face: float = cfg[2]           # lenses face the approaching train (-x for +x trains)
		var sz := zc + signf(zc) * 2.5
		var base := Vector3(sx, 0.0, sz)
		post.cylinder(Transform3D(Basis(), base), 0.09, 0.08, 4.6, 10)
		post.box(Transform3D(Basis(), base + Vector3(0, 0.15, 0)), Vector3(0.5, 0.3, 0.5))
		var hc := base + Vector3(0, 4.2, 0)
		head.box(Transform3D(Basis(), hc), Vector3(0.28, 1.25, 0.5))
		for k in 3:
			var ly := hc.y + 0.38 - k * 0.38
			var lp := Vector3(sx + face * 0.15, ly, sz)
			var lens := MB.new()
			lens.cylinder(Transform3D(Basis(Vector3.FORWARD, -face * PI * 0.5), lp), 0.1, 0.1, 0.02, 16)
			var on: bool = (2 - k) == lit_index
			var col: Color = lens_cols[2 - k]
			var m := Mats.std_emissive("signal_%d_%s" % [k, str(on)], col if on else col * 0.12, 8.0 if on else 0.0)
			lens.to_instance(rail, m, "SignalLens", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			head.box(Transform3D(Basis(), Vector3(sx + face * 0.22, ly + 0.11, sz)), Vector3(0.16, 0.02, 0.26))
			if on:
				var ol := OmniLight3D.new()
				ol.light_color = col
				ol.light_energy = 1.2
				ol.omni_range = 4.0
				ol.light_volumetric_fog_energy = 0.8
				ol.position = lp + Vector3(face * 0.3, 0, 0)
				rail.add_child(ol)
	post.to_instance(rail, Mats.surface("metal_galv", {"snow_threshold": 0.7}), "SignalPosts")
	head.to_instance(rail, Mats.surface("metal_dark", {"snow_threshold": 0.7}), "SignalHeads")
