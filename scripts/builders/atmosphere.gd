## WorldEnvironment, twilight sun, height fog volume, camera attributes and
## reflection probes. Forward+ features: SDFGI, SSR, SSAO, SSIL, volumetric
## fog, ACES filmic tonemapping, glow.
extends RefCounted

const SKY := preload("res://shaders/sky.gdshader")
const FOG := preload("res://shaders/height_fog.gdshader")

const SCREEN_READ_LAYER := 1 << 10
const SUN_DIR := Vector3(-0.56, 0.11, -0.82)   # direction *towards* the low sun (NW)

static func build(root: Node3D) -> Dictionary:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()

	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.78
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12
	env.tonemap_white = 6.0

	env.ssr_enabled = true
	env.ssr_max_steps = 56
	env.ssr_fade_in = 0.12
	env.ssr_fade_out = 2.5
	env.ssr_depth_tolerance = 0.25

	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_light_affect = 0.15

	# SSIL disabled: SDFGI already provides the bounce light at a fraction of the cost
	env.ssil_enabled = false
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8

	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_read_sky_light = true
	# 3 cascades cover the walled 128 m map completely
	env.sdfgi_cascades = 3
	env.sdfgi_min_cell_size = 0.2
	env.sdfgi_bounce_feedback = 0.55
	env.sdfgi_energy = 1.35
	env.sdfgi_normal_bias = 1.1
	env.sdfgi_probe_bias = 1.1

	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.8)
	env.set_glow_level(4, 0.5)
	env.set_glow_level(5, 0.3)

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.36, 0.38, 0.55)
	env.fog_light_energy = 0.9
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.25
	env.fog_height = 8.0
	env.fog_height_density = 0.04
	env.fog_aerial_perspective = 0.35

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color(0.85, 0.88, 0.98)
	env.volumetric_fog_emission = Color(0.01, 0.012, 0.025)
	env.volumetric_fog_emission_energy = 1.0
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 72.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_gi_inject = 0.6
	env.volumetric_fog_ambient_inject = 0.3
	env.volumetric_fog_sky_affect = 0.4
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.92

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08

	we.environment = env

	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 70.0
	attrs.dof_blur_far_transition = 60.0
	attrs.dof_blur_amount = 0.045
	attrs.auto_exposure_enabled = false
	we.camera_attributes = attrs
	root.add_child(we)

	# --- Low twilight sun (alpenglow on snow tops, long blue shadows)
	var sun := DirectionalLight3D.new()
	sun.name = "TwilightSun"
	sun.basis = Basis.looking_at(-SUN_DIR.normalized(), Vector3.UP)
	sun.light_color = Color(1.0, 0.66, 0.52)
	sun.light_energy = 1.0
	sun.light_indirect_energy = 1.0
	# the sun is already below the horizon (no visible disc): keep its glint
	# off glass and puddles so it never shows up as a mysterious glowing ball
	sun.light_specular = 0.0
	sun.light_volumetric_fog_energy = 0.6
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 2.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	# the diorama spans ~130 m corner to corner from any standing point: keep
	# the whole map inside the cascades and fade gently instead of cutting off
	sun.directional_shadow_max_distance = 120.0
	# --- Sky fill: the bright overcast twilight dome lights the streets too,
	# so alleys and north faces read clearly without leaning on the lamps.
	# Shadowless, no specular (no glints), not in fog.
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.basis = Basis.looking_at(Vector3(0.25, -1.0, 0.35).normalized(), Vector3.FORWARD)
	fill.light_color = Color(0.68, 0.74, 0.95)
	fill.light_energy = 0.32
	fill.light_indirect_energy = 0.5
	fill.light_specular = 0.0
	fill.light_volumetric_fog_energy = 0.0
	fill.shadow_enabled = false
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	root.add_child(fill)
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.5
	sun.directional_shadow_fade_start = 0.8
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_pancake_size = 30.0
	sun.light_angular_distance = 2.0
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	root.add_child(sun)

	# --- Ground-hugging volumetric mist with height falloff
	var fv := FogVolume.new()
	fv.name = "HeightMist"
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	fv.size = Vector3(136, 24, 136)
	fv.position = Vector3(0, 10, 0)
	var fm := ShaderMaterial.new()
	fm.shader = FOG
	fv.material = fm
	root.add_child(fv)

	return {"environment": env, "sun": sun, "attributes": attrs, "world_env": we}

static func add_reflection_probe(parent: Node3D, pos: Vector3, size: Vector3, interior := false,
		intensity := 1.0, blend := 2.5) -> ReflectionProbe:
	var rp := ReflectionProbe.new()
	rp.position = pos
	rp.size = size
	rp.box_projection = true
	rp.interior = interior
	rp.intensity = intensity
	rp.update_mode = ReflectionProbe.UPDATE_ONCE
	rp.blend_distance = blend
	rp.enable_shadows = true
	rp.max_distance = 0.0
	# screen-texture materials (frosted glass) have no valid screen buffer in
	# the probe pass; keep them out of the captures.
	rp.cull_mask = 0xFFFFF & ~SCREEN_READ_LAYER
	if interior:
		rp.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		rp.ambient_color = Color(0.25, 0.16, 0.09)
		rp.ambient_color_energy = 0.3
	parent.add_child(rp)
	return rp
