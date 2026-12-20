extends Node

const CarryableProp = preload("res://scripts/props/carryable_prop.gd")
const HidingSpot = preload("res://scripts/props/hiding_spot.gd")
const Motorcycle = preload("res://scripts/vehicles/motorcycle.gd")
const INTERACTION_ACTIONS := [&"interact", &"drop_prop", &"throw_prop", &"bike_engine"]
const INTERACTION_AREA_LAYER := 1 << 19

signal hiding_entered(spot: HidingSpot)
signal prop_released(prop: CarryableProp, release_velocity: Vector3)

@export_range(0.5, 8.0, 0.1) var interaction_distance: float = 2.5
## Only receivers with explicit punch HP support can take damage.
@export_range(0., 100., 1.) var punch_damage := 0.
@export_range(0.5, 3.0, 0.1) var punch_distance: float = 1.4
@export var carry_offset := Vector3(0.32, -0.34, -1.1)
@export_range(1.0, 20.0, 0.5) var throw_speed: float = 8.0

@onready var player: CharacterBody3D = get_parent()
@onready var camera: Camera3D = player.get_node("Camera3D")
@onready var hold = player.get_node_or_null("Rutvik/Hold")
@onready var player_collision: CollisionShape3D = player.get_node("Collision")
@onready var prompt: Label = $HUD/Prompt
@onready var _prompt_home := Vector3(prompt.anchor_top, prompt.offset_top, prompt.offset_bottom)

var carried_prop: CarryableProp
var hiding_spot: HidingSpot
var vehicle: Motorcycle
var bike_target: Motorcycle
var punch_override: Callable
var punch_blocked := false
var encounter_primary: Callable
var encounter_action: Callable
var ambient_prompt: Callable
var interaction_area_mask := 0
var encounter_vehicle_blocked := false
var _vehicle_collision: Vector2i
var _seated := false
var _standing_eye: Vector3
var _pending_actions: Array[StringName] = []
var _prompt_at_bottom := false


func is_hiding() -> bool:
	return is_instance_valid(hiding_spot)


func has_vehicle() -> bool:
	return is_instance_valid(vehicle)


func queue_input(event: InputEvent) -> bool:
	if not is_physics_processing() or (hold and hold.sequence):
		return false
	for action: StringName in INTERACTION_ACTIONS:
		if event.is_action_pressed(action):
			if action == &"throw_prop":
				if not has_vehicle() and not is_hiding():
					_pending_actions.append(action if is_instance_valid(carried_prop) else &"punch")
			else:
				_pending_actions.append(action)
			return true
	return false


func _physics_process(_delta: float) -> void:
	for action in _pending_actions:
		if not is_physics_processing() or (hold and hold.sequence):
			break
		if action == &"punch":
			if punch_override.is_valid():
				punch_override.call()
			else:
				camera.get_node("Hands").start()
			continue
		if encounter_action.is_valid() and encounter_action.call(action):
			continue
		if has_vehicle():
			vehicle.handle_action(action)
			continue
		if action == &"throw_prop" and encounter_primary.is_valid() and encounter_primary.call(action):
			continue
		match action:
			&"interact": _interact()
			&"drop_prop": _drop_or_push()
			&"throw_prop":
				if is_instance_valid(carried_prop) and carried_prop.allows_throwing():
					_release_prop(-camera.global_basis.z * throw_speed)
	_pending_actions.clear()

	if not is_physics_processing():
		return
	var can_release := is_instance_valid(carried_prop) and _update_carry_pose()
	var was_at_bottom := _prompt_at_bottom
	_prompt_at_bottom = false
	bike_target = null
	prompt.text = "" if hold and hold.sequence else _current_prompt(can_release)
	if was_at_bottom != _prompt_at_bottom:
		prompt.anchor_top = 1.0 if _prompt_at_bottom else _prompt_home.x
		prompt.anchor_bottom = prompt.anchor_top
		prompt.offset_top = -78.0 if _prompt_at_bottom else _prompt_home.y
		prompt.offset_bottom = -52.0 if _prompt_at_bottom else _prompt_home.z


func _target(distance: float = -1.0, include_interaction_areas := false) -> Object:
	return _trace(distance, include_interaction_areas).get("collider")

func _trace(distance: float, include_interaction_areas := false) -> Dictionary:
	var origin := camera.global_position
	var reach := interaction_distance if distance < 0.0 else distance
	var end := origin - camera.global_basis.z * reach
	var ray := PhysicsRayQueryParameters3D.create(origin, end, player.collision_mask, [player.get_rid()])
	var space := player.get_world_3d().direct_space_state
	var hit := space.intersect_ray(ray)
	if include_interaction_areas and interaction_area_mask != 0:
		ray.to = hit.get("position", end)
		ray.collision_mask = interaction_area_mask
		ray.collide_with_bodies = false
		ray.collide_with_areas = true
		var area_hit := space.intersect_ray(ray)
		if not area_hit.is_empty():
			return area_hit
	return hit


func resolve_punch() -> void:
	if encounter_action.is_valid() and encounter_action.call(&"punch"):
		return
	if encounter_primary.is_valid() and encounter_primary.call(&"punch"):
		return
	var hit := _trace(punch_distance)
	var target: Object = hit.get("collider")
	if target != null and target.has_method("receive_punch"):
		if target.receive_punch(self):
			if punch_damage > 0. and target.has_method("apply_punch_damage"):
				target.apply_punch_damage(punch_damage)
			play_punch_contact(hit)
	elif target is StaticBody3D or target is RigidBody3D:
		camera.get_node("Hands").contact(hit, false)

func play_punch_contact(hit: Dictionary, visual: Node3D = null, spirit := false) -> void:
	camera.get_node("Hands").contact(hit, true, visual, spirit)


func _current_prompt(can_release: bool) -> String:
	if has_vehicle():
		return vehicle.active_prompt()
	var carrying := is_instance_valid(carried_prop)
	if is_hiding():
		return "E  Leave hiding spot  ·  Prop held" if carrying else "E  Leave hiding spot"
	var target := _target(-1.0, not carrying)
	if carrying:
		if target is HidingSpot:
			return "E  Hide with prop"
		if can_release:
			return "G  Drop   ·   Left click  Throw" if carried_prop.allows_throwing() else "G  Drop"
		return "Prop held  ·  Move or aim into open space"
	if target != null and target.has_method("interaction_prompt"):
		if target is Motorcycle:
			bike_target = target
		if target is CarryableProp and not _can_pick_up(target):
			return ""
		var text: String = target.interaction_prompt()
		_prompt_at_bottom = not text.is_empty() and target.has_meta(&"bottom_interaction_prompt")
		return text
	return ambient_prompt.call() if ambient_prompt.is_valid() else ""


func _interact() -> void:
	if is_hiding():
		_leave_hiding_spot()
		return
	var target := _target(-1.0, not is_instance_valid(carried_prop))
	if is_instance_valid(carried_prop) and not target is HidingSpot:
		return
	if target != null and target.has_method("interact"):
		target.interact(self)


func pick_up(prop: CarryableProp) -> void:
	if is_instance_valid(carried_prop) or is_hiding() or has_vehicle() or prop.is_carried:
		return
	if not _can_pick_up(prop):
		return
	carried_prop = prop
	prop.begin_carry()
	if hold and prop.has_node("Grip"):
		hold.take(prop)


func _can_pick_up(prop: CarryableProp) -> bool:
	if not prop.has_meta(&"carry_enabled"):
		return true
	return prop.get_meta(&"carry_enabled") and (prop.sleeping or (
		prop.linear_velocity.length_squared() < 0.0016 and prop.angular_velocity.length_squared() < 0.0016))


func _drop_or_push() -> void:
	if is_instance_valid(carried_prop):
		_release_prop(Vector3.ZERO)
	elif not is_hiding():
		var target := _target()
		if target is Motorcycle:
			target.begin_use(self, true)


func attach_vehicle(bike: Motorcycle, restoring_checkpoint := false) -> bool:
	if has_vehicle() or is_hiding() or is_instance_valid(carried_prop):
		return false
	if encounter_vehicle_blocked and not restoring_checkpoint:
		return false
	if player.crouched:
		if not restoring_checkpoint and not player._standing_clear():
			return false
		player.restore_stance(false)
	vehicle = bike
	_vehicle_collision = Vector2i(player.collision_layer, player.collision_mask)
	player.collision_layer = 0
	player.collision_mask = 0
	camera.rotation.y = 0.0
	return true


func sync_vehicle_pose(pose: Transform3D) -> void:
	player.global_transform = pose
	player.velocity = Vector3.ZERO


func seat_rider() -> void:
	if not _seated:
		_seated = true
		_standing_eye = camera.position
		camera.position = Vector3(0, 1.506, 0.029)
		camera.rotation.x = -0.385


func _stand_up() -> void:
	if _seated:
		camera.position = _standing_eye
		_seated = false


## Checkpoint poses have already been validated by the chapter.
func detach_for_checkpoint() -> void:
	_stand_up()
	if has_vehicle():
		player.collision_layer = _vehicle_collision.x
		player.collision_mask = _vehicle_collision.y
		vehicle = null
	hiding_spot = null
	_pending_actions.clear()


func clear_carried_prop() -> void:
	if hold:
		hold.reset()
	if is_instance_valid(carried_prop):
		carried_prop.end_carry(Vector3.ZERO)
		carried_prop = null


func drop_for_encounter(prop: CarryableProp, position: Vector3) -> void:
	if carried_prop == prop:
		clear_carried_prop()
	prop.global_transform = Transform3D(Basis.IDENTITY, position)
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO
	prop.reset_physics_interpolation()


func vehicle_exit_at(exit_position: Vector3) -> Vector3:
	var sweep_lift := 0.06
	if not _can_stand_at(exit_position, _vehicle_collision.y):
		exit_position = _sloped_vehicle_exit(exit_position)
		if not exit_position.is_finite() or not _can_stand_at(exit_position, _vehicle_collision.y):
			return Vector3.INF
		sweep_lift = 0.16
	var pose := player_collision.global_transform
	# Raise the sweep above floor contact while still testing the standing capsule width.
	pose.origin.y += sweep_lift
	var query := _shape_query(player_collision.shape, pose, _vehicle_collision.y,
		[player.get_rid(), vehicle.get_rid()])
	var space := player.get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return Vector3.INF
	query.motion = exit_position - player.global_position
	query.motion.y -= sweep_lift
	if space.cast_motion(query)[0] < 1.0:
		return Vector3.INF
	return exit_position


func try_leave_vehicle(exit_position: Vector3) -> bool:
	exit_position = vehicle_exit_at(exit_position)
	if not exit_position.is_finite():
		return false
	_move_player_to(exit_position)
	_stand_up()
	player.rotate_y(camera.rotation.y)
	camera.rotation.y = 0.0
	player.collision_layer = _vehicle_collision.x
	player.collision_mask = _vehicle_collision.y
	vehicle = null
	return true


func _sloped_vehicle_exit(wanted: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(wanted + Vector3.UP * 0.4,
		wanted - Vector3.UP * 0.42, _vehicle_collision.y, [player.get_rid(), vehicle.get_rid()])
	var ground := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if ground.is_empty():
		return Vector3.INF
	var upright: float = ground.normal.dot(Vector3.UP)
	if upright >= 0.999 or upright < cos(player.floor_max_angle):
		return Vector3.INF
	return ground.position + Vector3.UP * 0.06


func _update_carry_pose() -> bool:
	if hold and hold.item == carried_prop:
		return hold.update_item()
	var start := Transform3D(camera.global_basis, camera.global_position)
	var desired := camera.to_global(carry_offset)
	var motion := desired - start.origin
	var query := _shape_query(carried_prop.shape, start, carried_prop.saved_mask,
		[player.get_rid(), carried_prop.get_rid()])
	var space := player.get_world_3d().direct_space_state
	var clear_start := space.intersect_shape(query, 1).is_empty()
	var safe_fraction := 0.0
	if clear_start:
		query.motion = motion
		safe_fraction = space.cast_motion(query)[0]
		if safe_fraction < 1.0 and not motion.is_zero_approx():
			safe_fraction = maxf(0.0, safe_fraction - 0.025 / motion.length())
	carried_prop.global_transform = Transform3D(start.basis, start.origin + motion * safe_fraction)

	# Include the player in the final fit check before showing or releasing the prop.
	query.transform = carried_prop.global_transform
	query.motion = Vector3.ZERO
	query.exclude = [carried_prop.get_rid()]
	query.collision_mask |= player.collision_layer
	var can_place := clear_start and space.intersect_shape(query, 1).is_empty()
	carried_prop.visible = can_place
	return can_place


func _release_prop(release_velocity: Vector3) -> void:
	if not is_hiding() and is_instance_valid(carried_prop) and _update_carry_pose():
		var prop := carried_prop
		if hold and hold.item == prop:
			hold.release()
		prop.end_carry(release_velocity)
		carried_prop = null
		prop_released.emit(prop, release_velocity)


func enter_hiding_spot(spot: HidingSpot) -> void:
	if is_hiding():
		return
	if _can_stand_at(spot.hide_position) and _can_stand_at(spot.exit_position):
		hiding_entered.emit(spot)
		hiding_spot = spot
		_move_player_to(spot.hide_position)


func _leave_hiding_spot() -> void:
	if _can_stand_at(hiding_spot.exit_position):
		_move_player_to(hiding_spot.exit_position)
		hiding_spot = null


func _move_player_to(position: Vector3) -> void:
	player.global_position = position
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()


func _can_stand_at(position: Vector3, mask: int = -1) -> bool:
	var query_mask := player.collision_mask if mask == -1 else mask
	var pose := player_collision.global_transform
	pose.origin += position - player.global_position
	var exclusions: Array[RID] = [player.get_rid()]
	var query := _shape_query(player_collision.shape, pose, query_mask, exclusions)
	var space := player.get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	var ground_ray := PhysicsRayQueryParameters3D.create(
		position, position - Vector3(0.0, 0.2, 0.0), query_mask, exclusions)
	var ground := space.intersect_ray(ground_ray)
	return not ground.is_empty() and ground.normal.dot(Vector3.UP) >= cos(player.floor_max_angle)


func _shape_query(shape: Shape3D, pose: Transform3D, mask: int,
		exclusions: Array[RID]) -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = pose
	query.collision_mask = mask
	query.exclude = exclusions
	query.margin = 0.015
	return query
