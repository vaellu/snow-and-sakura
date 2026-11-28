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

var WARMUP_FRAMES := 240
const SHOT_FRAMES := 75

var world: Node3D
var cam: Camera3D
var out_dir := ""
var _frame := 0
var _shot := -1
var _shot_frame := 0
var _shots: Array = []
var _fps_samples: Array[float] = []
var _walk_frame := -1
var _walk_t0 := 0
var _ms_shot := 0.0
var _ms_n := 0
var _ms_total := 0.0
var _ms_total_n := 0
var _gpu_ms := 0.0
var _cpu_ms := 0.0

func start(w: Node3D) -> void:
	world = w
	if OS.has_feature("template"):
		out_dir = OS.get_executable_path().get_base_dir().path_join("verify")
	else:
		out_dir = ProjectSettings.globalize_path("res://").path_join("verify")
	DirAccess.make_dir_recursive_absolute(out_dir)
	# uncapped frame rate so the reported GPU cost is real, not the vsync cap
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	Engine.max_fps = 0
	# keep the editor from importing QC screenshots as project assets
	var gi := FileAccess.open(out_dir.path_join(".gdignore"), FileAccess.WRITE)
	if gi:
		gi.close()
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
	for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			var keep := a.substr(8).split(",")
			_shots = _shots.filter(func(s: Dictionary) -> bool: return str(s["name"]).substr(0, 2) in keep)
		if a.begins_with("--suffix="):
			for s: Dictionary in _shots:
				s["name"] = str(s["name"]) + a.substr(9)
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
	if _walk_frame >= 0:
		_walk_frame += 1
		var timed_out := Time.get_ticks_msec() - _walk_t0 > 240000
		if world.call("verify_walk_test_done") or timed_out:
			var ok: bool = world.call("verify_walk_test_result")
			print("[Verify] traversal + facade-gap QC: %s" % ("PASS" if ok and not timed_out else "FAIL"))
			_finish()
		return
	if _shot < 0:
		_shot = 0
		_shot_frame = 0
		_place(_shots[0])
		return
	_shot_frame += 1
	if _shot_frame > 20:
		_fps_samples.append(1.0 / maxf(delta, 0.0001))
		_ms_shot += delta * 1000.0
		_ms_n += 1
		var vp := get_viewport().get_viewport_rid()
		_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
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
		print("[Verify] %s: %.2f ms/frame (%.0f fps)  gpu %.2f ms  render-cpu %.2f ms" % [shot["name"], _ms_shot / maxf(_ms_n, 1), 1000.0 * _ms_n / maxf(_ms_shot, 0.001), _gpu_ms / maxf(_ms_n, 1), _cpu_ms / maxf(_ms_n, 1)])
		_gpu_ms = 0.0
		_cpu_ms = 0.0
		_ms_total += _ms_shot
		_ms_total_n += _ms_n
		_ms_shot = 0.0
		_ms_n = 0
		_shot += 1
		_shot_frame = 0
		if _shot >= _shots.size() and world.has_method("verify_walk_test_start") and _walk_frame < 0:
			_walk_frame = 0
			_walk_t0 = Time.get_ticks_msec()
			world.call("verify_walk_test_start")
			return
		if _shot >= _shots.size():
			_finish()
			return
		_place(_shots[_shot])

func _finish() -> void:
	var avg := 0.0
	for f in _fps_samples:
		avg += f
	avg /= maxf(_fps_samples.size(), 1)
	print("[Verify] done. GPU-bound average over all shots: %.2f ms/frame = %.1f fps (uncapped)" % [_ms_total / maxf(_ms_total_n, 1), 1000.0 * _ms_total_n / maxf(_ms_total, 0.001)])
	set_process(false)
	get_tree().quit(0)
