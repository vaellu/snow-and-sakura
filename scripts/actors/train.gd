## Four-car commuter EMU running on a timetable through the level crossing.
## Procedural stainless car bodies with lit passenger windows, cab fronts with
## LED destination signs, volumetric headlight beams, pantograph on the wire.
## Audio is fully synthesized: wheel/rail roar, VVVF motor whine, rail-joint
## "ta-tan ta-tan", horn, all pitch-shifted by a computed Doppler factor from
## the train's radial velocity relative to the listener.
extends Node3D

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const L := preload("res://scripts/proc/layout.gd")
const Synth := preload("res://scripts/audio/synth.gd")
const Props := preload("res://scripts/builders/props.gd")
const BODY := preload("res://shaders/train_body.gdshader")

const N_CARS := 4
const CAR_LEN := 19.8
const GAP := 0.6
const PITCH := CAR_LEN + GAP
const TRAIN_LEN := N_CARS * PITCH - GAP
const BODY_Y := L.RAIL_TOP + 1.0
const START_X := 300.0
const WARN_TIME := 13.0
const JOINT := 25.0
const SOUND_C := 343.0

var crossing: Node
var cars: Array[Node3D] = []
var running := false
var head_x := -START_X
var dir := 1
var track_z := -1.9
var speed := 0.0
var wait := 10.0
var trains_run := 0
var _head_lights: Array[SpotLight3D] = []
var _head_mats: Array[StandardMaterial3D] = []
var _tail_mats: Array[StandardMaterial3D] = []
var _rng := RandomNumberGenerator.new()
var _forced := false
var _horned := false

# audio state
var _ap: AudioStreamPlayer3D
var _pb: AudioStreamGeneratorPlayback
var _doppler := 1.0
var _ph_m := 0.0
var _ph_h1 := 0.0
var _ph_h2 := 0.0
var _lp_rumble := 0.0
var _lp_hi := 0.0
var _lp_lo := 0.0
var _clacks: Array = []
var _last_joint: Dictionary = {}
var _horn_left := 0.0
var _listener_x := 0.0
var _gain := 0.0

func _ready() -> void:
	name = "CommuterTrain"
	transform = L.rail_xform()
	_rng.seed = 555
	for i in N_CARS:
		cars.append(_build_car(i))
	_setup_audio()
	_hide_all(true)

# --------------------------------------------------------------------------
func _body_profile() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-1.38, 0.0), Vector2(-1.45, 0.25), Vector2(-1.45, 2.25), Vector2(-1.4, 2.55),
		Vector2(-1.2, 2.78), Vector2(-0.7, 2.9), Vector2(0.0, 2.94), Vector2(0.7, 2.9),
		Vector2(1.2, 2.78), Vector2(1.4, 2.55), Vector2(1.45, 2.25), Vector2(1.45, 0.25), Vector2(1.38, 0.0)])

func _build_car(i: int) -> Node3D:
	var car := Node3D.new()
	car.name = "Car%d" % i
	add_child(car)
	var mat := ShaderMaterial.new()
	mat.shader = BODY
	mat.set_shader_parameter("car_length", CAR_LEN)
	mat.set_shader_parameter("seed", float(i) * 1.37)
	mat.set_shader_parameter("detail_tex", Mats.detail())
	var body := MB.new()
	body.extrude(Transform3D.IDENTITY, _body_profile(), -CAR_LEN * 0.5, CAR_LEN * 0.5, Color.WHITE, true, true)
	var bmi := body.to_instance(car, mat, "Body")
	bmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var dark := MB.new()
	var grey := MB.new()
	# underfloor equipment
	dark.box_minmax(Transform3D.IDENTITY, Vector3(-5.5, -0.55, -1.15), Vector3(5.5, 0.0, 1.15))
	for bx: float in [-7.0, 7.0]:
		dark.box(Transform3D(Basis(), Vector3(bx, -0.6, 0)), Vector3(2.7, 0.35, 2.1))
		for ax: float in [-1.05, 1.05]:
			for wz: float in [-L.GAUGE * 0.5, L.GAUGE * 0.5]:
				dark.cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(bx + ax, 0.43 - 1.0, wz - 0.06)), 0.43, 0.43, 0.12, 16, Color(0.12, 0.12, 0.12), true, true)
	# couplers / gangways
	for ex: float in [-1.0, 1.0]:
		dark.box(Transform3D(Basis(), Vector3(ex * (CAR_LEN * 0.5 + 0.15), 1.2, 0)), Vector3(0.3, 2.0, 1.1))
		dark.box(Transform3D(Basis(), Vector3(ex * (CAR_LEN * 0.5 + 0.2), -0.3, 0)), Vector3(0.4, 0.2, 0.3))
	# roof AC units
	for rx: float in [-5.0, 5.0]:
		grey.box(Transform3D(Basis(), Vector3(rx, 3.05, 0)), Vector3(3.2, 0.3, 1.9), Color(0.75, 0.76, 0.78))
	# pantograph on car 1 (single-arm), pressed against the contact wire
	if i == 1:
		var top := L.RAIL_TOP + 5.1 - BODY_Y
		grey.box(Transform3D(Basis(), Vector3(2.0, 3.0, 0)), Vector3(1.6, 0.12, 1.4), Color(0.3, 0.3, 0.32))
		grey.cylinder_between(Vector3(2.6, 3.05, 0), Vector3(1.2, (3.05 + top) * 0.5, 0), 0.04, 0.035, 6, Color(0.2, 0.2, 0.22))
		grey.cylinder_between(Vector3(1.2, (3.05 + top) * 0.5, 0), Vector3(2.3, top - 0.05, 0), 0.03, 0.025, 6, Color(0.2, 0.2, 0.22))
		grey.box(Transform3D(Basis(), Vector3(2.3, top - 0.03, 0)), Vector3(0.12, 0.05, 1.6), Color(0.15, 0.15, 0.15))
	dark.to_instance(car, Mats.surface("metal_dark", {"snow_amount": 0.0, "grime": 0.0}), "Underframe")
	grey.to_instance(car, Mats.surface("vertex_paint", {"metallic": 0.4, "roughness": 0.45, "snow_threshold": 0.6}), "RoofEquipment")
	# cab front on the outer ends of the first and last car
	if i == 0 or i == N_CARS - 1:
		_build_cab(car, i == 0)
	# interior lights spilling through the windows onto the snow
	for lx: float in [-5.0, 5.0]:
		var ol := OmniLight3D.new()
		ol.light_color = Color(0.92, 0.95, 1.0)
		ol.light_energy = 0.9
		ol.omni_range = 7.0
		ol.omni_attenuation = 1.6
		ol.light_volumetric_fog_energy = 0.0
		ol.light_specular = 0.1
		ol.position = Vector3(lx, 1.6, 0)
		car.add_child(ol)
	return car

func _build_cab(car: Node3D, leading: bool) -> void:
	var x := CAR_LEN * 0.5
	var cab := MB.new()
	cab.box_minmax(Transform3D.IDENTITY, Vector3(x, 0.0, -1.42), Vector3(x + 0.12, 2.6, 1.42), Color(0.6, 0.62, 0.65))
	cab.box_minmax(Transform3D.IDENTITY, Vector3(x, 0.72, -1.43), Vector3(x + 0.13, 0.95, 1.43), Color(0.1, 0.55, 0.85))
	cab.to_instance(car, Mats.surface("vertex_paint", {"metallic": 0.7, "roughness": 0.3, "snow_amount": 0.0}), "CabFront")
	var glass := Props.new_window_mb()
	glass.panel(Vector3(x + 0.125, 1.65, 0), Vector3(0, 0, -1), Vector3.UP, 2.5, 0.95, Vector3.RIGHT, Color(0, 0, 0, 0.05))
	glass.to_instance(car, Props.window_material(), "Windshield", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# LED destination sign
	var sign := MB.new()
	sign.box_minmax(Transform3D.IDENTITY, Vector3(x + 0.12, 2.25, -0.7), Vector3(x + 0.14, 2.5, 0.7))
	sign.to_instance(car, Mats.std_emissive("train_dest", Color(0.05, 0.05, 0.05), 0.0), "DestSign", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var lab := Props.label(car, "普通  桜町", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x + 0.145, 2.375, 0)), 0.17, Color(1.0, 0.6, 0.15), "gothic", Color(0, 0, 0, 0), true)
	lab.modulate = Color(1.6, 0.9, 0.25)
	# head + tail lamps
	var hm: StandardMaterial3D = Mats.std_emissive("train_head_%d" % _head_mats.size(), Color(1.0, 0.97, 0.9), 0.0).duplicate() as StandardMaterial3D
	var tm: StandardMaterial3D = Mats.std_emissive("train_tail_%d" % _tail_mats.size(), Color(1.0, 0.08, 0.04), 0.0).duplicate() as StandardMaterial3D
	for z: float in [-0.95, 0.95]:
		var hl := MB.new()
		hl.cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(x + 0.12, 0.45, z)), 0.11, 0.11, 0.03, 16)
		hl.to_instance(car, hm, "HeadLamp", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var tl := MB.new()
		tl.cylinder(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(x + 0.12, 0.45, z * 0.62)), 0.07, 0.07, 0.03, 12)
		tl.to_instance(car, tm, "TailLamp", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_head_mats.append(hm)
	_tail_mats.append(tm)
	var sl := SpotLight3D.new()
	sl.name = "Headlight"
	sl.light_color = Color(1.0, 0.96, 0.88)
	sl.light_energy = 0.0
	sl.spot_range = 90.0
	sl.spot_angle = 16.0
	sl.spot_angle_attenuation = 1.5
	sl.light_volumetric_fog_energy = 5.0
	sl.shadow_enabled = true
	sl.position = Vector3(x + 0.4, 0.5, 0)
	sl.rotation = Vector3(-0.03, -PI * 0.5, 0)
	car.add_child(sl)
	_head_lights.append(sl)

# --------------------------------------------------------------------------
func _hide_all(h: bool) -> void:
	for c in cars:
		c.visible = not h
	for l in _head_lights:
		l.visible = not h

func _start(force_dir := 0) -> void:
	trains_run += 1
	dir = force_dir if force_dir != 0 else (1 if trains_run % 2 == 1 else -1)
	track_z = -1.9 if dir > 0 else 1.9       # left-hand running
	head_x = -dir * START_X
	speed = L.TRAIN_SPEED * _rng.randf_range(0.9, 1.1)
	running = true
	_horned = false
	_last_joint.clear()
	_hide_all(false)
	# car 0 leads; car N-1 trails with its cab facing backwards
	for i in N_CARS:
		cars[i].rotation.y = 0.0 if dir > 0 else PI
		if i == N_CARS - 1:
			cars[i].rotation.y += PI
	_head_mats[0].emission_energy_multiplier = 9.0
	_tail_mats[0].emission_energy_multiplier = 0.0
	_head_mats[1].emission_energy_multiplier = 0.0
	_tail_mats[1].emission_energy_multiplier = 6.0
	_head_lights[0].light_energy = 14.0
	_head_lights[1].light_energy = 0.0

func tail_x() -> float:
	return head_x - dir * TRAIN_LEN

func _place_cars() -> void:
	for i in N_CARS:
		var cx := head_x - dir * (CAR_LEN * 0.5 + i * PITCH)
		cars[i].position = Vector3(cx, BODY_Y, track_z)
		# cars beyond the tunnel mouths are never visible: don't render them
		cars[i].visible = running and absf(cx) < L.RAIL_EXTENT + CAR_LEN * 0.5

## Verify/photo hook: freeze the train mid-crossing with gates down.
func force_pose(hx: float, direction: int) -> void:
	_start(direction)
	head_x = hx
	_forced = true
	_place_cars()
	if crossing:
		crossing.call("set_warning", true, dir)
		crossing.set("arm_angle", 0.0)
		crossing.set("_warn_time", 30.0)

func _physics_process(delta: float) -> void:
	if not running:
		wait -= delta
		if wait <= 0.0:
			_start()
		return
	if not _forced:
		head_x += dir * speed * delta
	_place_cars()
	var head_dist := (0.0 - head_x) * dir
	var cleared := (tail_x() - 0.0) * dir > 12.0
	if crossing:
		var warn := head_dist < speed * WARN_TIME + 6.0 and not cleared
		if crossing.get("warning") != warn:
			crossing.call("set_warning", warn, dir)
	if not _horned and head_dist < 170.0:
		_horned = true
		_horn_left = 1.1
	_push_player()
	if (tail_x() * dir) > START_X:
		running = false
		_hide_all(true)
		wait = _rng.randf_range(28.0, 48.0)

## Keep anyone standing on the tracks from being run through.
func _push_player() -> void:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return
	var lp := global_transform.affine_inverse() * p.global_position
	var lo := minf(head_x, tail_x())
	var hi := maxf(head_x, tail_x())
	if lp.x > lo - 0.5 and lp.x < hi + 0.5 and absf(lp.z - track_z) < 1.75 and lp.y < 4.5:
		var side := signf(lp.z - track_z)
		if side == 0.0:
			side = 1.0
		lp.z = track_z + side * 1.8
		p.global_position = global_transform * lp

# --------------------------------------------------------------------------
# Audio
# --------------------------------------------------------------------------
func _setup_audio() -> void:
	_ap = AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = Synth.RATE
	gen.buffer_length = 0.2
	_ap.stream = gen
	_ap.unit_size = 10.0
	_ap.max_db = -3.0
	_ap.bus = "Train"
	_ap.max_distance = 450.0
	_ap.attenuation_filter_cutoff_hz = 20500.0
	_ap.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED   # we do our own
	add_child(_ap)

func _process(delta: float) -> void:
	if _pb == null:
		_ap.play()
		_pb = _ap.get_stream_playback()
	var cam := get_viewport().get_camera_3d()
	var target_gain := 1.0 if running else 0.0
	_gain = move_toward(_gain, target_gain, delta * 2.0)
	if cam and running:
		var lp := global_transform.affine_inverse() * cam.global_position
		_listener_x = lp.x
		var tx := clampf(lp.x, minf(head_x, tail_x()), maxf(head_x, tail_x()))
		var src := Vector3(tx, BODY_Y + 0.3, track_z)
		_ap.position = src
		var to_l := (lp - src)
		var vr := 0.0
		if to_l.length() > 0.01:
			vr = Vector3(dir * speed, 0, 0).dot(to_l.normalized())
		var target := SOUND_C / maxf(SOUND_C - vr, 1.0)
		_doppler = lerpf(_doppler, target, clampf(delta * 6.0, 0.0, 1.0))
		_schedule_clacks()
	_fill(delta)

func _schedule_clacks() -> void:
	for i in N_CARS:
		var cx := head_x - dir * (CAR_LEN * 0.5 + i * PITCH)
		var k := 0
		for bx: float in [-7.0, 7.0]:
			for ax: float in [-1.05, 1.05]:
				var x := cx + bx + ax
				var j := int(floor(x / JOINT))
				var key := i * 4 + k
				k += 1
				if _last_joint.has(key) and _last_joint[key] != j:
					var dist := absf(x - _listener_x)
					var amp := 1.0 / (1.0 + dist / 5.0)
					if amp > 0.04 and _clacks.size() < 12:
						_clacks.append([0, amp * _rng.randf_range(0.8, 1.1)])
				_last_joint[key] = j

func _fill(delta: float) -> void:
	if _pb == null:
		return
	var n := _pb.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	if _gain <= 0.001 and _clacks.is_empty() and _horn_left <= 0.0:
		_pb.push_buffer(buf)
		return
	var dop := _doppler
	var sp := clampf(speed / 15.0, 0.0, 1.5) * _gain
	var a_rum := Synth.lp_coef(140.0 * dop)
	var a_hi := Synth.lp_coef(1300.0 * dop)
	var a_lo := Synth.lp_coef(450.0 * dop)
	var fm := (180.0 + speed * 26.0) * dop
	var fh1 := 311.0 * dop
	var fh2 := 392.0 * dop
	var inv := 1.0 / Synth.RATE
	for i in n:
		var noise := _rng.randf() * 2.0 - 1.0
		_lp_rumble += (noise - _lp_rumble) * a_rum
		_lp_hi += (noise - _lp_hi) * a_hi
		_lp_lo += (_lp_hi - _lp_lo) * a_lo
		var roar := (_lp_hi - _lp_lo)
		_ph_m = fmod(_ph_m + fm * inv, 1.0)
		var motor := sin(TAU * _ph_m) * 0.5 + sin(TAU * _ph_m * 2.0) * 0.3 + sin(TAU * _ph_m * 3.0) * 0.15
		var s := _lp_rumble * 1.6 * sp + roar * 0.3 * sp + motor * 0.03 * sp
		# rail joint clacks: sharp transient + low thump
		var c := 0
		while c < _clacks.size():
			var cl: Array = _clacks[c]
			var age: int = cl[0]
			var t := float(age) * inv
			var amp: float = cl[1]
			# rounded clack: low-passed transient + low thump (no white-noise spike)
			s += (_lp_hi * exp(-t / 0.008) * 1.2 + sin(TAU * 85.0 * dop * t) * exp(-t / 0.05) * 0.5) * amp
			cl[0] = age + 1
			if t > 0.25:
				_clacks.remove_at(c)
			else:
				c += 1
		if _horn_left > 0.0:
			_ph_h1 = fmod(_ph_h1 + fh1 * inv, 1.0)
			_ph_h2 = fmod(_ph_h2 + fh2 * inv, 1.0)
			var env := clampf(_horn_left / 0.1, 0.0, 1.0) * clampf((1.1 - _horn_left) / 0.04, 0.0, 1.0)
			var horn := tanh(1.6 * sin(TAU * _ph_h1)) + tanh(1.6 * sin(TAU * _ph_h2))
			s += horn * 0.07 * env
			_horn_left -= inv
		s = clampf(s, -1.0, 1.0)
		buf[i] = Vector2(s, s)
	_pb.push_buffer(buf)
