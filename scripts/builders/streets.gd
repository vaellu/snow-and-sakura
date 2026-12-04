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

const POLE_H := 10.5

var root: Node3D
var node: Node3D
var poles := MB.new()
var hardware := MB.new()
var ceramic := MB.new()
var guards := MB.new()
var wires := MB.new()
var lamps := MB.new()
var bolt_xforms: Array[Transform3D] = []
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

# --------------------------------------------------------------------------
func _pole(base: Vector3, line_dir: Vector3, street_dir: Vector3, transformer := false,
		lamp_h := 0.0) -> Dictionary:
	var y0 := base.y
	poles.cylinder(Transform3D(Basis(), base), 0.17, 0.12, POLE_H, 12)
	guards.cylinder(Transform3D(Basis(), base + Vector3(0, 0.0, 0)), 0.185, 0.18, 1.9, 12)
	var cross := line_dir.cross(Vector3.UP).normalized()
	var tips: Array[Vector3] = []
	for k in 2:
		var ah := y0 + POLE_H - 0.5 - k * 0.75
		var c := base + Vector3(0, ah - y0, 0)
		hardware.box(Transform3D(Basis(cross, Vector3.UP, line_dir), c), Vector3(1.9 - k * 0.4, 0.09, 0.09))
		# braces
		hardware.cylinder_between(c + cross * 0.6, c + Vector3(0, -0.45, 0), 0.015, 0.015, 4)
		hardware.cylinder_between(c - cross * 0.6, c + Vector3(0, -0.45, 0), 0.015, 0.015, 4)
		var offs := [-0.8, 0.0, 0.8] if k == 0 else [-0.55, 0.55]
		for o: float in offs:
			var ip := c + cross * o + Vector3(0, 0.05, 0)
			ceramic.cylinder(Transform3D(Basis(), ip), 0.06, 0.045, 0.16, 10)
			ceramic.cylinder(Transform3D(Basis(), ip + Vector3(0, 0.05, 0)), 0.08, 0.08, 0.025, 10)
			tips.append(ip + Vector3(0, 0.17, 0))
	# telecom cable clamp
	var tel := base + Vector3(0, 6.4, 0) + cross * 0.25
	hardware.box(Transform3D(Basis(cross, Vector3.UP, line_dir), tel - cross * 0.12), Vector3(0.3, 0.08, 0.08))
	tips.append(tel)
	if transformer:
		var tp := base + Vector3(0, 7.3, 0) - street_dir * 0.45
		hardware.cylinder(Transform3D(Basis(), tp), 0.3, 0.3, 1.0, 14, Color.WHITE, true, true)
		hardware.cylinder(Transform3D(Basis(), tp + Vector3(0, 1.0, 0)), 0.32, 0.25, 0.1, 14)
		ceramic.cylinder(Transform3D(Basis(), tp + Vector3(0.12, 1.1, 0)), 0.04, 0.03, 0.2, 8)
		ceramic.cylinder(Transform3D(Basis(), tp + Vector3(-0.12, 1.1, 0)), 0.04, 0.03, 0.2, 8)
		hardware.cylinder_between(tp + Vector3(0.12, 1.3, 0), tips[0], 0.008, 0.008, 3)
		hardware.cylinder_between(tp + Vector3(-0.12, 1.3, 0), tips[2], 0.008, 0.008, 3)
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
	hardware.box(Transform3D(Basis(cross, Vector3.UP, line_dir), base + Vector3(0, 2.6, 0) + street_dir * 0.17), Vector3(0.18, 0.4, 0.02), Color(0.9, 0.9, 0.85))
	if lamp_h > 0.0:
		_streetlight(base, street_dir, lamp_h)
	Terrain.add_box_collider(pole_body, Transform3D(Basis(), base + Vector3(0, 1.5, 0)), Vector3(0.34, 3.0, 0.34))
	return {"tips": tips, "base": base}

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

func _span(a: Vector3, b: Vector3, sag: float, radius: float, segs := 10) -> void:
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	for k in segs + 1:
		var t := float(k) / segs
		pts.append(a.lerp(b, t) + Vector3(0, -4.0 * t * (1.0 - t) * sag, 0))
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
	for sx: float in [-1.0, 1.0]:
		var line: Array[Dictionary] = []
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
			# don't string power lines across the railway (they go underground there)
			if signf(L.rail_s(Vector3(0, 0, za))) != signf(L.rail_s(Vector3(0, 0, zb))):
				continue
			_connect(line[i], line[i + 1])
		# occasional cable across the road
		if sx > 0.0:
			continue
		for i in line.size():
			if i % 2 == 0:
				var a: Vector3 = (line[i]["tips"] as Array[Vector3])[5]
				_span(a, Vector3(-a.x, a.y - 0.4, a.z + 1.5), 0.35, 0.02)

func _alley_lines() -> void:
	var rx := L.rail_xform()
	for zs: float in [-1.0, 1.0]:
		var zr := zs * (L.ALLEY_Z + L.ALLEY_HALF + 0.22)
		for dir: float in [-1.0, 1.0]:
			var line: Array[Dictionary] = []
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
				line.append(d)
				# service drops to the facades behind
				for k in 2:
					var tgt := rx * Vector3(xr + rng.randf_range(-4.0, 4.0), 5.2 + rng.randf_range(-0.4, 0.4), zs * (L.ROW_NEAR + 0.1))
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
