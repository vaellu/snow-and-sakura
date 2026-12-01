## Audio bus layout. Every synthesized source goes through a bus that trims
## harsh highs, then the master chain glues and protects the mix:
##   Master   : gentle 7 kHz high-cut, soft compressor, limiter at -6 dBFS
##   Ambience : wind, vending hum         (-6 dB, high-cut 1.6 kHz, outdoor reverb)
##   Interior : izakaya murmur & clinks   (-8 dB, high-cut 1.4 kHz, small-room reverb)
##   Footsteps: footsteps, door runner     (-4 dB, high-cut 2.8 kHz)
##   Train    : train roar/motor/clacks    (-3 dB, high-cut 3.2 kHz, outdoor reverb)
##   Bell     : level-crossing bell        (-7 dB, high-cut 3.5 kHz, outdoor reverb)
extends RefCounted

static var _ready := false

static func setup() -> void:
	if _ready:
		return
	_ready = true
	var master := 0
	var hc := AudioEffectLowPassFilter.new()
	hc.cutoff_hz = 7000.0
	hc.resonance = 0.5
	AudioServer.add_bus_effect(master, hc)
	var comp := AudioEffectCompressor.new()
	comp.threshold = -20.0
	comp.ratio = 3.0
	comp.attack_us = 8000.0
	comp.release_ms = 250.0
	comp.gain = 0.0
	AudioServer.add_bus_effect(master, comp)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -6.0
	lim.pre_gain_db = 0.0
	AudioServer.add_bus_effect(master, lim)
	_bus("Ambience", -6.0, 1600.0, _reverb(0.7, 0.35, 0.12))
	_bus("Interior", -8.0, 1400.0, _reverb(0.25, 0.6, 0.25))
	_bus("Footsteps", -4.0, 2800.0, null)
	_bus("Train", -3.0, 3200.0, _reverb(0.8, 0.4, 0.15))
	_bus("Bell", -7.0, 3500.0, _reverb(0.75, 0.4, 0.2))

static func _reverb(room: float, damp: float, wet: float) -> AudioEffectReverb:
	var r := AudioEffectReverb.new()
	r.room_size = room
	r.damping = damp
	r.wet = wet
	r.dry = 1.0
	r.spread = 0.6
	r.hipass = 0.15
	return r

static func _bus(bus_name: String, vol: float, cutoff: float, reverb: AudioEffectReverb) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	AudioServer.set_bus_volume_db(idx, vol)
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = cutoff
	lp.resonance = 0.5
	AudioServer.add_bus_effect(idx, lp)
	if reverb:
		AudioServer.add_bus_effect(idx, reverb)
