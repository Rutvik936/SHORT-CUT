extends Area3D
## Uses the same interaction ray as other chapter fixtures.

const Interaction := preload("res://scripts/player/player_interaction.gd")
const MOTION_TIME := 0.22

var prompt_closed := ""
var prompt_open := ""
var action: Callable
var changed: Callable
var prompt_override: Callable
var allow_interaction: Callable
var leaf: Node3D
var open_travel := Vector3.ZERO
var open_yaw := 0.0
var solid_leaf: StaticBody3D
var closed_pose := Transform3D.IDENTITY
var leaf_shape: BoxShape3D
var target_shape: CollisionShape3D
var open := false
var initially_open := false
var motion: Tween


func set_available(available: bool) -> void:
	collision_layer = Interaction.INTERACTION_AREA_LAYER if available else 0


func interaction_prompt() -> String:
	if prompt_override.is_valid():
		var text: String = prompt_override.call()
		if not text.is_empty():
			return text
	return prompt_open if open else prompt_closed


func interact(interaction: Node) -> void:
	if allow_interaction.is_valid() and not allow_interaction.call():
		return
	if leaf != null:
		set_open(not open)
	elif action.is_valid():
		action.call(self, interaction)


func can_close() -> bool:
	if not is_instance_valid(solid_leaf):
		return true
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = leaf_shape
	query.transform = global_transform * closed_pose
	query.collision_mask = 1
	query.exclude = [solid_leaf.get_rid()]
	query.margin = 0.06
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 12):
		if hit.collider is PhysicsBody3D and not hit.collider is StaticBody3D:
			return false
	return true


func set_open(value: bool, duration := MOTION_TIME) -> bool:
	if value == open:
		return true
	if not value and not can_close():
		return false
	if motion != null:
		motion.kill()
	open = value
	_update_solid()
	motion = create_tween().set_parallel()
	motion.tween_property(leaf, "position", open_travel if open else Vector3.ZERO, duration)
	motion.tween_property(leaf, "rotation:y", open_yaw if open else 0.0, duration)
	if changed.is_valid():
		changed.call()
	return true


func moving() -> bool:
	return motion != null and motion.is_running()


func reset() -> void:
	restore_open(initially_open)


func restore_open(value: bool) -> void:
	if motion != null:
		motion.kill()
	open = value
	if is_instance_valid(leaf):
		leaf.position = open_travel if open else Vector3.ZERO
		leaf.rotation.y = open_yaw if open else 0.0
	_update_solid()


func _update_solid() -> void:
	# The swinging leaf is cosmetic. The closed doorway alone has collision.
	if is_instance_valid(solid_leaf):
		solid_leaf.collision_layer = 0 if open else 1
		target_shape.transform = Transform3D(Basis(Vector3.UP, open_yaw), open_travel) * closed_pose if open else closed_pose
