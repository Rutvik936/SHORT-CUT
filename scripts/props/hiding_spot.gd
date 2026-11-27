extends StaticBody3D

@export var requires_stillness := false

var hide_position: Vector3:
	get:
		return $HidePosition.global_position
var exit_position: Vector3:
	get:
		return $ExitPosition.global_position


func interaction_prompt() -> String:
	return "E  Hide"


func interact(interactor: Node) -> void:
	if requires_stillness:
		var player: CharacterBody3D = interactor.player
		if not player.is_on_floor() or player.get_real_velocity().slide(Vector3.UP).length() > 0.05:
			return
		if not Input.get_vector("move_left", "move_right", "move_forward", "move_back").is_zero_approx():
			return
	interactor.enter_hiding_spot(self)
