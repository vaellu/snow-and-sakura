## Kōshi-do: wooden lattice sliding door. Slides open smoothly when the
## player approaches (proximity Area3D) and can be toggled with E. The panel is
## an AnimatableBody3D so its collision moves with it.
extends Node3D

const Synth := preload("res://scripts/audio/synth.gd")

@export var slide_distance := 1.0
@export var slide_axis := Vector3(-1, 0, 0)
@export var open_speed := 1.6

var panel: AnimatableBody3D
var sensor: Area3D
var open_amount := 0.0
var _target := 0.0
var _manual := 0        # 0 auto, 1 forced open, -1 forced closed
var _occupants := 0
var _rest: Transform3D
var _sfx: AudioStreamPlayer3D
var _sfx_pb: AudioStreamGeneratorPlayback
var _rumble := 0.0
var _rng := RandomNumberGenerator.new()
var _lp := 0.0

func setup(door_panel: AnimatableBody3D, area: Area3D) -> void:
	panel = door_panel
	sensor = area
	_rest = panel.transform
	panel.sync_to_physics = false
	sensor.body_entered.connect(_on_enter)
	sensor.body_exited.connect(_on_exit)
	_sfx = AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = Synth.RATE
	gen.buffer_length = 0.2
	_sfx.stream = gen
	_sfx.unit_size = 3.0
	_sfx.volume_db = -14.0
	_sfx.bus = "Footsteps"
	_sfx.position = _rest.origin + Vector3(0, 1.0, 0)
	add_child(_sfx)

func _on_enter(b: Node3D) -> void:
	if b is CharacterBody3D:
		_occupants += 1

func _on_exit(b: Node3D) -> void:
	if b is CharacterBody3D:
		_occupants = maxi(_occupants - 1, 0)
		if _occupants == 0:
			_manual = 0

func interact(_who: Node) -> void:
	_manual = -1 if _effective_target() > 0.5 else 1

func get_prompt() -> String:
	return "[E] 戸を閉める  Close the door" if _effective_target() > 0.5 else "[E] 戸を開ける  Open the door"

func _effective_target() -> float:
	if _manual == 1:
		return 1.0
	if _manual == -1:
		return 0.0
	return 1.0 if _occupants > 0 else 0.0

func _physics_process(delta: float) -> void:
	if panel == null:
		return
	_target = _effective_target()
	var prev := open_amount
	open_amount = move_toward(open_amount, _target, open_speed * delta)
	var eased := open_amount * open_amount * (3.0 - 2.0 * open_amount)
	panel.transform = Transform3D(_rest.basis, _rest.origin + slide_axis.normalized() * slide_distance * eased)
	_rumble = absf(open_amount - prev) / maxf(delta, 0.0001)

func _process(_delta: float) -> void:
	if _sfx == null:
		return
	if _sfx_pb == null:
		_sfx.play()
		_sfx_pb = _sfx.get_stream_playback()
	var n := _sfx_pb.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	var a := Synth.lp_coef(260.0)
	var amp := clampf(_rumble, 0.0, 1.0)
	for i in n:
		# wooden runner rumble: low filtered noise with rattling grains
		var x := (_rng.randf() * 2.0 - 1.0) * (1.0 if _rng.randf() < 0.3 else 0.3)
		_lp += (x - _lp) * a
		buf[i] = Vector2.ONE * _lp * amp * 0.9
	_sfx_pb.push_buffer(buf)
