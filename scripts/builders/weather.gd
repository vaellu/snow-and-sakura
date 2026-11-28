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
	hf.size = Vector3(150, 40, 150)
	hf.position = Vector3(0, 18, 0)
	hf.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
	hf.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	node.add_child(hf)

	# --- near snow: dense, follows the active camera
	var near := GPUParticles3D.new()
	near.name = "SnowNear"
	near.amount = 9000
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
	far.amount = 14000
	far.lifetime = 20.0
	far.preprocess = 20.0
	far.local_coords = false
	far.visibility_aabb = AABB(Vector3(-90, -30, -90), Vector3(180, 60, 180))
	far.process_material = _snow_process(Vector3(75, 4, 75), 1.0)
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
		pe.amount = 260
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
	var steam_mat := StandardMaterial3D.new()
	steam_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steam_mat.albedo_texture = soft_dot_texture()
	steam_mat.vertex_color_use_as_albedo = true
	steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	steam_mat.disable_receive_shadows = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.97, 0.92, 0.0))
	ramp.set_color(1, Color(1, 0.97, 0.92, 0.0))
	ramp.add_point(0.2, Color(1, 0.97, 0.92, 0.07))
	ramp.add_point(0.6, Color(1, 0.97, 0.92, 0.035))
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
		st.amount = 36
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
		p.scale_min = 0.18
		p.scale_max = 0.3
		p.angle_min = -180.0
		p.angle_max = 180.0
		st.process_material = p
		var sq := QuadMesh.new()
		sq.size = Vector2(1, 1)
		sq.material = steam_mat
		st.draw_pass_1 = sq
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(st)

	return {"node": node, "snow_near": near, "heightfield": hf}
