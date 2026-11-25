extends Node3D

const Jungle := preload("res://scripts/chapters/jungle_entry.gd")
const Player := preload("res://scripts/player/first_person_controller.gd")
const State := preload("res://scripts/state/run_state.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")
const Carryable := preload("res://scripts/props/carryable_prop.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

enum Stage { WAITING, INTRO, CHASE, KNOCKDOWN, CONFRONTATION, RELEASED }
enum Attack { NONE, TELEPORT, SCREAM, ROCK, BRANCH, OVERHEAD, DIRECT, GRAB }
const ATTACKS := {
	Attack.TELEPORT: Vector2(0, 15), Attack.SCREAM: Vector2(0, 10),
	Attack.ROCK: Vector2(10, 5), Attack.BRANCH: Vector2(15, 10),
	Attack.OVERHEAD: Vector2(15, 10), Attack.DIRECT: Vector2(30, 20),
	Attack.GRAB: Vector2(30, 20),
}
const RELEASE_LINE := "Tere ko itna jaldi nahi maarungi... ja bhaag teri bike tak. Main bhi dekhti hoon kahan tak bhagega."

signal escape_reached(payload: Dictionary)

@export var chase_warning := 1.25
@export var chase_spacing := 3.4
@export var attack_warning := 1.5
@export var attack_spacing := 6.0
@export var knockdown_time := 2.0
@export var confrontation_time := 34.0
@export var water_duration := 1.5
@export var stun_duration := 1.0
@export var vulnerability_duration := 4.0
@export var stagger_duration := 2.0

@onready var jungle: Jungle = get_parent().get_node("JungleEntry")
@onready var ghost: Node3D = $Bhakshi
@onready var hit_area: Area3D = $Bhakshi/HitArea
@onready var loose_branch: Carryable = $LooseBranch
@onready var warning: Label = $HUD/Warning
@onready var feedback: Label = $HUD/Feedback
@onready var sound: AudioStreamPlayer = $CueSound

var stage := Stage.WAITING
var sticker_recoil := false
var bike_touched := false
var first_escape_intercepted := false
var second_resistance := false
var attack := Attack.NONE
var water_left := 0.0
var stun_left := 0.0
var vulnerable_left := 0.0
var stagger_left := 0.0
var grab_left := 0.0
var stagger_used := false
var _elapsed := 0.0
var _intro_beat := 0
var _cooldown := 0.0
var _warning_left := 0.0
var _target := Vector3.ZERO
var _attack_origin := Vector3.ZERO
var _cycle := 0
var _branch_left := 0.0
var _branch_pose := Transform3D.IDENTITY
var _feedback_left := 0.0
var _marker: MeshInstance3D
var _hazard: MeshInstance3D
var _branch: MeshInstance3D
var _camera_height := 1.6
var _pending_items: Array[Key] = []
var _trail_samples: Array[Vector3] = []
var _sample_left := 0.0
var _pursuit_target := Vector3.ZERO
var _cue_clips: Dictionary[int, AudioStreamWAV] = {}


func _ready() -> void:
	jungle.terrain.extend_chase()
	jungle.checkpoint_prepared.connect(_register_checkpoint)
	jungle.confrontation_reached.connect(_begin)
	hit_area.body_entered.connect(_physical_hit)
	_marker = _mesh(Color(0.51, 0.20, 0.043), Vector3(1.7, 0.025, 1.7))
	_hazard = _mesh(Color(0.54, 0.48, 0.37), Vector3(0.25, 0.24, 0.28))
	_branch = _mesh(Color(0.38, 0.25, 0.14), Vector3(2.7, 0.20, 0.21))


func _exit_tree() -> void:
	if is_instance_valid(sound):
		sound.stop()


func _register_checkpoint(store: Checkpoints) -> void:
	store.register_participant(&"bhakshi", _capture, _restore)


func _begin(_payload: Dictionary) -> void:
	if stage != Stage.WAITING:
		return
	_camera_height = _player().camera.position.y
	stage = Stage.INTRO
	jungle.combat_item_input = _queue_item
	jungle.opening.interaction.encounter_primary = _primary
	jungle.opening.interaction.encounter_vehicle_blocked = true
	sticker_recoil = jungle.opening.bike.blocks_interference(Motorcycle.DIRECT_SUPERNATURAL)
	bike_touched = not sticker_recoil
	var bike_position := jungle.opening.bike.global_position
	var approach := _flat_direction(bike_position, _player().global_position)
	_place_ghost(bike_position + approach * (1.85 if sticker_recoil else 0.95))
	ghost.rotation.z = -0.13 if sticker_recoil else 0.09
	_line("Kahan gaya...? Yahin toh aaya tha...")
	_objective("Back away quietly")
	if sticker_recoil:
		_notice("She recoils from the motorcycle sticker")
	else:
		_notice("She reaches for the motorcycle")


func _physics_process(delta: float) -> void:
	if stage == Stage.WAITING or stage == Stage.RELEASED:
		return
	if _state().meter_value(&"health") <= _state().meter_bounds(&"health").x:
		return
	_elapsed += delta
	_tick_items(delta)
	_feedback_left = maxf(0, _feedback_left - delta)
	if _feedback_left == 0.0:
		feedback.text = ""
	match stage:
		Stage.INTRO: _update_intro(delta)
		Stage.CHASE: _update_chase(delta)
		Stage.KNOCKDOWN: _update_knockdown()
		Stage.CONFRONTATION: _update_confrontation(delta)


func _update_intro(delta: float) -> void:
	if _intro_beat == 0 and _elapsed > 0.55:
		var direction := _flat_direction(_player().global_position, jungle.opening.bike.global_position)
		var goal := _player().global_position + direction * 3.5
		ghost.global_position = ghost.global_position.move_toward(Vector3(goal.x, 0, goal.z), 4.2 * delta)
		ghost.rotation.z = move_toward(ghost.rotation.z, 0.0, 1.2 * delta)
	if _intro_beat == 0 and _elapsed >= 2.0 and (Input.is_action_pressed("move_back") or _elapsed >= 3.5):
		_intro_beat = 1
		_elapsed = 0
		_cue(0)
		_line("Lag gaye lode...")
	if _intro_beat == 1 and _elapsed >= 1.4:
		_intro_beat = 2
		_elapsed = 0
		ghost.hide()
	if _intro_beat == 2 and _elapsed >= 0.45:
		_intro_beat = 3
		_elapsed = 0
		_place_ghost(_player().global_position + _player().global_basis.z * 2.0)
		_apply_hit(Attack.TELEPORT)
		_line("Pakka mere peeche hai... main nahi mudunga.")
	if _intro_beat == 3 and _elapsed >= 2.1:
		stage = Stage.CHASE
		_pursuit_target = ghost.global_position
		_elapsed = 0
		_cooldown = 0.8
		_objective("Run down the new trail · Follow the pale stones")


func _update_chase(delta: float) -> void:
	var point := to_local(_player().global_position)
	if point.x < -61 and point.z > -469 and point.z < -450:
		_knock_down()
		return
	_follow_trail(delta)
	_update_branch(delta)
	if not _advance_attack(delta):
		return
	var sequence := [Attack.ROCK, Attack.BRANCH, Attack.SCREAM, Attack.ROCK, Attack.TELEPORT]
	var next: Attack = sequence[_cycle % sequence.size()]
	_cycle += 1
	_arm(next, chase_warning)
	_cooldown = chase_spacing


func _follow_trail(delta: float) -> void:
	_sample_left -= delta
	if _sample_left <= 0.0:
		var point := _player().global_position
		_trail_samples.append(Vector3(point.x, 0.0, point.z))
		if _trail_samples.size() > 8:
			_pursuit_target = _trail_samples.pop_front()
		_sample_left = 0.33
	if vulnerable_left > 0.0:
		return
	var offset := _planar_distance(_player().global_position, ghost.global_position)
	if offset > 2.2:
		ghost.global_position = ghost.global_position.move_toward(_pursuit_target, 4.7 * delta)


func _knock_down() -> void:
	_clear_attack()
	_branch_left = 0
	_branch.global_transform = Transform3D(Basis.IDENTITY,
		_player().global_position - _player().global_basis.z * 0.8 + Vector3.UP * 2.3)
	_branch.show()
	_apply_hit(Attack.OVERHEAD)
	if jungle.canister.is_carried:
		_place_canister_near_player()
	jungle.canister.pickup_enabled = false
	stage = Stage.KNOCKDOWN
	_elapsed = 0.0
	_player().encounter_motion_locked = true
	_player().camera.position.y = 0.63
	_cancel_water()
	_objective("An overhead branch knocks Rutvik down")
	_cue(0)


func _update_knockdown() -> void:
	var point := _branch.global_position
	point.y = lerpf(2.3, 0.11, clampf(_elapsed / 0.3, 0.0, 1.0))
	_branch.global_position = point
	if _elapsed < knockdown_time:
		return
	_branch.hide()
	stage = Stage.CONFRONTATION
	_elapsed = 0
	_cooldown = 2.9
	_cycle = 0
	_player().encounter_motion_locked = false
	_player().camera.position.y = _camera_height
	if vulnerable_left == 0:
		_place_ghost(_player().global_position - _player().global_basis.z * 3.0)
	_cue(1)
	_line("Jai Hanuman gyan gun sagar...")
	_objective("First resistance · Dodge the warnings")


func _update_confrontation(delta: float) -> void:
	if _elapsed >= 2.1 and _intro_beat == 3:
		_intro_beat = 4
		_line("CHUP!")
	elif _elapsed >= 4.2 and _intro_beat == 4:
		_intro_beat = 5
		_line("Jai Hanuman... gyan gun sagar...")
	if grab_left > 0.0:
		_update_grab(delta)
		return
	var at_exit := to_local(_player().global_position).x > -61.5
	if at_exit and not first_escape_intercepted and vulnerable_left == 0.0:
		first_escape_intercepted = true
		second_resistance = true
		_clear_attack()
		_cooldown = maxf(_cooldown, 4.0)
		_place_ghost(_player().global_position + Vector3.RIGHT * 2.0)
		_objective("She cut off the first escape · Keep resisting")
	if _elapsed >= 15.0 and not second_resistance:
		second_resistance = true
		_objective("Second resistance · Keep clear or try the trail exit")
	if _elapsed >= confrontation_time:
		_release_rutvik()
		return
	if not _advance_attack(delta):
		return
	var next := Attack.DIRECT if _cycle % 2 == 0 else Attack.GRAB
	_cycle += 1
	_arm(next, attack_warning)
	_cooldown = maxf(4.0, attack_spacing)


func _advance_attack(delta: float) -> bool:
	if attack != Attack.NONE:
		_warning_left -= delta
		if attack == Attack.ROCK and _warning_left < 0.30:
			_hazard.global_position = _attack_origin.lerp(_target + Vector3.UP * 0.75,
				clampf(1.0 - _warning_left / 0.30, 0.0, 1.0))
			_hazard.show()
		if _warning_left <= 0.0:
			_resolve_attack()
		return false
	_cooldown -= delta
	return _cooldown <= 0.0 and stun_left == 0.0 and stagger_left == 0.0


func _arm(kind: Attack, seconds: float) -> void:
	attack = kind
	_warning_left = seconds
	_target = _player().global_position
	if kind == Attack.BRANCH:
		var point := to_local(_target)
		var direction := Vector3.LEFT if point.z < -453 else Vector3.FORWARD
		var ahead := _target + direction * 5.0
		if jungle.terrain.contains_ground(ahead):
			_target = ahead
		_branch_pose = Transform3D(Basis.from_euler(Vector3(0, PI * 0.5 if direction == Vector3.LEFT else 0, 0)),
			Vector3(_target.x, 0.1, _target.z))
	_attack_origin = _target + Vector3.UP * 2.2 + Vector3.RIGHT * 2.0
	_marker.global_position = Vector3(_target.x, 0.035, _target.z)
	_marker.show()
	match kind:
		Attack.ROCK: warning.text = "Flying rock · Move off the marked spot"
		Attack.BRANCH: warning.text = "Falling branch · Jump or go around"
		Attack.SCREAM: warning.text = "She draws breath · Keep moving"
		Attack.TELEPORT: warning.text = "The forest falls silent"
		Attack.DIRECT: warning.text = "Incoming strike · Move off the marked spot"
		Attack.GRAB: warning.text = "Incoming grab · Dodge, or press Space if caught"
	if stage == Stage.CONFRONTATION and vulnerable_left == 0.0:
		var offset := _flat_direction(_target, ghost.global_position)
		_place_ghost(_target + offset * 2.1)
	if kind == Attack.ROCK:
		_cue(0)


func _resolve_attack() -> void:
	var kind := attack
	_clear_attack()
	var distance := _planar_distance(_target, _player().global_position)
	match kind:
		Attack.BRANCH:
			_branch.global_transform = _branch_pose
			_branch.show()
			_branch_left = 3.3
		Attack.TELEPORT:
			if distance < 2.0 and vulnerable_left == 0:
				_place_ghost(_player().global_position + _player().global_basis.z * 2.0)
				_apply_hit(kind)
		Attack.GRAB:
			if distance < 1.05 and _planar_distance(ghost.global_position, _player().global_position) < 3.25:
				grab_left = 0.85
				_player().encounter_motion_locked = true
				_cancel_water()
				warning.text = "Grabbed · Press Space now"
		Attack.ROCK:
			if distance < 0.78 and _player().global_position.y - _target.y < 0.38:
				_apply_hit(kind)
		Attack.SCREAM:
			_cue(2)
			if distance < 2.1:
				_apply_hit(kind)
		Attack.DIRECT:
			if distance < 1.05 and _planar_distance(ghost.global_position, _player().global_position) < 3.25:
				_apply_hit(kind)


func _update_branch(delta: float) -> void:
	if _branch_left <= 0:
		return
	_branch_left -= delta
	var point := _branch.to_local(_player().global_position)
	if absf(point.x) < 1.65 and absf(point.z) < 0.43 and point.y < 0.19:
		_apply_hit(Attack.BRANCH)
		_branch_left = 0
	if _branch_left <= 0:
		_branch.hide()


func _update_grab(delta: float) -> void:
	grab_left -= delta
	var escaped := Input.is_action_just_pressed("jump")
	if not escaped and grab_left > 0:
		return
	grab_left = 0
	_player().encounter_motion_locked = false
	warning.text = ""
	if escaped:
		_notice("You broke free")
	else:
		_apply_hit(Attack.GRAB)


func _apply_hit(kind: Attack) -> void:
	var values: Vector2 = ATTACKS[kind]
	var protected := _state().apply_damage(values.x, kind in [Attack.DIRECT, Attack.GRAB])
	_state().change_meter(&"fear", values.y)
	if protected:
		_notice("Taaviz absorbed the fatal hit")


func _release_rutvik() -> void:
	if _state().meter_value(&"health") <= _state().meter_bounds(&"health").x:
		return
	_clear_attack()
	_cancel_water()
	_branch.hide()
	ghost.hide()
	_place_canister_near_player()
	jungle.canister.pickup_enabled = true
	stage = Stage.RELEASED
	_reset_player_controls()
	_line(RELEASE_LINE)
	_objective("Bhakshi lets you go · CP2 saved · End of B08.3 prototype")
	if jungle.checkpoint.activate(Checkpoints.CP2):
		var payload := jungle._capture_world()
		payload.run = _state().snapshot()
		payload.encounter = _capture()
		escape_reached.emit(payload)


func _place_canister_near_player() -> void:
	var wanted := _player().global_position + Vector3(0.85, 0.0, -0.75)
	var safe := jungle.terrain.recovery_position(jungle.canister, jungle.canister.shape, wanted)
	if safe.is_finite():
		jungle.opening.interaction.drop_for_encounter(jungle.canister, safe)


func _queue_item(event: InputEventKey) -> bool:
	if stage in [Stage.WAITING, Stage.RELEASED] or event.physical_keycode not in [KEY_U, KEY_V, KEY_B]:
		return false
	_pending_items.append(event.physical_keycode)
	return true


func _tick_items(delta: float) -> void:
	stun_left = maxf(0, stun_left - delta)
	vulnerable_left = maxf(0, vulnerable_left - delta)
	stagger_left = maxf(0, stagger_left - delta)
	if water_left > 0 and is_instance_valid(jungle.opening.interaction.carried_prop):
		_cancel_water()
	if water_left > 0:
		water_left = maxf(0, water_left - delta)
		if water_left == 0:
			_player().encounter_sprint_blocked = false
			if _state().drink_water():
				_notice("Drank water")
	for key in _pending_items:
		_use_item(key)
	_pending_items.clear()


func _use_item(key: Key) -> void:
	if is_instance_valid(jungle.opening.interaction.carried_prop):
		_notice("Drop what you are holding to use that")
		return
	if _player().encounter_motion_locked or water_left > 0:
		_notice("Finish your current action first")
		return
	match key:
		KEY_U:
			if _state().quantity(State.WATER) > 0:
				water_left = water_duration
				_player().encounter_sprint_blocked = true
				_notice("Drinking · Walk while you finish")
			else:
				_notice("No water")
		KEY_V:
			if not _state().apply_vibhuti():
				_notice("No vibhuti")
		KEY_B:
			if not _state().consume_item(State.VIBHUTI):
				_notice("No vibhuti")
			elif _aim_hits_ghost(10.0):
				_vibhuti_hit()
			else:
				_notice("Vibhuti missed")


func _vibhuti_hit() -> void:
	if vulnerable_left > 0:
		_notice("Bhakshi is already vulnerable")
		return
	stun_left = stun_duration
	vulnerable_left = vulnerability_duration
	stagger_used = false
	_clear_attack()
	_notice("Bhakshi is briefly vulnerable")


func _primary(action: StringName) -> bool:
	if stage in [Stage.WAITING, Stage.RELEASED]:
		return false
	if jungle.canister.is_carried:
		_notice("Drop the petrol canister to punch")
		return true
	if water_left > 0 or _player().encounter_motion_locked:
		_notice("Finish your current action first")
		return true
	if action == &"throw_prop":
		return false
	if _aim_hits_ghost(1.65):
		_try_stagger()
	return true


func _physical_hit(body: Node3D) -> void:
	if body is Carryable and not body.is_carried and body.linear_velocity.length() >= 2.0 and ghost.visible:
		_try_stagger()


func _try_stagger() -> void:
	if vulnerable_left == 0.0:
		_notice("The strike passes through her")
	elif not stagger_used:
		stagger_used = true
		stagger_left = stagger_duration
		_clear_attack()
		_notice("Bhakshi staggers")


func _aim_hits_ghost(distance: float) -> bool:
	if not ghost.visible or stage not in [Stage.CHASE, Stage.CONFRONTATION]:
		return false
	var camera := _player().camera
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position,
		camera.global_position - camera.global_basis.z * distance, 17, [_player().get_rid()])
	ray.collide_with_areas = true
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == hit_area


func _capture() -> Dictionary:
	return {"stage": stage, "sticker_recoil": sticker_recoil, "bike_touched": bike_touched,
		"intercepted": first_escape_intercepted, "second_resistance": second_resistance,
		"branch_pose": loose_branch.global_transform, "branch_held": loose_branch.is_carried}


func _restore(saved: Dictionary) -> void:
	stage = saved.stage
	sticker_recoil = saved.sticker_recoil
	bike_touched = saved.bike_touched
	first_escape_intercepted = saved.intercepted
	second_resistance = saved.second_resistance
	loose_branch.global_transform = saved.branch_pose
	loose_branch.linear_velocity = Vector3.ZERO
	loose_branch.angular_velocity = Vector3.ZERO
	if saved.branch_held:
		jungle.opening.interaction.pick_up(loose_branch)
	_intro_beat = 0
	_elapsed = 0
	_cycle = 0
	grab_left = 0
	stun_left = 0
	vulnerable_left = 0
	stagger_left = 0
	stagger_used = false
	_branch_left = 0
	_branch.hide()
	_pending_items.clear()
	_trail_samples.clear()
	_sample_left = 0
	_feedback_left = 0
	feedback.text = ""
	sound.stop()
	ghost.hide()
	_clear_attack()
	_cancel_water()
	_reset_player_controls()
	if stage == Stage.RELEASED:
		_objective("Bhakshi lets you go · CP2 saved · End of B08.3 prototype")


func _clear_attack() -> void:
	attack = Attack.NONE
	_marker.hide()
	_hazard.hide()
	warning.text = ""


func _cancel_water() -> void:
	water_left = 0
	_player().encounter_sprint_blocked = false


func _reset_player_controls() -> void:
	_player().encounter_motion_locked = false
	_player().camera.position.y = _camera_height
	jungle.opening.interaction.encounter_vehicle_blocked = false


func _place_ghost(position: Vector3) -> void:
	ghost.global_position = Vector3(position.x, 0.0, position.z)
	ghost.rotation = Vector3.ZERO
	ghost.show()


func _mesh(color: Color, size: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.34
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.hide()
	return node


func _cue(kind: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _cue_clips.has(kind):
		sound.stream = _cue_clips[kind]
		sound.play()
		return
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 11025
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var clip := PackedByteArray()
	var length := 2600 if kind == 0 else 8500
	clip.resize(length * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 148
	for index in length:
		var time := float(index) / stream.mix_rate
		var value: float
		match kind:
			0: value = rng.randf_range(-1, 1) * exp(-time * 22)
			1: value = sin(TAU * (171 * time - 30 * time * time)) * maxf(0, sin(TAU * time * 5))
			2:
				var phase := TAU * (225 * time + 160 * sin(time * 2.3) / 2.3)
				value = (sin(phase) * 0.6 + sin(phase * 2.03) * 0.25 + rng.randf_range(-0.1, 0.1)) * minf(time * 12, 1)
		value *= 1.0 - float(index) / length
		clip.encode_s16(index * 2, roundi(value * 24000.0))
	stream.data = clip
	_cue_clips[kind] = stream
	sound.stream = stream
	sound.play()


func _notice(message: String) -> void:
	feedback.text = message
	_feedback_left = 2.2


func _line(line: String) -> void:
	jungle.opening.get_node("HUD/OptionalSubtitle").show_line(line)


func _objective(line: String) -> void:
	jungle.opening.objective.text = line


func _player() -> Player:
	return jungle.opening.player as Player


func _state() -> State:
	return jungle.opening.run_state


func _planar_distance(from: Vector3, to: Vector3) -> float:
	return Vector2(from.x, from.z).distance_to(Vector2(to.x, to.z))


func _flat_direction(from: Vector3, to: Vector3) -> Vector3:
	var offset := to - from
	offset.y = 0.0
	return offset.normalized() if not offset.is_zero_approx() else Vector3.RIGHT
