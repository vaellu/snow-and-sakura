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
			return _snow(rng)
		"gravel":
			return _crunch(rng, 0.26, 3.0, 1000.0, 0.4, 5.0)
		"wood":
			return _wood(rng)
		"stone":
			return _hard(rng, 0.22, 0.15)
		_:
			return _hard(rng, 0.28, 0.35)  # wet asphalt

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
	var gate_target := 0.0
	# two-stage step: heel then roll to toe
	var heel := rng.randf_range(0.0, 0.01)
	var toe := rng.randf_range(0.08, 0.12)
	for i in n:
		var t := float(i) / RATE
		if i % maxi(grain_len, 1) == 0:
			gate_target = pow(rng.randf(), sharp)
		# glide between grain levels: a stepped gate is an audible zipper buzz
		gate += (gate_target - gate) * 0.08
		var e := 0.75 * _env_ad(maxf(t - heel, 0.0), 0.012, 0.045) + 0.6 * _env_ad(maxf(t - toe, 0.0), 0.02, 0.06)
		var x := (rng.randf() * 2.0 - 1.0) * gate
		lp += (x - lp) * a
		lp2 += (lp - lp2) * a2
		hp = lp - lp2
		out[i] = hp * e * amp * 2.2
	return out

## Fresh snow underfoot: a soft, damped compaction. Sparse micro-crackles
## (Poisson grains, each a smooth decaying burst rather than a hard gate) ride
## on a low "whumpf" of the foot pressing the pack down. Everything is band
## limited to ~2 kHz and normalised, so it is muffled but never gritty.
static func _snow(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 0.36
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var heel := rng.randf_range(0.0, 0.008)
	var toe := rng.randf_range(0.09, 0.13)
	var bright := rng.randf_range(0.85, 1.15)
	var a_l1 := lp_coef(1900.0 * bright)
	var a_l2 := lp_coef(2400.0 * bright)
	var a_hp := lp_coef(140.0)
	var a_body := lp_coef(260.0)
	var a_body2 := lp_coef(420.0)
	var grain := 0.0          # current grain envelope (exponential decay)
	var grain_rise := 0.0     # smoothed: grains swell over ~0.4 ms, no clicks
	var g_decay := exp(-1.0 / (0.0022 * RATE))
	var l1 := 0.0
	var l2 := 0.0
	var hp := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var peak := 0.0
	var sum2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := 0.9 * _env_ad(maxf(t - heel, 0.0), 0.018, 0.05) + 0.7 * _env_ad(maxf(t - toe, 0.0), 0.025, 0.065)
		# crackle density follows the pressure envelope (up to ~700 grains/s)
		if rng.randf() < env * 700.0 / RATE:
			grain = maxf(grain, rng.randf_range(0.35, 1.0))
		grain *= g_decay
		grain_rise += (grain - grain_rise) * 0.06
		var noise := rng.randf() * 2.0 - 1.0
		var crackle := noise * grain_rise
		l1 += (crackle - l1) * a_l1
		l2 += (l1 - l2) * a_l2
		hp += (l2 - hp) * a_hp
		var c := l2 - hp
		# low compaction body
		b1 += ((rng.randf() * 2.0 - 1.0) - b1) * a_body
		b2 += (b1 - b2) * a_body2
		var v := c * 1.0 + b2 * env * 2.2
		# gentle fade-in / fade-out so the sample never starts or ends on a step
		v *= minf(1.0, t / 0.003) * minf(1.0, (dur - t) / 0.04)
		out[i] = v
		peak = maxf(peak, absf(v))
		sum2 += v * v
	# level by loudness (like the old step), with a low peak ceiling
	var rms := sqrt(sum2 / n)
	var g := minf(0.024 / maxf(rms, 1e-6), 0.2 / maxf(peak, 1e-6))
	for i in n:
		out[i] *= g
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
	var a := lp_coef(1800.0)
	var as1 := lp_coef(1600.0)
	var as2 := lp_coef(500.0)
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
	var a := lp_coef(1200.0)
	var creak := rng.randf() < 0.2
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
		out[i] = s * 0.32
	return out
