extends Node3D

signal final_confrontation_pending(payload: Dictionary)
signal lost_ending_pending

const Arena := preload("res://scenes/chapters/haveli_boss_arena.tscn")
const Hud := preload("res://scenes/ui/haveli_boss_hud.tscn")
const Prayer := preload("res://scripts/chapters/haveli_chalisa.gd")
const Microphone := preload("res://scripts/chapters/haveli_chalisa_microphone.gd")
const Clearance := preload("res://scripts/chapters/haveli_throw_path.gd")
const Carryable := preload("res://scripts/props/carryable_prop.gd")
const Player := preload("res://scripts/player/first_person_controller.gd")
const Interaction := preload("res://scripts/player/player_interaction.gd")
const CP := preload("res://scripts/state/checkpoint_store.gd")
const State := preload("res://scripts/state/run_state.gd")
const ACTOR_LAYER := 1 << 20
const OPENING_LINE := "Papa ka naam sunke darr gayi kya? Abhi toh poori padhi bhi nahi hai!"
const HALL_MIN := Vector2(-5.0, 4.40)
const HALL_MAX := Vector2(5.0, 14.40)
const CENTER := Vector3(0.0, 0.0, 9.40)
const PULL_ORIGINS := [
	CENTER, Vector3(-1.35, 0, 8.05), Vector3(1.35, 0, 8.05),
	Vector3(-1.35, 0, 10.75), Vector3(1.35, 0, 10.75),
]
const OPENING := [
	[Vector3(-3.50, 1.85, 5.65), Vector3(-3.50, 0.575, 13.10), 2.0, 10.0, 0.95],
	[Vector3(0, 1.95, 13.10), Vector3(0, 0.475, 4.72), 2.5, 20.0, 1.20],
	[Vector3(3.50, 1.80, 5.65), Vector3(3.50, 0.375, 13.10), 2.0, 15.0, 1.05],
]
const WATER_IDS := [&"haveli_boss_water_a", &"haveli_boss_water_b"]
const INTERVALS := [5.0, 4.0, 3.0]
const RECOVERY_SCALE := [1.0, 0.85, 0.75]
const PULL_SPEED := 1.50

enum Stage { DORMANT, LIFT, WARNING, FLIGHT, OPEN_GAP, SPEECH, IDLE, PULL, RECOVERY, DEFEAT, LOST_PENDING, HANDOFF }
enum Attack { NONE, FURNITURE, STRIKE, SCREAM, PULL }

var host
var player: Player
var interaction: Interaction
var branch: Carryable
var state: State
var arena: Node3D
var hud: CanvasLayer
var furniture: Array[RigidBody3D] = []
var rest_poses: Array[Transform3D] = []
var bottles: Array[Area3D] = []
var bottle_taken := [false, false]
var actor: Node3D
var actor_target: Area3D
var marker: MeshInstance3D
var cue_sound: AudioStreamPlayer3D
var sounds: Array[AudioStreamWAV] = []
var mic: Microphone
var prayer := Prayer.new()

var stage := Stage.DORMANT
var attack := Attack.NONE
var phase := 0
var opening_index := 0
var opening_done := false
var opening_seconds := 0.0
var left := 0.0
var duration := 0.0
var previous_attack := Attack.NONE
var attack_cursor := 0
var furniture_cursor := 0
var pending_save: StringName
var attack_data: Dictionary = {}
var airborne: Dictionary[RigidBody3D, Transform3D] = {}
var settling: Array[RigidBody3D] = []
var settle_lateral: Dictionary[RigidBody3D, Vector3] = {}
var spent_throw := false
var outside := false
var resume_grace := 0.0
var physical_used := true
var stagger_left := 0.0
var vibhuti_left := 0.0
var vibhuti_cooldown := 0.0
var releases: Dictionary[RigidBody3D, Dictionary] = {}
var pending_vibhuti := false
var last_health := 0.0
var final_payload: Dictionary = {}
var final_mic_settings := false
var lost_emitted := false

var _opening_skips: Dictionary = {}
var _primary_before: Callable
var _menu_locked_player := false
var _speaker_guard := 0.0
var _cue_prop: RigidBody3D
var _cue_material: StandardMaterial3D


func build(exploration) -> void:
	host = exploration
	player = host.player
	interaction = host.safe.interaction
	state = host.safe.state
	branch = host.safe.jungle.get_parent().get_node_or_null("BhakshiEncounter/LooseBranch") as Carryable
	Prayer.register_input()
	arena = Arena.instantiate()
	add_child(arena)
	for key in ["Chair", "HeavyTable", "Bench"]:
		var prop := arena.get_node(key) as RigidBody3D
		furniture.append(prop)
		rest_poses.append(prop.global_transform)
	for index in 2:
		var item := arena.get_node("Water%d" % index) as Area3D
		item.prompt_closed = "E  Collect water"
		item.action = _collect_water.bind(index)
		bottles.append(item)
	hud = Hud.instantiate()
	add_child(hud)
	mic = Microphone.new()
	add_child(mic)
	var toggle: CheckButton = hud.get_node("Microphone/Rows/Enable")
	var slider: HSlider = hud.get_node("Microphone/Rows/Sensitivity")
	slider.set_value_no_signal(mic.sensitivity)
	toggle.toggled.connect(_toggle_microphone)
	slider.value_changed.connect(mic.set_sensitivity)
	hud.get_node("Defeat/Center/Rows/Retry").pressed.connect(retry)
	hud.get_node("Defeat/Center/Rows/GiveUp").pressed.connect(give_up)
	get_window().focus_exited.connect(_lose_focus)
	marker = MeshInstance3D.new()
	marker.name = "AttackTelegraph"
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	marker.top_level = true
	marker.hide()
	_cue_material = StandardMaterial3D.new()
	_cue_material.albedo_color = Color(1.0, 0.53, 0.18, 1.0)
	_cue_material.emission_enabled = true
	_cue_material.emission = Color(0.53, 0.24, 0.09)
	cue_sound = AudioStreamPlayer3D.new()
	cue_sound.max_distance = 20.0
	cue_sound.volume_db = -12.0
	add_child(cue_sound)
	for tone in [164.0, 260.0, 105.0, 193.0]:
		sounds.append(_warning_sound(tone))
	actor_target = Area3D.new()
	actor_target.name = "BhakshiCounterTarget"
	actor_target.monitoring = false
	actor_target.monitorable = true
	actor_target.collision_mask = 0
	var collision := CollisionShape3D.new()
	var hull := CapsuleShape3D.new()
	hull.radius = 0.44
	hull.height = 1.80
	collision.shape = hull
	collision.position.y = 1.06
	actor_target.add_child(collision)
	add_child(actor_target)
	actor_target.top_level = true
	actor_target.collision_layer = 0
	interaction.prop_released.connect(_player_released)
	state.meter_changed.connect(_meter_changed)
	_sync_bottles()


func start() -> void:
	if stage != Stage.DORMANT:
		return
	actor = host.confrontation.aftermath_actor
	if not is_instance_valid(actor):
		return
	actor_target.collision_layer = ACTOR_LAYER
	actor_target.global_position = actor.global_position
	last_health = state.meter_value(&"health")
	_primary_before = interaction.encounter_primary
	interaction.encounter_primary = _primary
	host.safe.jungle.boss_defeat = handle_defeat
	host.safe.jungle.opening.objective.text = "Haveli · Hanuman Chalisa"
	if opening_done:
		_set_stage(Stage.IDLE, maxf(left, 0.0))
	else:
		_begin_lift()
	_sync_bottles()


func tick(delta: float) -> void:
	if stage == Stage.DORMANT:
		return
	_lower_props(delta)
	if stage in [Stage.HANDOFF, Stage.DEFEAT, Stage.LOST_PENDING]:
		return
	if state.meter_value(&"health") <= 0.0:
		handle_defeat()
		return
	_speaker_guard = maxf(0.0, _speaker_guard - delta)
	vibhuti_cooldown = maxf(0.0, vibhuti_cooldown - delta)
	vibhuti_left = maxf(0.0, vibhuti_left - delta)
	stagger_left = maxf(0.0, stagger_left - delta)
	mic.update(delta, _speaker_guard > 0.0 or stage == Stage.SPEECH)
	_update_mic_status()
	if not _inside(player.global_position):
		if not outside:
			_retreat()
		_update_hud()
		return
	if outside:
		outside = false
		resume_grace = 2.0
	_update_releases(delta)
	_use_vibhuti()
	var previous_interruption := prayer.interruption
	if resume_grace > 0.0:
		resume_grace = maxf(0.0, resume_grace - delta)
		if resume_grace <= 0.0 and not opening_done and stage != Stage.SPEECH:
			_begin_lift()
	elif pending_save == &"" and prayer.completed < Prayer.STOP_AT:
		_advance(delta)
	elif stage in [Stage.WARNING, Stage.FLIGHT, Stage.PULL, Stage.RECOVERY]:
		_advance(delta)
	if stage in [Stage.DEFEAT, Stage.LOST_PENDING]:
		return
	if opening_done and pending_save == &"" and prayer.completed < Prayer.STOP_AT:
		var requested := mic.audible or Input.is_action_pressed(Prayer.ACTION)
		if DisplayServer.get_name() != "headless" and not get_window().has_focus():
			requested = false
		if prayer.interruption <= previous_interruption and prayer.advance(delta, requested):
			if prayer.completed == 12:
				pending_save = CP.CP10
			elif prayer.completed == 24:
				pending_save = CP.CP11
			elif prayer.completed == Prayer.STOP_AT:
				_cancel_attack()
				_set_stage(Stage.IDLE, 0.0)
	_try_boundary()
	_update_hud()


func _advance(delta: float) -> void:
	var budget := delta
	for _iteration in 12:
		if stage in [Stage.DEFEAT, Stage.LOST_PENDING, Stage.HANDOFF, Stage.DORMANT]:
			return
		if stage == Stage.IDLE and (pending_save != &"" or prayer.completed >= Prayer.STOP_AT):
			return
		# Stagger pauses future attacks but does not touch a projectile already in flight.
		if stage == Stage.IDLE and (vibhuti_left > 0.0 or stagger_left > 0.0):
			return
		var step := minf(budget, left)
		left = maxf(0.0, left - step)
		budget -= step
		if not opening_done:
			opening_seconds += step
		match stage:
			Stage.LIFT:
				_lift_positions(1.0 - left)
			Stage.WARNING:
				if opening_done and attack == Attack.FURNITURE:
					_lift_recurring(clampf(duration - left, 0.0, 1.0))
			Stage.FLIGHT:
				_fly(1.0 - left / duration)
			Stage.PULL:
				_apply_pull()
		if stage in [Stage.DEFEAT, Stage.LOST_PENDING]:
			return
		if left > 0.000001:
			return
		match stage:
			Stage.LIFT, Stage.OPEN_GAP:
				_opening_warning()
			Stage.WARNING:
				_resolve_warning()
			Stage.FLIGHT, Stage.PULL:
				_finish_attack()
			Stage.SPEECH:
				opening_done = true
				_set_stage(Stage.IDLE, INTERVALS[phase])
			Stage.RECOVERY:
				if vibhuti_left <= 0.0:
					physical_used = true
				_set_stage(Stage.IDLE, INTERVALS[phase])
			Stage.IDLE:
				_select_attack()
		if budget < 0.000001 and left > 0.000001:
			return


func _set_stage(next: Stage, seconds: float) -> void:
	stage = next
	duration = seconds
	left = seconds


func _begin_lift() -> void:
	_opening_skips.clear()
	_set_stage(Stage.LIFT, 1.0)
	for index in range(opening_index, 3):
		var body := furniture[index]
		var lift := Transform3D(host.wada.global_basis, host.wada.to_global(OPENING[index][0]))
		if body in settling or body.get("is_carried") == true or not _box_path(body, body.global_transform, lift, true):
			_opening_skips[index] = true
			continue
		_suspend(body)


func _lift_positions(progress: float) -> void:
	for index in range(opening_index, 3):
		if _opening_skips.has(index):
			continue
		var body := furniture[index]
		var start: Transform3D = airborne[body]
		var next := start.interpolate_with(Transform3D(host.wada.global_basis,
			host.wada.to_global(OPENING[index][0])), progress)
		if _box_path(body, body.global_transform, next, true):
			body.global_transform = next
		else:
			_opening_skips[index] = true
			_queue_settle(body)


func _opening_warning() -> void:
	if opening_index >= 3:
		_show_opening_line()
		return
	if _opening_skips.has(opening_index):
		_finish_opening_throw()
		return
	var body := furniture[opening_index]
	var spec: Array = OPENING[opening_index]
	var info := _flight_info(body, body.global_transform,
		Transform3D(host.wada.global_basis, host.wada.to_global(spec[1])), spec[3], spec[4])
	if not _flight_clear(info) or not _furniture_escape(info):
		_queue_settle(body)
		_finish_opening_throw()
		return
	_warn(Attack.FURNITURE, info, spec[2])


func _finish_opening_throw() -> void:
	opening_index += 1
	if opening_index < 3:
		_set_stage(Stage.OPEN_GAP, 1.5)
	else:
		_show_opening_line()


func _show_opening_line() -> void:
	_set_stage(Stage.SPEECH, 4.0)
	var subtitle = host.safe.subtitle
	if subtitle.text != OPENING_LINE:
		subtitle.show_line(OPENING_LINE)
		subtitle.get_node("Timer").start(4.0)


func _warn(kind: Attack, info: Dictionary, seconds: float) -> void:
	attack = kind
	attack_data = info
	spent_throw = false
	_set_stage(Stage.WARNING, seconds)
	_show_cue()
	if kind != Attack.FURNITURE:
		_place_actor(info.origin)
	cue_sound.global_position = info.origin + Vector3.UP
	cue_sound.stream = sounds[kind - 1]
	cue_sound.play()
	_speaker_guard = maxf(_speaker_guard, 0.60)


func _resolve_warning() -> void:
	_hide_cue()
	match attack:
		Attack.FURNITURE:
			if not spent_throw and _flight_clear(attack_data) and _furniture_escape(attack_data):
				_set_stage(Stage.FLIGHT, attack_data.flight)
			else:
				_finish_attack(false)
		Attack.STRIKE:
			if _disc_can_clear(attack_data.center, 1.55, 2.0, 1.5) \
					and _on_mark(attack_data.center, 1.10) and _line_clear(attack_data.origin, player.global_position):
				_damage(15.0)
			_finish_attack()
		Attack.SCREAM:
			if _disc_can_clear(attack_data.origin, 3.20, 4.4, 2.0) \
					and _on_mark(attack_data.origin, 2.75) and _line_clear(attack_data.origin, player.global_position):
				state.change_meter(&"fear", 15.0)
				prayer.interruption = 0.80
			_finish_attack()
		Attack.PULL:
			if _pull_escape(attack_data.origin):
				attack_data.initial_range = _distance(player.global_position, attack_data.origin)
				_set_stage(Stage.PULL, 1.60)
				_apply_pull()
			else:
				_finish_attack()


func _finish_attack(resolved := true) -> void:
	if stage in [Stage.DEFEAT, Stage.LOST_PENDING]:
		return
	var kind := attack
	if kind == Attack.FURNITURE and attack_data.has("body"):
		_queue_settle(attack_data.body)
	if kind == Attack.PULL and stage == Stage.PULL and resolved \
			and _distance(player.global_position, attack_data.origin) < float(attack_data.initial_range) + 1.20:
		_damage(10.0)
	if stage in [Stage.DEFEAT, Stage.LOST_PENDING]:
		return
	_clear_hit()
	if not opening_done:
		_finish_opening_throw()
		return
	if resolved:
		previous_attack = kind
	if vibhuti_left <= 0.0:
		physical_used = not resolved
	var base := 2.5 if kind == Attack.SCREAM else 3.0
	_set_stage(Stage.RECOVERY, base * RECOVERY_SCALE[phase])


func _clear_hit() -> void:
	player.haveli_pull_velocity = Vector3.ZERO
	attack = Attack.NONE
	attack_data = {}
	spent_throw = false
	_hide_cue()


func _cancel_attack() -> void:
	for body in airborne.keys():
		_queue_settle(body)
	_clear_hit()
	cue_sound.stop()


func _retreat() -> void:
	outside = true
	resume_grace = 0.0
	if mic.enabled():
		mic.stop("Microphone stopped outside the Central Hall. Hold R or enable it again on return.")
		_update_mic_status()
	var skip_opening_throw := not opening_done and stage in [Stage.WARNING, Stage.FLIGHT]
	_cancel_attack()
	if skip_opening_throw:
		_finish_opening_throw()
	elif opening_done:
		_set_stage(Stage.IDLE, maxf(left, 2.0))
	physical_used = true
	releases.clear()
	pending_vibhuti = false


func _select_attack() -> void:
	var choices := [Attack.FURNITURE, Attack.STRIKE] if phase == 0 else \
		[Attack.FURNITURE, Attack.STRIKE, Attack.SCREAM, Attack.PULL]
	for offset in choices.size():
		var index := (attack_cursor + offset) % choices.size()
		var kind: Attack = choices[index]
		if kind == previous_attack:
			continue
		var proposal := _candidate(kind)
		if not proposal.is_empty():
			attack_cursor = (index + 1) % choices.size()
			if kind == Attack.FURNITURE:
				_suspend(proposal.body)
			_warn(kind, proposal, [0.0, 2.0, 1.5, 2.0, 2.5][kind])
			return
	_set_stage(Stage.IDLE, 0.5)


func _candidate(kind: Attack) -> Dictionary:
	var target: Vector3 = player.global_position
	var floor := host.wada.to_global(Vector3.ZERO) as Vector3
	target.y = floor.y
	match kind:
		Attack.FURNITURE:
			return _recurring_flight(target)
		Attack.STRIKE:
			if _distance(actor.global_position, target) > 6.5 or not _disc_can_clear(target, 1.55, 2.0, 1.5):
				return {}
			for index in 16:
				var origin := target + _bearing(index) * 2.20
				if _actor_clear(origin) and _line_clear(origin, target):
					return {"origin": origin, "center": target}
		Attack.SCREAM:
			var origin: Vector3 = host.wada.to_global(CENTER)
			if _actor_clear(origin) and _line_clear(origin, target) \
					and _on_mark(origin, 2.75) and _disc_can_clear(origin, 3.20, 4.4, 2.0):
				return {"origin": origin}
		Attack.PULL:
			for local: Vector3 in PULL_ORIGINS:
				var origin: Vector3 = host.wada.to_global(local)
				if _actor_clear(origin) and _pull_escape(origin):
					return {"origin": origin}
	return {}


func _recurring_flight(target: Vector3) -> Dictionary:
	for offset in 3:
		var index := (furniture_cursor + offset) % 3
		var body := furniture[index]
		if not _settled(body) or body in settling or body.get("is_carried") == true:
			continue
		var start := body.global_transform
		var distance := _distance(start.origin, target)
		if distance < 3.0 or distance > 8.4 or not _inside(start.origin, 1.15):
			continue
		var lift := start
		lift.origin.y = host.wada.global_position.y + OPENING[index][0].y
		if not _lift_path(body, start, lift):
			continue
		var direction := _horizontal(target - start.origin).normalized()
		for beyond in [0.65, 0.35, 0.0]:
			var landing := start
			landing.origin = target + direction * beyond
			landing.origin.y = host.wada.global_position.y + _half_extent(body, start.basis, Vector3.UP) + 0.025
			if not _in_plan(landing.origin, 0.40):
				continue
			var info := _flight_info(body, lift, landing, OPENING[index][3], OPENING[index][4])
			if _flight_clear(info) and _furniture_escape(info):
				furniture_cursor = (index + 1) % 3
				return info
	return {}


func _flight_info(body: RigidBody3D, lift: Transform3D, landing: Transform3D, damage: float, flight: float) -> Dictionary:
	var axis := _horizontal(landing.origin - lift.origin).normalized()
	var normal := axis.cross(Vector3.UP)
	return {"body": body, "start": lift, "end": landing, "damage": damage, "flight": flight,
		"origin": lift.origin, "normal": normal, "width": _half_extent(body, lift.basis, normal)}


func _flight_pose(info: Dictionary, progress: float) -> Transform3D:
	var at: Transform3D = info.start.interpolate_with(info.end, progress)
	at.origin.y += 0.60 * progress * (1.0 - progress)
	return at


func _flight_clear(info: Dictionary) -> bool:
	var body: RigidBody3D = info.body
	var previous: Transform3D = info.start
	for index in range(1, 17):
		var next := _flight_pose(info, float(index) / 16.0)
		if not _box_path(body, previous, next, false):
			return false
		previous = next
	return true


func _lift_recurring(progress: float) -> void:
	if spent_throw:
		return
	var body: RigidBody3D = attack_data.body
	var next: Transform3D = airborne[body].interpolate_with(attack_data.start, progress)
	if _lift_path(body, body.global_transform, next):
		body.global_transform = next
	else:
		spent_throw = true
		_queue_settle(body)
		_hide_cue()


func _fly(progress: float) -> void:
	if spent_throw:
		return
	var body: RigidBody3D = attack_data.body
	var previous := body.global_transform
	var next := _flight_pose(attack_data, progress)
	if not _box_path(body, previous, next, false):
		spent_throw = true
		left = 0.0
		return
	if not spent_throw and not attack_data.get("hit", false) and _prop_hits_player(body, previous, next):
		if not _furniture_escape(attack_data):
			spent_throw = true
			left = 0.0
			return
		attack_data.hit = true
		_damage(attack_data.damage)
		if stage == Stage.DEFEAT:
			return
	body.global_transform = next


func _prop_hits_player(body: RigidBody3D, start: Transform3D, end: Transform3D) -> bool:
	# Geometry is swept first. The player is the only damageable body in this sweep.
	var query := _box_query(body, start, false)
	var space := get_world_3d().direct_space_state
	for hit in space.intersect_shape(query, 8):
		if hit.collider == player:
			return true
	query.motion = end.origin - start.origin
	var fractions := space.cast_motion(query)
	if fractions[0] >= 1.0:
		query.motion = Vector3.ZERO
		query.transform = end
		return space.intersect_shape(query, 8).any(func(hit): return hit.collider == player)
	query.transform.origin = start.origin.lerp(end.origin, minf(1.0, fractions[1] + 0.005))
	query.motion = Vector3.ZERO
	return space.intersect_shape(query, 8).any(func(hit): return hit.collider == player)


func _apply_pull() -> void:
	var direction := _horizontal(player.global_position - attack_data.origin)
	if direction.length() >= float(attack_data.initial_range) + 1.20:
		_finish_attack()
		return
	if not _line_clear(attack_data.origin, player.global_position) or not _pull_route(direction):
		_finish_attack(false)
		return
	# Stop short of the origin. Standing still remains a failed escape.
	var speed := minf(PULL_SPEED, maxf(0.0, (direction.length() - 0.55) * Engine.physics_ticks_per_second))
	player.haveli_pull_velocity = -direction.normalized() * speed


func _pull_escape(origin: Vector3) -> bool:
	var relative := _horizontal(player.global_position - origin)
	return relative.length() >= 0.75 and relative.length() <= 4.0 \
		and _line_clear(origin, player.global_position) and _pull_route(relative)


func _pull_route(relative: Vector3) -> bool:
	return not player.crouched and relative.length() > 0.10 \
		and _walk_clear(player.global_position, player.global_position + relative.normalized() * 1.30)


func _disc_can_clear(center: Vector3, radius: float, budget: float, seconds: float) -> bool:
	var current: Vector3 = player.global_position
	if _distance(current, center) > radius:
		return true
	var walk_speed: float = player.CROUCH_SPEED if player.crouched else player.walk_speed
	var travel := minf(budget, walk_speed * (seconds - 0.45))
	for slice in [1.0, 0.85, 0.70, 0.55, 0.40]:
		for index in 16:
			var end := current + _bearing(index) * travel * float(slice)
			if _distance(end, center) > radius and _walk_clear(current, end):
				return true
	return false


func _furniture_escape(info: Dictionary) -> bool:
	var point: Vector3 = _horizontal(player.global_position - info.start.origin)
	var axis: Vector3 = _horizontal(info.end.origin - info.start.origin)
	var projection := point.dot(axis.normalized())
	var margin := player.standing_shape.radius + 0.10
	if projection < -margin or projection > axis.length() + margin:
		return true
	var normal: Vector3 = info.normal
	var offset := point.dot(normal)
	var danger: float = info.width + margin
	if absf(offset) >= danger:
		return true
	for side in [-1.0, 1.0]:
		var shift := float(side) * (danger + 0.05) - offset
		if absf(shift) <= 1.50 and _walk_clear(player.global_position, player.global_position + shift * normal):
			return true
	return false


func _walk_clear(from: Vector3, to: Vector3) -> bool:
	var floor: float = host.wada.global_position.y
	if not _in_plan(to, 0.38):
		return false
	from.y = floor
	to.y = floor
	if not _floor_clear(to):
		return false
	var query := Clearance.query_for(player, player.capsule.shape)
	var offset := Vector3.UP * (player.capsule.position.y + 0.025)
	return Clearance.sweep(get_world_3d().direct_space_state, query,
		PackedVector3Array([from + offset, to + offset])).clear


func _floor_clear(point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.11,
		point + Vector3.DOWN * 0.12, 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and absf(hit.position.y - point.y) <= 0.035 and hit.normal.y > 0.97


func _actor_clear(feet: Vector3) -> bool:
	if not _in_plan(feet, 0.45) or not _floor_clear(feet) or _distance(feet, player.global_position) < 0.91:
		return false
	var query := Clearance.query_for(player, actor_target.get_child(0).shape)
	query.transform.origin = feet + Vector3.UP * 1.06
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _line_clear(from: Vector3, to: Vector3) -> bool:
	var floor: float = host.wada.global_position.y
	from.y = floor + 1.0
	to.y = floor + 1.0
	if from.distance_squared_to(to) < 0.0001:
		return true
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		from, to, 1, [player.get_rid()])).is_empty()


func _place_actor(at: Vector3) -> void:
	actor.global_position = at
	actor_target.global_position = at
	var target: Vector3 = player.global_position
	target.y = at.y
	if at.distance_squared_to(target) > 0.01:
		actor.look_at(target)


func _on_mark(center: Vector3, radius: float) -> bool:
	return _inside(player.global_position) and _distance(player.global_position, center) <= radius + player.standing_shape.radius


func _inside(at: Vector3, elevation := 0.78) -> bool:
	return _in_plan(at) and absf(at.y - host.wada.global_position.y) <= elevation


func _in_plan(at: Vector3, inset := 0.0) -> bool:
	var local: Vector3 = host.wada.to_local(at)
	return local.x >= HALL_MIN.x + inset and local.x <= HALL_MAX.x - inset \
		and local.z >= HALL_MIN.y + inset and local.z <= HALL_MAX.y - inset


func _bearing(index: int) -> Vector3:
	var angle := index * TAU / 16.0
	return host.wada.global_basis * Vector3(cos(angle), 0.0, sin(angle))


func _horizontal(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)


func _distance(a: Vector3, b: Vector3) -> float:
	return _horizontal(a - b).length()


func _box_query(body: RigidBody3D, pose: Transform3D, ignore_player: bool) -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body.get_node("Collision").shape
	query.collision_mask = 1
	query.exclude = [body.get_rid(), player.get_rid()] if ignore_player else [body.get_rid()]
	query.transform = pose
	return query


func _box_path(body: RigidBody3D, start: Transform3D, end: Transform3D, check_player: bool) -> bool:
	return Clearance.sweep(get_world_3d().direct_space_state, _box_query(body, end, not check_player),
		PackedVector3Array([start.origin, end.origin])).clear


func _lift_path(body: RigidBody3D, start: Transform3D, end: Transform3D) -> bool:
	# Settled rigid bodies can have a few millimeters of contact at the floor.
	# Sweep from just above that support while still checking the full lift volume.
	var adjusted := start
	var floor: float = host.wada.global_position.y
	var bottom := start.origin.y - _half_extent(body, start.basis, Vector3.UP)
	if absf(bottom - floor) < 0.035:
		adjusted.origin.y += 0.015
		if end.origin.y < adjusted.origin.y:
			end.origin.y = adjusted.origin.y
	return _box_path(body, adjusted, end, true)


func _half_extent(body: RigidBody3D, basis: Basis, direction: Vector3) -> float:
	var size: Vector3 = body.get_node("Collision").shape.size
	return 0.5 * (absf(basis.x.dot(direction)) * size.x + absf(basis.y.dot(direction)) * size.y
		+ absf(basis.z.dot(direction)) * size.z)


func _suspend(body: RigidBody3D) -> void:
	airborne[body] = body.global_transform
	body.freeze = true
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.collision_layer = 0
	body.collision_mask = 0
	if body is Carryable:
		body.set_meta(&"carry_enabled", false)


func _queue_settle(body: RigidBody3D) -> void:
	if body in airborne and body not in settling:
		settling.append(body)


func _lower_props(delta: float) -> void:
	for index in range(settling.size() - 1, -1, -1):
		var body := settling[index]
		var from := body.global_transform
		var query := _box_query(body, from, false)
		var space := get_world_3d().direct_space_state
		var hits := space.intersect_shape(query, 12)
		if not hits.is_empty():
			var floor: float = host.wada.global_position.y
			var feet := Vector3(from.origin.x, floor, from.origin.z)
			var bottom := from.origin.y - _half_extent(body, from.basis, Vector3.UP)
			var contact := space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.11,
				feet + Vector3.DOWN * 0.12, 1, [body.get_rid(), player.get_rid()]))
			if absf(bottom - floor) < 0.018 and not contact.is_empty() and contact.normal.y > 0.97 \
					and hits.all(func(hit): return hit.rid == contact.rid):
				_restore_prop_collision(body, false)
				settling.remove_at(index)
			continue
		if settle_lateral.has(body):
			var lateral := from
			lateral.origin = from.origin.move_toward(settle_lateral[body], delta * 1.8)
			if _box_path(body, from, lateral, true):
				body.global_transform = lateral
				if lateral.origin.is_equal_approx(settle_lateral[body]):
					settle_lateral.erase(body)
				continue
			settle_lateral.erase(body)
		query.motion = Vector3.DOWN * 0.085
		var support := space.cast_motion(query)
		if support[0] < 1.0:
			query.exclude = [body.get_rid(), player.get_rid()]
			if space.cast_motion(query)[0] >= 1.0:
				_find_settle_side(body, from)
				continue
			_restore_prop_collision(body, false)
			settling.remove_at(index)
			continue
		var next := from.translated(Vector3.DOWN * minf(delta * 2.4, 0.075))
		if _box_path(body, from, next, true):
			body.global_transform = next
		else:
			_find_settle_side(body, from)


func _find_settle_side(body: RigidBody3D, from: Transform3D) -> void:
	var floor: float = host.wada.global_position.y
	for separation in [0.45, 0.75, 1.10]:
		for index in 16:
			var side := from.translated(_bearing(index) * separation)
			if not _in_plan(side.origin, 0.55) or not _box_path(body, from, side, true):
				continue
			var end := side
			end.origin.y = floor + _half_extent(body, side.basis, Vector3.UP) + 0.025
			var feet := Vector3(end.origin.x, floor, end.origin.z)
			if end.origin.y < side.origin.y and _floor_clear(feet) and _box_path(body, side, end, true):
				settle_lateral[body] = side.origin
				return


func _restore_prop_collision(body: RigidBody3D, frozen: bool) -> void:
	airborne.erase(body)
	settle_lateral.erase(body)
	if body == furniture[2]:
		body.get_node("Collision").disabled = not frozen
		for child in body.get_children():
			if child is CollisionShape3D and child.name.begins_with("RestCollision"):
				child.disabled = frozen
	body.collision_layer = 1
	body.collision_mask = 1
	body.freeze = frozen
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.sleeping = frozen
	if body is Carryable:
		body.set_meta(&"carry_enabled", not frozen)


func _settled(body: RigidBody3D) -> bool:
	return body not in airborne and (body.freeze or body.sleeping or
		(body.linear_velocity.length_squared() < 0.0016 and body.angular_velocity.length_squared() < 0.0016))


func _meter_changed(meter: StringName, value: float) -> void:
	if meter != &"health":
		return
	if value < last_health and stage not in [Stage.DORMANT, Stage.HANDOFF, Stage.DEFEAT, Stage.LOST_PENDING]:
		prayer.elapsed = 0.0
	last_health = value


func _damage(amount: float) -> void:
	if _inside(player.global_position) and not outside:
		state.apply_damage(amount, true)
		if state.meter_value(&"health") <= 0.0:
			handle_defeat()


func _primary(action: StringName) -> bool:
	if action == &"punch" and not outside and opening_done and stage not in [Stage.HANDOFF, Stage.DEFEAT, Stage.LOST_PENDING]:
		if _aim(1.40):
			_physical_counter(1.0)
		return true
	return _primary_before.is_valid() and _primary_before.call(action)


func queue_item(key: Key) -> bool:
	if stage in [Stage.DORMANT, Stage.HANDOFF]:
		return false
	if key == KEY_V:
		if stage not in [Stage.DEFEAT, Stage.LOST_PENDING] and not is_instance_valid(interaction.carried_prop):
			state.apply_vibhuti()
		return true
	if key == KEY_B:
		pending_vibhuti = stage not in [Stage.DEFEAT, Stage.LOST_PENDING]
		return true
	return false


func _use_vibhuti() -> void:
	if not pending_vibhuti:
		return
	pending_vibhuti = false
	if not opening_done or outside or is_instance_valid(interaction.carried_prop):
		return
	if not state.consume_item(State.VIBHUTI) or vibhuti_cooldown > 0.0 or not _aim(10.0):
		return
	vibhuti_left = 3.0
	vibhuti_cooldown = 12.0
	stagger_left = 0.0
	physical_used = false
	if stage == Stage.WARNING:
		_finish_attack(false)
		physical_used = false


func _aim(distance: float) -> bool:
	var camera: Camera3D = player.camera
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position,
		camera.global_position - camera.global_basis.z * distance, 1 | ACTOR_LAYER, [player.get_rid()])
	ray.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == actor_target


func _physical_counter(seconds: float) -> bool:
	if physical_used or (stage != Stage.RECOVERY and vibhuti_left <= 0.0):
		return false
	physical_used = true
	stagger_left = minf(seconds, vibhuti_left) if vibhuti_left > 0.0 else seconds
	if stage == Stage.RECOVERY and vibhuti_left <= 0.0:
		left = maxf(left, stagger_left)
	return true


func _player_released(body: Carryable, speed: Vector3) -> void:
	releases.erase(body)
	if not opening_done or outside or stage in [Stage.DORMANT, Stage.HANDOFF, Stage.DEFEAT, Stage.LOST_PENDING] \
			or speed.length() < 2.0:
		return
	var heavy := body == furniture[0] or body == furniture[2]
	if not heavy and body != branch:
		return
	releases[body] = {"left": 1.50, "pose": body.global_transform, "speed": speed.length(), "stagger": 2.0 if heavy else 1.0}


func _update_releases(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	for body in releases.keys():
		if not is_instance_valid(body) or body.is_carried:
			releases.erase(body)
			continue
		var token: Dictionary = releases[body]
		token.left -= delta
		if token.left <= 0.0:
			releases.erase(body)
			continue
		var old: Transform3D = token.pose
		var pose: Transform3D = body.global_transform
		var step := pose.origin - old.origin
		var query := _box_query(body, old, true)
		query.motion = step
		var solid := space.cast_motion(query)[0]
		query.transform = pose
		query.motion = Vector3.ZERO
		if not space.intersect_shape(query, 1).is_empty():
			solid = minf(solid, 0.999)
		query.collision_mask = ACTOR_LAYER
		query.collide_with_areas = true
		query.collide_with_bodies = false
		var actual_overlap := not space.intersect_shape(query, 1).is_empty()
		query.transform = old
		query.motion = step
		var actor_fraction := space.cast_motion(query)[0]
		if (actual_overlap or actor_fraction < 1.0) and actor_fraction <= solid and token.speed >= 2.0:
			_physical_counter(token.stagger)
			releases.erase(body)
			continue
		if solid < 1.0:
			releases.erase(body)
			continue
		token.pose = pose
		token.speed = body.linear_velocity.length()


func _collect_water(_bottle: Area3D, _interactor: Node, index: int) -> void:
	if stage in [Stage.DORMANT, Stage.DEFEAT, Stage.LOST_PENDING, Stage.HANDOFF] or bottle_taken[index]:
		return
	if state.grant_item(State.WATER, 1, WATER_IDS[index]):
		bottle_taken[index] = true
		_sync_bottles()


func _sync_bottles() -> void:
	for index in bottles.size():
		bottles[index].visible = not bottle_taken[index]
		bottles[index].set_available(stage != Stage.DORMANT and not bottle_taken[index])


func _try_boundary() -> void:
	if pending_save == &"" and prayer.completed < Prayer.STOP_AT:
		return
	if stage not in [Stage.IDLE, Stage.RECOVERY] or attack != Attack.NONE or not airborne.is_empty():
		return
	if prayer.completed == Prayer.STOP_AT:
		_finish_boss()
		return
	if not player.is_on_floor() or not _walk_clear(player.global_position, player.global_position):
		return
	for body in furniture:
		if body.get("is_carried") != true and not _settled(body):
			return
	if is_instance_valid(branch) and not branch.is_carried and _inside(branch.global_position, 1.5) and not _settled(branch):
		return
	var before := phase
	phase = 1 if pending_save == CP.CP10 else 2
	var store: CP = host.safe.jungle.checkpoint
	var previous_left := left
	left = INTERVALS[phase]
	if not store.activate(pending_save):
		phase = before
		left = previous_left
		return
	pending_save = &""
	physical_used = true
	_set_stage(Stage.IDLE, INTERVALS[phase])


func _finish_boss() -> void:
	if stage == Stage.HANDOFF:
		return
	_cancel_attack()
	releases.clear()
	mic.stop()
	hud.get_node("Microphone").hide()
	actor_target.collision_layer = 0
	_set_stage(Stage.HANDOFF, 0.0)
	host.safe.jungle.opening.objective.text = "Hanuman Chalisa · Final confrontation pending"
	final_payload = {"completed_chaupais": 36, "next_chaupai_index": 36, "verse_time": 0.0,
		"completed_dohas": 2, "attack_active": false, "run": state.snapshot(), "boss": capture()}
	final_confrontation_pending.emit(final_payload.duplicate(true))


func handle_defeat() -> bool:
	if stage in [Stage.DORMANT, Stage.HANDOFF]:
		return false
	if stage in [Stage.DEFEAT, Stage.LOST_PENDING]:
		return true
	if not _inside(player.global_position):
		return false
	_cancel_attack()
	releases.clear()
	pending_vibhuti = false
	mic.stop()
	hud.get_node("Microphone").hide()
	hud.get_node("Prayer").hide()
	hud.get_node("Defeat").show()
	hud.get_node("Defeat/Center/Rows/GiveUp").show()
	hud.get_node("Defeat/Center/Rows/Message").text = "Rutvik can no longer fight."
	hud.get_node("Defeat/Center/Rows/Retry").grab_focus()
	_set_stage(Stage.DEFEAT, 0.0)
	_menu_locked_player = true
	player.encounter_motion_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return true


func give_up() -> void:
	if stage != Stage.DEFEAT or lost_emitted:
		return
	lost_emitted = true
	_set_stage(Stage.LOST_PENDING, 0.0)
	hud.get_node("Defeat/Center/Rows/Message").text = "Development state · LOST ending pending"
	hud.get_node("Defeat/Center/Rows/GiveUp").hide()
	hud.get_node("Defeat/Center/Rows/Retry").grab_focus()
	lost_ending_pending.emit()


func retry() -> void:
	if stage in [Stage.DEFEAT, Stage.LOST_PENDING]:
		host.safe.jungle.retry_jungle()


func capture() -> Dictionary:
	var poses: Array[Transform3D] = []
	var frozen: Array[bool] = []
	for body in furniture:
		poses.append(body.global_transform)
		frozen.append(body.freeze and body.get("is_carried") != true)
	return {"poses": poses, "frozen": frozen, "water": bottle_taken.duplicate(), "completed": prayer.completed,
		"phase": phase, "opening_done": opening_done, "opening_seconds": opening_seconds, "pose": actor.global_transform if is_instance_valid(actor) else Transform3D.IDENTITY,
		"has_actor": is_instance_valid(actor), "previous": previous_attack, "cursor": attack_cursor,
		"furniture_cursor": furniture_cursor, "cooldown": vibhuti_cooldown, "interval": left,
		"handoff": stage == Stage.HANDOFF}


func restore(saved: Dictionary) -> void:
	reset()
	if not saved.is_empty():
		prayer.restore(saved.completed)
		phase = saved.phase
		opening_done = saved.opening_done
		opening_index = 3 if opening_done else 0
		opening_seconds = saved.opening_seconds
		previous_attack = saved.previous
		attack_cursor = saved.cursor
		furniture_cursor = saved.furniture_cursor
		vibhuti_cooldown = saved.cooldown
		left = saved.interval if opening_done else 0.0
		bottle_taken = saved.water.duplicate()
	for index in furniture.size():
		var body := furniture[index]
		var frozen: bool = saved.get("frozen", [true, true, true])[index]
		body.global_transform = saved.get("poses", rest_poses)[index]
		_restore_prop_collision(body, frozen)
		body.reset_physics_interpolation()
	if not saved.is_empty() and saved.has_actor and is_instance_valid(host.confrontation.aftermath_actor):
		host.confrontation.aftermath_actor.global_transform = saved.pose
	if saved.get("handoff", false):
		actor = host.confrontation.aftermath_actor
		_set_stage(Stage.HANDOFF, 0.0)
	_sync_bottles()


func reset() -> void:
	_cancel_attack()
	mic.stop()
	actor_target.collision_layer = 0
	if interaction.encounter_primary == _primary:
		interaction.encounter_primary = _primary_before
	if host.safe.jungle.boss_defeat == handle_defeat:
		host.safe.jungle.boss_defeat = Callable()
	if _menu_locked_player:
		_menu_locked_player = false
		player.encounter_motion_locked = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.get_node("Defeat").hide()
	hud.get_node("Microphone").hide()
	hud.get_node("Prayer").hide()
	hud.get_node("Microphone/Rows/Enable").set_pressed_no_signal(false)
	_set_stage(Stage.DORMANT, 0.0)
	airborne.clear()
	settling.clear()
	settle_lateral.clear()
	releases.clear()
	prayer.restore(1)
	phase = 0
	opening_index = 0
	opening_done = false
	opening_seconds = 0.0
	pending_save = &""
	pending_vibhuti = false
	previous_attack = Attack.NONE
	attack_cursor = 0
	furniture_cursor = 0
	stagger_left = 0.0
	vibhuti_left = 0.0
	vibhuti_cooldown = 0.0
	resume_grace = 0.0
	outside = false
	physical_used = true
	_speaker_guard = 0.0
	bottle_taken = [false, false]
	final_payload.clear()
	final_mic_settings = false
	lost_emitted = false


func toggle_settings() -> bool:
	if stage in [Stage.DORMANT, Stage.DEFEAT, Stage.LOST_PENDING] or (stage == Stage.HANDOFF and not final_mic_settings):
		return false
	var panel: Control = hud.get_node("Microphone")
	panel.visible = not panel.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if panel.visible else Input.MOUSE_MODE_CAPTURED
	return true


func _toggle_microphone(enabled: bool) -> void:
	if enabled and stage not in [Stage.DORMANT, Stage.DEFEAT, Stage.LOST_PENDING] \
			and (stage != Stage.HANDOFF or final_mic_settings):
		if not mic.start():
			hud.get_node("Microphone/Rows/Enable").set_pressed_no_signal(false)
	else:
		mic.stop()
	_update_mic_status()


func _lose_focus() -> void:
	if mic.enabled():
		mic.stop("Microphone stopped on focus loss. Hold R or enable it again.")
		_update_mic_status()


func _update_mic_status() -> void:
	var toggle: CheckButton = hud.get_node("Microphone/Rows/Enable")
	if toggle.button_pressed and not mic.enabled():
		toggle.set_pressed_no_signal(false)
	hud.get_node("Microphone/Rows/Status").text = mic.status


func _update_hud() -> void:
	var panel: Control = hud.get_node("Prayer")
	panel.visible = opening_done and stage not in [Stage.DEFEAT, Stage.LOST_PENDING]
	if not panel.visible:
		return
	var text_node: Label = panel.get_node("Rows/Text")
	text_node.text = prayer.text()
	panel.get_node("Rows/Verse").value = prayer.elapsed
	panel.get_node("Rows/Overall").value = prayer.completed + prayer.elapsed / Prayer.VERSE_SECONDS
	var hint := "Hold R to recite   ·   Esc for microphone"
	if outside:
		hint = "Return to the Central Hall to continue the prayer"
	elif pending_save != &"":
		hint = "Checkpoint pending · Stand on clear ground"
	elif stage == Stage.HANDOFF:
		hint = "Final confrontation pending"
	elif prayer.interruption > 0.0:
		hint = "Prayer interrupted"
	elif mic.latched:
		hint = "Microphone · Hold R at any time"
	panel.get_node("Rows/Status").text = "%d / 40   ·   %s" % [prayer.completed, hint]


func _show_cue() -> void:
	var label: Label = hud.get_node("Cue")
	label.show()
	var floor: float = host.wada.global_position.y + 0.019
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(0.95, 0.29, 0.12, 0.53)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	if attack == Attack.FURNITURE:
		label.text = ["Chair", "Heavy table", "Bench"][furniture.find(attack_data.body)] + " incoming · Move sideways"
		_cue_prop = attack_data.body
		for child in _cue_prop.get_children():
			if child is MeshInstance3D:
				child.material_overlay = _cue_material
		var start: Vector3 = attack_data.start.origin
		var end: Vector3 = attack_data.end.origin
		start.y = floor
		end.y = floor
		var side: Vector3 = attack_data.normal * (float(attack_data.width) + 0.45)
		_quad(mesh, start - side, end - side, end + side, start + side)
	elif attack == Attack.PULL:
		label.text = "Telekinetic pull · Move away from Bhakshi"
		var from: Vector3 = attack_data.origin
		from.y = floor
		var outward := _horizontal(player.global_position - from).normalized()
		var side := outward.cross(Vector3.UP) * 0.31
		for index in range(1, 5):
			var base := from + outward * (0.55 + 0.47 * index)
			_triangle(mesh, base - side, base + outward * 0.44, base + side)
	else:
		var radius := 1.55 if attack == Attack.STRIKE else 3.20
		label.text = "Strike · Leave the marked circle" if attack == Attack.STRIKE else "Scream · Get outside the ring"
		var center: Vector3 = attack_data.get("center", attack_data.origin)
		center.y = floor
		for index in 32:
			var a := Vector3(cos(index * TAU / 32.0), 0, sin(index * TAU / 32.0))
			var b := Vector3(cos((index + 1) * TAU / 32.0), 0, sin((index + 1) * TAU / 32.0))
			_quad(mesh, center + a * (radius - 0.10), center + a * radius,
				center + b * radius, center + b * (radius - 0.10))
	mesh.surface_end()
	marker.mesh = mesh
	marker.global_transform = Transform3D.IDENTITY
	marker.show()


func _hide_cue() -> void:
	marker.hide()
	hud.get_node("Cue").hide()
	if is_instance_valid(_cue_prop):
		for child in _cue_prop.get_children():
			if child is MeshInstance3D:
				child.material_overlay = null
	_cue_prop = null


func _quad(mesh: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_triangle(mesh, a, b, c)
	_triangle(mesh, a, c, d)


func _triangle(mesh: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3) -> void:
	mesh.surface_add_vertex(a)
	mesh.surface_add_vertex(b)
	mesh.surface_add_vertex(c)


func _warning_sound(tone: float) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 11025
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	var samples := roundi(stream.mix_rate * 0.42)
	data.resize(samples * 2)
	for index in samples:
		var t := float(index) / samples
		var strength := sin(PI * t) * (0.6 + 0.4 * sin(t * PI * 8.0))
		var sample := sin(TAU * (tone * 0.42 * t + 21.0 * t * t)) * strength
		data.encode_s16(index * 2, roundi(12500.0 * sample))
	stream.data = data
	return stream
