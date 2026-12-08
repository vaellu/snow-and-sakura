## Dual particle weather: slow wet snowflakes (near-camera dense layer + wide
## sparse layer) and wind-swirled sakura petals shed from every crown that
## tumble, drift across the tracks and settle (heightfield collision) on roofs,
## snow and puddles. Plus steam rising from the ramen bowls.
extends RefCounted

const Mats := preload("res://scripts/proc/materials.gd")
const SakuraBuilder := preload("res://scripts/builders/sakura.gd")

const WIND := Vector3(0.9, 0.0, 0.35)

static func soft_dot_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.85))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t

static func _flake_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.albedo_texture = soft_dot_texture()
	m.albedo_color = Color(0.95, 0.97, 1.0, 0.9)
	m.vertex_color_use_as_albedo = true
	m.emission_enabled = true
	m.emission = Color(0.25, 0.28, 0.38)
	m.emission_energy_multiplier = 0.35
	m.roughness = 0.8
	m.disable_receive_shadows = true
	return m

static func _snow_process(spread: Vector3, fall: float) -> ParticleProcessMaterial:
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = spread
	p.direction = Vector3(0, -1, 0)
	p.spread = 12.0
	p.initial_velocity_min = fall * 0.7
	p.initial_velocity_max = fall * 1.2
	p.gravity = Vector3(WIND.x * 0.4, -0.35, WIND.z * 0.4)
	p.damping_min = 0.2
	p.damping_max = 0.4
	p.turbulence_enabled = true
	p.turbulence_noise_strength = 1.2
	p.turbulence_noise_scale = 6.0
	p.turbulence_noise_speed = Vector3(0.15, 0.0, 0.1)
	p.turbulence_influence_min = 0.04
	p.turbulence_influence_max = 0.12
	p.scale_min = 0.6
	p.scale_max = 1.4
	p.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	p.collision_use_scale = true
	return p

static func build(root: Node3D, canopy_points: Array[Vector3], steam_points: Array[Vector3]) -> Dictionary:
	var node := Node3D.new()
	node.name = "Weather"
	root.add_child(node)

	# --- heightfield collider so snow/petals land on roofs, roads and puddles
	var hf := GPUParticlesCollisionHeightField3D.new()
	hf.name = "ParticleHeightfield"
	hf.size = Vector3(130, 40, 130)
	hf.position = Vector3(0, 18, 0)
	hf.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	hf.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	node.add_child(hf)

	# --- near snow: dense, follows the active camera
	var near := GPUParticles3D.new()
	near.name = "SnowNear"
	near.amount = 6000
	near.lifetime = 10.0
	near.preprocess = 10.0
	near.local_coords = false
	near.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 50, 80))
	near.process_material = _snow_process(Vector3(18, 7, 18), 0.9)
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	q.material = _flake_material()
	near.draw_pass_1 = q
	near.collision_base_size = 0.02
	near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near.position = Vector3(0, 8, 0)
	node.add_child(near)

	# --- far snow: sparse big volume over the whole diorama for depth
	var far := GPUParticles3D.new()
	far.name = "SnowFar"
	far.amount = 7000
	far.lifetime = 20.0
	far.preprocess = 20.0
	far.local_coords = false
	far.visibility_aabb = AABB(Vector3(-70, -30, -70), Vector3(140, 60, 140))
	far.process_material = _snow_process(Vector3(63, 4, 63), 1.0)
	var q2 := QuadMesh.new()
	q2.size = Vector2(0.06, 0.06)
	q2.material = _flake_material()
	far.draw_pass_1 = q2
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.position = Vector3(0, 22, 0)
	node.add_child(far)

	# --- sakura petals from every crown
	var petal_quad := QuadMesh.new()
	petal_quad.size = Vector2(0.022, 0.028)
	petal_quad.material = SakuraBuilder.petal_material(1.0, "fall")
	for cp in canopy_points:
		var pe := GPUParticles3D.new()
		pe.name = "PetalFall"
		pe.amount = 170
		pe.lifetime = 16.0
		pe.preprocess = 16.0
		pe.local_coords = false
		pe.position = cp
		pe.visibility_aabb = AABB(Vector3(-30, -15, -30), Vector3(60, 25, 60))
		var p := ParticleProcessMaterial.new()
		p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 4.5
		p.direction = WIND.normalized()
		p.spread = 35.0
		p.initial_velocity_min = 0.3
		p.initial_velocity_max = 1.1
		p.gravity = Vector3(WIND.x * 0.6, -0.42, WIND.z * 0.6)
		p.damping_min = 0.6
		p.damping_max = 1.0
		p.turbulence_enabled = true
		p.turbulence_noise_strength = 3.2
		p.turbulence_noise_scale = 3.5
		p.turbulence_noise_speed = Vector3(0.3, 0.1, 0.2)
		p.turbulence_influence_min = 0.12
		p.turbulence_influence_max = 0.3
		p.particle_flag_align_y = true
		p.scale_min = 0.8
		p.scale_max = 1.3
		p.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
		p.collision_friction = 1.0
		p.collision_bounce = 0.0
		p.collision_use_scale = true
		pe.process_material = p
		pe.draw_pass_1 = petal_quad
		pe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pe.collision_base_size = 0.01
		node.add_child(pe)

	# --- steam over the ramen bowls
	# thin vertical wisps (Y-billboards) rather than round puffs
	var wisp := Image.create(32, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 32:
			var u := (float(x) / 31.0 - 0.5) * 2.0
			var v := float(y) / 127.0
			var a := exp(-u * u * 6.0) * sin(v * PI) * (0.75 + 0.25 * sin(v * 19.0 + u * 3.0))
			wisp.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	wisp.generate_mipmaps()
	var steam_mat := StandardMaterial3D.new()
	steam_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steam_mat.albedo_texture = ImageTexture.create_from_image(wisp)
	steam_mat.vertex_color_use_as_albedo = true
	steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	steam_mat.disable_receive_shadows = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.97, 0.92, 0.0))
	ramp.set_color(1, Color(1, 0.97, 0.92, 0.0))
	ramp.add_point(0.25, Color(0.92, 0.88, 0.82, 0.07))
	ramp.add_point(0.65, Color(0.92, 0.88, 0.82, 0.03))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(1, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	for sp in steam_points:
		var st := GPUParticles3D.new()
		st.name = "RamenSteam"
		st.amount = 22
		st.lifetime = 2.6
		st.preprocess = 3.0
		st.local_coords = false
		st.position = sp
		var p := ParticleProcessMaterial.new()
		p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.07
		p.direction = Vector3.UP
		p.spread = 12.0
		p.initial_velocity_min = 0.08
		p.initial_velocity_max = 0.16
		p.gravity = Vector3(0.0, 0.12, 0.0)
		p.turbulence_enabled = true
		p.turbulence_noise_strength = 0.6
		p.turbulence_noise_scale = 0.8
		p.turbulence_influence_min = 0.05
		p.turbulence_influence_max = 0.12
		p.color_ramp = ramp_tex
		p.scale_curve = grow_tex
		p.scale_min = 0.8
		p.scale_max = 1.2
		st.process_material = p
		var sq := QuadMesh.new()
		sq.size = Vector2(0.05, 0.24)
		sq.material = steam_mat
		st.draw_pass_1 = sq
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(st)

	_build_plumes(node, root)
	return {"node": node, "snow_near": near, "heightfield": hf}

# ==========================================================================
# Vapour plumes: izakaya kitchen exhaust, town chimney flues, road vents
# ==========================================================================
const PLUME_SHADER := preload("res://shaders/plume.gdshader")
const MB := preload("res://scripts/proc/mesh_builder.gd")
const L := preload("res://scripts/proc/layout.gd")
const ROOF_PITCH := 0.45          # town.gd machiya gable pitch
## Night vapour lit only by the sky: cool grey-blue, slightly brighter base.
const SKY_LIT := Color(0.56, 0.6, 0.72)
const SKY_LIT_BASE := Color(0.62, 0.64, 0.72)

static var _plume_mesh: ArrayMesh

## Flat strip (UV.x across, UV.y along); the plume shader places every vertex.
static func plume_mesh() -> ArrayMesh:
	if _plume_mesh:
		return _plume_mesh
	var segs := 40
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in segs + 1:
		var t := float(i) / segs
		for s in 2:
			v.append(Vector3(float(s) - 0.5, t, 0))
			uv.append(Vector2(float(s), t))
	for i in segs:
		var a := i * 2
		idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_plume_mesh = ArrayMesh.new()
	_plume_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _plume_mesh

## One soft plume rising from `pos`. Keys: height, drift, width0, width1,
## opacity, speed, blob, meander, push (Vector3), wind (Vector3), seed,
## color, color_base, brightness, fade_start, soft.
static func add_plume(parent: Node3D, pos: Vector3, name: String, p: Dictionary) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = PLUME_SHADER
	var wind: Vector3 = p.get("wind", WIND.normalized())
	var push: Vector3 = p.get("push", Vector3.ZERO)
	var h: float = p.get("height", 4.0)
	var drift: float = p.get("drift", 2.5)
	var w1: float = p.get("width1", 1.2)
	var meander: float = p.get("meander", 0.25)
	m.set_shader_parameter("height", h)
	m.set_shader_parameter("drift", drift)
	m.set_shader_parameter("wind_dir", wind)
	m.set_shader_parameter("push", push)
	m.set_shader_parameter("width0", p.get("width0", 0.12))
	m.set_shader_parameter("width1", w1)
	m.set_shader_parameter("opacity", p.get("opacity", 0.35))
	m.set_shader_parameter("rise_speed", p.get("speed", 0.6))
	m.set_shader_parameter("blob", p.get("blob", 0.55))
	m.set_shader_parameter("meander", meander)
	m.set_shader_parameter("seed", p.get("seed", 0.0))
	m.set_shader_parameter("fade_start", p.get("fade_start", 0.4))
	m.set_shader_parameter("soft_depth", p.get("soft", 0.4))
	m.set_shader_parameter("color_top", p.get("color", SKY_LIT))
	m.set_shader_parameter("color_base", p.get("color_base", p.get("color", SKY_LIT_BASE)))
	m.set_shader_parameter("brightness", p.get("brightness", 1.0))
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = plume_mesh()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# the shader sweeps the strip along the bent centreline: cull on its hull
	var reach := drift + push.length() + w1 * 1.7 + meander + 0.3
	mi.custom_aabb = AABB(Vector3(-reach, -0.5, -reach), Vector3(reach * 2.0, h + meander + w1 + 1.0, reach * 2.0))
	parent.add_child(mi)
	# translation only: the shader works in world orientation
	mi.global_transform = Transform3D(Basis(), pos)
	return mi

static func _build_plumes(weather: Node3D, root: Node3D) -> void:
	var node := Node3D.new()
	node.name = "Plumes"
	weather.add_child(node)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4417
	var wind := WIND.normalized()
	var n_hero := 0
	# ---- the izakaya: kitchen stack, extractor fan, pots on the range
	var iz := root.find_child("Izakaya_Sakuraya", true, false) as Node3D
	var hero_pos := Vector3.ZERO
	if iz:
		hero_pos = iz.global_position
		for src: Dictionary in iz.get_meta("plume_sources", []):
			var pos: Vector3 = src["pos"]
			match str(src["kind"]):
				"stack":
					# dense kitchen vapour, warm-tinted by the lanterns and kanban
					# light below, cooling to sky-lit grey as it rises downwind
					add_plume(node, pos, "IzakayaExhaustPlume", {"height": 6.5, "drift": 4.2, "width0": float(src.get("width", 0.25)),
						"width1": 1.9, "opacity": 0.78, "speed": 0.9, "blob": 0.55, "meander": 0.45, "seed": 0.37,
						"color_base": Color(0.86, 0.74, 0.62), "color": Color(0.6, 0.62, 0.72), "fade_start": 0.45})
					add_plume(node, pos + Vector3(0, 0.05, 0), "IzakayaExhaustWisp", {"height": 3.6, "drift": 2.6, "width0": 0.3,
						"width1": 1.0, "opacity": 0.4, "speed": 1.1, "blob": 0.35, "meander": 0.25, "seed": 0.81,
						"color_base": Color(0.9, 0.78, 0.66), "color": Color(0.66, 0.66, 0.74), "fade_start": 0.3})
				"fan":
					add_plume(node, pos, "IzakayaFanVapour", {"height": 1.8, "drift": 0.25, "push": src.get("push", Vector3.ZERO),
						"width0": 0.1, "width1": 0.55, "opacity": 0.45, "speed": 0.55, "blob": 0.3, "meander": 0.12, "seed": 0.53,
						"color_base": Color(0.78, 0.7, 0.64), "color": Color(0.6, 0.62, 0.7), "fade_start": 0.3, "soft": 0.25})
				"stove":
					# indoors: no wind, tungsten-lit, rising into the hood
					add_plume(node, pos, "StoveSteam", {"height": 0.75, "drift": 0.0, "width0": float(src.get("width", 0.15)),
						"width1": 0.45, "opacity": 0.5, "speed": 0.35, "blob": 0.2, "meander": 0.06, "seed": rng.randf(),
						"color_base": Color(1.0, 0.88, 0.74), "color": Color(1.0, 0.86, 0.72), "brightness": 1.5, "fade_start": 0.35, "soft": 0.15})
			n_hero += 1
	# ---- town: metal flue pipes with rain caps on a handful of roofs
	var town := root.get_node_or_null("Town")
	var flues := MB.new()
	var soot := MB.new()
	var caps_snow := MB.new()
	var n_flue := 0
	var lights: Array[Node] = root.find_children("*", "Light3D", true, false)
	if town:
		var cands: Array[Dictionary] = []
		for b in town.get_children():
			var bn := str(b.name)
			if not (bn.begins_with("Machiya_") or bn.begins_with("Store_")):
				continue
			var dims := _building_dims(b as Node3D)
			if dims == Vector3.ZERO:
				continue
			var bp := (b as Node3D).global_position
			var dist := Vector2(bp.x - hero_pos.x, bp.z - hero_pos.z).length()
			if dist > 50.0 or dist < 4.0:
				continue
			# favour the front rows (on the tracks' alleys and the main road):
			# their roofs are the ones seen against the sky from the street
			var front := absf(absf(L.rail_s(bp)) - L.ROW_NEAR) < 0.6 or absf(absf(bp.x) - (L.STREET_EDGE + 0.2)) < 0.6
			cands.append({"node": b, "dims": dims, "score": dist - (16.0 if front else 0.0), "store": bn.begins_with("Store_")})
		cands.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return float(a["score"]) < float(c["score"]))
		var chosen: Array[Vector3] = []
		for c in cands:
			if n_flue >= 10:
				break
			var b: Node3D = c["node"]
			var bp := b.global_position
			var ok := rng.randf() < 0.75
			for q in chosen:
				if Vector2(bp.x - q.x, bp.z - q.z).length() < 8.0:
					ok = false
			if not ok:
				continue
			var src := _add_flue(flues, soot, caps_snow, b.global_transform, c["dims"], bool(c["store"]), rng)
			if src == Vector3.INF:
				continue
			chosen.append(bp)
			n_flue += 1
			var store := bool(c["store"])
			add_plume(node, src, "ChimneyPlume", {"height": rng.randf_range(4.5, 6.5), "drift": rng.randf_range(2.6, 4.0),
				"width0": 0.08, "width1": rng.randf_range(1.0, 1.5), "opacity": rng.randf_range(0.48, 0.62) * (1.1 if store else 1.0),
				"speed": rng.randf_range(0.5, 0.8), "blob": rng.randf_range(0.4, 0.6), "meander": rng.randf_range(0.25, 0.45),
				"seed": rng.randf(), "fade_start": rng.randf_range(0.38, 0.5),
				"color_base": _lamp_lit(SKY_LIT_BASE, lights, src, 7.0)})
	if not flues.is_empty():
		var fm := flues.to_instance(node, Mats.surface("metal_galv"), "RoofFlues")
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		soot.to_instance(node, Mats.surface("metal_dark"), "RoofFlueCaps").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		caps_snow.to_instance(node, Mats.surface("snow"), "RoofFlueSnow").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# ---- road: vapour from the painted manhole covers and a kerb slot grate
	# (positions match the asphalt shader's covers / grates)
	var n_vent := 0
	for vent: Array in [[Vector2(2.0, -29.0), 0.3], [Vector2(-2.0, 21.0), 0.3], [Vector2(3.72, -11.5), 0.22]]:
		var p2: Vector2 = vent[0]
		var base := Vector3(p2.x, L.road_surface(p2.x, p2.y) + 0.02, p2.y)
		for k in 2:
			var off := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.2, 0.2))
			add_plume(node, base + off, "VentSteam", {"height": rng.randf_range(1.3, 1.7) * (1.0 - 0.3 * k), "drift": rng.randf_range(1.4, 1.9),
				"width0": float(vent[1]) * (1.0 - 0.3 * k), "width1": rng.randf_range(1.0, 1.3), "opacity": 0.4 - 0.12 * k,
				"speed": 0.35, "blob": 0.35, "meander": 0.2, "seed": rng.randf(), "fade_start": 0.2, "soft": 0.12,
				"color_base": _lamp_lit(Color(0.64, 0.65, 0.7), lights, base + Vector3(0, 0.6, 0), 9.0), "color": SKY_LIT})
		n_vent += 1
	print("[Weather] plumes: %d izakaya (stack, fan, stove), %d roof flues, %d road vents" % [n_hero, n_flue, n_vent])

## Base tint of a plume: the sky-lit colour plus the warm/cool contribution
## of street lamps, lanterns and shop spill within `radius` of `p`.
static func _lamp_lit(sky: Color, lights: Array[Node], p: Vector3, radius: float) -> Color:
	var acc := Color(0, 0, 0)
	for n in lights:
		if n is DirectionalLight3D or not (n as Light3D).visible:
			continue
		var d := (n as Node3D).global_position.distance_to(p)
		if d > radius:
			continue
		var k := (n as Light3D).light_energy * pow(1.0 - d / radius, 2.0)
		acc += (n as Light3D).light_color * k
	var e := clampf(acc.get_luminance() * 0.12, 0.0, 0.5)
	var lit := sky.lerp(Color(acc.r, acc.g, acc.b).clamp() * 1.1 + sky * 0.35, e)
	return Color(lit.r, lit.g, lit.b)

## (w, h, d) of a town building from the whole-body collider town.gd adds in
## _end(): a box centred at (0, h/2, -d/2). ZERO if not found.
static func _building_dims(b: Node3D) -> Vector3:
	for sb in b.get_children():
		if not (sb is StaticBody3D):
			continue
		for cs in sb.get_children():
			if cs is CollisionShape3D and (cs as CollisionShape3D).shape is BoxShape3D:
				var s: Vector3 = ((cs as CollisionShape3D).shape as BoxShape3D).size
				var o: Vector3 = (cs as CollisionShape3D).transform.origin
				if absf(o.x) < 0.01 and absf(o.z + s.z * 0.5) < 0.01 and absf(o.y - s.y * 0.5) < 0.01 and s.x > 3.0:
					return s
	return Vector3.ZERO

## Galvanised flue pipe with storm collar, clamp, soot-dark tip and a
## Chinese-hat rain cap (snow on top). Machiya: through one gable slope (ridge
## along local x at z = -d/2). Stores: on the flat roof near a back corner,
## clear of any water tank. Returns the world-space outlet or INF.
static func _add_flue(mb: MB, dark: MB, snow: MB, xf: Transform3D, dims: Vector3, store: bool, rng: RandomNumberGenerator) -> Vector3:
	var w := dims.x
	var h := dims.y
	var d := dims.z
	var r := 0.06
	var lx: float
	var lz: float
	var base_y: float       # bottom of the pipe (inside the roof)
	var surf_y: float       # snow surface at the pipe
	var top: float
	if store:
		var roof := h - 0.6
		lx = (w * 0.5 - 0.75) * (1.0 if rng.randf() < 0.5 else -1.0)
		lz = -d + 0.85
		base_y = roof
		surf_y = roof + 0.22
		top = surf_y + rng.randf_range(1.3, 1.8)
		r = 0.075
	else:
		var tp := tan(ROOF_PITCH)
		var side := -1.0 if rng.randf() < 0.65 else 1.0
		var dist := rng.randf_range(0.9, 1.6)
		lx = rng.randf_range(-w * 0.5 + 1.3, w * 0.5 - 1.3)
		lz = -d * 0.5 + side * dist
		var mid := h - dist * tp + 0.06
		base_y = mid - 0.12
		surf_y = mid + 0.17 / cos(ROOF_PITCH)
		top = h + rng.randf_range(0.55, 0.9)
	var at := func(y: float) -> Transform3D: return xf * Transform3D(Basis(), Vector3(lx, y, lz))
	# pipe, storm collar and (on slopes) a flashing boot
	mb.cylinder(at.call(base_y), r, r, top - base_y, 12, Color.WHITE, false, false)
	mb.cylinder(at.call(surf_y + 0.12), r + 0.025, r + 0.025, 0.04, 12)
	if not store:
		mb.cylinder(at.call(base_y - 0.05), 0.2, r + 0.015, surf_y - base_y + 0.2, 12)
	else:
		mb.cylinder(at.call(base_y), r + 0.05, r + 0.03, surf_y - base_y + 0.12, 12)
	mb.cylinder(at.call(top - 0.55), r + 0.012, r + 0.012, 0.035, 12)
	# guy rods from the clamp to the roof
	var cy := top - 0.55
	for k in 3:
		var a := TAU * (float(k) / 3.0) + rng.randf() * 0.5
		var dir := Vector3(cos(a), 0, sin(a))
		var foot_l := Vector3(lx, 0, lz) + dir * (0.5 if store else 0.7)
		var fy: float
		if store:
			fy = surf_y - 0.03
		else:
			fy = h - absf(foot_l.z + d * 0.5) * tan(ROOF_PITCH) + 0.06 + 0.15
		mb.cylinder_between(xf * (Vector3(lx, cy + 0.02, lz) + dir * (r + 0.01)), xf * Vector3(foot_l.x, fy, foot_l.z), 0.007, 0.007, 4)
	# soot-dark tip and the rain cap on three straps
	dark.cylinder(at.call(top - 0.09), r + 0.003, r + 0.003, 0.09, 12, Color.WHITE, false, false)
	var cap_y := top + 0.08
	for k in 3:
		var a := TAU * float(k) / 3.0
		var dd := Vector3(cos(a), 0, sin(a))
		dark.cylinder_between(xf * (Vector3(lx, top - 0.06, lz) + dd * (r + 0.004)), xf * (Vector3(lx, cap_y + 0.01, lz) + dd * (r + 0.07)), 0.005, 0.005, 4)
	dark.cylinder(at.call(cap_y - 0.03), 0.03, r + 0.1, 0.03, 12, Color.WHITE, false, false)
	mb.cylinder(at.call(cap_y), r + 0.1, 0.012, 0.1, 12, Color.WHITE, true, false)
	snow.cylinder(at.call(cap_y + 0.02), r + 0.075, 0.012, 0.1, 12)
	return xf * Vector3(lx, top + 0.03, lz)
