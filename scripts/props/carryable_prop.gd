extends RigidBody3D

@onready var shape: Shape3D = $Collision.shape

var is_carried: bool = false
var saved_mask: int
var _saved_layer: int


func interaction_prompt() -> String:
	return "E  Pick up"


func interact(interactor: Node) -> void:
	interactor.pick_up(self)


func allows_throwing() -> bool:
	return true


func begin_carry() -> void:
	_saved_layer = collision_layer
	saved_mask = collision_mask
	is_carried = true
	freeze = true
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO


func end_carry(release_velocity: Vector3) -> void:
	collision_layer = _saved_layer
	collision_mask = saved_mask
	is_carried = false
	visible = true
	freeze = false
	sleeping = false
	linear_velocity = release_velocity
