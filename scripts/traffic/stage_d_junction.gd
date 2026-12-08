class_name StageDJunction
extends Node3D
## Stage D: Seamless road extension past X = -440 m with Y-fork junction,
## heavy Indian rush-hour traffic jam (Main Road), and traffic-free Alternate Route.

const TrafficVehiclesScript := preload("res://scripts/traffic/traffic_vehicles.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

signal shortcut_endpoint_reached

const ROAD_APPROACH_START_X := -440.0
const FORK_SPLIT_X := -468.0
const MAIN_END_X := -710.0
const ALT_END_X := -625.0
const ALT_ENDPOINT_TRIGGER_X := -610.0

const HORN_STREAMS := [
	"res://assets/audio/traffic_horn_01.wav",
	"res://assets/audio/traffic_horn_02.wav",
]
const ENGINE_STREAM := "res://assets/audio/traffic_engine_loop.wav"

var bike: Motorcycle
var player: CharacterBody3D
var _subtitle_cb: Callable

var jam_vehicles: Array[Dictionary] = []
var distant_jam_count := 0
var sign_node: Node3D
var alternate_route_clear := true
var shortcut_reached := false

var _jam_dialogue_shown := false
var _alt_dialogue_shown := false
var _entered_main_jam := false
var _loop_dialogue_shown := false
var _sim_time := 0.0
var _horn_cooldown_until_usec := 0
var _horn_player: AudioStreamPlayer3D
var _ambience_player: AudioStreamPlayer
var _horn_clips: Array[AudioStream] = []
var _rng := RandomNumberGenerator.new()


func setup(target_bike: Motorcycle, target_player: CharacterBody3D, subtitle_callback: Callable) -> void:
	bike = target_bike
	player = target_player
	_subtitle_cb = subtitle_callback
	_rng.seed = 20261209
	_clear_west_extension_stop()
	_build_road_network()


func _clear_west_extension_stop() -> void:
	var search_root := get_parent() if get_parent() != null else self
	var stop := search_root.find_child("FutureExtensionStop", true, false) as StaticBody3D
	if stop != null:
		stop.hide()
		for col: CollisionShape3D in stop.find_children("*", "CollisionShape3D", true, false):
			col.set_deferred("disabled", true)
	_build_indian_road_sign()
	_build_main_road_jam()
	_build_distant_jam_illusion()
	_build_alternate_route_scenery()
	_build_audio()


func _physics_process(delta: float) -> void:
	_sim_time += delta
	var pos := _active_position()
	if pos.x <= -415.0:
		_step_jam_vehicles(delta)
	_step_audio()
	_check_player_progression()


func _active_position() -> Vector3:
	if player != null and bike != null and bike.mode == bike.Mode.PARKED:
		return player.global_position
	if bike != null:
		return bike.global_position
	if player != null:
		return player.global_position
	return Vector3(-440.0, 0.0, 16.0)


func _check_player_progression() -> void:
	var pos := _active_position()
	if not _jam_dialogue_shown and pos.x <= -454.0:
		_jam_dialogue_shown = true
		_say("Itna bada traffic jam?! Agar yahan fasa toh maa ke paas time pe nahi pahuch paunga...")
	elif not _alt_dialogue_shown and pos.x <= -466.0:
		_alt_dialogue_shown = true
		_say("Yeh right wala rasta khali lag raha hai... shayad yahan se jaldi nikal jaunga.")

	if pos.x <= -490.0 and pos.z >= 25.0:
		_entered_main_jam = true
	if _entered_main_jam and not _loop_dialogue_shown and pos.x >= -462.0 and pos.z <= 23.0:
		_loop_dialogue_shown = true
		_say("Bilkul rasta band hai... alternate route hi lena padega.")

	if not shortcut_reached and pos.x <= ALT_ENDPOINT_TRIGGER_X and pos.z <= -2.0:
		shortcut_reached = true
		_say("Rasta toh bilkul khali hai... bas jaldi ghar pahuch jau.")
		shortcut_endpoint_reached.emit()


func _say(line: String) -> void:
	if _subtitle_cb.is_valid():
		_subtitle_cb.call(line)


func _build_road_network() -> void:
	var asphalt := _mat(Color(0.135, 0.14, 0.155), 0.92)
	var alt_asphalt := _mat(Color(0.145, 0.15, 0.16), 0.94)
	var shoulder_mat := _mat(Color(0.24, 0.22, 0.19), 0.95)
	var ground_mat := _mat(Color(0.085, 0.105, 0.08), 0.96)
	var fp_mat := _mat(Color(0.28, 0.28, 0.30), 0.92)
	var curb_mat := _mat(Color(0.44, 0.44, 0.42), 0.88)
	var dash_mat := _mat(Color(0.86, 0.80, 0.48), 0.85)
	var edge_mat := _mat(Color(0.84, 0.85, 0.88), 0.85)

	# Continuous terrain support across the entire Stage D area.
	_static_box(self, "StageDTerrain", Vector3(-585.0, -0.30, 20.0), Vector3(310.0, 0.40, 140.0), ground_mat)

	# 1. 28 m seamless approach from X = -440.0 to X = -468.0 (Z = 16.0, width 7.0 m).
	_static_box(self, "ApproachRoad", Vector3(-454.0, -0.10, 16.0), Vector3(28.0, 0.20, 7.0), asphalt)
	for z_sign in [-1.0, 1.0]:
		_static_box(self, "ApproachFootpath", Vector3(-454.0, -0.03, 16.0 + z_sign * 4.36), Vector3(28.0, 0.34, 1.3), fp_mat)
		_static_box(self, "ApproachCurb", Vector3(-454.0, 0.08, 16.0 + z_sign * 3.61), Vector3(28.0, 0.20, 0.22), curb_mat)
		add_child(_box(Vector3(28.0, 0.012, 0.14), Vector3(-454.0, 0.008, 16.0 + z_sign * 3.32), edge_mat))
	for x in range(-442, -468, -5):
		add_child(_box(Vector3(2.2, 0.012, 0.14), Vector3(float(x), 0.008, 16.0), dash_mat))

	# 2. Central Divider Island at the Y-fork split (-468..-479, Z = 16.0).
	_static_box(self, "ForkDividerIsland", Vector3(-473.5, 0.10, 16.0), Vector3(8.5, 0.24, 2.2), curb_mat)
	var chev_post := _box(Vector3(0.08, 1.4, 0.08), Vector3(-470.2, 0.75, 16.0), _mat(Color(0.2, 0.22, 0.24), 0.8))
	add_child(chev_post)
	add_child(_box(Vector3(0.08, 0.45, 0.95), Vector3(-470.2, 1.25, 16.0), _emissive(Color(0.95, 0.72, 0.15), 0.7)))

	# 3. Left Branch — Main Road Fork (-468, 16.0) -> (-512, 40.0), yaw = +0.4993 rad.
	var fork_len := 50.6
	var fork_yaw := atan2(24.0, 44.0)
	_build_angled_road("MainFork", Vector3(-490.0, -0.10, 28.0), fork_len, 7.0, fork_yaw, asphalt, edge_mat, dash_mat, curb_mat, true)

	# Straight Main Road (-512, 40.0) -> (-710, 40.0).
	_static_box(self, "MainStraightRoad", Vector3(-611.0, -0.10, 40.0), Vector3(198.0, 0.20, 7.0), asphalt)
	for z_sign in [-1.0, 1.0]:
		_static_box(self, "MainCurb", Vector3(-611.0, 0.08, 40.0 + z_sign * 3.61), Vector3(198.0, 0.20, 0.22), curb_mat)
		add_child(_box(Vector3(198.0, 0.012, 0.14), Vector3(-611.0, 0.008, 40.0 + z_sign * 3.32), edge_mat))
	for x in range(-514, -708, -5):
		add_child(_box(Vector3(2.2, 0.012, 0.14), Vector3(float(x), 0.008, 40.0), dash_mat))

	# Optional Physical U-Turn Service Loop (from Main Road X = -534, Z = 43.5 -> Z = 54.0 -> X = -456 -> Z = 19.5).
	_static_box(self, "UTurnExitLeg", Vector3(-534.0, -0.10, 48.5), Vector3(5.6, 0.20, 11.0), asphalt)
	_static_box(self, "UTurnReturnRun", Vector3(-495.0, -0.10, 54.0), Vector3(83.6, 0.20, 5.6), asphalt)
	_static_box(self, "UTurnRejoinLeg", Vector3(-456.0, -0.10, 36.8), Vector3(5.6, 0.20, 35.0), asphalt)

	# 4. Right Branch — Alternate Route Fork (-468, 16.0) -> (-512, -8.0), yaw = -0.4993 rad.
	_build_angled_road("AltFork", Vector3(-490.0, -0.10, 4.0), fork_len, 6.4, -fork_yaw, alt_asphalt, edge_mat, dash_mat, curb_mat, false)

	# Straight Alternate Route (-512, -8.0) -> (-625, -8.0).
	_static_box(self, "AltStraightRoad", Vector3(-568.5, -0.10, -8.0), Vector3(113.0, 0.20, 6.2), alt_asphalt)
	for z_sign in [-1.0, 1.0]:
		_static_box(self, "AltShoulder", Vector3(-568.5, -0.07, -8.0 + z_sign * 3.65), Vector3(113.0, 0.14, 1.1), shoulder_mat)
		add_child(_box(Vector3(113.0, 0.012, 0.12), Vector3(-568.5, 0.008, -8.0 + z_sign * 2.95), edge_mat))
	for x in range(-514, -623, -5):
		add_child(_box(Vector3(2.2, 0.012, 0.12), Vector3(float(x), 0.008, -8.0), dash_mat))


func _build_angled_road(prefix: String, center: Vector3, length: float, width: float, yaw: float,
		road_mat: Material, edge_mat: Material, dash_mat: Material, curb_mat: Material, add_curbs: bool) -> void:
	var holder := Node3D.new()
	holder.name = prefix
	holder.position = center
	holder.rotation.y = yaw
	add_child(holder)

	_static_box(holder, prefix + "Deck", Vector3.ZERO, Vector3(length, 0.20, width), road_mat)
	for z_sign in [-1.0, 1.0]:
		if add_curbs:
			_static_box(holder, prefix + "Curb", Vector3(0.0, 0.18, z_sign * (width * 0.5 + 0.11)), Vector3(length, 0.20, 0.22), curb_mat)
		holder.add_child(_box(Vector3(length, 0.012, 0.13), Vector3(0.0, 0.108, z_sign * (width * 0.5 - 0.18)), edge_mat))
	var steps := int(length / 5.0)
	for i in steps:
		var lx := -length * 0.5 + 2.5 + float(i) * 5.0
		holder.add_child(_box(Vector3(2.2, 0.012, 0.13), Vector3(lx, 0.108, 0.0), dash_mat))


func _build_indian_road_sign() -> void:
	sign_node = Node3D.new()
	sign_node.name = "IndianHighwaySign"
	sign_node.position = Vector3(-457.5, 0.0, 11.2)
	sign_node.rotation.y = PI * 0.5 - 0.20
	add_child(sign_node)

	var pole_mat := _mat(Color(0.55, 0.56, 0.58), 0.45, 0.6)
	var board_green := _emissive(Color(0.06, 0.34, 0.18), 0.18)
	var border_white := _emissive(Color(0.92, 0.94, 0.92), 0.25)

	for x_off in [-1.25, 1.25]:
		sign_node.add_child(_box(Vector3(0.11, 3.3, 0.11), Vector3(x_off, 1.65, 0.0), pole_mat))

	# Outer white border & inner green plate.
	sign_node.add_child(_box(Vector3(3.65, 1.42, 0.06), Vector3(0.0, 2.75, 0.04), border_white))
	sign_node.add_child(_box(Vector3(3.52, 1.29, 0.07), Vector3(0.0, 2.75, 0.045), board_green))
	# Center vertical divider line.
	sign_node.add_child(_box(Vector3(0.03, 1.05, 0.02), Vector3(0.0, 2.75, 0.082), border_white))

	var left_lbl := Label3D.new()
	left_lbl.text = "↖ मुख्य रस्ता\nMAIN ROAD"
	left_lbl.font_size = 36
	left_lbl.pixel_size = 0.0052
	left_lbl.modulate = Color(0.97, 0.98, 0.97)
	left_lbl.position = Vector3(-0.88, 2.75, 0.09)
	sign_node.add_child(left_lbl)

	var right_lbl := Label3D.new()
	right_lbl.text = "पर्यायी मार्ग ↗\nALTERNATE ROUTE"
	right_lbl.font_size = 36
	right_lbl.pixel_size = 0.0052
	right_lbl.modulate = Color(0.97, 0.98, 0.97)
	right_lbl.position = Vector3(0.88, 2.75, 0.09)
	sign_node.add_child(right_lbl)


func _build_main_road_jam() -> void:
	# Angled jam tail along MainFork (-482.. -508) plus dense 2-lane bumper-to-bumper jam (-514..-595).
	var kinds := ["bus", "sedan", "auto", "hatchback", "suv", "delivery", "motorcycle", "sedan"]
	var palette := [
		Color(0.68, 0.16, 0.15), Color(0.76, 0.78, 0.82), Color(0.12, 0.42, 0.22),
		Color(0.24, 0.27, 0.32), Color(0.42, 0.44, 0.48), Color(0.18, 0.34, 0.60),
		Color(0.84, 0.84, 0.86), Color(0.55, 0.16, 0.16),
	]
	var fork_yaw := atan2(24.0, 44.0)

	# 1. Angled tail queue on MainFork (so player sees brake lights immediately from the fork).
	for i in 5:
		var t := 0.28 + float(i) * 0.16
		var pos := Vector3(lerpf(-468.0, -512.0, t), 0.0, lerpf(16.0, 40.0, t))
		var lane_offset := Vector3(0.0, 0.0, 1.35 if i % 2 == 0 else -1.35).rotated(Vector3.UP, fork_yaw)
		_spawn_jam_vehicle(kinds[i % kinds.size()], pos + lane_offset, PI + fork_yaw, palette[i % palette.size()], i)

	# 2. Straight Main Road bumper-to-bumper 2-column gridlock (-514..-594).
	for col_idx in 2:
		var z_lane := 38.45 if col_idx == 0 else 41.55
		var cursor_x := -515.0 - float(col_idx) * 2.2
		var idx := 0
		while cursor_x > -596.0:
			var kind: String = kinds[(idx + col_idx * 3) % kinds.size()]
			var built_col: Color = palette[(idx + col_idx * 2) % palette.size()]
			var v := _spawn_jam_vehicle(kind, Vector3(cursor_x, 0.0, z_lane), PI, built_col, 20 + col_idx * 30 + idx)
			cursor_x -= float(v.length) + _rng.randf_range(0.95, 1.45)
			idx += 1


func _spawn_jam_vehicle(kind: String, pos: Vector3, yaw: float, color: Color, idx: int) -> Dictionary:
	var built := TrafficVehiclesScript.create_vehicle(kind, color)
	var node: AnimatableBody3D = built.node
	node.name = "Jam_%s_%02d" % [kind.capitalize(), idx]
	node.position = pos
	node.rotation.y = yaw
	add_child(node)

	var brake_mat := built.brake_mat as StandardMaterial3D
	if brake_mat != null:
		brake_mat.emission_energy_multiplier = 2.4

	var spec := {
		"node": node,
		"base_pos": pos,
		"yaw": yaw,
		"length": built.length,
		"wheels": built.wheels,
		"brake_mat": brake_mat,
		"phase": _rng.randf_range(0.0, 7.0),
		"crawl_offset": 0.0,
	}
	jam_vehicles.append(spec)
	return spec


func _build_distant_jam_illusion() -> void:
	# Optimized MultiMesh distant silhouettes + red brake lights + headlights from X = -598 to -704 m
	# (3 draw calls total instead of 96 individual nodes).
	var tail_mat := _emissive(Color(1.0, 0.14, 0.12), 2.8)
	var head_mat := _emissive(Color(1.0, 0.92, 0.72), 1.6)
	var body_mat := _mat(Color(0.32, 0.34, 0.38), 0.7)

	var body_mm := MultiMesh.new()
	body_mm.transform_format = MultiMesh.TRANSFORM_3D
	body_mm.instance_count = 32
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(4.2, 1.6, 1.7)
	body_mm.mesh = body_mesh

	var tail_mm := MultiMesh.new()
	tail_mm.transform_format = MultiMesh.TRANSFORM_3D
	tail_mm.instance_count = 32
	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(0.08, 0.18, 1.35)
	tail_mm.mesh = tail_mesh

	var head_mm := MultiMesh.new()
	head_mm.transform_format = MultiMesh.TRANSFORM_3D
	head_mm.instance_count = 32
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.08, 0.16, 1.25)
	head_mm.mesh = head_mesh

	for i in 32:
		var lane := i % 2
		var x := -599.0 - float(i / 2) * 6.5 - float(lane) * 2.4
		var z := 38.45 if lane == 0 else 41.55
		var is_tall := (i % 5 == 0)
		var sy := 1.55 if is_tall else 0.95
		var sx := 1.35 if is_tall else 0.92
		body_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sx, sy, 1.0)), Vector3(x, 0.8 * sy, z)))
		tail_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x + 2.1 * sx + 0.03, 0.65, z)))
		head_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x - 2.1 * sx - 0.03, 0.58, z)))
		distant_jam_count += 1

	for spec in [
		{"name": "DistantJamBodies", "mm": body_mm, "mat": body_mat},
		{"name": "DistantJamTails", "mm": tail_mm, "mat": tail_mat},
		{"name": "DistantJamHeads", "mm": head_mm, "mat": head_mat},
	]:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = spec.name
		mmi.multimesh = spec.mm
		mmi.material_override = spec.mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


func _build_alternate_route_scenery() -> void:
	# Gradually thin streetlights & urban buildings along Alternate Route, transitioning to quiet trees.
	var lamp_scene := load("res://scenes/tests/urban_streetlight.tscn") as PackedScene
	var street_block_scene := load("res://assets/tests/urban_phase1/street_block_building.glb") as PackedScene
	var trunk_mat := _mat(Color(0.26, 0.19, 0.14), 0.95)
	var leaf_mat := _mat(Color(0.11, 0.22, 0.12), 0.92)

	if lamp_scene != null:
		for x in [-448.0, -462.0]:
			var lamp := lamp_scene.instantiate() as Node3D
			lamp.position = Vector3(x, 0.14, 20.58)
			lamp.rotation.y = 0.0
			add_child(lamp)
		for x in [-518.0, -540.0, -568.0]:
			var alt_lamp := lamp_scene.instantiate() as Node3D
			alt_lamp.position = Vector3(x, 0.08, -11.6)
			alt_lamp.rotation.y = PI
			add_child(alt_lamp)

	if street_block_scene != null:
		# Place buildings cleanly behind the roadside footpaths (rotated PI on +Z side, 0.0 on -Z side).
		for spec in [
			{"x": -452.0, "z": 24.5, "yaw": PI},
			{"x": -492.0, "z": -16.5, "yaw": 0.0},
			{"x": -525.0, "z": -16.5, "yaw": 0.0},
		]:
			var b := street_block_scene.instantiate() as Node3D
			b.position = Vector3(spec.x, 0.0, spec.z)
			b.rotation.y = spec.yaw
			add_child(b)

	# Quiet roadside trees along the Alternate Route (-545..-625).
	for i in 12:
		var tx := -538.0 - float(i) * 7.8
		var tz := -13.6 if i % 2 == 0 else -2.4
		add_child(_box(Vector3(0.38, 2.8, 0.38), Vector3(tx, 1.4, tz), trunk_mat))
		var canopy := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 2.1
		sp.height = 3.2
		canopy.mesh = sp
		canopy.material_override = leaf_mat
		canopy.position = Vector3(tx, 3.6, tz)
		add_child(canopy)


func _step_jam_vehicles(delta: float) -> void:
	for v in jam_vehicles:
		var node: AnimatableBody3D = v.node
		var wave := sin(_sim_time * 0.75 + float(v.phase))
		var crawl := maxf(0.0, wave) * 0.85
		var prev_crawl := float(v.crawl_offset)
		v.crawl_offset = move_toward(prev_crawl, crawl, 0.38 * delta)
		var fwd := Vector3(-cos(float(v.yaw)), 0.0, sin(float(v.yaw)))
		node.position = (v.base_pos as Vector3) + fwd * float(v.crawl_offset)
		var step_dist := float(v.crawl_offset) - prev_crawl
		for wheel: Node3D in v.wheels:
			wheel.rotate_z(-step_dist * 2.6)


func _build_audio() -> void:
	for p in HORN_STREAMS:
		var s := _load_wav(p)
		if s != null:
			_horn_clips.append(s)
	_horn_player = AudioStreamPlayer3D.new()
	_horn_player.name = "StageDJamHorn3D"
	_horn_player.max_distance = 45.0
	_horn_player.volume_db = -7.0
	add_child(_horn_player)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "StageDJamAmbience"
	var eng := _load_wav(ENGINE_STREAM)
	if eng != null:
		eng.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_ambience_player.stream = eng
	_ambience_player.volume_db = -21.0
	add_child(_ambience_player)


func _step_audio() -> void:
	var pos := _active_position()
	var near_jam := pos.x <= -450.0 and pos.z >= 10.0
	if _ambience_player != null and _ambience_player.stream != null:
		if near_jam and not _ambience_player.playing:
			_ambience_player.play()
		elif not near_jam and _ambience_player.playing:
			_ambience_player.stop()
	if near_jam and not _horn_clips.is_empty():
		var now_usec := Time.get_ticks_usec()
		if now_usec >= _horn_cooldown_until_usec and _rng.randf() < 0.012:
			_horn_cooldown_until_usec = now_usec + 2400000
			_horn_player.stream = _horn_clips[_rng.randi_range(0, _horn_clips.size() - 1)]
			_horn_player.global_position = Vector3(-515.0, 1.0, 40.0)
			_horn_player.play()


func _load_wav(path: String) -> AudioStreamWAV:
	if ResourceLoader.exists(path):
		var res := load(path) as AudioStreamWAV
		if res != null:
			return res
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		return AudioStreamWAV.load_from_file(abs_path)
	return null


func _static_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	parent.add_child(body)
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	body.add_child(col)
	body.add_child(_box(size, Vector3.ZERO, mat))


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _mat(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.35
	return m
