## Level crossing (fumikiri): four warning posts (alternating red lamps with
## hooded back boards, crossbucks, directional arrow indicators, electronic
## bell, junction box, name plate), gate machines (shōdanki) with an access
## door, drive hub, counterweight and a tapered striped boom carrying flashing
## lamps and a tip light, and a synthesized electronic crossing bell.
extends Node3D

const MB := preload("res://scripts/proc/mesh_builder.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const L := preload("res://scripts/proc/layout.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")
const Synth := preload("res://scripts/audio/synth.gd")
const STRIPES := preload("res://shaders/stripes.gdshader")
const Props := preload("res://scripts/builders/props.gd")

const ARM_UP := deg_to_rad(84.0)
const LOWER_DELAY := 3.5
const LOWER_TIME := 6.0
const RAISE_TIME := 4.0
const FLASH_HZ := 0.9

var warning := false
var from_dir := 1            # +1: train approaching from rail -x (moving +x)
var arm_angle := ARM_UP
var _warn_time := 0.0
var _arms: Array[Node3D] = []
var _lamp_a: StandardMaterial3D
var _lamp_b: StandardMaterial3D
var _arrow_w: StandardMaterial3D
var _arrow_e: StandardMaterial3D
var _lights_a: Array[OmniLight3D] = []
var _lights_b: Array[OmniLight3D] = []
var _players: Array[AudioStreamPlayer3D] = []
var _playbacks: Array[AudioStreamGeneratorPlayback] = []
var _bell_t := 0.0
var _bell_strike := 0
var _bell_gain := 0.0

func _ready() -> void:
	name = "LevelCrossing"
	_lamp_a = _emissive(Color(1.0, 0.08, 0.03))
	_lamp_b = _emissive(Color(1.0, 0.08, 0.03))
	_arrow_w = _emissive(Color(1.0, 0.55, 0.1))
	_arrow_e = _emissive(Color(1.0, 0.55, 0.1))
	var pole_mat := _stripe_mat(Vector3(0, 1, 0), Vector3(0.7, 0, 0.7), 0.16)
	var arm_mat := _stripe_mat(Vector3(1, 0, 0), Vector3(0, 0.9, 0), 0.2)
	var n := L.track_normal()
	for sx: float in [-1.0, 1.0]:
		for ss: float in [-1.0, 1.0]:
			var x := sx * (L.ROAD_HALF + 0.55)
			var s := ss * (L.CROSSING_HALF + 0.9)
			var z := (s - n.x * x) / n.z
			_build_unit(Vector3(x, L.road_surface(x, z) + 0.0, z), sx, ss, pole_mat, arm_mat)
	_set_lamps(0, 0)
	_update_arms(0.0)

func _emissive(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c * 0.35
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.0
	m.roughness = 0.2
	return m

func _stripe_mat(axis: Vector3, skew: Vector3, width: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = STRIPES
	m.set_shader_parameter("axis", axis)
	m.set_shader_parameter("skew", skew)
	m.set_shader_parameter("stripe_width", width)
	m.set_shader_parameter("detail_tex", Mats.detail())
	return m

## Curved lamp hood (visor): an arc of thin sheet over the top of a lamp,
## projecting `length` along +z*face from the back plate at `c`.
func _hood(mb: MB, c: Vector3, face: float, r: float, length: float, col: Color) -> void:
	var t := 0.006
	var segs := 9
	var a0 := deg_to_rad(-12.0)
	var a1 := deg_to_rad(192.0)
	var z1 := Vector3(0, 0, face * length)
	for i in segs:
		var aa := lerpf(a0, a1, float(i) / segs)
		var ab := lerpf(a0, a1, float(i + 1) / segs)
		var da := Vector3(cos(aa), sin(aa), 0)
		var db := Vector3(cos(ab), sin(ab), 0)
		# the hood's lower edge is cut back toward the plate (a raked visor)
		var la := z1 * (0.55 + 0.45 * clampf(sin(aa) + 0.2, 0.0, 1.0))
		var lb := z1 * (0.55 + 0.45 * clampf(sin(ab) + 0.2, 0.0, 1.0))
		var oa := c + da * (r + t)
		var ob := c + db * (r + t)
		var ia := c + da * r
		var ib := c + db * r
		mb.quad_auto(oa, ob, ob + lb, oa + la, (da + db) * 0.5, col)
		mb.quad_auto(ia, ib, ib + lb, ia + la, -(da + db) * 0.5, col)
		mb.quad_auto(oa + la, ob + lb, ib + lb, ia + la, Vector3(0, 0, face), col)
	for k in 2:
		var a := a0 if k == 0 else a1
		var d := Vector3(cos(a), sin(a), 0)
		var l := z1 * (0.55 + 0.45 * clampf(sin(a) + 0.2, 0.0, 1.0))
		var tang := Vector3(-sin(a), cos(a), 0) * (-1.0 if k == 0 else 1.0)
		mb.quad_auto(c + d * r, c + d * (r + t), c + d * (r + t) + l, c + d * r + l, tang, col)

func _build_unit(base: Vector3, sx: float, ss: float, pole_mat: ShaderMaterial, arm_mat: ShaderMaterial) -> void:
	# gate machine housing beside the post, nearer the track; the boom hangs on
	# a shaft out of its track-side face
	var gm_pos := Vector3(sx * 0.15, 0, -ss * 0.45)
	var piv_z := gm_pos.z - ss * 0.26
	Occ.add(base, 0.22, 0.0, 3.7, "crossing_post")
	Occ.add(base + gm_pos + Vector3(0, 0, -ss * 0.05), 0.3, 0.0, 1.3, "gate_machine")
	var unit := Node3D.new()
	unit.name = "CrossingPost"
	unit.position = base
	add_child(unit)
	var body := MB.new()
	var metal := MB.new()
	var striped := Color(1, 1, 1, 1)
	var dark := Color(0.06, 0.06, 0.065, 0.0)
	var grey := Color(0.32, 0.33, 0.34, 0.0)
	var box_grey := Color(0.42, 0.44, 0.43, 0.0)
	var conc := Color(0.5, 0.5, 0.48, 0.0)
	var mcol := Color(1, 1, 1)
	# ---------------- warning post ----------------
	body.cylinder(Transform3D(Basis(), Vector3(0, -0.02, 0)), 0.22, 0.2, 0.14, 14, conc)
	for k in 4:
		var a := TAU * (float(k) + 0.5) / 4.0
		metal.cylinder(Transform3D(Basis(), Vector3(cos(a) * 0.15, 0.12, sin(a) * 0.15)), 0.018, 0.018, 0.02, 6, mcol)
	body.cylinder(Transform3D(Basis(), Vector3(0, 0.12, 0)), 0.11, 0.1, 0.06, 14, dark)
	body.cylinder(Transform3D(Basis(), Vector3(0, 0.12, 0)), 0.075, 0.07, 3.45, 14, striped)
	body.cylinder(Transform3D(Basis(), Vector3(0, 3.57, 0)), 0.08, 0.03, 0.07, 12, dark)
	# lamp heads on both faces (towards approaching traffic and behind)
	var lamp_h := 2.45
	for face: float in [-1.0, 1.0]:
		var fz := face * 0.09
		body.box(Transform3D(Basis(), Vector3(0, lamp_h, fz * 0.4)), Vector3(0.9, 0.08, 0.06), dark)
		for lx: float in [-0.33, 0.33]:
			var rb := Basis(Vector3.RIGHT, PI * 0.5 * face)
			# round black back board with a raised rim
			body.cylinder(Transform3D(rb, Vector3(lx, lamp_h, fz)), 0.2, 0.2, 0.025, 24, dark, true, true)
			body.cylinder(Transform3D(rb, Vector3(lx, lamp_h, fz + face * 0.025)), 0.2, 0.194, 0.008, 24, Color(0.1, 0.1, 0.105, 0.0), false, false)
			body.cylinder(Transform3D(rb, Vector3(lx, lamp_h, fz)), 0.13, 0.13, 0.1, 18, dark, false, false)
			_hood(body, Vector3(lx, lamp_h, fz + face * 0.033), face, 0.145, 0.2, dark)
			var lens := MB.new()
			lens.cylinder(Transform3D(rb, Vector3(lx, lamp_h, fz + face * 0.09)), 0.118, 0.112, 0.022, 24, Color.WHITE, true, false)
			var lmi := lens.to_instance(unit, _lamp_a if lx < 0.0 else _lamp_b, "Lamp", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			lmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		# directional arrow indicator box with a rain hood
		var ay := 1.98
		body.box(Transform3D(Basis(), Vector3(0, ay, fz)), Vector3(0.62, 0.22, 0.1), dark)
		body.box(Transform3D(Basis(), Vector3(0, ay + 0.125, fz + face * 0.02)), Vector3(0.66, 0.012, 0.15), dark)
		for dirx: float in [-1.0, 1.0]:
			var arrow := MB.new()
			var tip := Vector3(dirx * 0.27, ay, fz + face * 0.056)
			var b0 := Vector3(dirx * 0.14, ay + 0.08, fz + face * 0.056)
			var b1 := Vector3(dirx * 0.14, ay - 0.08, fz + face * 0.056)
			arrow.tri(tip, b0, b1, Vector3(0, 0, face))
			arrow.quad_auto(Vector3(dirx * 0.14, ay + 0.03, fz + face * 0.056), Vector3(dirx * 0.04, ay + 0.03, fz + face * 0.056),
				Vector3(dirx * 0.04, ay - 0.03, fz + face * 0.056), Vector3(dirx * 0.14, ay - 0.03, fz + face * 0.056), Vector3(0, 0, face))
			arrow.to_instance(unit, _arrow_w if dirx < 0.0 else _arrow_e, "Arrow", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# electronic bell: louvred drum on a bracket, horn speaker on top
	var bell_c := Vector3(0, 3.33, 0)
	body.cylinder(Transform3D(Basis(), bell_c + Vector3(0, -0.09, 0)), 0.1, 0.1, 0.16, 16, box_grey)
	body.cylinder(Transform3D(Basis(), bell_c + Vector3(0, 0.07, 0)), 0.115, 0.06, 0.05, 16, dark)
	for k in 3:
		body.cylinder(Transform3D(Basis(), bell_c + Vector3(0, -0.07 + k * 0.045, 0)), 0.108, 0.108, 0.012, 16, dark, false, false)
	body.cylinder(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 * ss), Vector3(0, 3.48, 0)), 0.035, 0.1, 0.15, 12, dark)
	# junction box on the field side of the post, with its conduit
	var jx := sx * (0.075 + 0.075)
	body.box(Transform3D(Basis(), Vector3(jx, 1.36, 0)), Vector3(0.15, 0.34, 0.24), box_grey)
	body.box(Transform3D(Basis(), Vector3(jx, 1.545, 0)), Vector3(0.17, 0.02, 0.27), dark)
	body.box(Transform3D(Basis(), Vector3(jx + sx * 0.08, 1.36, 0)), Vector3(0.012, 0.28, 0.19), box_grey)
	metal.box(Transform3D(Basis(), Vector3(jx + sx * 0.09, 1.36, 0.07)), Vector3(0.014, 0.05, 0.018), mcol)
	for y: float in [1.25, 1.47]:
		metal.cylinder(Transform3D(Basis(), Vector3(0, y, 0)), 0.082, 0.082, 0.03, 14, mcol, false, false)
	metal.cylinder(Transform3D(Basis(), Vector3(jx, 0.1, -0.06)), 0.022, 0.022, 1.09, 8, mcol)
	# crossing name plate facing the approach
	body.box(Transform3D(Basis(), Vector3(0, 1.64, ss * 0.08)), Vector3(0.3, 0.14, 0.02), Color(0.9, 0.9, 0.88, 0.0))
	var lb := Transform3D(Basis(Vector3.UP, 0.0 if ss > 0.0 else PI), Vector3(0, 1.64, ss * 0.096))
	Props.label(unit, "桜町踏切", lb, 0.062, Color(0.05, 0.05, 0.06), "gothic")
	# ---------------- gate machine ----------------
	body.box(Transform3D(Basis(), gm_pos + Vector3(0, 0.05, 0)), Vector3(0.52, 0.1, 0.46), conc)
	body.box(Transform3D(Basis(), gm_pos + Vector3(0, 0.6, 0)), Vector3(0.36, 1.0, 0.3), striped)
	body.box(Transform3D(Basis(), gm_pos + Vector3(0, 1.12, 0)), Vector3(0.42, 0.04, 0.36), dark)
	body.box(Transform3D(Basis(), gm_pos + Vector3(0, 1.16, 0)), Vector3(0.3, 0.04, 0.24), dark)
	# access door on the field-side face: gasket frame, door leaf, handle, lock, hinges
	var dx := gm_pos.x + sx * 0.18
	var gz := gm_pos.z
	body.box(Transform3D(Basis(), Vector3(dx + sx * 0.004, 0.62, gz)), Vector3(0.01, 0.76, 0.25), dark)
	body.box(Transform3D(Basis(), Vector3(dx + sx * 0.01, 0.62, gz)), Vector3(0.016, 0.74, 0.23), Color(0.78, 0.64, 0.1, 0.0))
	metal.box(Transform3D(Basis(), Vector3(dx + sx * 0.027, 0.68, gz + ss * 0.08)), Vector3(0.02, 0.11, 0.024), mcol)
	metal.cylinder(Transform3D(Basis(Vector3.BACK, -PI * 0.5 * sx), Vector3(dx + sx * 0.017, 0.58, gz + ss * 0.08)), 0.012, 0.012, 0.013, 8, mcol)
	for hy: float in [0.34, 0.86]:
		metal.cylinder(Transform3D(Basis(), Vector3(dx + sx * 0.013, hy, gz - ss * 0.107)), 0.011, 0.011, 0.07, 8, mcol)
	# ventilation louvres on the approach-side face
	for k in 4:
		body.box(Transform3D(Basis(Vector3.RIGHT, ss * 0.35), Vector3(gm_pos.x, 0.8 + k * 0.05, gz + ss * 0.158)), Vector3(0.22, 0.026, 0.012), dark)
	# drive shaft out of the track-side face, with its bearing boss
	var shaft_b := Basis(Vector3.RIGHT, -PI * 0.5 * ss)
	metal.cylinder(Transform3D(shaft_b, Vector3(gm_pos.x, 0.95, gm_pos.z - ss * 0.15)), 0.085, 0.075, 0.03, 14, mcol)
	metal.cylinder(Transform3D(shaft_b, Vector3(gm_pos.x, 0.95, gm_pos.z - ss * 0.15)), 0.04, 0.04, 0.12, 10, mcol)
	body.to_instance(unit, pole_mat, "PostBody")
	metal.to_instance(unit, Mats.surface("metal_dark", {"albedo": Color(0.2, 0.2, 0.21), "rust": 0.35, "snow_threshold": 0.75}), "CrossingHardware", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# crossbuck (X) boards on a bracket, one board just in front of the other
	var cb_br := MB.new()
	cb_br.box(Transform3D(Basis(), Vector3(0, 3.05, ss * 0.093)), Vector3(0.09, 0.12, 0.05), dark)
	cb_br.cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5 * ss), Vector3(0, 3.05, ss * 0.181)), 0.045, 0.04, 0.012, 12, dark)
	cb_br.to_instance(unit, pole_mat, "CrossbuckBracket")
	var k_cb := 0
	for ang: float in [deg_to_rad(35.0), deg_to_rad(-35.0)]:
		var cb := MB.new()
		cb.box(Transform3D.IDENTITY, Vector3(1.1, 0.16, 0.03))
		var cmi := cb.to_instance(unit, arm_mat, "Crossbuck")
		cmi.position = Vector3(0, 3.05, ss * (0.133 + 0.031 * k_cb))
		cmi.rotation = Vector3(0, 0, ang)
		k_cb += 1
	# ---------------- boom on its pivot ----------------
	var pivot := Node3D.new()
	pivot.name = "ArmPivot"
	pivot.position = Vector3(gm_pos.x, 0.95, piv_z)
	pivot.rotation.y = PI if sx > 0.0 else 0.0
	unit.add_child(pivot)
	var arm_node := Node3D.new()
	arm_node.name = "Arm"
	pivot.add_child(arm_node)
	var arm_len := L.ROAD_HALF + 0.2
	var r0 := 0.045
	var r1 := 0.026
	var x0 := 0.22
	var x1 := arm_len + 0.12
	var arm := MB.new()
	# tapered octagonal fibreglass boom, yellow/black
	arm.cylinder(Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(x0, 0, 0)), r0, r1, x1 - x0, 8, striped)
	arm.to_instance(arm_node, arm_mat, "ArmMesh")
	var hw := MB.new()
	# hub with a bolt circle, boom clamp, counterweight arm and stacked weights
	var hub_b := Basis(Vector3.RIGHT, PI * 0.5)
	hw.cylinder(Transform3D(hub_b, Vector3(0, 0, -0.03)), 0.11, 0.11, 0.06, 18, Color(0.2, 0.2, 0.21))
	for k in 6:
		var a := TAU * float(k) / 6.0
		hw.cylinder(Transform3D(hub_b, Vector3(cos(a) * 0.075, sin(a) * 0.075, 0.03)), 0.014, 0.014, 0.012, 6, Color(0.5, 0.5, 0.5))
		hw.cylinder(Transform3D(hub_b, Vector3(cos(a) * 0.075, sin(a) * 0.075, -0.042)), 0.014, 0.014, 0.012, 6, Color(0.5, 0.5, 0.5))
	hw.box(Transform3D(Basis(), Vector3(0.2, 0, 0)), Vector3(0.36, 0.12, 0.12), Color(0.22, 0.22, 0.23))
	for bx: float in [0.1, 0.3]:
		hw.box(Transform3D(Basis(), Vector3(bx, 0, 0)), Vector3(0.035, 0.14, 0.14), Color(0.3, 0.3, 0.31))
	hw.box(Transform3D(Basis(), Vector3(-0.3, 0, 0)), Vector3(0.42, 0.06, 0.05), Color(0.22, 0.22, 0.23))
	for k in 3:
		hw.box(Transform3D(Basis(), Vector3(-0.42 - k * 0.075, 0, 0)), Vector3(0.065, 0.2, 0.13), Color(0.16, 0.16, 0.17))
	hw.to_instance(arm_node, Mats.surface("metal_dark", {"albedo": Color(0.2, 0.2, 0.21), "rust": 0.4, "snow_threshold": 0.7}), "ArmHardware")
	# small red lamps along the boom (lit with lamp A/B) and a tip lamp
	for i in 3:
		var lxp := 0.9 + i * 1.3
		var ry := lerpf(r0, r1, (lxp - x0) / (x1 - x0))
		var lh := MB.new()
		lh.cylinder(Transform3D(Basis(), Vector3(lxp, ry - 0.006, 0)), 0.036, 0.034, 0.03, 12, Color(0.05, 0.05, 0.05))
		lh.to_instance(arm_node, Mats.surface("rubber"), "ArmLampBase", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var lm := MB.new()
		lm.cylinder(Transform3D(Basis(), Vector3(lxp, ry + 0.024, 0)), 0.03, 0.012, 0.026, 12)
		lm.to_instance(arm_node, _lamp_a if i % 2 == 0 else _lamp_b, "ArmLamp", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var tipb := MB.new()
	tipb.cylinder(Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(x1 - 0.004, 0, 0)), 0.03, 0.03, 0.05, 10, Color(0.05, 0.05, 0.05), true, false)
	tipb.to_instance(arm_node, Mats.surface("rubber"), "ArmTipCap", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var tipl := MB.new()
	tipl.cylinder(Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(x1 + 0.046, 0, 0)), 0.024, 0.008, 0.03, 12)
	tipl.to_instance(arm_node, _lamp_b, "ArmTipLamp", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_arms.append(arm_node)
	# real lights for the flashers
	for lx: float in [-0.33, 0.33]:
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.12, 0.05)
		ol.light_energy = 0.0
		ol.omni_range = 7.0
		ol.omni_attenuation = 1.4
		ol.light_volumetric_fog_energy = 1.0
		ol.light_size = 0.0
		ol.position = Vector3(lx, lamp_h, 0.36 * ss)
		ol.shadow_enabled = false
		unit.add_child(ol)
		(_lights_a if lx < 0.0 else _lights_b).append(ol)
	# collision for the post and machine
	var sb := StaticBody3D.new()
	sb.set_meta("surface", "asphalt")
	unit.add_child(sb)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.12
	cyl.height = 3.5
	cs.shape = cyl
	cs.position = Vector3(0, 1.75, 0)
	sb.add_child(cs)
	var cs2 := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.4, 1.2, 0.34)
	cs2.shape = bx
	cs2.position = gm_pos + Vector3(0, 0.6, 0)
	sb.add_child(cs2)
	# bell speakers on two diagonal posts
	if sx * ss > 0.0:
		var ap := AudioStreamPlayer3D.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = Synth.RATE
		gen.buffer_length = 0.2
		ap.stream = gen
		ap.position = Vector3(0, 3.4, 0)
		ap.unit_size = 5.0
		ap.max_db = -6.0
		ap.volume_db = -8.0
		ap.bus = "Bell"
		ap.attenuation_filter_cutoff_hz = 9000.0
		ap.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		unit.add_child(ap)
		_players.append(ap)

func set_warning(on: bool, direction := 1) -> void:
	if on and not warning:
		_warn_time = 0.0
		_bell_strike = 0
		_bell_t = 0.0
	warning = on
	from_dir = direction

func _process(delta: float) -> void:
	_warn_time += delta
	var target := ARM_UP
	if warning and _warn_time > LOWER_DELAY:
		target = 0.0
	var speed := ARM_UP / (LOWER_TIME if target < arm_angle else RAISE_TIME)
	arm_angle = move_toward(arm_angle, target, speed * delta)
	_update_arms(arm_angle)
	if warning:
		var ph := fmod(_warn_time * FLASH_HZ, 1.0)
		_set_lamps(1.0 if ph < 0.5 else 0.0, 0.0 if ph < 0.5 else 1.0)
		_arrow_w.emission_energy_multiplier = 3.0 if from_dir > 0 else 0.0
		_arrow_e.emission_energy_multiplier = 3.0 if from_dir < 0 else 0.0
	else:
		_set_lamps(0.0, 0.0)
		_arrow_w.emission_energy_multiplier = 0.0
		_arrow_e.emission_energy_multiplier = 0.0
	_bell_gain = move_toward(_bell_gain, 1.0 if warning else 0.0, delta * 3.0)
	_fill_audio()

func _update_arms(a: float) -> void:
	# ease so the arm decelerates at both ends like the real mechanism
	var t := a / ARM_UP
	var eased := t * t * (3.0 - 2.0 * t)
	for arm in _arms:
		arm.rotation.z = eased * ARM_UP

func _set_lamps(a: float, b: float) -> void:
	_lamp_a.emission_energy_multiplier = a * 9.0
	_lamp_b.emission_energy_multiplier = b * 9.0
	_lamp_a.albedo_color = Color(0.3 + 0.7 * a, 0.03, 0.02)
	_lamp_b.albedo_color = Color(0.3 + 0.7 * b, 0.03, 0.02)
	for l in _lights_a:
		l.light_energy = a * 2.2
	for l in _lights_b:
		l.light_energy = b * 2.2

## Two-tone electronic bell: inharmonic struck partials, alternating pitch.
func _bell_sample() -> float:
	var dt := 1.0 / Synth.RATE
	_bell_t += dt
	var interval := 0.42
	if _bell_t >= interval:
		_bell_t -= interval
		_bell_strike += 1
	var f0 := 760.0 if _bell_strike % 2 == 0 else 715.0
	var t := _bell_t
	# rounder bell: fundamental + a soft octave, gentle upper partial, 4 ms attack
	var s := sin(TAU * f0 * t) * exp(-t / 0.2)
	s += 0.32 * sin(TAU * f0 * 2.02 * t) * exp(-t / 0.1)
	s += 0.08 * sin(TAU * f0 * 2.98 * t) * exp(-t / 0.05)
	s *= minf(t / 0.004, 1.0)
	return s * 0.2

func _fill_audio() -> void:
	if _playbacks.is_empty():
		for p in _players:
			p.play()
			_playbacks.append(p.get_stream_playback())
	var n := 1 << 30
	for pb in _playbacks:
		n = mini(n, pb.get_frames_available())
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	for i in n:
		var v := 0.0
		if _bell_gain > 0.001:
			v = _bell_sample() * _bell_gain
		buf[i] = Vector2(v, v)
	for pb in _playbacks:
		pb.push_buffer(buf)
