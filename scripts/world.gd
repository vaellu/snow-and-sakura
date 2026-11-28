## Root of the procedural world. Builds every system at startup, spawns the
## player, and when launched with `--verify` runs the automated screenshot QC.
extends Node3D

const L := preload("res://scripts/proc/layout.gd")
const Atmosphere := preload("res://scripts/builders/atmosphere.gd")
const Terrain := preload("res://scripts/builders/terrain.gd")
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

static func has_flag(flag: String) -> bool:
	return flag in OS.get_cmdline_args() or flag in OS.get_cmdline_user_args()

func _ready() -> void:
	verify_mode = has_flag("--verify")
	var t0 := Time.get_ticks_msec()
	_timed("atmosphere", func() -> void: atmosphere = Atmosphere.build(self))
	_timed("terrain", func() -> void: Terrain.build(self))
	_spawn_player()
	print("[SnowSakura] world built in %d ms %s" % [Time.get_ticks_msec() - t0, str(build_ms)])
	if verify_mode:
		var v := Node.new()
		v.set_script(VerifyScript)
		v.name = "Verify"
		add_child(v)
		v.call("start", self)

func _timed(label: String, fn: Callable) -> void:
	var t := Time.get_ticks_msec()
	fn.call()
	build_ms[label] = Time.get_ticks_msec() - t

func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(PlayerScript)
	player.name = "Player"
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
