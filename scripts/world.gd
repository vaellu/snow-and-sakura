## Root of the procedural world. Builds every system at startup, spawns the
## player, and when launched with `--verify` runs the automated screenshot QC.
extends Node3D

const L := preload("res://scripts/proc/layout.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const Atmosphere := preload("res://scripts/builders/atmosphere.gd")
const Terrain := preload("res://scripts/builders/terrain.gd")
const Railway := preload("res://scripts/builders/railway.gd")
const Izakaya := preload("res://scripts/builders/izakaya.gd")
const TownBuilder := preload("res://scripts/builders/town.gd")
const StreetsBuilder := preload("res://scripts/builders/streets.gd")
const CrossingScript := preload("res://scripts/actors/crossing.gd")
const SakuraBuilder := preload("res://scripts/builders/sakura.gd")
const Weather := preload("res://scripts/builders/weather.gd")
const TrainScript := preload("res://scripts/actors/train.gd")
const AmbienceScript := preload("res://scripts/audio/ambience.gd")
const PlayerScript := preload("res://scripts/actors/player.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const VerifyScript := preload("res://scripts/verify.gd")

const SPAWN := Vector3(-2.6, 0.3, 30.0)
const SPAWN_YAW := 0.12

var verify_mode := false
var atmosphere: Dictionary
var player: CharacterBody3D
var hud: CanvasLayer
var build_ms := {}
var crossing: Node3D
var izakaya: Dictionary
var town: Node3D
var sakura: RefCounted
var weather: Dictionary
var train: Node3D
var ambience: Node

static func has_flag(flag: String) -> bool:
	return flag in OS.get_cmdline_args() or flag in OS.get_cmdline_user_args()

func _ready() -> void:
	verify_mode = has_flag("--verify")
	var t0 := Time.get_ticks_msec()
	_timed("atmosphere", func() -> void: atmosphere = Atmosphere.build(self))
	_timed("terrain", func() -> void: Terrain.build(self))
	_timed("railway", func() -> void: Railway.build(self))
	_timed("crossing", func() -> void:
		crossing = Node3D.new()
		crossing.set_script(CrossingScript)
		add_child(crossing))
	_timed("izakaya", func() -> void: izakaya = Izakaya.build(self))
	_timed("town", func() -> void:
		var reserved: Array[PackedVector2Array] = [Izakaya.footprint()]
		town = TownBuilder.new().build_town(self, reserved))
	_timed("streets", func() -> void: StreetsBuilder.new().build_streets(self, town))
	_timed("sakura", func() -> void:
		sakura = SakuraBuilder.new()
		sakura.call("build_trees", self))
	_timed("weather", func() -> void:
		var canopy: Array[Vector3] = sakura.get("canopy_points") if sakura else ([] as Array[Vector3])
		var steam: Array[Vector3] = izakaya.get("steam_points", [] as Array[Vector3])
		weather = Weather.build(self, canopy, steam))
	_timed("train", func() -> void:
		train = Node3D.new()
		train.set_script(TrainScript)
		train.set("crossing", crossing)
		add_child(train))
	_timed("ambience", func() -> void: _ambience())
	_timed("probes", func() -> void: _reflection_probes())
	_apply_debug_flags()
	_spawn_player()
	print("[SnowSakura] world built in %d ms %s" % [Time.get_ticks_msec() - t0, str(build_ms)])
	if verify_mode:
		var v := Node.new()
		v.set_script(VerifyScript)
		v.name = "Verify"
		add_child(v)
		v.call("start", self)

## Developer toggles for isolating rendering issues: --no-vfog --no-sdfgi
## --no-ssr --no-glow --no-ssao --no-ssil --no-fogvol --no-lights
func _apply_debug_flags() -> void:
	var env: Environment = atmosphere["environment"]
	if has_flag("--no-vfog"): env.volumetric_fog_enabled = false
	if has_flag("--no-sdfgi"): env.sdfgi_enabled = false
	if has_flag("--no-ssr"): env.ssr_enabled = false
	if has_flag("--no-glow"): env.glow_enabled = false
	if has_flag("--no-ssao"): env.ssao_enabled = false
	if has_flag("--no-ssil"): env.ssil_enabled = false
	if has_flag("--no-taa"): get_viewport().use_taa = false
	if has_flag("--no-dof"): (atmosphere["attributes"] as CameraAttributesPractical).dof_blur_far_enabled = false
	if has_flag("--no-fog"): env.fog_enabled = false
	if has_flag("--no-probes"):
		for n in find_children("*", "ReflectionProbe", true, false):
			n.queue_free()
	if has_flag("--no-fogvol"):
		for n in find_children("*", "FogVolume", true, false):
			n.queue_free()
	if has_flag("--no-lights"):
		for n in find_children("*", "Light3D", true, false):
			if not (n is DirectionalLight3D):
				n.visible = false

## Fixed QC camera angles, derived from the layout so they track design changes.
func verify_shot_overrides(_shots: Array) -> Array:
	var iz := Izakaya.world_xform()
	return [
		{"name": "01_street", "pos": Vector3(-2.4, 1.7, 31.0), "look": Vector3(1.0, 2.2, 0.0)},
		{"name": "02_crossing", "pos": L.rail_to_world(-15.0, 8.2, 1.65), "look": L.rail_to_world(4.0, -6.0, 1.6)},
		{"name": "03_alley", "pos": L.rail_to_world(-32.0, -10.6, 1.65), "look": L.rail_to_world(2.0, -14.5, 2.2)},
		{"name": "04_interior", "pos": iz * Vector3(3.9, 1.55, -1.2), "look": iz * Vector3(-0.8, 1.15, -4.6)},
		{"name": "05_overview", "pos": Vector3(-30.0, 24.0, 44.0), "look": Vector3(2.0, 0.0, -4.0)},
		{"name": "06_doorstep", "pos": iz * Vector3(-2.9, 1.6, 2.4), "look": Vector3(0.0, 1.5, 6.0)},
		{"name": "07_train", "pos": Vector3(-5.4, 1.65, 13.5), "look": L.rail_to_world(14.0, -1.9, 2.4)},
	]

## QC: walk the player from the alley straight through the izakaya doorway.
func verify_walk_test_start() -> void:
	var iz := Izakaya.world_xform()
	player.global_position = iz * Vector3(-2.97, 0.1, 2.2)
	player.velocity = Vector3.ZERO
	player.set("auto_move", -iz.basis.z)
	var cam: Camera3D = player.get("cam")
	cam.current = true

func verify_walk_test_result() -> bool:
	var local := Izakaya.world_xform().affine_inverse() * player.global_position
	player.set("auto_move", Vector3.ZERO)
	print("[Verify] player ended at izakaya-local %s, surface=%s" % [str(local), player.get("surface")])
	return local.z < -1.5 and absf(local.x + 2.97) < 0.6

func _ambience() -> void:
	ambience = Node.new()
	ambience.set_script(AmbienceScript)
	ambience.name = "Ambience"
	add_child(ambience)
	var vend: Array[Vector3] = []
	for n in find_children("VendingMachine*", "Node3D", true, false):
		vend.append((n as Node3D).global_position + Vector3(0, 1.0, 0))
	ambience.call("setup", Izakaya.world_xform() * Vector3(0.5, 1.6, -4.0), vend)

## Called by the verify harness as each QC camera is placed.
func on_verify_shot(shot_name: String) -> void:
	if shot_name.begins_with("07") and train:
		train.call("force_pose", 30.0, 1)

func _reflection_probes() -> void:
	# street-level probes tuned for wet asphalt, shop glass and rails
	Atmosphere.add_reflection_probe(self, Vector3(0, 4, 18), Vector3(16, 10, 30), false, 0.9)
	Atmosphere.add_reflection_probe(self, Vector3(0, 4, -20), Vector3(16, 10, 30), false, 0.9)
	Atmosphere.add_reflection_probe(self, Vector3(0, 4, 0), Vector3(22, 10, 14), false, 1.0)
	for zs: float in [-1.0, 1.0]:
		for xs: float in [-1.0, 1.0]:
			var c := L.rail_to_world(xs * 30.0, zs * L.ALLEY_Z, 3.0)
			var rp := Atmosphere.add_reflection_probe(self, c, Vector3(48, 8, 8), false, 0.8)
			rp.rotation.y = deg_to_rad(L.TRACK_ANGLE_DEG)

func _timed(label: String, fn: Callable) -> void:
	if has_flag("--skip-" + label):
		return
	var t := Time.get_ticks_msec()
	fn.call()
	build_ms[label] = Time.get_ticks_msec() - t

func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(PlayerScript)
	player.name = "Player"
	player.add_to_group("player")
	player.position = SPAWN
	player.rotation.y = SPAWN_YAW
	player.set("input_enabled", not verify_mode)
	add_child(player)
	player.call("set_camera_attributes", atmosphere["attributes"])
	hud = CanvasLayer.new()
	hud.set_script(HudScript)
	hud.name = "HUD"
	hud.set("player", player)
	add_child(hud)
	player.connect("photo_mode_changed", func(a: bool) -> void: hud.call("set_photo_mode", a))
	if verify_mode:
		hud.visible = false

func _exit_tree() -> void:
	# release statically cached procedural textures/materials cleanly
	Mats.clear_cache()
	(load("res://scripts/builders/props.gd") as GDScript).call("clear_cache")

func _process(_delta: float) -> void:
	# keep the dense snow layer centred on whichever camera is active
	if weather.has("snow_near"):
		var cam := get_viewport().get_camera_3d()
		if cam:
			(weather["snow_near"] as Node3D).global_position = cam.global_position + Vector3(0, 6.0, 0)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen"):
		var m := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif event.is_action_pressed("screenshot"):
		var dir := OS.get_user_data_dir().path_join("screenshots")
		DirAccess.make_dir_recursive_absolute(dir)
		var path := dir.path_join("snow_sakura_%d.png" % Time.get_unix_time_from_system())
		get_viewport().get_texture().get_image().save_png(path)
		print("[SnowSakura] screenshot saved: ", path)
