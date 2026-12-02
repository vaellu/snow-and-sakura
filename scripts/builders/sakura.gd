## Somei Yoshino cherry trees: recursive branching trunks (tapered tubes with
## organic bends, bark + world-space snow on top), umbrella-shaped crowns of
## instanced blossom-cluster cards, and fallen petals scattered underneath.
## Trees line the railway and arch over it; branches are pruned out of the
## train/catenary clearance envelope like real line-side trees.
extends RefCounted

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const L := preload("res://scripts/proc/layout.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")
const BLOSSOM := preload("res://shaders/blossom.gdshader")
const PETAL := preload("res://shaders/petal.gdshader")

const MAX_DEPTH := 7

var rng := RandomNumberGenerator.new()
var bark: MB
var cards: Array[Transform3D] = []
var card_var: Array[float] = []
var crown_center := Vector3.ZERO
var tree_count := 0
var canopy_points: Array[Vector3] = []   # world positions (petal emitters)
var tree_bases: Array[Vector3] = []      # world trunk bases (QC cameras)
var ground_petals: Array[Transform3D] = []
var card_instances: Array[MultiMeshInstance3D] = []

const BLOSSOM_BAKE := preload("res://shaders/blossom_bake.gdshader")
const BLOSSOM_BAKED := preload("res://shaders/blossom_baked.gdshader")

## Render the flower atlas once on the GPU, then switch every crown to the
## cheap textured card shader. Falls back to the procedural shader when no
## renderer is available (headless).
func bake_blossoms(host: Node) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 1024)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.size = Vector2(1024, 1024)
	var m := ShaderMaterial.new()
	m.shader = BLOSSOM_BAKE
	rect.material = m
	vp.add_child(rect)
	host.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img == null or img.is_empty():
		return
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := ShaderMaterial.new()
	mat.shader = BLOSSOM_BAKED
	mat.set_shader_parameter("atlas", tex)
	for mmi in card_instances:
		mmi.material_override = mat
	print("[Sakura] blossom atlas baked (1024x1024) -> %d crowns switched to textured cards" % card_instances.size())

static func blossom_material() -> ShaderMaterial:
	return Mats.shader_mat("__blossom", BLOSSOM, {})

static func petal_material(flutter: float, key: String) -> ShaderMaterial:
	return Mats.shader_mat("__petal_" + key, PETAL, {"flutter": flutter})

func build_trees(root: Node3D) -> Node3D:
	rng.seed = 3377
	var node := Node3D.new()
	node.name = "Sakura"
	root.add_child(node)
	var rx := L.rail_xform()
	# (rail x, side) pairs along both sides of the tracks
	var spots := [
		[-50.0, 1.0], [-37.0, 1.0], [-24.0, 1.0], [17.0, 1.0], [30.0, 1.0], [42.0, 1.0], [52.0, 1.0],
		[-52.0, -1.0], [-41.0, -1.0], [-30.0, -1.0], [-17.5, -1.0], [24.0, -1.0], [37.0, -1.0], [50.0, -1.0],
	]
	for sp in spots:
		var xr: float = sp[0] + rng.randf_range(-1.5, 1.5)
		var zs: float = sp[1]
		var base := Vector3(xr, 0.0, zs * rng.randf_range(7.6, 8.0))
		# slide the trunk along the walk until it is clear of posts and masts
		var tries := 0
		while not Occ.is_free(rx * base, 0.45, 0.0, 4.0, 0.15) and tries < 20:
			base.x += 0.35 * (1.0 if tries % 2 == 0 else -1.0) * (tries + 1)
			tries += 1
		Occ.add(rx * base, 0.42, 0.0, 3.2, "trunk")
		tree_bases.append(rx * base)
		_tree(node, rx, base, Vector3(0, 0, -zs))
	print("[Sakura] %d trees, %d blossom cards" % [tree_count, _total_cards])
	return node

var _total_cards := 0
# first ring of the trunk tube (depth 0), so the root flare can be welded to it
var _trunk_p0 := Vector3.ZERO
var _trunk_t0 := Vector3.UP
var _trunk_r0 := 0.3
const TRUNK_SEGS := 24

func _tree(parent: Node3D, frame: Transform3D, base: Vector3, lean_dir: Vector3, scale := 1.0) -> void:
	bark = MB.new()
	cards.clear()
	card_var.clear()
	var lean := deg_to_rad(rng.randf_range(12.0, 22.0))
	var dir := (Vector3.UP * cos(lean) + lean_dir.normalized() * sin(lean)).normalized()
	crown_center = base + dir * 3.2 * scale + Vector3(0, 2.2 * scale, 0)
	# the trunk tube starts at knee height; below it a lofted, buttressed root
	# flare is welded onto its first ring so trunk and roots are one surface
	_grow(frame, base + dir * 0.72 * scale, dir, 2.35 * scale, 0.3 * scale, 0)
	_root_flare(base, scale)
	# a soft snow mound around the foot; the buttresses rise out of it
	var mound := MB.new()
	var mp := PackedVector2Array()
	for k in 13:
		var r := 1.1 * scale * float(k) / 12.0
		mp.append(Vector2(r, 0.09 * scale * pow(1.0 - pow(float(k) / 12.0, 2.0), 1.2) - 0.03))
	mp.reverse()
	mp.append(Vector2(0.0, 0.06 * scale))
	mp.reverse()
	mound.lathe(Transform3D(Basis(), base), mp, 22)
	var t := Node3D.new()
	t.name = "SomeiYoshino_%d" % tree_count
	t.transform = frame
	parent.add_child(t)
	bark.to_instance(t, Mats.surface("bark"), "Branches")
	mound.to_instance(t, Mats.surface("snow", {"snow_patchiness": 0.15}), "SnowMound")
	# blossom crown
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = cards.size()
	for i in cards.size():
		mm.set_instance_transform(i, cards[i])
		mm.set_instance_custom_data(i, Color(0, 0, 0, card_var[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BlossomCardsMM"
	mmi.multimesh = mm
	mmi.material_override = blossom_material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.add_child(mmi)
	card_instances.append(mmi)
	_total_cards += cards.size()
	# remember crown sample points (world) for petal emitters, and drop petals
	var cw := frame * crown_center
	canopy_points.append(cw)
	for i in 220:
		var r := sqrt(rng.randf()) * 6.5 * scale
		var a := rng.randf() * TAU
		var p := cw + Vector3(cos(a) * r, 0, sin(a) * r)
		p.y = _ground_y(p)
		if p.y < -1.0:
			continue
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, -PI * 0.5 + rng.randf_range(-0.25, 0.25))
		ground_petals.append(Transform3D(b.scaled(Vector3.ONE * rng.randf_range(0.022, 0.032)), p + Vector3(0, 0.012, 0)))
	tree_count += 1

## Root flare: a loft from a lobed footprint below the snow up to the trunk's
## first ring. The top ring reproduces MeshBuilder.tube()'s ring exactly (same
## centre, frame, radius, segment count and radial normals), so the bark runs
## from the roots into the stem without a seam. Buttress lobes swell towards
## the ground and continue as surface roots that dive under the snow.
func _root_flare(base: Vector3, scale: float) -> void:
	var t0 := _trunk_t0
	var ref := Vector3.UP if absf(t0.y) < 0.9 else Vector3.RIGHT
	var nrm := t0.cross(ref).normalized()
	var bin := t0.cross(nrm).normalized()
	var top := _trunk_p0
	var r_top := _trunk_r0
	var foot := Vector3(top.x, base.y - 0.08, top.z).lerp(base + Vector3(0, -0.08, 0), 0.6)
	var n_lobes := rng.randi_range(4, 6)
	var phase := rng.randf() * TAU
	var lobes: Array = []
	for i in n_lobes:
		lobes.append([phase + TAU * i / n_lobes + rng.randf_range(-0.35, 0.35), rng.randf_range(0.55, 1.0)])
	var K := 10
	var segs := TRUNK_SEGS
	var grid: Array = []      # grid[k][s] = position
	var centres: Array = []
	for k in K + 1:
		var t := pow(float(k) / K, 1.35)
		var c := foot.lerp(top, t)
		# the ring tilts from horizontal at the foot to the trunk's own frame
		var tilt := smoothstep(0.0, 1.0, t)
		var swell := pow(1.0 - t, 2.3)
		var ring: Array = []
		for sI in segs + 1:
			var a := TAU * float(sI) / segs
			var d3 := nrm * cos(a) + bin * sin(a)
			var hz := Vector3(d3.x, 0.0, d3.z).normalized()
			var dd := hz.lerp(d3, tilt).normalized()
			var az := atan2(hz.z, hz.x)
			# buttresses: broad near the trunk, narrowing into root ridges that
			# run out along the ground before they sink under the snow
			var width := lerpf(0.34, 0.62, smoothstep(0.0, 0.6, t))
			var lobe := 0.0
			for lb in lobes:
				var da := wrapf(az - float(lb[0]), -PI, PI)
				lobe += float(lb[1]) * exp(-pow(da / width, 2.0))
			var root_run := pow(1.0 - t, 4.0) * 2.6 * lobe
			var r := r_top * (1.0 + swell * (0.4 + 1.2 * lobe) + root_run)
			var p := c + dd * r
			# the outer root ridges hug the ground instead of floating
			p.y -= root_run * 0.025 * scale
			ring.append(p)
		grid.append(ring)
		centres.append(c)
	# smooth normals from the grid; the top ring keeps the tube's radial ones
	var normals: Array = []
	for k in K + 1:
		var nr: Array = []
		for sI in segs + 1:
			var a := TAU * float(sI) / segs
			if k == K:
				nr.append(nrm * cos(a) + bin * sin(a))
				continue
			var sp := (sI + 1) % segs
			var sm := (sI - 1 + segs) % segs
			var du: Vector3 = grid[k][sp] - grid[k][sm]
			var dv: Vector3 = grid[mini(k + 1, K)][sI] - grid[maxi(k - 1, 0)][sI]
			var n := dv.cross(du).normalized()
			if n.dot((grid[k][sI] as Vector3) - (centres[k] as Vector3)) < 0.0:
				n = -n
			nr.append(n)
		normals.append(nr)
	# UVs match tube(): x around, y in metres along the bark (top ring = 0)
	var vlen: Array = []
	for k in K + 1:
		vlen.append(0.0)
	for k in range(K - 1, -1, -1):
		vlen[k] = float(vlen[k + 1]) - ((centres[k + 1] as Vector3).distance_to(centres[k]))
	for k in K:
		for sI in segs:
			var a: Vector3 = grid[k][sI]; var b: Vector3 = grid[k][sI + 1]
			var c: Vector3 = grid[k + 1][sI + 1]; var d: Vector3 = grid[k + 1][sI]
			var na: Vector3 = normals[k][sI]; var nb: Vector3 = normals[k][sI + 1]
			var nc: Vector3 = normals[k + 1][sI + 1]; var nd: Vector3 = normals[k + 1][sI]
			var ua := Vector2(float(sI) / segs, vlen[k]); var ub := Vector2(float(sI + 1) / segs, vlen[k])
			var uc := Vector2(float(sI + 1) / segs, vlen[k + 1]); var ud := Vector2(float(sI) / segs, vlen[k + 1])
			bark.tri_n(a, b, c, na, nb, nc, ua, ub, uc, Color.WHITE)
			bark.tri_n(a, c, d, na, nc, nd, ua, uc, ud, Color.WHITE)

## Approximate surface height for scattering fallen petals.
func _ground_y(p: Vector3) -> float:
	var s := absf(L.rail_s(p))
	if absf(p.x) < L.ROAD_HALF:
		return L.road_surface(p.x, p.z)
	if absf(p.x) < L.STREET_EDGE:
		return L.road_surface(p.x, p.z) + L.CURB_H * L.curb_factor(p.x, p.z)
	if s < L.BALLAST_TOP_HALF:
		return L.BALLAST_TOP + L.SLEEPER_H * 0.5
	if s < L.BALLAST_BOTTOM_HALF:
		return L.BALLAST_TOP * (L.BALLAST_BOTTOM_HALF - s) / (L.BALLAST_BOTTOM_HALF - L.BALLAST_TOP_HALF)
	if s > L.ALLEY_Z - L.ALLEY_HALF and s < L.ALLEY_Z + L.ALLEY_HALF:
		return 0.035
	if s > L.ROW_NEAR:
		return -10.0
	return 0.0

func _pruned(frame: Transform3D, p: Vector3) -> bool:
	var s := absf(p.z)
	# keep limbs clear of poles, masts, lamp arms and the alley power lines
	var w := frame * p
	for it in Occ.items:
		var tag: String = it["tag"]
		if tag == "pole" or tag == "mast" or tag == "lantern_post":
			var clear := 1.6 if tag == "pole" else (0.9 if tag == "mast" else 0.4)
			if Vector2(w.x, w.z).distance_to(it["p"]) < clear and w.y < float(it["y1"]) + 0.6:
				return true
	if s > 12.3 and p.y > 4.6:
		return true      # power lines run above the alley edge
	if s < 4.3 and p.y < 7.0:
		return true      # train + catenary envelope
	if s > L.ROW_NEAR - 0.3 and p.y < 6.5:
		return true      # don't grow into the houses
	if s > L.ALLEY_Z - L.ALLEY_HALF and s < L.ROW_NEAR and p.y < 2.6:
		return true      # headroom over the alley
	return false

func _grow(frame: Transform3D, p: Vector3, dir: Vector3, length: float, radius: float, depth: int,
		parent_dir := Vector3.ZERO, parent_r := 0.0) -> void:
	var steps := 6 if depth == 0 else (5 if depth < 3 else (4 if depth < 5 else 3))
	var end_r := radius * (0.72 if depth == 0 else 0.6)
	var pts := PackedVector3Array()
	var rads := PackedFloat32Array()
	# Joint: start inside the parent limb with a flared collar so the child
	# grows out of the bark instead of floating at the parent's end ring.
	if parent_r > 0.0:
		pts.append(p - parent_dir * parent_r * 0.6)
		rads.append(minf(parent_r * 0.92, radius * 1.45))
	pts.append(p)
	rads.append(radius * (1.18 if parent_r > 0.0 else 1.0))
	var cur := p
	var d := dir
	var gnarl := 0.16 + depth * 0.045
	for i in steps:
		var wob := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.6), rng.randf_range(-1, 1)) * gnarl
		# Somei Yoshino: spreading crown, tips droop slightly under the blossoms
		var gravity := Vector3(0, -0.06 * depth, 0) if depth >= 3 else Vector3(0, 0.05, 0)
		d = (d + wob + gravity).normalized()
		cur += d * (length / steps)
		pts.append(cur)
		var t := float(i + 1) / steps
		rads.append(lerpf(radius, end_r, t))
	if _pruned(frame, cur) and depth > 0:
		return
	var segs := TRUNK_SEGS if depth == 0 else (10 if depth == 1 else (8 if depth == 2 else (6 if depth < 5 else 4)))
	if depth == 0:
		_trunk_p0 = pts[0]
		_trunk_t0 = (pts[1] - pts[0]).normalized()
		_trunk_r0 = rads[0]
	bark.tube(pts, rads, segs, Color.WHITE, depth >= MAX_DEPTH - 1)
	# knuckle at the fork: closes the open end ring where children diverge
	if depth < MAX_DEPTH and end_r >= 0.02:
		var kp := PackedVector2Array()
		for k in 7:
			var a := PI * float(k) / 6.0
			kp.append(Vector2(sin(a) * end_r * 1.06, -cos(a) * end_r * 1.06))
		bark.lathe(Transform3D(Basis(), cur), kp, maxi(segs - 2, 5))
	# blossoms along the outer branches, each on its own short spur
	if depth >= 3:
		var n_along := 1 + depth
		for k in n_along:
			var t := rng.randf_range(0.35, 0.95)
			var idx := clampi(int(t * (pts.size() - 1)), 1, pts.size() - 1)
			var bp := pts[idx]
			var sdir := (d.cross(Vector3.UP).normalized().rotated(d, rng.randf() * TAU) + Vector3(0, 0.6, 0)).normalized()
			var spur_end := bp + sdir * rng.randf_range(0.12, 0.28)
			bark.tube(PackedVector3Array([bp - sdir * rads[idx] * 0.5, spur_end]), PackedFloat32Array([0.012, 0.005]), 3, Color.WHITE, false)
			_cluster(spur_end, 0.1, 2)
	if depth >= MAX_DEPTH or end_r < 0.02:
		_twigs(cur, d)
		return
	var n_child := 3 if depth <= 1 else (rng.randi_range(2, 3) if depth < 4 else 2)
	var base_az := rng.randf() * TAU
	for c in n_child:
		var az := base_az + TAU * c / n_child + rng.randf_range(-0.4, 0.4)
		var spread := deg_to_rad(rng.randf_range(26.0, 46.0) if depth > 0 else rng.randf_range(35.0, 55.0))
		var side := d.cross(Vector3.UP)
		if side.length() < 0.01:
			side = Vector3.RIGHT
		side = side.normalized().rotated(d, az)
		var nd := d.rotated(side, spread).normalized()
		# keep the crown umbrella-shaped: push early limbs outward and level
		if depth <= 1:
			var flat := Vector3(nd.x, 0, nd.z).normalized()
			nd = (nd * 0.6 + flat * 0.4 + Vector3(0, 0.2, 0)).normalized()
		var nl := length * rng.randf_range(0.66, 0.82)
		if depth == 0:
			nl = length * rng.randf_range(0.95, 1.15)
		# children leave from slightly below the tip so forks look grown, not stacked
		var start := pts[pts.size() - 1].lerp(pts[pts.size() - 2], rng.randf_range(0.0, 0.35) if c > 0 else 0.0)
		_grow(frame, start, nd, nl, end_r * rng.randf_range(0.7, 0.85), depth + 1, d, end_r)

## Blossom cards hug the twig they sit on (centre within a few cm) and face
## outward from the crown, so no cluster floats free of a branch.
func _cluster(center: Vector3, radius: float, count: int) -> void:
	for i in count:
		var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.5, 0.8), rng.randf_range(-1, 1)).normalized() * radius * sqrt(rng.randf())
		var p := center + off
		var out := (p - crown_center).normalized()
		out = (out + Vector3(0, 0.6, 0) + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5))).normalized()
		var x := out.cross(Vector3.UP if absf(out.y) < 0.95 else Vector3.RIGHT).normalized()
		x = x.rotated(out, rng.randf() * TAU)
		var y := out.cross(x).normalized()
		var s := rng.randf_range(0.34, 0.52)
		cards.append(Transform3D(Basis(x * s, y * s, out * s), p))
		card_var.append(rng.randf())

func _ground_petal_multimesh(parent: Node3D) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = ground_petals.size()
	for i in ground_petals.size():
		mm.set_instance_transform(i, ground_petals[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "FallenPetalsMM"
	mmi.multimesh = mm
	mmi.material_override = Mats.shader_mat("__petal_ground", PETAL, {"flutter": 0.0, "wet": 0.6})
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

## Fine twig sprays at the branch tips so the crown silhouette reads as
## branches + blossom rather than floating clusters.
func _twigs(tip: Vector3, d: Vector3) -> void:
	for k in rng.randi_range(4, 6):
		var dir := (d + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.2, 0.7), rng.randf_range(-0.8, 0.8))).normalized()
		var l := rng.randf_range(0.3, 0.6)
		var mid := tip + dir * l * 0.5 + Vector3(0, rng.randf_range(-0.04, 0.07), 0)
		var end := tip + dir * l
		bark.tube(PackedVector3Array([tip - d * 0.01, mid, end]), PackedFloat32Array([0.016, 0.009, 0.004]), 4, Color.WHITE, false)
		_cluster(end, 0.08, 2)
		_cluster(mid, 0.06, 1)

## Drop fallen petals with physics raycasts so they rest exactly on whatever
## is underneath: snow banks, wet asphalt and puddles, kerbs, pavers, ballast.
func place_fallen_petals(space: PhysicsDirectSpaceState3D, parent: Node3D) -> int:
	var xfs: Array[Transform3D] = []
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1 | 2
	q.collide_with_areas = false
	var samples: Array[Vector3] = []
	for cw in canopy_points:
		for i in 260:
			var r := sqrt(rng.randf()) * 7.5
			var a := rng.randf() * TAU
			samples.append(cw + Vector3(cos(a) * r, 0, sin(a) * r))
	# wind-blown drift across the crossing, gathering along kerbs and banks
	for i in 900:
		var x := rng.randf_range(-L.STREET_EDGE + 0.1, L.STREET_EDGE - 0.1)
		if rng.randf() < 0.6:
			x = signf(rng.randf() - 0.5) * rng.randf_range(2.6, 4.4)
		samples.append(Vector3(x, 0, rng.randf_range(-22.0, 22.0)))
	samples = samples.filter(func(v: Vector3) -> bool: return maxf(absf(v.x), absf(v.z)) < L.MAP_INNER)
	for sp in samples:
		q.from = Vector3(sp.x, 14.0, sp.z)
		q.to = Vector3(sp.x, -1.0, sp.z)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var nrm: Vector3 = hit["normal"]
		if nrm.y < 0.45:
			continue
		var pos: Vector3 = hit["position"]
		if pos.y > 4.0:
			continue
		var zx := nrm.cross(Vector3.FORWARD if absf(nrm.z) < 0.9 else Vector3.RIGHT).normalized()
		zx = zx.rotated(nrm, rng.randf() * TAU)
		var yy := nrm.cross(zx).normalized()
		var sc := rng.randf_range(0.022, 0.032)
		xfs.append(Transform3D(Basis(zx * sc, yy * sc, nrm * sc), pos + nrm * 0.008))
	ground_petals = xfs
	_ground_petal_multimesh(parent)
	return xfs.size()
