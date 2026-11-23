extends StaticBody3D

var hide_position: Vector3:
	get:
		return $HidePosition.global_position
var exit_position: Vector3:
	get:
		return $ExitPosition.global_position


func interaction_prompt() -> String:
	return "E  Hide"


func interact(interactor: Node) -> void:
	interactor.enter_hiding_spot(self)
