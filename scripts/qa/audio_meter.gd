## Objective loudness QC (run with `--headless --audio-report`; the dummy
## driver mixes audio without any output, so this is silent).
## Puts the listener into typical situations and measures the master bus via
## an AudioEffectCapture:
##   RMS dBFS   - average loudness
##   peak dBFS  - loudest sample (must stay well below 0 dBFS)
##   bright dB  - RMS of the first difference relative to RMS: a proxy for
##                high-frequency / hissy content (lower = softer, less piercing)
extends Node

const L := preload("res://scripts/proc/layout.gd")
const Izakaya := preload("res://scripts/builders/izakaya.gd")

const PHASE_TIME := 4.0
const SETTLE := 1.0

var world: Node3D
var player: CharacterBody3D
var capture: AudioEffectCapture
var phases: Array = []
var _i := -1
var _t := 0.0
var _sum2 := 0.0
var _dsum2 := 0.0
var _peak := 0.0
var _n := 0
var _prev := 0.0
var results: Array = []

func start(w: Node3D, p: CharacterBody3D) -> void:
	world = w
	player = p
	AudioServer.set_bus_mute(0, false)
	capture = AudioEffectCapture.new()
	capture.buffer_length = 0.5
	AudioServer.add_bus_effect(0, capture)
	var iz := Izakaya.world_xform()
	phases = [
		{"name": "street (idle)", "pos": Vector3(-2.6, 0.3, 30.0), "move": Vector3.ZERO},
		{"name": "sidewalk (walking)", "pos": Vector3(-5.3, 0.6, 40.0), "move": Vector3(0, 0, -1)},
		{"name": "crossing + train", "pos": Vector3(-5.4, 0.6, 12.5), "move": Vector3.ZERO, "train": true},
		{"name": "izakaya (inside)", "pos": iz * Vector3(1.0, 0.3, -2.6), "move": Vector3.ZERO},
		{"name": "beside vending machines", "pos": Vector3(-4.8, 0.6, 26.5), "move": Vector3.ZERO},
	]
	_next()

func _next() -> void:
	if _i >= 0:
		var rms := sqrt(_sum2 / maxf(_n, 1))
		var drms := sqrt(_dsum2 / maxf(_n, 1))
		results.append([phases[_i]["name"], _db(rms), _db(_peak), _db(drms) - _db(rms)])
	_i += 1
	if _i >= phases.size():
		_report()
		return
	var ph: Dictionary = phases[_i]
	var train: Node = world.get("train")
	if not ph.get("train", false) and train and bool(train.get("running")):
		# park the train out of earshot again
		train.set("head_x", -400.0)
		train.set("running", false)
		train.call("_hide_all", true)
		var cr: Node = world.get("crossing")
		if cr:
			cr.call("set_warning", false, 1)
	player.global_position = ph["pos"]
	player.velocity = Vector3.ZERO
	player.set("auto_move", ph["move"])
	if ph.get("train", false):
		train.call("_start", 1)
		train.set("head_x", -40.0)
	_t = 0.0
	_sum2 = 0.0
	_dsum2 = 0.0
	_peak = 0.0
	_n = 0

func _db(v: float) -> float:
	return 20.0 * log(maxf(v, 1e-7)) / log(10.0)

func _process(delta: float) -> void:
	if _i < 0 or _i >= phases.size():
		return
	_t += delta
	var avail := capture.get_frames_available()
	if avail > 0:
		var buf := capture.get_buffer(avail)
		if _t > SETTLE:
			for f in buf:
				var m := (f.x + f.y) * 0.5
				_sum2 += m * m
				var d := m - _prev
				_dsum2 += d * d
				_prev = m
				_peak = maxf(_peak, maxf(absf(f.x), absf(f.y)))
				_n += 1
		elif buf.size() > 0:
			_prev = (buf[buf.size() - 1].x + buf[buf.size() - 1].y) * 0.5
	if _t >= PHASE_TIME + (2.0 if phases[_i].get("train", false) else 0.0):
		_next()

func _report() -> void:
	print("[Audio] %-26s %10s %10s %10s" % ["situation", "RMS dBFS", "peak dBFS", "bright dB"])
	for r in results:
		print("[Audio] %-26s %10.1f %10.1f %10.1f" % [r[0], r[1], r[2], r[3]])
	world.get_tree().quit(0)
