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

func _gen(rate := Synth.RATE) -> AudioStreamGenerator:
	var g := AudioStreamGenerator.new()
	g.mix_rate = rate
	g.buffer_length = 0.25
	return g

func setup(izakaya_pos: Vector3, vending_positions: Array[Vector3]) -> void:
	_rng.seed = 99
	_wind = AudioStreamPlayer.new()
	_wind.stream = _gen()
	_wind.volume_db = -14.0
	add_child(_wind)
	_murmur = AudioStreamPlayer3D.new()
	_murmur.stream = _gen()
	_murmur.position = izakaya_pos
	_murmur.unit_size = 3.5
	_murmur.max_distance = 30.0
	_murmur.volume_db = -6.0
	add_child(_murmur)
	for vp in vending_positions:
		var h := AudioStreamPlayer3D.new()
		h.stream = _gen(11025)
		h.position = vp
		h.unit_size = 1.2
		h.max_distance = 12.0
		h.volume_db = -18.0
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
	var n := _wind_pb.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	for i in n:
		if i % 512 == 0:
			if _rng.randf() < 0.01:
				_gust_target = _rng.randf_range(0.25, 1.0)
		_gust = lerpf(_gust, _gust_target, 0.0002)
		var x := _rng.randf() * 2.0 - 1.0
		var a := Synth.lp_coef(180.0 + 500.0 * _gust)
		_w1 += (x - _w1) * a
		_w2 += (_w1 - _w2) * 0.02
		var s := (_w1 - _w2 * 0.5) * (0.6 + 1.4 * _gust)
		buf[i] = Vector2(s * 0.9, s * 1.1)
	_wind_pb.push_buffer(buf)

func _fill_murmur() -> void:
	var n := _murmur_pb.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	var inv := 1.0 / Synth.RATE
	for i in n:
		# voices: noise through a formant-ish band, gated at syllable rate
		if i % 1200 == 0:
			_syll_target = _rng.randf() if _rng.randf() < 0.7 else 0.0
		_syll = lerpf(_syll, _syll_target, 0.002)
		var x := _rng.randf() * 2.0 - 1.0
		_m1 += (x - _m1) * 0.12
		_m2 += (_m1 - _m2) * 0.03
		var voice := (_m1 - _m2) * _syll * 0.8
		# occasional glass / ceramic clink
		if _clink_t < 0.0 and _rng.randf() < 0.00004:
			_clink_t = 0.0
			_clink_f = _rng.randf_range(1800.0, 3400.0)
		var clink := 0.0
		if _clink_t >= 0.0:
			clink = sin(TAU * _clink_f * _clink_t) * exp(-_clink_t / 0.09) * 0.35 + sin(TAU * _clink_f * 2.71 * _clink_t) * exp(-_clink_t / 0.04) * 0.15
			_clink_t += inv
			if _clink_t > 0.6:
				_clink_t = -1.0
		# simmering stock pot bubbles
		var bub := 0.0
		if _rng.randf() < 0.0008:
			_bubble = 1.0
		if _bubble > 0.001:
			bub = sin(_t * 900.0 + float(i) * 0.25) * _bubble * 0.08
			_bubble *= 0.997
		var s := voice + clink + bub
		buf[i] = Vector2(s, s)
	_murmur_pb.push_buffer(buf)

func _fill_hum(pb: AudioStreamGeneratorPlayback) -> void:
	var n := pb.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	for i in n:
		_hum_ph = fmod(_hum_ph + 100.0 / 11025.0, 1.0)
		var s := sin(TAU * _hum_ph) * 0.6 + sin(TAU * _hum_ph * 2.0) * 0.3 + sin(TAU * _hum_ph * 3.0) * 0.1
		s += (_rng.randf() * 2.0 - 1.0) * 0.03
		buf[i] = Vector2(s, s) * 0.5
	pb.push_buffer(buf)
