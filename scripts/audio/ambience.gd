## Synthesized ambience: gusting winter wind (global), muffled izakaya
## murmur with clinks and a simmering pot (positional, inside the shop), and
## the electrical hum of vending machines (positional).
extends Node

const Synth := preload("res://scripts/audio/synth.gd")

var _rng := RandomNumberGenerator.new()
var _wind: AudioStreamPlayer
var _wind_pb: AudioStreamGeneratorPlayback
var _murmur: AudioStreamPlayer3D
var _murmur_pb: AudioStreamGeneratorPlayback
var _hums: Array[AudioStreamPlayer3D] = []
var _hum_pbs: Array[AudioStreamGeneratorPlayback] = []
var _t := 0.0

# filter state
var _w1 := 0.0
var _w2 := 0.0
var _gust := 0.5
var _gust_target := 0.5
var _m1 := 0.0
var _m2 := 0.0
var _syll := 0.0
var _syll_target := 0.0
var _clink_t := -1.0
var _clink_f := 2400.0
var _bubble := 0.0
var _hum_ph := 0.0
var _brown := 0.0
var _m_brown := 0.0

func _gen(rate := Synth.RATE) -> AudioStreamGenerator:
	var g := AudioStreamGenerator.new()
	g.mix_rate = rate
	g.buffer_length = 0.25
	return g

func setup(izakaya_pos: Vector3, vending_positions: Array[Vector3]) -> void:
	_rng.seed = 99
	_wind = AudioStreamPlayer.new()
	_wind.stream = _gen()
	_wind.volume_db = -12.0
	_wind.bus = "Ambience"
	add_child(_wind)
	_murmur = AudioStreamPlayer3D.new()
	_murmur.stream = _gen()
	_murmur.position = izakaya_pos
	_murmur.unit_size = 2.5
	_murmur.max_distance = 18.0
	_murmur.volume_db = -10.0
	_murmur.max_db = -6.0
	_murmur.bus = "Interior"
	add_child(_murmur)
	for vp in vending_positions:
		var h := AudioStreamPlayer3D.new()
		h.stream = _gen(11025)
		h.position = vp
		h.unit_size = 0.8
		h.max_distance = 6.0
		h.volume_db = -20.0
		h.max_db = -12.0
		h.bus = "Ambience"
		add_child(h)
		_hums.append(h)

func _process(delta: float) -> void:
	_t += delta
	if _wind_pb == null and _wind:
		_wind.play()
		_wind_pb = _wind.get_stream_playback()
		_murmur.play()
		_murmur_pb = _murmur.get_stream_playback()
		for h in _hums:
			h.play()
			_hum_pbs.append(h.get_stream_playback())
	if _wind_pb == null:
		return
	_fill_wind()
	_fill_murmur()
	for pb in _hum_pbs:
		_fill_hum(pb)

func _fill_wind() -> void:
	# Soft winter wind: brown noise (leaky-integrated white noise) through two
	# low-pass stages, slowly swelling gusts. No hiss: almost nothing above ~400 Hz.
	var n := _wind_pb.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	var a1 := Synth.lp_coef(120.0 + 220.0 * _gust)
	var a2 := Synth.lp_coef(260.0)
	for i in n:
		if i % 512 == 0 and _rng.randf() < 0.012:
			_gust_target = _rng.randf_range(0.2, 0.8)
		_gust = lerpf(_gust, _gust_target, 0.00008)
		_brown = (_brown + (_rng.randf() * 2.0 - 1.0) * 0.02) * 0.998
		_w1 += (_brown - _w1) * a1
		_w2 += (_w1 - _w2) * a2
		var s := _w2 * (0.5 + 0.9 * _gust) * 0.55
		buf[i] = Vector2(s * 0.92, s * 1.08)
	_wind_pb.push_buffer(buf)

func _fill_murmur() -> void:
	# Muffled conversation heard through the room: low brown-noise "voices"
	# under a 320 Hz low-pass with slow syllabic swells, quiet clinks and the
	# occasional bubble from the stock pot. Deliberately understated.
	var n := _murmur_pb.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	var inv := 1.0 / Synth.RATE
	var a_v := Synth.lp_coef(320.0)
	for i in n:
		if i % 2400 == 0:
			_syll_target = _rng.randf_range(0.15, 0.6) if _rng.randf() < 0.6 else 0.05
		_syll = lerpf(_syll, _syll_target, 0.0006)
		_m_brown = (_m_brown + (_rng.randf() * 2.0 - 1.0) * 0.03) * 0.997
		_m1 += (_m_brown - _m1) * a_v
		_m2 += (_m1 - _m2) * a_v
		var voice := _m2 * _syll * 0.7
		if _clink_t < 0.0 and _rng.randf() < 0.00002:
			_clink_t = 0.0
			_clink_f = _rng.randf_range(1200.0, 2000.0)
		var clink := 0.0
		if _clink_t >= 0.0:
			clink = sin(TAU * _clink_f * _clink_t) * exp(-_clink_t / 0.07) * 0.05 * minf(_clink_t / 0.003, 1.0)
			_clink_t += inv
			if _clink_t > 0.4:
				_clink_t = -1.0
		var bub := 0.0
		if _rng.randf() < 0.0004:
			_bubble = 1.0
		if _bubble > 0.001:
			bub = sin(_t * 520.0 + float(i) * 0.12) * _bubble * 0.02
			_bubble *= 0.996
		var s := voice + clink + bub
		buf[i] = Vector2(s, s)
	_murmur_pb.push_buffer(buf)

func _fill_hum(pb: AudioStreamGeneratorPlayback) -> void:
	# compressor hum: pure low sines, no noise
	var n := pb.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	for i in n:
		_hum_ph = fmod(_hum_ph + 100.0 / 11025.0, 1.0)
		var s := sin(TAU * _hum_ph) * 0.7 + sin(TAU * _hum_ph * 2.0) * 0.18
		buf[i] = Vector2(s, s) * 0.06
	pb.push_buffer(buf)
