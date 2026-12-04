## Procedural mesh construction helper wrapping SurfaceTool.
## All primitives are auto-wound (Godot front faces are clockwise) using the
## supplied normal, carry meter-based UVs and per-vertex colour (used by shaders
## as tint / material-region masks), and get tangents on commit.
extends RefCounted

var st := SurfaceTool.new()
var vcount := 0
var color := Color.WHITE
## When true every vertex also carries UV2 (set via `uv2`). Must be decided
## before the first vertex is added.
var use_uv2 := false
var uv2 := Vector2.ZERO
var _face_n := Vector3.UP
## Z-fighting audit (enabled by --verify): every box() face is recorded and
## transformed to world space when the mesh is instanced.
static var audit_enabled := false
static var audit_faces: Array = []
static var _box_id := 0
static var _quad_id := 0
static var audit_checked := 0
var _faces_local: Array = []
## Depth layering: every box is inflated by a sub-2 mm amount that grows as the
## box gets thinner, plus a small per-box step. Coplanar faces of different
## boxes (a trim board flush on a wall, a snow cap on a parapet, two abutting
## walls) therefore never share a depth and cannot z-fight; the thinner detail
## always wins. Disable for geometry that must stay exact.
var zbias := true
var _in_box := false

func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

func is_empty() -> bool:
	return vcount == 0

# --------------------------------------------------------------------------
# Low level
# --------------------------------------------------------------------------
func _vert(p: Vector3, n: Vector3, uv: Vector2, c: Color) -> void:
	# never emit a zero/NaN normal: a single NaN texel poisons reflection-probe
	# cubemaps (their mip filtering spreads it everywhere).
	if not n.is_finite() or n.length_squared() < 1e-10:
		n = _face_n if _face_n.length_squared() > 1e-10 else Vector3.UP
	st.set_color(c)
	st.set_normal(n)
	st.set_uv(uv)
	if use_uv2:
		st.set_uv2(uv2)
	st.add_vertex(p)
	vcount += 1

## Triangle with explicit per-vertex normals; orientation corrected against the
## average normal so callers never have to think about winding.
func tri_n(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, col: Color = color) -> void:
	var face := (b - a).cross(c - a)
	if face.length_squared() < 1e-14:
		return   # degenerate triangle: skip
	_face_n = face.normalized()
	if _face_n.dot(na + nb + nc) < 0.0:
		_face_n = -_face_n
	if face.dot(na + nb + nc) > 0.0:
		_vert(a, na, ua, col); _vert(c, nc, uc, col); _vert(b, nb, ub, col)
	else:
		_vert(a, na, ua, col); _vert(b, nb, ub, col); _vert(c, nc, uc, col)

func tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua := Vector2.ZERO,
		ub := Vector2.ZERO, uc := Vector2.ZERO, col: Color = color) -> void:
	tri_n(a, b, c, n, n, n, ua, ub, uc, col)

## Quad a-b-c-d (in order around the perimeter).
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3,
		ua := Vector2(0, 0), ub := Vector2(1, 0), uc := Vector2(1, 1), ud := Vector2(0, 1),
		col: Color = color) -> void:
	if audit_enabled and not _in_box and (a + c - b - d).length_squared() < 1e-6:
		var gn := (b - a).cross(d - a)
		if gn.length_squared() > 1e-10:
			_quad_id -= 1	# separate counter: auditing must not shift box ids
			_faces_local.append([(a + b + c + d) * 0.25, gn.normalized(), (b - a) * 0.5, (d - a) * 0.5, _quad_id])
	tri(a, b, c, n, ua, ub, uc, col)
	tri(a, c, d, n, ua, uc, ud, col)

## Quad with automatic flat normal (pointing to `facing` side if given).
func quad_auto(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing := Vector3.ZERO,
		col: Color = color) -> void:
	var n := (b - a).cross(d - a)
	if n.length_squared() < 1e-12:
		n = (c - a).cross(d - b)
	if n.length_squared() < 1e-12:
		n = facing if facing != Vector3.ZERO else Vector3.UP
	n = n.normalized()
	if facing != Vector3.ZERO and n.dot(facing) < 0.0:
		n = -n
	var u := (b - a).normalized()
	var v := n.cross(u)
	quad(a, b, c, d, n, Vector2(a.dot(u), a.dot(v)), Vector2(b.dot(u), b.dot(v)),
		Vector2(c.dot(u), c.dot(v)), Vector2(d.dot(u), d.dot(v)), col)

# --------------------------------------------------------------------------
# Primitives
# --------------------------------------------------------------------------
## Axis aligned box in the local space of `xf`, centred on xf.origin.
func box(xf: Transform3D, size: Vector3, col: Color = color, skip_bottom := false) -> void:
	_box_id += 1
	if zbias:
		var mn := minf(size.x, minf(size.y, size.z))
		var mx := maxf(size.x, maxf(size.y, size.z))
		var md := size.x + size.y + size.z - mn - mx
		var hsh := ((_box_id * 2654435761) >> 13) % 23
		var base_e := 0.0003 + 0.0011 / (1.0 + 15.0 * mn) + 0.0004 / (1.0 + 3.0 * md) + 0.00025 / (1.0 + 0.7 * mx)
		# deterministic de-confliction: step to the next depth level while any
		# face would coincide with an overlapping face already placed in this
		# layer space (one building, or one builder's local frame)
		var e := base_e + 0.00003 * float(hsh)
		for attempt in 23:
			e = base_e + 0.00003 * float((hsh + attempt) % 23)
			if not _plane_conflict(xf, size * 0.5 + Vector3.ONE * e):
				break
		_plane_register(xf, size * 0.5 + Vector3.ONE * e)
		size += Vector3.ONE * 2.0 * e
	var h := size * 0.5
	var b := xf.basis
	var o := xf.origin
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	]
	_in_box = true
	for f in faces:
		var n: Vector3 = f[0]
		if skip_bottom and n.y < -0.5:
			continue
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := n * h
		var du := u * h
		var dv := v * h
		var p0 := c - du - dv
		var p1 := c + du - dv
		var p2 := c + du + dv
		var p3 := c - du + dv
		var su := u.dot(size)
		var sv := v.dot(size)
		var wn := (b * n).normalized()
		if audit_enabled:
			_faces_local.append([o + b * c, wn, b * du, b * dv, _box_id])
		quad(o + b * p0, o + b * p1, o + b * p2, o + b * p3, wn,
			Vector2(0, 0), Vector2(su, 0), Vector2(su, sv), Vector2(0, sv), col)
	_in_box = false

## World-space plane registry used by the box depth layering. Builders whose
## meshes live in a local frame set layer_xform to that frame's world
## transform, so neighbouring buildings are de-conflicted against each other.
static var _planes: Dictionary = {}
static var layer_xform := Transform3D.IDENTITY
const _PLANE_Q := 0.00002

static func _box_faces(lxf: Transform3D, h: Vector3) -> Array:
	var out: Array = []
	var xf := layer_xform * lxf
	var b := xf.basis
	for f in [[Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
			[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
			[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0)]]:
		var n: Vector3 = f[0]
		var c: Vector3 = xf.origin + b * (n * h)
		var wn := (b * n).normalized()
		out.append([c, wn, b * ((f[1] as Vector3) * h), b * ((f[2] as Vector3) * h)])
	return out

static func _plane_key(wn: Vector3, d: float) -> String:
	return "%d,%d,%d,%d" % [roundi(wn.x * 50.0), roundi(wn.y * 50.0), roundi(wn.z * 50.0), roundi(d / _PLANE_Q)]

func _plane_conflict(xf: Transform3D, h: Vector3) -> bool:
	for f in _box_faces(xf, h):
		var wn: Vector3 = f[1]
		var d := wn.dot(f[0])
		var k0 := roundi(d / _PLANE_Q)
		for k in [k0 - 1, k0, k0 + 1]:
			var key := "%d,%d,%d,%d" % [roundi(wn.x * 50.0), roundi(wn.y * 50.0), roundi(wn.z * 50.0), k]
			if not _planes.has(key):
				continue
			for g in _planes[key]:
				if _rect_overlap([f[0], wn, f[2], f[3]], g) > 0.0002:
					return true
	return false

func _plane_register(xf: Transform3D, h: Vector3) -> void:
	for f in _box_faces(xf, h):
		var wn: Vector3 = f[1]
		var key := _plane_key(wn, wn.dot(f[0]))
		if not _planes.has(key):
			_planes[key] = []
		_planes[key].append([f[0], wn, f[2], f[3]])

## Box given by two corner points in local frame of xf.
func box_minmax(xf: Transform3D, mn: Vector3, mx: Vector3, col: Color = color, skip_bottom := false) -> void:
	box(xf * Transform3D(Basis(), (mn + mx) * 0.5), (mx - mn).abs(), col, skip_bottom)

## Cylinder / cone frustum along local +Y, base at xf.origin.
func cylinder(xf: Transform3D, r0: float, r1: float, h: float, segs := 12,
		col: Color = color, cap_top := true, cap_bottom := false) -> void:
	var b := xf.basis
	var o := xf.origin
	var slope := (r0 - r1) / maxf(h, 0.0001)
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var n0 := (b * (d0 + Vector3(0, slope, 0))).normalized()
		var n1 := (b * (d1 + Vector3(0, slope, 0))).normalized()
		var p0 := o + b * (d0 * r0)
		var p1 := o + b * (d1 * r0)
		var p2 := o + b * (d1 * r1 + Vector3(0, h, 0))
		var p3 := o + b * (d0 * r1 + Vector3(0, h, 0))
		var u0 := float(i) / segs * TAU * r0
		var u1 := float(i + 1) / segs * TAU * r0
		tri_n(p0, p1, p2, n0, n1, n1, Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, h), col)
		tri_n(p0, p2, p3, n0, n1, n0, Vector2(u0, 0), Vector2(u1, h), Vector2(u0, h), col)
		if cap_top and r1 > 0.0:
			var ct := o + b * Vector3(0, h, 0)
			tri(ct, p3, p2, (b * Vector3.UP).normalized(), Vector2(0, 0), Vector2(d0.x, d0.z) * r1, Vector2(d1.x, d1.z) * r1, col)
		if cap_bottom and r0 > 0.0:
			tri(o, p0, p1, (b * Vector3.DOWN).normalized(), Vector2(0, 0), Vector2(d0.x, d0.z) * r0, Vector2(d1.x, d1.z) * r0, col)

## Cylinder between two arbitrary points.
func cylinder_between(a: Vector3, b: Vector3, r0: float, r1: float, segs := 8,
		col: Color = color, caps := true) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.0001:
		return
	var y := d / l
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	cylinder(Transform3D(Basis(x, y, z), a), r0, r1, l, segs, col, caps, caps)

## Surface of revolution around local Y. profile: Array of Vector2(radius, y).
func lathe(xf: Transform3D, profile: PackedVector2Array, segs := 16, col: Color = color) -> void:
	var b := xf.basis
	var o := xf.origin
	var n_prof := profile.size()
	# profile normals (2D perpendicular, smoothed)
	var pn := PackedVector2Array()
	pn.resize(n_prof)
	for j in n_prof:
		var a := profile[maxi(j - 1, 0)]
		var c := profile[mini(j + 1, n_prof - 1)]
		var t := (c - a).normalized()
		pn[j] = Vector2(t.y, -t.x)
	var vlen := 0.0
	var vcoords := PackedFloat32Array([0.0])
	for j in range(1, n_prof):
		vlen += profile[j].distance_to(profile[j - 1])
		vcoords.append(vlen)
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		var c0 := Vector2(cos(a0), sin(a0))
		var c1 := Vector2(cos(a1), sin(a1))
		for j in range(n_prof - 1):
			var pa := profile[j]
			var pb := profile[j + 1]
			var v00 := o + b * Vector3(c0.x * pa.x, pa.y, c0.y * pa.x)
			var v10 := o + b * Vector3(c1.x * pa.x, pa.y, c1.y * pa.x)
			var v11 := o + b * Vector3(c1.x * pb.x, pb.y, c1.y * pb.x)
			var v01 := o + b * Vector3(c0.x * pb.x, pb.y, c0.y * pb.x)
			var na := pn[j]
			var nb := pn[j + 1]
			var n00 := (b * Vector3(c0.x * na.x, na.y, c0.y * na.x)).normalized()
			var n10 := (b * Vector3(c1.x * na.x, na.y, c1.y * na.x)).normalized()
			var n11 := (b * Vector3(c1.x * nb.x, nb.y, c1.y * nb.x)).normalized()
			var n01 := (b * Vector3(c0.x * nb.x, nb.y, c0.y * nb.x)).normalized()
			var u0 := float(i) / segs
			var u1 := float(i + 1) / segs
			var uv00 := Vector2(u0, vcoords[j]); var uv10 := Vector2(u1, vcoords[j])
			var uv11 := Vector2(u1, vcoords[j + 1]); var uv01 := Vector2(u0, vcoords[j + 1])
			if pa.x > 0.0001:
				tri_n(v00, v10, v11, n00, n10, n11, uv00, uv10, uv11, col)
			if pb.x > 0.0001:
				tri_n(v00, v11, v01, n00, n11, n01, uv00, uv11, uv01, col)

## Tube along a polyline with per-point radius (parallel-transport frames).
func tube(points: PackedVector3Array, radii: PackedFloat32Array, segs := 6,
		col: Color = color, cap_end := true) -> void:
	var n := points.size()
	if n < 2:
		return
	var tangents: Array[Vector3] = []
	for i in n:
		var t: Vector3
		if i == 0:
			t = points[1] - points[0]
		elif i == n - 1:
			t = points[n - 1] - points[n - 2]
		else:
			t = points[i + 1] - points[i - 1]
		tangents.append(t.normalized())
	var ref := Vector3.UP if absf(tangents[0].y) < 0.9 else Vector3.RIGHT
	var nrm := tangents[0].cross(ref).normalized()
	var rings: Array = []
	var dist := 0.0
	for i in n:
		if i > 0:
			var axis := tangents[i - 1].cross(tangents[i])
			if axis.length() > 0.00001:
				var ang := tangents[i - 1].angle_to(tangents[i])
				nrm = nrm.rotated(axis.normalized(), ang)
			dist += points[i].distance_to(points[i - 1])
		var bin := tangents[i].cross(nrm).normalized()
		var ring: Array = []
		for s in segs + 1:
			var a := TAU * float(s) / segs
			var dir := nrm * cos(a) + bin * sin(a)
			ring.append([points[i] + dir * radii[i], dir, Vector2(float(s) / segs, dist)])
		rings.append(ring)
	for i in n - 1:
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		for s in segs:
			var a: Array = r0[s]; var b: Array = r0[s + 1]
			var c: Array = r1[s + 1]; var d: Array = r1[s]
			tri_n(a[0], b[0], c[0], a[1], b[1], c[1], a[2], b[2], c[2], col)
			tri_n(a[0], c[0], d[0], a[1], c[1], d[1], a[2], c[2], d[2], col)
	if cap_end and radii[n - 1] > 0.0005:
		var last: Array = rings[n - 1]
		var cn := tangents[n - 1]
		for s in segs:
			var a: Array = last[s]; var b: Array = last[s + 1]
			tri(points[n - 1], a[0], b[0], cn, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, col)

## Extrude a closed 2D profile (in the local YZ plane: Vector2(z, y)) along local X.
func extrude(xf: Transform3D, profile: PackedVector2Array, x0: float, x1: float,
		col: Color = color, caps := true, smooth := false) -> void:
	var b := xf.basis
	var o := xf.origin
	var n := profile.size()
	var perim := 0.0
	for i in n:
		var p := profile[i]
		var q := profile[(i + 1) % n]
		var e := q - p
		var en := Vector2(e.y, -e.x).normalized()
		# make outward: compare with centroid
		var cen := Vector2.ZERO
		for k in profile:
			cen += k
		cen /= n
		if en.dot((p + q) * 0.5 - cen) < 0.0:
			en = -en
		var nn := (b * Vector3(0, en.y, en.x)).normalized()
		var na := nn
		var nb := nn
		if smooth:
			var pr := profile[(i - 1 + n) % n]
			var qn := profile[(i + 2) % n]
			var ea := p - pr
			var eb := qn - q
			var ena := Vector2(ea.y, -ea.x).normalized()
			var enb := Vector2(eb.y, -eb.x).normalized()
			if ena.dot(en) < 0.0: ena = -ena
			if enb.dot(en) < 0.0: enb = -enb
			na = (b * Vector3(0, (en.y + ena.y), (en.x + ena.x))).normalized()
			nb = (b * Vector3(0, (en.y + enb.y), (en.x + enb.x))).normalized()
		var l := e.length()
		var a0 := o + b * Vector3(x0, p.y, p.x)
		var a1 := o + b * Vector3(x1, p.y, p.x)
		var b1 := o + b * Vector3(x1, q.y, q.x)
		var b0 := o + b * Vector3(x0, q.y, q.x)
		var uv_a0 := Vector2(x0, perim); var uv_a1 := Vector2(x1, perim)
		var uv_b1 := Vector2(x1, perim + l); var uv_b0 := Vector2(x0, perim + l)
		tri_n(a0, a1, b1, na, na, nb, uv_a0, uv_a1, uv_b1, col)
		tri_n(a0, b1, b0, na, nb, nb, uv_a0, uv_b1, uv_b0, col)
		perim += l
	if caps:
		var idx := Geometry2D.triangulate_polygon(profile)
		for x in [x0, x1]:
			var cn := (b * Vector3(1 if x == x1 else -1, 0, 0)).normalized()
			for t in range(0, idx.size(), 3):
				var p0 := profile[idx[t]]; var p1 := profile[idx[t + 1]]; var p2 := profile[idx[t + 2]]
				tri(o + b * Vector3(x, p0.y, p0.x), o + b * Vector3(x, p1.y, p1.x), o + b * Vector3(x, p2.y, p2.x),
					cn, Vector2(p0.x, p0.y), Vector2(p1.x, p1.y), Vector2(p2.x, p2.y), col)

## Height-field grid. f(x,z)->height. Bounds in local XZ.
func grid(xf: Transform3D, x0: float, z0: float, x1: float, z1: float, nx: int, nz: int,
		height_fn: Callable, col: Color = color) -> void:
	var pts: Array = []
	for j in nz + 1:
		var row: Array = []
		for i in nx + 1:
			var x := lerpf(x0, x1, float(i) / nx)
			var z := lerpf(z0, z1, float(j) / nz)
			row.append(Vector3(x, height_fn.call(x, z), z))
		pts.append(row)
	var cells: Array = []
	for j in nz + 1:
		var crow: Array = []
		for i in nx + 1:
			var p: Vector3 = pts[j][i]
			var pl: Vector3 = pts[j][maxi(i - 1, 0)]
			var pr: Vector3 = pts[j][mini(i + 1, nx)]
			var pd: Vector3 = pts[maxi(j - 1, 0)][i]
			var pu: Vector3 = pts[mini(j + 1, nz)][i]
			var nrm := (pu - pd).cross(pr - pl).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			crow.append([p, nrm])
		cells.append(crow)
	pts = cells
	for j in nz:
		for i in nx:
			var a: Array = pts[j][i]; var b: Array = pts[j][i + 1]
			var c: Array = pts[j + 1][i + 1]; var d: Array = pts[j + 1][i]
			var wa: Vector3 = xf * (a[0] as Vector3); var wb: Vector3 = xf * (b[0] as Vector3)
			var wc: Vector3 = xf * (c[0] as Vector3); var wd: Vector3 = xf * (d[0] as Vector3)
			var na: Vector3 = (xf.basis * (a[1] as Vector3)).normalized()
			var nb: Vector3 = (xf.basis * (b[1] as Vector3)).normalized()
			var nc: Vector3 = (xf.basis * (c[1] as Vector3)).normalized()
			var nd: Vector3 = (xf.basis * (d[1] as Vector3)).normalized()
			var ua := Vector2((a[0] as Vector3).x, (a[0] as Vector3).z)
			var ub := Vector2((b[0] as Vector3).x, (b[0] as Vector3).z)
			var uc := Vector2((c[0] as Vector3).x, (c[0] as Vector3).z)
			var ud := Vector2((d[0] as Vector3).x, (d[0] as Vector3).z)
			tri_n(wa, wb, wc, na, nb, nc, ua, ub, uc, col)
			tri_n(wa, wc, wd, na, nc, nd, ua, uc, ud, col)

## Flat rectangle (e.g. a window pane) centred at `center`, spanning `w` along
## `right` and `h` along `up`, facing `right x up`... auto-oriented toward
## `facing`. UV is metres from the bottom-left corner, UV2 = (w, h).
func panel(center: Vector3, right: Vector3, up: Vector3, w: float, h: float, facing: Vector3,
		col: Color = color) -> void:
	var r := right.normalized() * w * 0.5
	var u := up.normalized() * h * 0.5
	var a := center - r - u
	var b := center + r - u
	var c := center + r + u
	var d := center - r + u
	var prev := uv2
	uv2 = Vector2(w, h)
	quad(a, b, c, d, facing.normalized(), Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h), col)
	uv2 = prev

# --------------------------------------------------------------------------
func commit(material: Material = null) -> ArrayMesh:
	if vcount == 0:
		return null
	st.generate_tangents()
	var m := st.commit()
	if material:
		m.surface_set_material(0, material)
	return m

## Convenience: commit to a MeshInstance3D added under parent.
func to_instance(parent: Node, material: Material, name := "Mesh",
		shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_ON) -> MeshInstance3D:
	var m := commit(material)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = m
	mi.cast_shadow = shadows
	parent.add_child(mi)
	if audit_enabled and not _faces_local.is_empty():
		audit_faces.append([mi, _faces_local.duplicate()])
	return mi

## Pairs of same-facing, coplanar (< 3 mm) faces from different boxes whose
## rectangles overlap: these z-fight and make textures flicker.
static func zfight_audit(min_area := 0.0005) -> Array:
	var faces: Array = []
	for rec in audit_faces:
		var mi = rec[0]
		if not is_instance_valid(mi) or not (mi as MeshInstance3D).is_visible_in_tree():
			continue
		var g: Transform3D = (mi as MeshInstance3D).global_transform
		var label := "%s/%s" % [(mi as Node).get_parent().name, (mi as Node).name]
		for f in rec[1]:
			var wc: Vector3 = g * (f[0] as Vector3)
			var wn: Vector3 = (g.basis * (f[1] as Vector3)).normalized()
			if wn.y < -0.5 and wc.y < 0.05:
				continue	# undersides resting on the ground are never seen
			faces.append([wc, wn, g.basis * (f[2] as Vector3), g.basis * (f[3] as Vector3), f[4], label])
	audit_checked = faces.size()
	var buckets := {}
	for i in faces.size():
		var f: Array = faces[i]
		var n: Vector3 = f[1]
		var d := n.dot(f[0]) / 0.004
		var kb := "%d,%d,%d," % [roundi(n.x * 50.0), roundi(n.y * 50.0), roundi(n.z * 50.0)]
		var k0 := floori(d)
		for k in [k0, k0 + 1 if d - k0 > 0.5 else k0 - 1]:
			var key: String = kb + str(k)
			if not buckets.has(key):
				buckets[key] = []
			buckets[key].append(i)
	var out: Array = []
	var seen := {}
	for key in buckets:
		var idx: Array = buckets[key]
		if idx.size() < 2:
			continue
		for a in idx.size():
			var fa: Array = faces[idx[a]]
			for b in range(a + 1, idx.size()):
				var fb: Array = faces[idx[b]]
				if fa[4] == fb[4]:
					continue
				if absf((fa[1] as Vector3).dot((fb[0] as Vector3) - (fa[0] as Vector3))) > 0.00001:
					continue
				var pk := Vector2i(mini(idx[a], idx[b]), maxi(idx[a], idx[b]))
				if seen.has(pk):
					continue
				seen[pk] = true
				var area := _rect_overlap(fa, fb)
				if area > min_area:
					out.append([fa[5], fb[5], fa[0], snappedf(area, 0.0001), fb[0], fa[1], (fa[2] as Vector3).length() * 2.0, (fa[3] as Vector3).length() * 2.0, (fb[2] as Vector3).length() * 2.0, (fb[3] as Vector3).length() * 2.0])
	return out

## Approximate overlap area of two coplanar rectangles (centre, half-axes u, v).
static func _rect_overlap(fa: Array, fb: Array) -> float:
	var n: Vector3 = fa[1]
	var ax := (fa[2] as Vector3)
	if ax.length() < 1e-6:
		return 0.0
	var e1 := ax.normalized()
	var e2 := n.cross(e1).normalized()
	var pa := _proj(fa, e1, e2)
	var pb := _proj(fb, e1, e2)
	if not _sat(pa, pb):
		return 0.0
	# bounding overlap in the face frame (exact for aligned rectangles)
	var a0 := Vector2(INF, INF)
	var a1 := Vector2(-INF, -INF)
	var b0 := Vector2(INF, INF)
	var b1 := Vector2(-INF, -INF)
	for p in pa:
		a0 = a0.min(p)
		a1 = a1.max(p)
	for p in pb:
		b0 = b0.min(p)
		b1 = b1.max(p)
	var ow := minf(a1.x, b1.x) - maxf(a0.x, b0.x)
	var oh := minf(a1.y, b1.y) - maxf(a0.y, b0.y)
	return maxf(ow, 0.0) * maxf(oh, 0.0)

static func _proj(f: Array, e1: Vector3, e2: Vector3) -> PackedVector2Array:
	var c: Vector3 = f[0]
	var u: Vector3 = f[2]
	var v: Vector3 = f[3]
	var out := PackedVector2Array()
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p: Vector3 = c + u * s.x + v * s.y
		out.append(Vector2(p.dot(e1), p.dot(e2)))
	return out

static func _sat(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for poly in [a, b]:
		var pp: PackedVector2Array = poly
		for i in 4:
			var e := pp[(i + 1) % 4] - pp[i]
			var axis := Vector2(-e.y, e.x).normalized()
			var amin := INF
			var amax := -INF
			var bmin := INF
			var bmax := -INF
			for p in a:
				amin = minf(amin, p.dot(axis))
				amax = maxf(amax, p.dot(axis))
			for p in b:
				bmin = minf(bmin, p.dot(axis))
				bmax = maxf(bmax, p.dot(axis))
			if amax <= bmin + 0.002 or bmax <= amin + 0.002:
				return false
	return true
