## Root of the procedural world. Builds every system at startup, spawns the
## player, and when launched with `--verify` runs the automated screenshot QC.
extends Node3D

const L := preload("res://scripts/proc/layout.gd")
const Occ := preload("res://scripts/proc/occupancy.gd")
const Mats := preload("res://scripts/proc/materials.gd")
const Atmosphere := preload("res://scripts/builders/atmosphere.gd")
const Terrain := preload("res://scripts/builders/terrain.gd")
const Boundary := preload("res://scripts/builders/boundary.gd")
const Railway := preload("res://scripts/builders/railway.gd")
const Izakaya := preload("res://scripts/builders/izakaya.gd")
const TownBuilder := preload("res://scripts/builders/town.gd")
const StreetsBuilder := preload("res://scripts/builders/streets.gd")
const CrossingScript := preload("res://scripts/actors/crossing.gd")
const SakuraBuilder := preload("res://scripts/builders/sakura.gd")
const Weather := preload("res://scripts/builders/weather.gd")
const TrainScript := preload("res://scripts/actors/train.gd")
const AmbienceScript := preload("res://scripts/audio/ambience.gd")
const PlayerScript := preload("res://scripts/actors/player.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const VerifyScript := preload("res://scripts/verify.gd")
const TraversalScript := preload("res://scripts/qa/traversal_test.gd")

const SPAWN := Vector3(-2.6, 0.3, 30.0)
const SPAWN_YAW := 0.12

var verify_mode := false
var atmosphere: Dictionary
var player: CharacterBody3D
var hud: CanvasLayer
var build_ms := {}
var crossing: Node3D
var izakaya: Dictionary
var town: Node3D
var sakura: RefCounted
var weather: Dictionary
var train: Node3D
var ambience: Node

static func has_flag(flag: String) -> bool:
	return flag in OS.get_cmdline_args() or flag in OS.get_cmdline_user_args()

func _ready() -> void:
	verify_mode = has_flag("--verify")
	(load("res://scripts/proc/mesh_builder.gd") as GDScript).set("audit_enabled", verify_mode or has_flag("--zfight"))
	(load("res://scripts/audio/mixer.gd") as GDScript).call("setup")
	# the game starts muted; M toggles sound (or launch with --sound)
	AudioServer.set_bus_mute(0, not has_flag("--sound"))
	var t0 := Time.get_ticks_msec()
	_timed("atmosphere", func() -> void: atmosphere = Atmosphere.build(self))
	Occ.clear()
	_timed("terrain", func() -> void: Terrain.build(self))
	_timed("boundary", func() -> void: Boundary.new().build_boundary(self))
	_timed("railway", func() -> void: Railway.build(self))
	_timed("crossing", func() -> void:
		crossing = Node3D.new()
		crossing.set_script(CrossingScript)
		add_child(crossing))
	_timed("izakaya", func() -> void: izakaya = Izakaya.build(self))
	# fixed street furniture first, so building-front props can avoid it
	var streets: RefCounted = StreetsBuilder.new()
	_timed("streets", func() -> void: streets.call("build_streets", self))
	_timed("town", func() -> void:
		var reserved: Array[PackedVector2Array] = [Izakaya.footprint()]
		var tb: RefCounted = TownBuilder.new()
		tb.set("hero_xf", Izakaya.world_xform())
		tb.set("hero_w", Izakaya.W)
		tb.set("hero_d", Izakaya.D)
		town = tb.call("build_town", self, reserved))
	_timed("lanterns", func() -> void: streets.call("add_entrance_lanterns", town))
	_timed("sakura", func() -> void:
		sakura = SakuraBuilder.new()
		sakura.call("build_trees", self))
	# snow banks last: they flow around every registered object
	_timed("snowbanks", func() -> void: Terrain.build_snowbanks(get_node("Terrain")))
	_timed("weather", func() -> void:
		var canopy: Array[Vector3] = sakura.get("canopy_points") if sakura else ([] as Array[Vector3])
		var steam: Array[Vector3] = izakaya.get("steam_points", [] as Array[Vector3])
		weather = Weather.build(self, canopy, steam))
	_timed("train", func() -> void:
		train = Node3D.new()
		train.set_script(TrainScript)
		train.set("crossing", crossing)
		add_child(train))
	_timed("ambience", func() -> void: _ambience())
	_timed("probes", func() -> void: _reflection_probes())
	_timed("light_budget", func() -> void: _light_budget())
	_apply_debug_flags()
	_spawn_player()
	if sakura:
		sakura.call("bake_blossoms", self)
	_settle_petals()
	print("[SnowSakura] world built in %d ms %s" % [Time.get_ticks_msec() - t0, str(build_ms)])
	if has_flag("--zfight"):
		var zf: Array = (load("res://scripts/proc/mesh_builder.gd") as GDScript).call("zfight_audit")
		var counts := {}
		for z in zf:
			var k := "%s | %s" % [z[0], z[1]]
			counts[k] = int(counts.get(k, 0)) + 1
		print("[ZFight] %d coplanar overlapping face pairs (%d faces checked)" % [zf.size(), (load("res://scripts/proc/mesh_builder.gd") as GDScript).get("audit_checked")])
		if has_flag("--zfight-dump"):
			for z in zf:
				print("[ZF]	%s	%s	%s	%s	%s" % [z[0], z[1], z[2], z[3], str(z.slice(4))])
		var keys := counts.keys()
		keys.sort_custom(func(a, b) -> bool: return counts[a] > counts[b])
		for k in keys.slice(0, 25):
			print("[ZFight]   %4d  %s" % [counts[k], k])
		var seen := {}
		for z in zf:
			var k2 := "%s | %s" % [z[0], z[1]]
			if int(seen.get(k2, 0)) >= 3:
				continue
			seen[k2] = int(seen.get(k2, 0)) + 1
			print("[ZFight]   e.g. ", z)
		get_tree().quit(0)
	if has_flag("--audio-report"):
		var am := Node.new()
		am.set_script(load("res://scripts/qa/audio_meter.gd"))
		am.name = "AudioMeter"
		add_child(am)
		am.call("start", self, player)
	if verify_mode:
		var v := Node.new()
		v.set_script(VerifyScript)
		v.name = "Verify"
		add_child(v)
		v.call("start", self)

## Every local light fades out with distance, and only lights near the
## camera render shadows. Shadowed street lamps are limited to the ones that
## frame the crossing.
func _light_budget() -> void:
	var lights := find_children("*", "Light3D", true, false)
	var shadowed := 0
	for n in lights:
		if n is DirectionalLight3D or n.name == "Headlight":
			continue
		var l := n as Light3D
		l.distance_fade_enabled = true
		l.distance_fade_begin = 38.0
		l.distance_fade_length = 12.0
		l.distance_fade_shadow = 18.0
		if l is SpotLight3D and l.shadow_enabled and l.get_parent().name == "Streets":
			var p := (l as Node3D).global_position
			l.shadow_enabled = absf(p.z) < 24.0 and absf(p.x) < 10.0
		if l.shadow_enabled:
			shadowed += 1
	print("[SnowSakura] light budget: %d local lights (distance-faded), %d with shadows" % [lights.size() - 1, shadowed])

func _settle_petals() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if sakura:
		var n: int = sakura.call("place_fallen_petals", get_world_3d().direct_space_state, self)
		print("[Sakura] %d fallen petals settled by raycast" % n)

## Developer toggles for isolating rendering issues: --no-vfog --no-sdfgi
## --no-ssr --no-glow --no-ssao --no-ssil --no-fogvol --no-lights
func _apply_debug_flags() -> void:
	var env: Environment = atmosphere["environment"]
	if has_flag("--no-vfog"): env.volumetric_fog_enabled = false
	if has_flag("--no-sdfgi"): env.sdfgi_enabled = false
	if has_flag("--no-ssr"): env.ssr_enabled = false
	if has_flag("--no-glow"): env.glow_enabled = false
	if has_flag("--no-ssao"): env.ssao_enabled = false
	if has_flag("--no-ssil"): env.ssil_enabled = false
	if has_flag("--no-taa"): get_viewport().use_taa = false
	if has_flag("--no-dof"): (atmosphere["attributes"] as CameraAttributesPractical).dof_blur_far_enabled = false
	if has_flag("--no-fog"): env.fog_enabled = false
	if has_flag("--no-window-emission"):
		(load("res://scripts/builders/props.gd") as GDScript).call("window_material").set_shader_parameter("emission_scale", 0.0)
	if has_flag("--no-glow-objects"):
		for n in find_children("*", "GeometryInstance3D", true, false):
			var gi := n as GeometryInstance3D
			if gi.material_override is StandardMaterial3D and (gi.material_override as StandardMaterial3D).emission_enabled:
				gi.visible = false
	if has_flag("--no-shadows"):
		for n in find_children("*", "Light3D", true, false):
			(n as Light3D).shadow_enabled = false
	if has_flag("--no-taa"): get_viewport().use_taa = false
	if has_flag("--no-probes"):
		for n in find_children("*", "ReflectionProbe", true, false):
			n.queue_free()
	if has_flag("--no-fogvol"):
		for n in find_children("*", "FogVolume", true, false):
			n.queue_free()
	if has_flag("--no-lights"):
		for n in find_children("*", "Light3D", true, false):
			if not (n is DirectionalLight3D):
				n.visible = false

## Fixed QC camera angles, derived from the layout so they track design changes.
func verify_shot_overrides(_shots: Array) -> Array:
	var iz := Izakaya.world_xform()
	var shots := [
		{"name": "01_crossing", "pos": Vector3(-4.6, 1.7, 15.0), "look": Vector3(2.5, 1.5, -4.0)},
		{"name": "02_sidewalk_snow", "pos": Vector3(-5.7, 1.15, 21.5), "look": Vector3(-4.7, 0.05, 17.6)},
		{"name": "03_side_road", "pos": L.rail_to_world(-32.0, -10.6, 1.65), "look": L.rail_to_world(2.0, -14.5, 2.2)},
	]
	# building-to-building junction: frame the first fenced service gap on an alley row
	var spots: Array = (town.get_meta("gap_spots", []) if town else []).duplicate()
	spots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["pos"] as Vector3).length() < (b["pos"] as Vector3).length())
	var junction := {"name": "04_junction", "pos": L.rail_to_world(-24.0, 10.0, 1.6), "look": L.rail_to_world(-24.0, 13.6, 1.8)}
	for sp: Dictionary in spots:
		var pos: Vector3 = sp["pos"]
		var nrm: Vector3 = sp["normal"]
		if absf(L.rail_s(pos)) > L.ROW_NEAR - 0.5 and absf(L.rail_s(pos)) < L.ROW_NEAR + 1.0:
			junction = {"name": "04_junction", "pos": pos + nrm * 3.2 + nrm.cross(Vector3.UP) * 1.2 + Vector3(0, 1.6, 0), "look": pos + Vector3(0, 1.3, 0)}
			break
	shots.append(junction)
	shots.append({"name": "05_interior", "pos": iz * Vector3(3.9, 1.55, -1.2), "look": iz * Vector3(-0.8, 1.15, -4.6)})
	shots.append({"name": "06_train", "pos": Vector3(-5.4, 1.65, 13.5), "look": L.rail_to_world(14.0, -1.9, 2.4)})
	shots.append({"name": "07_wall_road_portal", "pos": Vector3(-2.5, 1.7, -42.0), "look": Vector3(1.0, 3.2, -64.0)})
	shots.append({"name": "08_wall_rail_portal", "pos": L.rail_to_world(42.0, 5.6, 1.7), "look": L.rail_to_world(70.0, -1.0, 2.6)})
	# izakaya surroundings, interior, trees, windows
	shots.append({"name": "09_shop_front", "pos": iz * Vector3(0.0, 1.7, 7.0), "look": iz * Vector3(0.0, 2.6, -1.0)})
	shots.append({"name": "10_shop_west", "pos": iz * Vector3(-8.0, 1.7, 3.2), "look": iz * Vector3(-4.0, 2.2, -3.0)})
	shots.append({"name": "11_shop_east", "pos": iz * Vector3(8.0, 1.7, 3.0), "look": iz * Vector3(4.0, 2.2, -2.0)})
	shots.append({"name": "12_shop_aerial", "pos": iz * Vector3(-2.0, 15.0, 13.0), "look": iz * Vector3(0.0, 2.0, -4.0)})
	shots.append({"name": "13_interior_door", "pos": iz * Vector3(-2.9, 1.55, -0.7), "look": iz * Vector3(2.8, 1.2, -6.5)})
	var bases: Array = sakura.get("tree_bases") if sakura else []
	if bases.size() > 4:
		var tb: Vector3 = bases[3]
		var away := Vector3(tb.x, 0, tb.z).normalized() * -1.0 if Vector3(tb.x, 0, tb.z).length() > 0.1 else Vector3(1, 0, 0)
		shots.append({"name": "14_tree_trunk", "pos": tb + Vector3(0, 1.4, 0) + L.track_dir() * 3.2 + L.track_normal() * signf(L.rail_s(tb)) * 1.5, "look": tb + Vector3(0, 2.6, 0)})
		shots.append({"name": "17_tree_roots", "pos": tb + Vector3(0, 1.25, 0) + L.track_dir() * 2.2 + L.track_normal() * signf(L.rail_s(tb)) * 1.0, "look": tb + Vector3(0, 0.45, 0)})
		shots.append({"name": "15_tree_crown", "pos": tb + Vector3(0, 1.6, 0) + L.track_dir() * 1.6, "look": tb + Vector3(0, 6.5, 0) - L.track_normal() * signf(L.rail_s(tb)) * 2.0})
	shots.append({"name": "18_alley_sidewalk", "pos": L.rail_to_world(L.rail_x_at_world_x(5.6, 14.0), 14.0, 1.75), "look": L.rail_to_world(L.rail_x_at_world_x(7.2, 9.0), 9.0, 0.1)})
	shots.append({"name": "19_store_row", "pos": Vector3(-43.0, 1.7, 6.2), "look": Vector3(-44.83, 3.0, 12.94)})
	shots.append({"name": "20_hanami_post", "pos": L.rail_to_world(-22.2, 6.0, 1.7), "look": L.rail_to_world(-19.4, 8.4, 2.5)})
	shots.append({"name": "21_rooftops", "pos": Vector3(0.5, 11.5, 44.0), "look": Vector3(-9.0, 7.5, 50.0)})
	shots.append({"name": "16_window_close", "pos": L.rail_to_world(-21.0, -11.2, 2.6), "look": L.rail_to_world(-23.0, -13.4, 3.9)})
	return shots

## Called by the verify harness as each QC camera is placed.
func on_verify_shot(shot_name: String) -> void:
	if shot_name.begins_with("06") and train:
		train.call("force_pose", 30.0, 1)

var _traversal: Node

## QC: drive the player over kerbs, the crossing, alleys and into the izakaya,
## then ray-test every facade line for gaps.
func verify_walk_test_start() -> void:
	if train:
		train.set("running", false)
		train.call("_hide_all", true)
	var cam: Camera3D = player.get("cam")
	cam.current = true
	_traversal = Node.new()
	_traversal.set_script(TraversalScript)
	_traversal.name = "TraversalTest"
	add_child(_traversal)
	_traversal.call("start", self, player)

func verify_walk_test_done() -> bool:
	return _traversal != null and bool(_traversal.get("done"))

func verify_walk_test_result() -> bool:
	if _traversal == null or not bool(_traversal.get("done")):
		print("[Verify] traversal test did not complete")
		return false
	var r: Dictionary = _traversal.get("report")
	var gaps: Dictionary = r["facade_gaps"]
	print("[Verify] traversal: %d legs, %.1f m walked, %d kerb/step-ups, stalls=%d, timeouts=%d, entered izakaya=%s" % [
		r["legs"], r["distance_m"], r["kerb_steps"], (r["stalls"] as Array).size(), (r["timeouts"] as Array).size(), str(r["entered_izakaya"])])
	for st in r["stalls"]:
		print("[Verify]   stall: ", st)
	for st in r["timeouts"]:
		print("[Verify]   timeout: ", st)
	print("[Verify] facade gap rays: %d cast, %d open %s" % [gaps["rays"], gaps["open"], str(gaps["first"])])
	var clip: Dictionary = r["clip"]
	print("[Verify] clip audit: %d footprints, %d overlapping pairs %s; %d props physics-tested, %d intersecting %s" % [clip["footprints"], clip["pair_overlaps"], str(clip["pairs"]), clip["phys_tested"], clip["phys_hits"], str(clip["hits"])])
	var mbs := load("res://scripts/proc/mesh_builder.gd") as GDScript
	var zf: Array = mbs.call("zfight_audit")
	print("[Verify] z-fight audit: %d faces checked, %d coplanar overlapping pairs %s" % [mbs.get("audit_checked"), zf.size(), str(zf.slice(0, 4))])
	return (r["stalls"] as Array).is_empty() and (r["timeouts"] as Array).is_empty() and bool(r["entered_izakaya"]) and int(gaps["open"]) == 0 and int(clip["pair_overlaps"]) == 0 and int(clip["phys_hits"]) == 0 and zf.is_empty()

func _ambience() -> void:
	ambience = Node.new()
	ambience.set_script(AmbienceScript)
	ambience.name = "Ambience"
	add_child(ambience)
	var vend: Array[Vector3] = []
	for n in find_children("VendingMachine*", "Node3D", true, false):
		vend.append((n as Node3D).global_position + Vector3(0, 1.0, 0))
	ambience.call("setup", Izakaya.world_xform() * Vector3(0.5, 1.6, -4.0), vend)

func _reflection_probes() -> void:
	# Overlapping, blended probe boxes covering every walkable street:
	# 5 along the main road, 10 along the railway corridor + both alleys.
	for k in 5:
		var z := -52.0 + 26.0 * k
		Atmosphere.add_reflection_probe(self, Vector3(0, 4.5, z), Vector3(14.5, 11, 31), false, 0.65, 3.0)
	for zs: float in [-1.0, 1.0]:
		for k in 5:
			var xr := -50.0 + 25.0 * k
			var rp := Atmosphere.add_reflection_probe(self, L.rail_to_world(xr, zs * 6.9, 4.0), Vector3(30, 9, 14.6), false, 0.6, 3.0)
			rp.rotation.y = deg_to_rad(L.TRACK_ANGLE_DEG)
			rp.position = L.rail_to_world(xr, zs * 6.9, 4.0)

func _timed(label: String, fn: Callable) -> void:
	if has_flag("--skip-" + label):
		return
	var t := Time.get_ticks_msec()
	fn.call()
	build_ms[label] = Time.get_ticks_msec() - t

func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(PlayerScript)
	player.name = "Player"
	player.add_to_group("player")
	player.position = SPAWN
	player.rotation.y = SPAWN_YAW
	player.set("input_enabled", not verify_mode)
	add_child(player)
	player.call("set_camera_attributes", atmosphere["attributes"])
	hud = CanvasLayer.new()
	hud.set_script(HudScript)
	hud.name = "HUD"
	hud.set("player", player)
	add_child(hud)
	player.connect("photo_mode_changed", func(a: bool) -> void: hud.call("set_photo_mode", a))
	hud.call_deferred("set_muted", AudioServer.is_bus_mute(0))
	if verify_mode:
		hud.visible = false

func set_muted(muted: bool) -> void:
	AudioServer.set_bus_mute(0, muted)
	if hud:
		hud.call("set_muted", muted)
	print("[SnowSakura] sound %s" % ("muted" if muted else "on"))

func _exit_tree() -> void:
	# release statically cached procedural textures/materials cleanly
	Mats.clear_cache()
	(load("res://scripts/builders/props.gd") as GDScript).call("clear_cache")

func _process(_delta: float) -> void:
	# keep the dense snow layer centred on whichever camera is active
	if weather.has("snow_near"):
		var cam := get_viewport().get_camera_3d()
		if cam:
			(weather["snow_near"] as Node3D).global_position = cam.global_position + Vector3(0, 6.0, 0)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen"):
		var m := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif event.is_action_pressed("toggle_mute"):
		set_muted(not AudioServer.is_bus_mute(0))
	elif event.is_action_pressed("screenshot"):
		var dir := OS.get_user_data_dir().path_join("screenshots")
		DirAccess.make_dir_recursive_absolute(dir)
		var path := dir.path_join("snow_sakura_%d.png" % Time.get_unix_time_from_system())
		get_viewport().get_texture().get_image().save_png(path)
		print("[SnowSakura] screenshot saved: ", path)
