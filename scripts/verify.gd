## Automated visual QC. Launched with `--verify`: lets SDFGI / probes
## converge, flies a camera through fixed shots, saves PNGs and render stats
## to ./verify/ (next to the project, or next to the exported .exe), then quits.
extends Node

const SHOTS := [
	{"name": "01_street", "pos": Vector3(-2.2, 1.65, 34.0), "look": Vector3(1.5, 2.2, 0.0)},
	{"name": "02_crossing", "pos": Vector3(5.2, 1.7, 10.5), "look": Vector3(-1.0, 1.4, -2.0)},
	{"name": "03_alley", "pos": Vector3(-34.0, 1.65, -18.5), "look": Vector3(-8.0, 2.0, -13.6)},
	{"name": "04_interior", "pos": Vector3(11.6, 1.5, -15.2), "look": Vector3(15.5, 1.1, -16.6)},
	{"name": "05_overview", "pos": Vector3(-26.0, 16.0, 38.0), "look": Vector3(4.0, 0.0, -2.0)},
	{"name": "06_train", "pos": Vector3(-10.0, 1.65, 12.0), "look": Vector3(4.0, 2.0, 0.0)},
]

const WARMUP_FRAMES := 240
const SHOT_FRAMES := 75

var world: Node3D
var cam: Camera3D
var out_dir := ""
var _frame := 0
var _shot := -1
var _shot_frame := 0
var _shots: Array = []
var _fps_samples: Array[float] = []

func start(w: Node3D) -> void:
	world = w
	if OS.has_feature("template"):
		out_dir = OS.get_executable_path().get_base_dir().path_join("verify")
	else:
		out_dir = ProjectSettings.globalize_path("res://").path_join("verify")
	DirAccess.make_dir_recursive_absolute(out_dir)
	cam = Camera3D.new()
	cam.name = "VerifyCamera"
	cam.fov = 68.0
	cam.near = 0.05
	cam.far = 4000.0
	if world.get("atmosphere") and (world.get("atmosphere") as Dictionary).has("attributes"):
		cam.attributes = world.get("atmosphere")["attributes"]
	world.add_child(cam)
	cam.current = true
	_shots = SHOTS.duplicate(true)
	if world.has_method("verify_shot_overrides"):
		_shots = world.call("verify_shot_overrides", _shots)
	print("[Verify] writing to ", out_dir)
	_place(_shots[0])

func _place(shot: Dictionary) -> void:
	cam.global_position = shot["pos"]
	cam.look_at(shot["look"], Vector3.UP)
	if world.has_method("on_verify_shot"):
		world.call("on_verify_shot", shot["name"])

func _process(delta: float) -> void:
	if world == null:
		return
	_frame += 1
	if _frame < WARMUP_FRAMES:
		return
	if _shot < 0:
		_shot = 0
		_shot_frame = 0
		_place(_shots[0])
		return
	_shot_frame += 1
	_fps_samples.append(1.0 / maxf(delta, 0.0001))
	if _shot_frame >= SHOT_FRAMES:
		var shot: Dictionary = _shots[_shot]
		var img := get_viewport().get_texture().get_image()
		var path := out_dir.path_join("%s.png" % shot["name"])
		var err := img.save_png(path)
		print("[Verify] saved %s (%dx%d) err=%d  draw_calls=%d  objects=%d  prims=%d  vram=%.0fMB" % [
			path, img.get_width(), img.get_height(), err,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
		_shot += 1
		_shot_frame = 0
		if _shot >= _shots.size():
			var avg := 0.0
			for f in _fps_samples:
				avg += f
			avg /= maxf(_fps_samples.size(), 1)
			print("[Verify] done. average fps during capture: %.1f" % avg)
			get_tree().quit(0)
			return
		_place(_shots[_shot])
