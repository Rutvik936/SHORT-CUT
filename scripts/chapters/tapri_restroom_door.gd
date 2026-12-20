extends AnimatableBody3D
## The visible leaf and its collision rotate together around the outside hinge.

const OPEN_ANGLE := PI / 2.0
const SWING_SPEED := 3.6

@onready var _leaf: CollisionShape3D = $Collision
var _goal := 0.0


func interaction_prompt() -> String:
	return "E  Open restroom door" if is_zero_approx(_goal) else "E  Close restroom door"


func interact(interactor: Node) -> void:
	if not interactor.has_vehicle():
		_goal = OPEN_ANGLE if is_zero_approx(_goal) else 0.0


func _physics_process(delta: float) -> void:
	if is_equal_approx(rotation.y, _goal):
		return
	var next := move_toward(rotation.y, _goal, SWING_SPEED * delta)
	var hinge_parent := get_parent_node_3d()
	var hinge_pose := hinge_parent.global_transform * Transform3D(Basis(Vector3.UP, next), position)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _leaf.shape
	query.transform = hinge_pose * _leaf.transform
	query.exclude = [get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		if hit.collider is CharacterBody3D:
			return
	rotation.y = next
