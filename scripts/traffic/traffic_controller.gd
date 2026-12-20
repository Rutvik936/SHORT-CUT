class_name TrafficController
extends Node3D
## Dynamic Indian rush-hour stop-and-go traffic controller for Stage B.

const TrafficVehiclesScript := preload("res://scripts/traffic/traffic_vehicles.gd")
const RunState := preload("res://scripts/state/run_state.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

const HORN_STREAMS := [
	"res://assets/audio/traffic_horn_01.wav",
	"res://assets/audio/traffic_horn_02.wav",
]
const BUMP_STREAM := "res://assets/audio/traffic_bump.wav"
const ENGINE_STREAM := "res://assets/audio/traffic_engine_loop.wav"

const NPC_REACTIONS := [
	"Are dekh ke chala bhai!",
	"Bhai side se nikal na!",
	"Kya kar raha hai yaar?!",
	"Thoda aaram se!",
	"Horn nahi sunai deta kya?!",
]

const MIN_VISIBLE_RECYCLE_DIST := 105.0
const MIN_HEADWAY := 1.9
const URBAN_ROAD_SHIFT := 150.36

@export var seed_value := 20261208

var bike: Motorcycle
var run_state: RunState
var vehicles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _sim_time := 0.0
var _last_bike_speed := 0.0
var _damage_cooldown_until_usec := 0
var _reaction_cooldown_until_usec := 0
var _last_reaction_idx := -1
var _horn_cooldown_until_usec := 0
signal vehicle_bumped(actor: Node3D)
var directed_audio := false
var _horn_player: AudioStreamPlayer3D
var _bump_player: AudioStreamPlayer3D
var _ambience_player: AudioStreamPlayer
var _horn_clips: Array[AudioStream] = []
var _enabled := true
var westbound_stop_x := -330.0
var _accident_slowdown := false
var _shortened_route := false
var _reserve_accident_approach := false
var _east_stop: StaticBody3D
var _pending_event_bus := Vector3.INF


func queue_event_bus(spawn: Vector3) -> void:
	_pending_event_bus = spawn


func _dispatch_event_bus() -> void:
	if not _pending_event_bus.is_finite():
		return
	# The marker is on the inside tire line. Keep the bus body and mirrors clear of the curb.
	var lane_pose := _pending_event_bus + Vector3.BACK * 0.25
	var clearance := BoxShape3D.new()
	clearance.size = Vector3(9.25, 2.85, 2.40)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	query.transform.origin = lane_pose + Vector3.UP * 1.46
	query.collision_mask = 1
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return
	_add_vehicle("bus", to_local(lane_pose), 1.0, Color(0.18, 0.34, 0.60), 200)
	var event := vehicles[-1]
	event.node.name = "EventBus"
	event["event_bus"] = true
	event.max_speed = 5.8
	_pending_event_bus = Vector3.INF


func setup(target_bike: Motorcycle, target_run_state: RunState, custom_seed := -1,
		shortened_route := false, reserve_accident_approach := false) -> void:
	bike = target_bike
	run_state = target_run_state
	_shortened_route = shortened_route
	_reserve_accident_approach = reserve_accident_approach
	if _reserve_accident_approach:
		_east_stop = get_parent().get_node_or_null("ApprovedParkingAndUrban/TemporaryEndStops/EastStop")
	if _shortened_route:
		position = Vector3(URBAN_ROAD_SHIFT, 0.02, 0.0)
	_rng.seed = custom_seed if custom_seed >= 0 else seed_value
	_setup_audio()
	_spawn_rush_hour_traffic()
	if bike != null and not bike.obstacle_hit.is_connected(_on_bike_obstacle_hit):
		bike.obstacle_hit.connect(_on_bike_obstacle_hit)


func reset_traffic(new_seed := -1) -> void:
	for v in vehicles:
		if is_instance_valid(v.node):
			(v.node as Node).queue_free()
	vehicles.clear()
	_sim_time = 0.0
	_damage_cooldown_until_usec = 0
	_reaction_cooldown_until_usec = 0
	_horn_cooldown_until_usec = 0
	_rng.seed = new_seed if new_seed >= 0 else seed_value
	_spawn_rush_hour_traffic()


func _load_wav(path: String) -> AudioStreamWAV:
	if ResourceLoader.exists(path):
		var res := load(path) as AudioStreamWAV
		if res != null:
			return res
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		return AudioStreamWAV.load_from_file(abs_path)
	return null


func _setup_audio() -> void:
	if _horn_player != null:
		return
	for p in HORN_STREAMS:
		var stream := _load_wav(p)
		if stream != null:
			_horn_clips.append(stream)
	_horn_player = AudioStreamPlayer3D.new()
	_horn_player.name = "TrafficHorn3D"
	_horn_player.max_distance = 35.0
	_horn_player.volume_db = -6.0
	add_child(_horn_player)

	_bump_player = AudioStreamPlayer3D.new()
	_bump_player.name = "TrafficBump3D"
	_bump_player.stream = _load_wav(BUMP_STREAM)
	_bump_player.max_distance = 25.0
	_bump_player.volume_db = -4.0
	add_child(_bump_player)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "TrafficAmbience"
	var eng := _load_wav(ENGINE_STREAM)
	if eng != null:
		eng.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_ambience_player.stream = eng
	_ambience_player.volume_db = -22.0
	add_child(_ambience_player)


func _spawn_rush_hour_traffic() -> void:
	# Westbound (-X) staggered Indian rush-hour clusters from x = -118 to -345.
	var west_specs := [
		{"kind": "bus", "x": -132.0, "z": 18.28, "color": Color(0.68, 0.16, 0.15)},
		{"kind": "suv", "x": -143.0, "z": 16.92, "color": Color(0.24, 0.27, 0.32)},
		{"kind": "delivery", "x": -151.0, "z": 17.95, "color": Color(0.18, 0.24, 0.34)},
		{"kind": "auto", "x": -164.0, "z": 18.42, "color": Color(0.12, 0.42, 0.22)},
		{"kind": "hatchback", "x": -175.0, "z": 16.88, "color": Color(0.76, 0.78, 0.82)},
		{"kind": "scooter", "x": -184.0, "z": 17.88, "color": Color(0.26, 0.36, 0.56)},
		{"kind": "sedan", "x": -198.0, "z": 18.40, "color": Color(0.18, 0.20, 0.24)},
		{"kind": "auto", "x": -210.0, "z": 16.85, "color": Color(0.12, 0.12, 0.13)},
		{"kind": "motorcycle", "x": -222.0, "z": 18.10, "color": Color(0.55, 0.16, 0.16)},
		{"kind": "hatchback", "x": -235.0, "z": 16.90, "color": Color(0.20, 0.34, 0.48)},
		{"kind": "suv", "x": -250.0, "z": 18.35, "color": Color(0.72, 0.72, 0.70)},
		{"kind": "delivery", "x": -262.0, "z": 17.10, "color": Color(0.22, 0.22, 0.25)},
		{"kind": "sedan", "x": -278.0, "z": 18.38, "color": Color(0.42, 0.44, 0.48)},
		{"kind": "auto", "x": -292.0, "z": 16.92, "color": Color(0.14, 0.44, 0.24)},
		{"kind": "scooter", "x": -306.0, "z": 18.15, "color": Color(0.66, 0.22, 0.20)},
		{"kind": "hatchback", "x": -320.0, "z": 16.95, "color": Color(0.84, 0.84, 0.86)},
	]
	var compact_west := {0: -257.0, 1: -266.0, 2: -273.0, 3: -280.0, 4: -287.0,
		5: -294.0, 6: -301.0, 8: -307.0, 12: -313.0, 15: -320.0}
	for i in west_specs.size():
		if _reserve_accident_approach:
			break
		if _shortened_route and not compact_west.has(i):
			continue
		var s: Dictionary = west_specs[i]
		var jitter := _rng.randf_range(-1.4, 1.4)
		var spawn_x: float = compact_west[i] if _shortened_route else s.x
		_add_vehicle(s.kind, Vector3(spawn_x + jitter, 0.0, s.z), -1.0, s.color, i)

	# Oncoming Eastbound (+X) traffic in z = 13.7..15.1.
	var east_specs := [
		{"kind": "hatchback", "x": -155.0, "z": 14.35, "color": Color(0.68, 0.70, 0.74)},
		{"kind": "auto", "x": -195.0, "z": 14.45, "color": Color(0.12, 0.42, 0.22)},
		{"kind": "sedan", "x": -238.0, "z": 14.30, "color": Color(0.22, 0.24, 0.28)},
		{"kind": "bus", "x": -288.0, "z": 14.20, "color": Color(0.18, 0.34, 0.60)},
		{"kind": "motorcycle", "x": -325.0, "z": 14.55, "color": Color(0.16, 0.16, 0.18)},
	]
	var compact_east := [-260.0, -275.0, -290.0, -305.0, -322.0]
	for i in east_specs.size():
		var s: Dictionary = east_specs[i]
		var spawn_x: float = compact_east[i] if _shortened_route else s.x
		_add_vehicle(s.kind, Vector3(spawn_x, 0.0, s.z), 1.0, s.color, i + 100)


func _add_vehicle(kind: String, pos: Vector3, dir: float, color: Color, idx: int) -> void:
	var built := TrafficVehiclesScript.create_vehicle(kind, color)
	var node: AnimatableBody3D = built.node
	node.name = "Traffic_%s_%02d" % [kind.capitalize(), idx]
	node.position = pos
	node.rotation.y = 0.0 if dir > 0.0 else PI
	add_child(node)
	if dir > 0.0 and _east_stop != null:
		node.add_collision_exception_with(_east_stop)

	var max_spd := _rng.randf_range(1.4, 2.2) if dir < 0.0 else _rng.randf_range(2.6, 4.4)
	if _reserve_accident_approach:
		max_spd = _rng.randf_range(6.0, 6.5)
	vehicles.append({
		"node": node,
		"kind": kind,
		"dir": dir,
		"length": built.length,
		"width": built.width,
		"wheels": built.wheels,
		"brake_mat": built.brake_mat,
		"left_ind_mat": built.left_ind_mat,
		"right_ind_mat": built.right_ind_mat,
		"base_z": pos.z,
		"speed": 0.0,
		"max_speed": max_spd,
		"cycle_period": _rng.randf_range(5.2, 8.2),
		"cycle_phase": _rng.randf_range(0.0, 8.0),
		"go_ratio": _rng.randf_range(0.45, 0.65),
		"braking": false,
		"passed_time": 0.0,
		"fading": false,
		"fade_alpha": 1.0,
	})


func set_accident_slowdown(active: bool) -> void:
	_accident_slowdown = active
	for v in vehicles:
		if active:
			v.max_speed = 0.0
		else:
			v.max_speed = _rng.randf_range(1.4, 2.2) if float(v.dir) < 0.0 else _rng.randf_range(2.6, 4.4)


func _physics_process(delta: float) -> void:
	if not _enabled:
		return
	_dispatch_event_bus()
	_sim_time += delta
	var world_x := bike.global_position.x if bike != null else -100.0
	var player_x := to_local(bike.global_position).x if bike != null else world_x
	if bike != null:
		_last_bike_speed = absf(bike.speed())
		if not directed_audio and _ambience_player != null and _ambience_player.stream != null:
			if world_x < -80.0 and not _ambience_player.playing:
				_ambience_player.play()
			elif world_x >= -80.0 and _ambience_player.playing:
				_ambience_player.stop()

	var to_remove: Array[Dictionary] = []
	for v in vehicles:
		if _step_vehicle(v, delta, player_x):
			to_remove.append(v)
	for v in to_remove:
		vehicles.erase(v)
		if is_instance_valid(v.node):
			var node := v.node as Node
			for col: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
				col.disabled = true
			node.set_physics_process(false)
			node.queue_free()

	if not directed_audio and bike != null and _rng.randf() < delta * 0.28 and world_x < -105.0:
		_maybe_play_ambient_horn(player_x)


func _step_vehicle(v: Dictionary, delta: float, player_x: float) -> bool:
	var node: AnimatableBody3D = v.node
	var dir: float = v.dir
	var half_len: float = float(v.length) * 0.5
	var pos := node.position
	var passed := pos.x > player_x + 4.5

	# Independent stop-and-go cycle.
	var phase := fmod(_sim_time + float(v.cycle_phase), float(v.cycle_period)) / float(v.cycle_period)
	var target_speed: float = float(v.max_speed) if phase < float(v.go_ratio) else 0.0
	var event_bus: bool = v.get("event_bus", false)
	if event_bus or _reserve_accident_approach:
		target_speed = float(v.max_speed)
	if passed and dir < 0.0:
		# Overtaken westbound vehicles gradually ease down and continue moving naturally.
		target_speed *= 0.65

	# Check forward headway against same-lane vehicles and the player's Bullet.
	var blocked := false
	for other in vehicles:
		if other.node == node or other.dir != dir:
			continue
		var other_pos: Vector3 = (other.node as Node3D).position
		if absf(other_pos.z - pos.z) > (float(v.width) + float(other.width)) * 0.48:
			continue
		var ahead_dist := (other_pos.x - pos.x) * dir - (half_len + float(other.length) * 0.5)
		if ahead_dist > -0.2 and ahead_dist < MIN_HEADWAY:
			blocked = true
			break

	v.blocked_by_bike = false
	if not blocked and bike != null:
		var bike_pos := to_local(bike.global_position)
		if absf(bike_pos.z - pos.z) <= (float(v.width) * 0.5 + 0.42):
			var ahead_bike := (bike_pos.x - pos.x) * dir - (half_len + 1.05)
			if ahead_bike > -0.2 and ahead_bike < MIN_HEADWAY:
				v.blocked_by_bike = target_speed > 0.
				blocked = true

	if not blocked and dir < 0.0 and pos.x <= westbound_stop_x:
		blocked = true
	if event_bus and not blocked:
		var raised := node.global_transform.translated(Vector3.UP * 0.045)
		blocked = node.test_move(raised, Vector3.RIGHT * maxf(0.45, float(v.speed) * 0.6))

	if blocked:
		target_speed = 0.0

	var prev_speed: float = float(v.speed)
	var decel := 1.6 if _accident_slowdown else 3.8
	var accel := 2.4 if target_speed > prev_speed else decel
	var new_speed := move_toward(prev_speed, target_speed, accel * delta)
	v.speed = new_speed
	v.braking = new_speed < prev_speed - 0.02 or new_speed < 0.08

	pos.x += dir * new_speed * delta
	node.position = pos

	var brake_mat := v.brake_mat as StandardMaterial3D
	if brake_mat != null:
		brake_mat.emission_energy_multiplier = 2.3 if v.braking else 0.35

	for wheel: Node3D in v.wheels:
		wheel.rotate_z(-new_speed * delta * 2.6)

	if _reserve_accident_approach:
		# The eastbound vehicles continue past the playable boundary on the existing road.
		# Retire them only after the road extension and beyond the current camera's view.
		if node.global_position.x < 76.0:
			return false
		var camera := get_viewport().get_camera_3d()
		if camera == null:
			return true
		var center := node.global_position + Vector3.UP * 1.3
		var extent := Vector3.RIGHT * half_len
		return not (
			camera.is_position_in_frustum(center - extent)
			or camera.is_position_in_frustum(center)
			or camera.is_position_in_frustum(center + extent)
		)

	if bool(v.fading):
		var alpha := move_toward(float(v.fade_alpha), 0.0, delta / 1.2)
		v.fade_alpha = alpha
		var fade_mats: Array = v.get("fade_mats", [])
		for mat: StandardMaterial3D in fade_mats:
			var c := mat.albedo_color
			c.a = alpha
			mat.albedo_color = c
		return alpha <= 0.01

	if passed:
		if absf(pos.x - player_x) < 45.0:
			v.passed_time = 0.0
		else:
			v.passed_time = float(v.passed_time) + delta
		if float(v.passed_time) >= 16.0 and absf(pos.x - player_x) > 155.0 and not _is_player_looking_at(pos.x, player_x):
			v.fading = true
			v["fade_mats"] = _prepare_fade_mats(node)
			return false
	else:
		v.passed_time = 0.0

	if event_bus:
		return node.global_position.x > 15.0
	_try_recycle_offscreen(v, player_x)
	return false


func _prepare_fade_mats(root_node: Node) -> Array[StandardMaterial3D]:
	var mats: Array[StandardMaterial3D] = []
	for mesh: MeshInstance3D in root_node.find_children("*", "MeshInstance3D", true, false):
		var mat := mesh.material_override as StandardMaterial3D
		if mat == null and mesh.mesh != null and mesh.get_surface_override_material_count() > 0:
			mat = mesh.get_active_material(0) as StandardMaterial3D
		if mat == null:
			continue
		if mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
			mat = mat.duplicate() as StandardMaterial3D
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mesh.material_override = mat
		mats.append(mat)
	return mats


func _is_player_looking_at(target_x: float, player_x: float) -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var cam := vp.get_camera_3d()
	if cam == null:
		return false
	var cam_fwd := -cam.global_basis.z
	var to_target := target_x - player_x
	if absf(to_target) < 0.5:
		return true
	return (cam_fwd.x * signf(to_target)) > 0.12


func clear_westbound_past(limit_x: float) -> void:
	westbound_stop_x = limit_x
	for v in vehicles:
		if float(v.dir) < 0.0:
			var node: AnimatableBody3D = v.node
			if node.position.x < limit_x:
				node.position.x = limit_x + 12.0


func _try_recycle_offscreen(v: Dictionary, player_x: float) -> void:
	var node: AnimatableBody3D = v.node
	var dir: float = v.dir
	var pos := node.position
	if absf(pos.x - player_x) <= MIN_VISIBLE_RECYCLE_DIST or _is_player_looking_at(pos.x, player_x):
		return
	var target_x := 0.0
	var east_limit_x := to_local(Vector3(16.0, 0.0, 0.0)).x if _shortened_route else 25.0
	if dir < 0.0 and pos.x < -365.0:
		target_x = -254.0 if _shortened_route else -112.0
	elif dir > 0.0 and pos.x > east_limit_x:
		target_x = -352.0
	else:
		return

	if absf(target_x - player_x) <= MIN_VISIBLE_RECYCLE_DIST:
		return
	for other in vehicles:
		if other.node == node:
			continue
		if absf((other.node as Node3D).position.x - target_x) < 7.5 and other.dir == dir:
			return
	node.position.x = target_x
	v.speed = 0.0


func _on_bike_obstacle_hit(body: Object) -> void:
	if not (body is Node) or not is_ancestor_of(body as Node):
		return
	var now_usec := Time.get_ticks_usec()
	if now_usec < _damage_cooldown_until_usec:
		return
	_damage_cooldown_until_usec = now_usec + 1000000

	var dmg := _speed_scaled_damage(_last_bike_speed)
	if dmg > 0.0 and run_state != null:
		run_state.apply_damage(dmg, false)

	if _bump_player != null and _bump_player.stream != null:
		_bump_player.global_position = bike.global_position
		_bump_player.play()
	if directed_audio:
		vehicle_bumped.emit(body)
		return
	_play_horn_at((body as Node3D).global_position)
	_emit_npc_reaction(now_usec)


static func _speed_scaled_damage(impact_speed: float) -> float:
	if impact_speed < 1.2:
		return 0.0
	if impact_speed < 3.0:
		return 2.0
	if impact_speed < 5.5:
		return 5.0
	return 10.0


func _play_horn_at(world_pos: Vector3) -> void:
	if _horn_player == null or _horn_clips.is_empty():
		return
	var now_usec := Time.get_ticks_usec()
	if now_usec < _horn_cooldown_until_usec:
		return
	_horn_cooldown_until_usec = now_usec + 1800000
	_horn_player.stream = _horn_clips[_rng.randi_range(0, _horn_clips.size() - 1)]
	_horn_player.global_position = world_pos
	_horn_player.play()


func _maybe_play_ambient_horn(player_x: float) -> void:
	var candidates: Array[Vector3] = []
	for v in vehicles:
		var vehicle := v.node as Node3D
		if absf(vehicle.position.x - player_x) < 28.0:
			candidates.append(vehicle.global_position)
	if not candidates.is_empty():
		_play_horn_at(candidates[_rng.randi_range(0, candidates.size() - 1)])


func _emit_npc_reaction(now_usec: int) -> void:
	if run_state == null or now_usec < _reaction_cooldown_until_usec:
		return
	_reaction_cooldown_until_usec = now_usec + 2800000
	var idx := _rng.randi_range(0, NPC_REACTIONS.size() - 1)
	if idx == _last_reaction_idx:
		idx = (idx + 1) % NPC_REACTIONS.size()
	_last_reaction_idx = idx
	run_state.dialogue_requested.emit(NPC_REACTIONS[idx])
