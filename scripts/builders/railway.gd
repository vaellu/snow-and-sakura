## Double-track narrow-gauge railway: gravel ballast bed, MultiMesh wooden
## sleepers + fastenings, extruded steel rails, line-side fences and overhead
## catenary for the EMU's pantograph.
extends RefCounted

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const L := preload("res://scripts/proc/layout.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")
const Terrain := preload("res://scripts/builders/terrain.gd")
const RAIL_SHADER := preload("res://shaders/rail.gdshader")

const SLEEPER_SPACING := 0.62
const MAST_SPACING := 38.0
const MAST_END := 58.0       # last masts just inside the boundary wall
const FENCE_END := 60.0

static func build(root: Node3D) -> Node3D:
	var rail := Node3D.new()
	rail.name = "Railway"
	rail.transform = L.rail_xform()
	root.add_child(rail)
	_ballast(rail)
	_sleepers(rail)
	_rails(rail)
	_fences(rail)
	_catenary(rail)
	_signals(rail)
	return rail

## Rail-frame x-range covered by the road (plus margin) at rail-frame z.
static func road_gap(zr: float, margin := 0.4) -> Vector2:
	var a := L.rail_x_at_world_x(-L.STREET_EDGE - margin, zr)
	var b := L.rail_x_at_world_x(L.STREET_EDGE + margin, zr)
	return Vector2(minf(a, b), maxf(a, b))

static func _ballast(rail: Node3D) -> void:
	var mb := MB.new()
	var e := L.RAIL_EXTENT
	var prof := PackedVector2Array([
		Vector2(-L.BALLAST_BOTTOM_HALF, -0.05), Vector2(-L.BALLAST_TOP_HALF, L.BALLAST_TOP),
		Vector2(L.BALLAST_TOP_HALF, L.BALLAST_TOP), Vector2(L.BALLAST_BOTTOM_HALF, -0.05)])
	mb.extrude(Transform3D.IDENTITY, prof, -e, e, Color.WHITE, false)
	var mesh := mb.commit(Mats.surface("ballast"))
	var mi := MeshInstance3D.new()
	mi.name = "Ballast"
	mi.mesh = mesh
	rail.add_child(mi)
	var body := Terrain.static_body(rail, "BallastBody", "gravel")
	Terrain.add_trimesh(body, mesh)

static func _sleepers(rail: Node3D) -> void:
	# wooden sleeper with chamfered top
	var smb := MB.new()
	smb.box(Transform3D(Basis(), Vector3(0, L.SLEEPER_H * 0.5, 0)), Vector3(0.2, L.SLEEPER_H, 2.1))
	var sleeper_mesh := smb.commit(Mats.surface("sleeper"))
	# fastenings: base plates + spikes under both rails
	var fmb := MB.new()
	for zs: float in [-L.GAUGE * 0.5, L.GAUGE * 0.5]:
		fmb.box(Transform3D(Basis(), Vector3(0, L.SLEEPER_H + 0.008, zs)), Vector3(0.17, 0.016, 0.32))
		for dz: float in [-0.11, 0.11]:
			fmb.box(Transform3D(Basis(), Vector3(0.05, L.SLEEPER_H + 0.025, zs + dz)), Vector3(0.025, 0.035, 0.025))
			fmb.box(Transform3D(Basis(), Vector3(-0.05, L.SLEEPER_H + 0.025, zs - dz)), Vector3(0.025, 0.035, 0.025))
	var fast_mesh := fmb.commit(Mats.surface("metal_dark", {"snow_threshold": 0.8, "grime": 0.0}))
	var xforms: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var e := L.RAIL_EXTENT - 1.0
	for zc: float in L.TRACK_CENTERS:
		var x := -e
		while x < e:
			var jitter := Basis(Vector3.UP, rng.randf_range(-0.015, 0.015))
			xforms.append(Transform3D(jitter, Vector3(x + rng.randf_range(-0.02, 0.02), L.BALLAST_TOP - 0.02, zc)))
			x += SLEEPER_SPACING
	for pair in [[sleeper_mesh, "SleepersMM"], [fast_mesh, "FasteningsMM"]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pair[0]
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = pair[1]
		mmi.multimesh = mm
		rail.add_child(mmi)

static func rail_profile() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-0.0635, 0.0), Vector2(-0.0635, 0.011), Vector2(-0.012, 0.026), Vector2(-0.0085, 0.034),
		Vector2(-0.0085, 0.098), Vector2(-0.0325, 0.11), Vector2(-0.0325, 0.153),
		Vector2(0.0325, 0.153), Vector2(0.0325, 0.11), Vector2(0.0085, 0.098),
		Vector2(0.0085, 0.034), Vector2(0.012, 0.026), Vector2(0.0635, 0.011), Vector2(0.0635, 0.0)])

static func _rails(rail: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = RAIL_SHADER
	mat.set_shader_parameter("detail_tex", Mats.detail())
	mat.set_shader_parameter("head_y", 0.15)
	var e := L.RAIL_EXTENT
	var mb := MB.new()
	mb.extrude(Transform3D.IDENTITY, rail_profile(), -e, e, Color.WHITE, true)
	var mesh := mb.commit(mat)
	var y := L.RAIL_TOP - L.RAIL_H
	for zc: float in L.TRACK_CENTERS:
		for side: float in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			mi.name = "Rail"
			mi.mesh = mesh
			mi.position = Vector3(0, y, zc + side * L.GAUGE * 0.5)
			rail.add_child(mi)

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
