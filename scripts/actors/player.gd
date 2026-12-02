## First-person explorer: WASD + mouse look, sprint, smooth head-bob,
## step-up over kerbs, synthesized surface-aware footsteps, E to interact and
## Tab for a free-fly photo-mode camera.
extends CharacterBody3D

const Synth := preload("res://scripts/audio/synth.gd")

signal photo_mode_changed(active: bool)

const WALK_SPEED := 2.3
const SPRINT_SPEED := 4.6
const ACCEL := 8.0
const AIR_ACCEL := 2.0
const GRAVITY := 9.8
const EYE_HEIGHT := 1.62
const STEP_HEIGHT := 0.35
const MOUSE_SENS := 0.0022
const INTERACT_RANGE := 2.6

var head: Node3D
var cam: Camera3D
var photo_cam: Camera3D
var yaw := 0.0
var pitch := 0.0
var bob_phase := 0.0
var bob_amount := 0.0
var last_bob_sin := 0.0
var photo_mode := false
var photo_speed := 4.0
var input_enabled := true
var look_target: Object = null
var surface := "snow"
## Scripted movement (world-space direction) used by automated QC tests.
var auto_move := Vector3.ZERO

var _fs_player: AudioStreamPlayer
var _fs_playback: AudioStreamGeneratorPlayback
var _fs_queue := PackedFloat32Array()
var _fs_pos := 0
var _fs_bank: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _smoothed_cam_y := EYE_HEIGHT
var _air_time := 0.0
var steps_taken := 0

static func ensure_input_actions() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT], "interact": [KEY_E], "photo_mode": [KEY_TAB],
		"fly_up": [KEY_SPACE, KEY_E], "fly_down": [KEY_CTRL, KEY_Q],
		"toggle_help": [KEY_F1], "fullscreen": [KEY_F11], "screenshot": [KEY_F12],
		"release_mouse": [KEY_ESCAPE], "toggle_mute": [KEY_M],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			for k in keys[action]:
				var ev := InputEventKey.new()
				ev.physical_keycode = k
				InputMap.action_add_event(action, ev)

func _ready() -> void:
	ensure_input_actions()
	_rng.seed = 77
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)
	safe_margin = 0.02
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.75
	cs.shape = cap
	cs.position = Vector3(0, 0.875, 0)
	add_child(cs)
	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, EYE_HEIGHT, 0)
	add_child(head)
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.fov = 70.0
	cam.near = 0.05
	cam.far = 4000.0
	head.add_child(cam)
	cam.current = true
	photo_cam = Camera3D.new()
	photo_cam.name = "PhotoCamera"
	photo_cam.fov = 60.0
	photo_cam.near = 0.05
	photo_cam.far = 4000.0
	photo_cam.top_level = true
	add_child(photo_cam)
	yaw = rotation.y
	rotation.y = 0.0
	_apply_look()
	_setup_audio()
	if input_enabled and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func set_camera_attributes(attrs: CameraAttributes) -> void:
	cam.attributes = attrs
	photo_cam.attributes = attrs

func _setup_audio() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = Synth.RATE
	gen.buffer_length = 0.25
	_fs_player = AudioStreamPlayer.new()
	_fs_player.stream = gen
	_fs_player.volume_db = -6.0
	_fs_player.bus = "Footsteps"
	add_child(_fs_player)
	_fs_player.play()
	_fs_playback = _fs_player.get_stream_playback()
	for s in ["snow", "gravel", "wood", "stone", "asphalt"]:
		var arr: Array = []
		for v in 5:
			arr.append(Synth.footstep(s, _rng))
		_fs_bank[s] = arr

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		yaw -= mm.relative.x * MOUSE_SENS
		pitch = clampf(pitch - mm.relative.y * MOUSE_SENS, deg_to_rad(-85), deg_to_rad(85))
		_apply_look()
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif photo_mode and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			photo_cam.fov = clampf(photo_cam.fov - 3.0, 15.0, 100.0)
		elif photo_mode and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			photo_cam.fov = clampf(photo_cam.fov + 3.0, 15.0, 100.0)
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("photo_mode"):
		toggle_photo_mode()
	elif event.is_action_pressed("interact") and not photo_mode:
		_interact()

func _apply_look() -> void:
	if photo_mode:
		photo_cam.rotation = Vector3(pitch, yaw, 0)
	else:
		head.rotation = Vector3(pitch, yaw, 0)

func toggle_photo_mode() -> void:
	photo_mode = not photo_mode
	if photo_mode:
		photo_cam.global_transform = cam.global_transform
		photo_cam.fov = cam.fov
		photo_cam.current = true
	else:
		cam.current = true
		# restore walking look direction from the head
		yaw = head.rotation.y
		pitch = head.rotation.x
	photo_mode_changed.emit(photo_mode)

func _physics_process(delta: float) -> void:
	if photo_mode:
		_fly(delta)
		velocity = Vector3.ZERO
		return
	var dir := Vector3.ZERO
	var sprinting := false
	if input_enabled:
		var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		dir = (Basis(Vector3.UP, yaw) * Vector3(iv.x, 0, iv.y))
		if dir.length() > 1.0:
			dir = dir.normalized()
		sprinting = Input.is_action_pressed("sprint")
	if auto_move != Vector3.ZERO:
		dir = auto_move.normalized()
	var target_speed := SPRINT_SPEED if sprinting else WALK_SPEED
	var hv := Vector3(velocity.x, 0, velocity.z)
	var target := dir * target_speed
	var acc := ACCEL if is_on_floor() else AIR_ACCEL
	hv = hv.lerp(target, clampf(acc * delta, 0.0, 1.0))
	velocity.x = hv.x
	velocity.z = hv.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
		_air_time += delta
	else:
		velocity.y = minf(velocity.y, 0.0)
		_air_time = 0.0
	_try_step_up(delta)
	move_and_slide()
	_update_bob(delta, hv.length())
	_update_surface()
	_update_look_target()

## Stair / kerb step-up solver: probe ahead at foot height; if a wall-like
## contact blocks us, search for the lowest lift (<= STEP_HEIGHT) that clears
## it, move up-and-over, then snap back down onto the new surface.
func _try_step_up(delta: float) -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	if hv.length() < 0.05 or _air_time > 0.15:
		return
	var motion := hv * delta
	var probe := hv.normalized() * maxf(motion.length(), 0.1)
	var col := KinematicCollision3D.new()
	if not test_move(global_transform, probe, col):
		return
	if col.get_normal().y > 0.7:
		return   # walkable slope: move_and_slide handles it
	var step := -1.0
	for h: float in [0.06, 0.12, 0.18, 0.24, 0.3, STEP_HEIGHT]:
		if test_move(global_transform, Vector3.UP * h):
			break   # head would hit something
		if not test_move(global_transform.translated(Vector3.UP * h), probe):
			step = h
			break
	if step < 0.0:
		return
	global_position += Vector3.UP * step + motion
	var down := KinematicCollision3D.new()
	if test_move(global_transform, Vector3.DOWN * (step + 0.1), down):
		global_position += down.get_travel()
	_smoothed_cam_y -= step * 0.7
	steps_taken += 1

func _update_bob(delta: float, speed: float) -> void:
	var moving := is_on_floor() and speed > 0.3
	bob_amount = lerpf(bob_amount, clampf(speed / SPRINT_SPEED, 0.0, 1.0) if moving else 0.0, 6.0 * delta)
	if moving:
		bob_phase += delta * (5.2 + speed * 0.9)
	var s := sin(bob_phase * 2.0)
	_smoothed_cam_y = lerpf(_smoothed_cam_y, EYE_HEIGHT, 10.0 * delta)
	head.position.y = _smoothed_cam_y + s * 0.045 * bob_amount
	head.position.x = cos(bob_phase) * 0.03 * bob_amount
	cam.rotation.z = cos(bob_phase) * 0.006 * bob_amount
	if moving and last_bob_sin > -0.6 and s <= -0.6:
		_footstep(speed)
	last_bob_sin = s

func _update_surface() -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3, global_position + Vector3.DOWN * 0.4)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	var c: Object = hit["collider"]
	if c and c.has_meta("surface"):
		surface = str(c.get_meta("surface"))

func _footstep(speed: float) -> void:
	var bank: Array = _fs_bank.get(surface, _fs_bank["asphalt"])
	var s: PackedFloat32Array = bank[_rng.randi() % bank.size()]
	var gain := 0.6 + 0.5 * clampf(speed / SPRINT_SPEED, 0.0, 1.0)
	# overlap-add onto whatever is still ringing from the previous step:
	# truncating it mid-wave was an audible click on every fast step
	var rest := maxi(_fs_queue.size() - _fs_pos, 0)
	var q := PackedFloat32Array()
	q.resize(maxi(rest, s.size()))
	for i in rest:
		q[i] = _fs_queue[_fs_pos + i]
	for i in s.size():
		q[i] += s[i] * gain
	_fs_queue = q
	_fs_pos = 0

func _process(_delta: float) -> void:
	if _fs_playback == null:
		return
	var n := _fs_playback.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	for i in n:
		var v := 0.0
		if _fs_pos < _fs_queue.size():
			v = _fs_queue[_fs_pos]
			_fs_pos += 1
		buf[i] = Vector2(v, v)
	_fs_playback.push_buffer(buf)

func _fly(delta: float) -> void:
	if not input_enabled:
		return
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var b := photo_cam.global_transform.basis
	var v := b * Vector3(iv.x, 0, iv.y)
	if Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_E):
		v += Vector3.UP
	if Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_Q):
		v += Vector3.DOWN
	var spd := photo_speed * (4.0 if Input.is_action_pressed("sprint") else 1.0)
	photo_cam.global_position += v * spd * delta

func _update_look_target() -> void:
	var space := get_world_3d().direct_space_state
	var from := cam.global_position
	var to := from - cam.global_transform.basis.z * INTERACT_RANGE
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	q.collide_with_areas = true
	var hit := space.intersect_ray(q)
	look_target = null
	if not hit.is_empty():
		var c: Object = hit["collider"]
		var n: Node = c as Node
		while n != null:
			if n.has_method("interact"):
				look_target = n
				break
			n = n.get_parent()

func _interact() -> void:
	if look_target and look_target.has_method("interact"):
		look_target.call("interact", self)

func get_prompt() -> String:
	if photo_mode or look_target == null:
		return ""
	if look_target.has_method("get_prompt"):
		return str(look_target.call("get_prompt"))
	return "[E]"
