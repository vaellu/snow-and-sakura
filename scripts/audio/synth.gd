## Offline/real-time DSP helpers: all game audio is synthesized, no samples.
extends RefCounted

const RATE := 22050.0

## One-pole low-pass coefficient for a cutoff frequency.
static func lp_coef(cutoff: float, rate := RATE) -> float:
	return 1.0 - exp(-TAU * cutoff / rate)

## Generate a footstep for a surface. Returns mono samples.
static func footstep(surface: String, rng: RandomNumberGenerator) -> PackedFloat32Array:
	match surface:
		"snow":
			return _crunch(rng, 0.30, 3.0, 2600.0, 0.55, 1.5)
		"gravel":
			return _crunch(rng, 0.26, 5.0, 1700.0, 0.75, 4.0)
		"wood":
			return _wood(rng)
		"stone":
			return _hard(rng, 0.35, 0.25)
		_:
			return _hard(rng, 0.55, 0.9)   # wet asphalt

static func _env_ad(t: float, attack: float, decay: float) -> float:
	if t < attack:
		return t / attack
	return exp(-(t - attack) / decay)

## Compressed-snow / gravel crunch: dense random grains through a band filter.
static func _crunch(rng: RandomNumberGenerator, dur: float, sharp: float, cutoff: float,
		amp: float, grain_ms: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var hp := 0.0
	var a := lp_coef(cutoff * rng.randf_range(0.85, 1.2))
	var a2 := lp_coef(180.0)
	var grain_len := int(grain_ms * 0.001 * RATE)
	var gate := 0.0
	# two-stage step: heel then roll to toe
	var heel := rng.randf_range(0.0, 0.01)
	var toe := rng.randf_range(0.08, 0.12)
	for i in n:
		var t := float(i) / RATE
		if i % maxi(grain_len, 1) == 0:
			gate = pow(rng.randf(), sharp)
		var e := 0.75 * _env_ad(maxf(t - heel, 0.0), 0.012, 0.045) + 0.6 * _env_ad(maxf(t - toe, 0.0), 0.02, 0.06)
		var x := (rng.randf() * 2.0 - 1.0) * gate
		lp += (x - lp) * a
		lp2 += (lp - lp2) * a2
		hp = lp - lp2
		out[i] = hp * e * amp * 2.2
	return out

## Hard wet surface: heel click + toe click + small splash.
static func _hard(rng: RandomNumberGenerator, amp: float, splash: float) -> PackedFloat32Array:
	var dur := 0.32
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp_s := 0.0
	var lp_s2 := 0.0
	var a := lp_coef(4200.0)
	var as1 := lp_coef(3200.0)
	var as2 := lp_coef(900.0)
	var toe := rng.randf_range(0.07, 0.1)
	var f0 := rng.randf_range(160.0, 220.0)
	for i in n:
		var t := float(i) / RATE
		var x := rng.randf() * 2.0 - 1.0
		lp += (x - lp) * a
		var click := lp * (exp(-t / 0.006) + 0.6 * exp(-maxf(t - toe, 0.0) / 0.007) * float(t >= toe))
		var body := sin(TAU * f0 * t) * exp(-t / 0.025) * 0.5
		lp_s += (x - lp_s) * as1
		lp_s2 += (lp_s - lp_s2) * as2
		var sp := (lp_s - lp_s2) * _env_ad(t, 0.015, 0.07) * splash * (0.6 + 0.8 * rng.randf())
		out[i] = (click * 0.9 + body * 0.4 + sp * 1.6) * amp
	return out

## Wooden floorboards: low resonant thump with a soft creak.
static func _wood(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 0.35
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var f0 := rng.randf_range(95.0, 125.0)
	var f1 := f0 * rng.randf_range(2.2, 2.6)
	var lp := 0.0
	var a := lp_coef(2500.0)
	var creak := rng.randf() < 0.3
	var cf := rng.randf_range(600.0, 900.0)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := rng.randf() * 2.0 - 1.0
		lp += (x - lp) * a
		var bend := 1.0 + 0.6 * exp(-t / 0.01)
		phase += TAU * f0 * bend / RATE
		var thump := sin(phase) * exp(-t / 0.07) + 0.4 * sin(TAU * f1 * t) * exp(-t / 0.035)
		var click := lp * exp(-t / 0.005)
		var s := thump * 0.8 + click * 0.5
		if creak and t > 0.05:
			var ct := t - 0.05
			s += sin(TAU * cf * ct + 3.0 * sin(TAU * 31.0 * ct)) * exp(-ct / 0.08) * 0.08 * (1.0 + sin(TAU * 140.0 * ct))
		out[i] = s * 0.45
	return out
