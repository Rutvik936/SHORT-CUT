extends Node

const CarryableProp = preload("res://scripts/props/carryable_prop.gd")
const HidingSpot = preload("res://scripts/props/hiding_spot.gd")
const INTERACTION_ACTIONS := [&"interact", &"drop_prop", &"throw_prop"]

@export_range(0.5, 8.0, 0.1) var interaction_distance: float = 2.5
@export var carry_offset := Vector3(0.32, -0.34, -1.1)
@export_range(1.0, 20.0, 0.5) var throw_speed: float = 8.0

@onready var player: CharacterBody3D = get_parent()
@onready var camera: Camera3D = player.get_node("Camera3D")
@onready var player_collision: CollisionShape3D = player.get_node("Collision")
@onready var prompt: Label = $HUD/Prompt

var carried_prop: CarryableProp
var hiding_spot: HidingSpot
var _pending_actions: Array[StringName] = []


func is_hiding() -> bool:
	return is_instance_valid(hiding_spot)


func queue_input(event: InputEvent) -> bool:
	for action: StringName in INTERACTION_ACTIONS:
		if event.is_action_pressed(action):
			_pending_actions.append(action)
			return true
	return false


func _physics_process(_delta: float) -> void:
	for action in _pending_actions:
		match action:
			&"interact": _interact()
			&"drop_prop": _release_prop(Vector3.ZERO)
			&"throw_prop": _release_prop(-camera.global_basis.z * throw_speed)
	_pending_actions.clear()

	var can_release := is_instance_valid(carried_prop) and _update_carry_pose()
	prompt.text = _current_prompt(can_release)


func _target() -> Object:
	var origin := camera.global_position
	var end := origin - camera.global_basis.z * interaction_distance
	var ray := PhysicsRayQueryParameters3D.create(origin, end, player.collision_mask, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.get("collider")


func _current_prompt(can_release: bool) -> String:
	var carrying := is_instance_valid(carried_prop)
	if is_hiding():
		return "E  Leave hiding spot  ·  Prop held" if carrying else "E  Leave hiding spot"
	var target := _target()
	if carrying:
		if target is HidingSpot:
			return "E  Hide with prop"
		if can_release:
			return "G  Drop   ·   Left click  Throw"
		return "Prop held  ·  Move or aim into open space"
	if target != null and target.has_method("interaction_prompt"):
		return target.interaction_prompt()
	return ""


func _interact() -> void:
	if is_hiding():
		_leave_hiding_spot()
		return
	var target := _target()
	if is_instance_valid(carried_prop) and not target is HidingSpot:
		return
	if target != null and target.has_method("interact"):
		target.interact(self)


func pick_up(prop: CarryableProp) -> void:
	if is_instance_valid(carried_prop) or is_hiding() or prop.is_carried:
		return
	carried_prop = prop
	prop.begin_carry()


func _update_carry_pose() -> bool:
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
		carried_prop.end_carry(release_velocity)
		carried_prop = null


func enter_hiding_spot(spot: HidingSpot) -> void:
	if is_hiding():
		return
	if _can_stand_at(spot.hide_position) and _can_stand_at(spot.exit_position):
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


func _can_stand_at(position: Vector3) -> bool:
	var pose := player_collision.global_transform
	pose.origin += position - player.global_position
	var exclusions: Array[RID] = [player.get_rid()]
	var query := _shape_query(player_collision.shape, pose, player.collision_mask, exclusions)
	var space := player.get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	var ground_ray := PhysicsRayQueryParameters3D.create(
		position, position - Vector3(0.0, 0.2, 0.0), player.collision_mask, exclusions)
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
