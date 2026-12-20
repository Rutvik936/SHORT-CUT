extends Node3D

const Jungle := preload("res://scripts/chapters/jungle_entry.gd")
const Player := preload("res://scripts/player/first_person_controller.gd")
const State := preload("res://scripts/state/run_state.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")
const Carryable := preload("res://scripts/props/carryable_prop.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

enum Stage { WAITING, INTRO, CHASE, KNOCKDOWN, CONFRONTATION, RELEASED }
enum Attack { NONE, TELEPORT, SCREAM, ROCK, BRANCH, OVERHEAD, DIRECT, GRAB }
enum IntroMotion { APPROACH_BIKE, CONTACT, APPROACH_TRAIL, BACKSTEP }
enum Cue { TWIG, LAUGH, SCREAM, RECOIL, TELEPORT, ROCK, STRIKE, GRAB, IMPACT, RELEASE, CRANK, WHISPER, COUNT }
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
@onready var left_arm: Node3D = $Bhakshi/LeftArm
@onready var right_arm: Node3D = $Bhakshi/RightArm

var stage := Stage.WAITING
var escape_combat := false
var silent_hunt_active := false
var release_dialogue := RELEASE_LINE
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
var _intro_motion := IntroMotion.APPROACH_BIKE
var _contact_elapsed := 0.0
var _contact_shown := false
var _bike_contact := Vector3.ZERO
var _bike_approach := Vector3.ZERO
var _overhead_applied := false
var _previous_exit_x := 0.0
var _exit_pending := false
var last_cue := -1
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
var _direction_line: MeshInstance3D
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
	_direction_line = _mesh(Color(0.75, 0.34, 0.07), Vector3(0.08, 0.035, 1.0))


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
	var side := -1.0 if bike_position.x > 0 else 1.0
	_bike_contact = bike_position + Vector3.RIGHT * side * 1.25
	_bike_contact.y = 0
	var road_z := to_local(bike_position).z
	_bike_approach = _bike_contact + Vector3.BACK * (14.0 if road_z < -25.0 else -14.0)
	_place_ghost(_bike_approach)
	_face_ghost(_bike_contact)
	_line("Kahan gaya...? Yahin toh aaya tha...")
	_objective("Someone is approaching the motorcycle")


func _physics_process(delta: float) -> void:
	_feedback_left = maxf(0, _feedback_left - delta)
	if _feedback_left == 0.0:
		feedback.text = ""
	if silent_hunt_active:
		_tick_items(delta)
		return
	if stage in [Stage.WAITING, Stage.RELEASED] or _state().meter_value(&"health") <= _state().meter_bounds(&"health").x:
		return
	_elapsed += delta
	_tick_items(delta)
	match stage:
		Stage.INTRO: _update_intro(delta)
		Stage.CHASE: _update_chase(delta)
		Stage.KNOCKDOWN: _update_knockdown()
		Stage.CONFRONTATION: _update_confrontation(delta)


func _update_intro(delta: float) -> void:
	if _intro_beat == 0 and _intro_motion != IntroMotion.BACKSTEP:
		_stage_intro_walk(delta)
		return
	if _intro_beat == 0 and _elapsed >= 2.0 and (Input.is_action_pressed("move_back") or _elapsed >= 3.5):
		_intro_beat = 1
		_elapsed = 0
		_cue(Cue.TWIG)
		_line("Lag gaye lode...")
	if _intro_beat == 1 and _elapsed >= 1.4:
		_intro_beat = 2
		_elapsed = 0
		ghost.hide()
	if _intro_beat == 2 and _elapsed >= 0.45:
		_intro_beat = 3
		_elapsed = 0
		_teleport_scare(false)
		_apply_hit(Attack.TELEPORT)
		_line("Pakka mere peeche hai... main nahi mudunga.")
	if _intro_beat == 3 and _elapsed >= 2.1:
		stage = Stage.CHASE
		_pursuit_target = ghost.global_position
		_elapsed = 0
		_cooldown = 0.8
		_objective("Run down the new trail · Follow the pale stones")


func _stage_intro_walk(delta: float) -> void:
	match _intro_motion:
		IntroMotion.APPROACH_BIKE:
			if _walk_ghost(_bike_contact, delta):
				_intro_motion = IntroMotion.CONTACT
				_face_ghost(jungle.opening.bike.global_position)
		IntroMotion.CONTACT:
			_contact_elapsed += delta
			right_arm.rotation.x = lerpf(0.0, 1.45, clampf(_contact_elapsed / 0.36, 0.0, 1.0))
			if _contact_elapsed >= 0.36 and not _contact_shown:
				_contact_shown = true
				if sticker_recoil:
					_cue(Cue.RECOIL)
					_notice("The sticker repels her touch")
				else:
					_cue(Cue.RELEASE)
			if sticker_recoil and _contact_shown:
				var away := _flat_direction(jungle.opening.bike.global_position, _bike_contact)
				ghost.global_position = _bike_contact + away * minf((_contact_elapsed - 0.36) * 2.0, 0.85)
				ghost.rotation.x = -0.32 * (1.0 - clampf((_contact_elapsed - 0.36) / 0.76, 0, 1))
				right_arm.rotation.x = -0.7
			if _contact_elapsed >= 1.1:
				_intro_motion = IntroMotion.APPROACH_TRAIL
		IntroMotion.APPROACH_TRAIL:
			var mouth := jungle.trail_mouth.global_position
			var goal := Vector3(-3.2, 0, mouth.z)
			if _walk_ghost(goal, delta):
				_intro_motion = IntroMotion.BACKSTEP
				_elapsed = 0.0
				_face_ghost(_player().global_position)
				_set_reach(0)
				_objective("Back away quietly")


func _walk_ghost(goal: Vector3, delta: float) -> bool:
	_face_ghost(goal)
	ghost.global_position = ghost.global_position.move_toward(goal, 4.2 * delta)
	var swing := sin(_elapsed * 11.0) * 0.36
	left_arm.rotation.x = swing
	right_arm.rotation.x = -swing
	return ghost.global_position.distance_squared_to(goal) < 0.0025


func _face_ghost(target: Vector3) -> void:
	var direction := _flat_direction(ghost.global_position, target)
	ghost.rotation = Vector3(0, atan2(-direction.x, -direction.z), 0)


func _set_reach(amount: float) -> void:
	left_arm.rotation.x = amount
	right_arm.rotation.x = amount


func _teleport_scare(off_axis: bool) -> void:
	var behind := _player().camera.global_basis.z
	behind.y = 0
	var side := behind.cross(Vector3.UP).normalized()
	var offset := (behind.normalized() * 0.45 + side * 1.8) if off_axis else behind.normalized() * 2.0
	_place_ghost(_player().global_position + offset)
	_face_ghost(_player().global_position)
	_cue(Cue.TELEPORT)
	if off_axis:
		_notice("Bhakshi appears beside you")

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
		_player().global_position - _player().global_basis.z * 0.8 + Vector3.UP * 2.85)
	_branch.show()
	jungle.canister.pickup_enabled = false
	stage = Stage.KNOCKDOWN
	_elapsed = 0.0
	_overhead_applied = false
	_player().encounter_motion_locked = true
	_cancel_water()
	_objective("A branch falls from overhead")
	_cue(Cue.TWIG)


func _update_knockdown() -> void:
	var point := _branch.global_position
	point.y = lerpf(2.85, 0.11, pow(clampf(_elapsed / 0.28, 0.0, 1.0), 1.6))
	_branch.global_position = point
	if _elapsed >= 0.28 and not _overhead_applied:
		_overhead_applied = true
		_cue(Cue.IMPACT)
		_apply_hit(Attack.OVERHEAD)
		if jungle.canister.is_carried:
			_place_canister_near_player()
		_notice("The branch knocks Rutvik down")
	var down := smoothstep(0.28, 0.52, _elapsed)
	var rising := smoothstep(knockdown_time - 0.36, knockdown_time, _elapsed)
	_player().camera.position.y = lerpf(_camera_height, 0.63, down * (1.0 - rising))
	if _elapsed < knockdown_time:
		return
	_branch.hide()
	stage = Stage.CONFRONTATION
	_elapsed = 0
	_cooldown = 2.9
	_cycle = 0
	_previous_exit_x = to_local(_player().global_position).x
	_exit_pending = false
	_player().encounter_motion_locked = false
	_player().camera.position.y = _camera_height
	if vulnerable_left == 0:
		_place_ghost(_player().global_position - _player().global_basis.z * 3.0)
	_cue(Cue.LAUGH)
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
	var point := to_local(_player().global_position)
	if not first_escape_intercepted and _previous_exit_x <= -59.6 and point.x > -59.6 and point.z > -461.0 and point.z < -453.0:
		_exit_pending = true
	_previous_exit_x = point.x
	if _exit_pending and point.x > -60.5 and vulnerable_left == 0.0:
		_exit_pending = false
		first_escape_intercepted = true
		second_resistance = true
		_clear_attack()
		_cooldown = maxf(_cooldown, 4.0)
		var intercept := to_global(Vector3(maxf(-57.0, point.x + 1.8), 0, clampf(point.z, -460.1, -453.9)))
		_place_ghost(intercept)
		_face_ghost(_player().global_position)
		_set_reach(0.85)
		_cue(Cue.TELEPORT)
		_notice("She intercepts the trail exit")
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
		if attack in [Attack.ROCK, Attack.DIRECT, Attack.GRAB]:
			_show_directional_warning()
			var pulse := 1.0 + sin(_warning_left * 16.0) * 0.07
			_marker.scale = Vector3(pulse, 1, pulse)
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
	_attack_origin = _rock_start() if kind == Attack.ROCK else ghost.global_position
	_marker.global_position = Vector3(_target.x, 0.035, _target.z)
	_marker.show()
	match kind:
		Attack.BRANCH: warning.text = "Falling branch · Jump or go around"
		Attack.SCREAM: warning.text = "She draws breath · Keep moving"
		Attack.TELEPORT: warning.text = "The forest falls silent"
	if (stage == Stage.CONFRONTATION or escape_combat) and kind in [Attack.DIRECT, Attack.GRAB] and vulnerable_left == 0.0:
		var offset := _flat_direction(_target, ghost.global_position)
		_place_ghost(_target + offset * 2.1)
		_face_ghost(_target)
	if kind in [Attack.DIRECT, Attack.GRAB]:
		_attack_origin = ghost.global_position
		_set_reach(1.4 if kind == Attack.GRAB else 0.9)
	if kind in [Attack.ROCK, Attack.DIRECT, Attack.GRAB]:
		_show_directional_warning()
		_cue(Cue.ROCK if kind == Attack.ROCK else (Cue.GRAB if kind == Attack.GRAB else Cue.STRIKE))


func _rock_start() -> Vector3:
	var space := get_world_3d().direct_space_state
	for direction: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var point := _target + direction * 3.0
		if not jungle.terrain.contains_ground(point):
			continue
		var origin := point + Vector3.UP * 1.65
		var ray := PhysicsRayQueryParameters3D.create(origin, _target + Vector3.UP * 0.75, 1, [_player().get_rid()])
		if space.intersect_ray(ray).is_empty():
			return origin
	return _target + Vector3.UP * 2.6


func _show_directional_warning() -> void:
	var heading := _attack_origin - _target
	heading.y = 0.0
	var direction := "above"
	if heading.length() > 0.12:
		var forward := -_player().camera.global_basis.z
		forward.y = 0
		forward = forward.normalized()
		var along := heading.dot(forward)
		var across := heading.dot(forward.cross(Vector3.UP))
		if absf(across) > absf(along):
			direction = "right" if across > 0 else "left"
		else:
			direction = "ahead" if along > 0 else "behind"
		var floor_start := Vector3(_target.x, 0.045, _target.z)
		_direction_line.global_position = floor_start + heading * 0.5
		_direction_line.global_basis = Basis.looking_at(heading).scaled_local(Vector3(1, 1, heading.length()))
		_direction_line.show()
	var name_text := "Flying rock" if attack == Attack.ROCK else ("Incoming grab" if attack == Attack.GRAB else "Incoming strike")
	warning.text = "%s from %s · Step out of the mark" % [name_text, direction]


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
			if vulnerable_left == 0:
				_teleport_scare(true)
				if distance < 2.0:
					_apply_hit(kind)
		Attack.GRAB:
			if distance < 1.05 and _planar_distance(ghost.global_position, _player().global_position) < 3.25:
				grab_left = 0.85
				_player().encounter_motion_locked = true
				_cancel_water()
				_cue(Cue.GRAB)
				if vulnerable_left == 0:
					var toward := _flat_direction(_player().global_position, ghost.global_position)
					_place_ghost(_player().global_position + toward * 0.85)
					_face_ghost(_player().global_position)
				_set_reach(1.75)
				warning.text = "Grabbed · Tap Space to break free"
			else:
				_notice("Grab dodged")
		Attack.ROCK:
			if distance < 0.78 and _player().global_position.y - _target.y < 0.38:
				_cue(Cue.IMPACT)
				_notice("The rock hit you")
				_apply_hit(kind)
			else:
				_notice("Rock dodged")
		Attack.SCREAM:
			_cue(Cue.SCREAM)
			if distance < 2.1:
				_apply_hit(kind)
		Attack.DIRECT:
			if distance < 1.05 and _planar_distance(ghost.global_position, _player().global_position) < 3.25:
				_cue(Cue.IMPACT)
				_notice("The strike hit you")
				_apply_hit(kind)
			else:
				_notice("Strike dodged")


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
	warning.modulate.a = 0.75 + 0.25 * absf(sin(grab_left * 22.0))
	var escaped := Input.is_action_just_pressed("jump")
	if not escaped and grab_left > 0:
		return
	grab_left = 0
	_player().encounter_motion_locked = false
	warning.text = ""
	warning.modulate.a = 1.0
	_set_reach(0.0)
	if escaped:
		_cue(Cue.RELEASE)
		_notice("You broke free")
	else:
		_cue(Cue.IMPACT)
		_notice("You failed to break free")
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
	_line(release_dialogue)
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
	if (stage in [Stage.WAITING, Stage.RELEASED] and not escape_combat and not silent_hunt_active) or event.physical_keycode not in [KEY_U, KEY_V, KEY_B]:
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
	if stage in [Stage.WAITING, Stage.RELEASED] and not escape_combat and not silent_hunt_active:
		return false
	if jungle.canister.is_carried:
		_notice("Drop the petrol canister to punch")
		return true
	if water_left > 0 or _player().encounter_motion_locked:
		_notice("Finish your current action first")
		return true
	if action == &"throw_prop":
		return false
	if _aim_hits_ghost(jungle.opening.interaction.punch_distance + .25):
		var already_used := stagger_used
		_try_stagger()
		if stagger_used and not already_used:
			jungle.opening.interaction.play_punch_contact(_aim_contact, ghost, true)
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


var _aim_contact: Dictionary

func _aim_hits_ghost(distance: float) -> bool:
	if not ghost.visible or (stage not in [Stage.CHASE, Stage.CONFRONTATION] and not escape_combat and not silent_hunt_active):
		return false
	var camera := _player().camera
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position,
		camera.global_position - camera.global_basis.z * distance, 17, [_player().get_rid()])
	ray.collide_with_areas = true
	ray.hit_from_inside = true
	_aim_contact = get_world_3d().direct_space_state.intersect_ray(ray)
	return _aim_contact.get("collider") == hit_area


func _capture() -> Dictionary:
	return {"stage": stage, "sticker_recoil": sticker_recoil, "bike_touched": bike_touched,
		"intercepted": first_escape_intercepted, "second_resistance": second_resistance,
		"branch_pose": loose_branch.global_transform, "branch_held": loose_branch.is_carried}


func _restore(saved: Dictionary) -> void:
	silent_hunt_active = false
	escape_combat = false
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
	_intro_motion = IntroMotion.APPROACH_BIKE
	_contact_elapsed = 0
	_contact_shown = false
	_overhead_applied = false
	_exit_pending = false
	last_cue = -1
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
	_direction_line.hide()
	_marker.scale = Vector3.ONE
	warning.modulate.a = 1.0
	_set_reach(0)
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


func _cue(kind: Cue) -> void:
	last_cue = kind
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
	var length := 2600 if kind in [Cue.TWIG, Cue.IMPACT] else (8500 if kind in [Cue.LAUGH, Cue.SCREAM] else 4700)
	clip.resize(length * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 148
	for index in length:
		var time := float(index) / stream.mix_rate
		var value: float
		match kind:
			Cue.TWIG: value = rng.randf_range(-1, 1) * exp(-time * 22)
			Cue.LAUGH: value = sin(TAU * (171 * time - 30 * time * time)) * maxf(0, sin(TAU * time * 5))
			Cue.SCREAM:
				var phase := TAU * (225 * time + 160 * sin(time * 2.3) / 2.3)
				value = (sin(phase) * 0.6 + sin(phase * 2.03) * 0.25 + rng.randf_range(-0.1, 0.1)) * minf(time * 12, 1)
			Cue.RECOIL: value = (sin(TAU * (720 * time - 510 * time * time)) * 0.62 + rng.randf_range(-0.45, 0.45)) * exp(-time * 8)
			Cue.TELEPORT: value = (sin(TAU * (180 * time + 490 * time * time)) * 0.7 + rng.randf_range(-0.3, 0.3)) * exp(-time * 4)
			Cue.ROCK: value = sin(TAU * (1090 * time - 920 * time * time)) * sin(PI * float(index) / length) * 0.6
			Cue.STRIKE: value = sin(TAU * (140 * time + 770 * time * time)) * minf(1, time * 14) * 0.78
			Cue.GRAB: value = sin(TAU * 215 * time) * maxf(0, sin(TAU * time * 8)) * 0.7
			Cue.IMPACT: value = (sin(TAU * 68 * time) * 0.8 + rng.randf_range(-0.2, 0.2)) * exp(-time * 18)
			Cue.RELEASE: value = sin(TAU * (270 * time + 85 * time * time)) * exp(-time * 12) * 0.4
			Cue.CRANK: value = (sin(TAU * 51.0 * time) * 0.65 + rng.randf_range(-0.3, 0.3)) * maxf(0.0, sin(TAU * 17.0 * time))
			Cue.WHISPER: value = rng.randf_range(-0.34, 0.34) * sin(PI * float(index) / length)
			Cue.COUNT: value = sin(TAU * (185 * time - 65 * time * time)) * exp(-time * 6) * 0.5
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
