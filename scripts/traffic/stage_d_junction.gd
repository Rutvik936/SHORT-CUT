class_name StageDJunction
extends Node3D
## Traffic and route progression for the editable Stage D junction scene.
## Positions used by the traffic and triggers are local to this scene.

const TrafficVehiclesScript := preload("res://scripts/traffic/traffic_vehicles.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

signal shortcut_endpoint_reached

const ROAD_APPROACH_START_X := -440.0
const FORK_SPLIT_X := -466.0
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

var _jam_container: Node3D
var _jam_dialogue_shown := false
var _alt_dialogue_shown := false
var _entered_main_jam := false
var _loop_dialogue_shown := false
var _sim_time := 0.0
var _horn_cooldown_until_usec := 0
var directed_audio := false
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
	sign_node = $StaticLayout/OverheadHighwayGantry
	distant_jam_count = $StaticLayout/DistantJamBodies.multimesh.instance_count
	_build_main_road_jam()
	_build_audio()
	set_physics_process(true)


func _ready() -> void:
	set_physics_process(false)


func _clear_west_extension_stop() -> void:
	var search_root := get_parent() if get_parent() != null else self
	var stop := search_root.find_child("FutureExtensionStop", true, false) as StaticBody3D
	if stop != null:
		stop.hide()
		for col: CollisionShape3D in stop.find_children("*", "CollisionShape3D", true, false):
			col.set_deferred("disabled", true)


func _physics_process(delta: float) -> void:
	_sim_time += delta
	var pos := to_local(_active_position())
	var near_stage_d := pos.x <= -375.0
	if _jam_container != null and _jam_container.visible != near_stage_d:
		_jam_container.visible = near_stage_d
	if pos.x <= -415.0:
		_step_jam_vehicles(delta)
	if not directed_audio:
		_step_audio()
	_check_player_progression()


func _active_position() -> Vector3:
	if player != null and bike != null and bike.mode == bike.Mode.PARKED:
		return player.global_position
	if bike != null:
		return bike.global_position
	if player != null:
		return player.global_position
	return to_global(Vector3(ROAD_APPROACH_START_X, 0.0, 16.0))


func _check_player_progression() -> void:
	var pos := to_local(_active_position())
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


func _build_main_road_jam() -> void:
	_jam_container = Node3D.new()
	_jam_container.name = "StageDJamVehicles"
	add_child(_jam_container)
	var kinds := ["bus", "sedan", "auto", "hatchback", "suv", "delivery", "motorcycle", "sedan"]
	var palette := [
		Color(0.68, 0.16, 0.15), Color(0.76, 0.78, 0.82), Color(0.12, 0.42, 0.22),
		Color(0.24, 0.27, 0.32), Color(0.42, 0.44, 0.48), Color(0.18, 0.34, 0.60),
		Color(0.84, 0.84, 0.86), Color(0.55, 0.16, 0.16),
	]
	var p0 := Vector2(-466.0, 16.0)
	var p1 := Vector2(-484.0, 16.0)
	var p2 := Vector2(-498.0, 40.0)
	var p3 := Vector2(-516.0, 40.0)

	# 1. Curved tail queue well past the divider island (t >= 0.48 -> X <= -488, never touching island!).
	for i in 4:
		var t := 0.48 + float(i) * 0.15
		var pt := p0.bezier_interpolate(p1, p2, p3, t)
		var tan_v := (p0.bezier_interpolate(p1, p2, p3, minf(t + 0.04, 1.0)) - pt).normalized()
		var yaw := atan2(-tan_v.y, tan_v.x) + PI
		var nrm := Vector2(-tan_v.y, tan_v.x)
		var lane_p := pt + nrm * (1.45 if i % 2 == 0 else -1.45)
		_spawn_jam_vehicle(kinds[(i + 1) % kinds.size()], Vector3(lane_p.x, 0.0, lane_p.y), yaw, palette[i % palette.size()], i)

	# 2. Straight Main Road bumper-to-bumper 2-column gridlock (-518..-596).
	for col_idx in 2:
		var z_lane := 38.45 if col_idx == 0 else 41.55
		var cursor_x := -518.0 - float(col_idx) * 2.2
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
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _jam_container != null:
		_jam_container.add_child(node)
	else:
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
	var pos := to_local(_active_position())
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
			_horn_player.position = Vector3(-515.0, 1.0, 40.0)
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
