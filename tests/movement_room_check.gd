extends RefCounted

const MovementRoomFixture := preload("res://tests/fixtures/movement_room_fixture.gd")

var fixture: MovementRoomFixture
var player: CharacterBody3D
var _check: Callable


func run(scene_fixture: MovementRoomFixture, check: Callable) -> bool:
	fixture = scene_fixture
	player = fixture.player
	_check = check
	_check.call(ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility",
		"Compatibility renderer configured")
	_check.call(player.global_position.is_equal_approx(MovementRoomFixture.SPAWN), "Player spawns at the intended position")
	await fixture.advance(24)
	_check.call(player.is_on_floor() and absf(player.position.y) < 0.02, "Gravity lands player on floor")

	var walk_distance := await _distance(["move_forward"])
	var diagonal_distance := await _distance(["move_forward", "move_right"])
	var sprint_distance := await _distance(["move_forward", "sprint"])
	_check.call(absf(walk_distance - 3.5 / 2.0) < 0.02, "Walk covers 1.75 m in 30 ticks", walk_distance)
	_check.call(absf(diagonal_distance - walk_distance) < 0.02, "Diagonal and forward distances match",
		diagonal_distance)
	_check.call(absf(sprint_distance - 6.0 / 2.0) < 0.02, "Sprint covers 3 m in 30 ticks", sprint_distance)

	var wall_directions := {
		"move_forward": Vector3.FORWARD,
		"move_back": Vector3.BACK,
		"move_left": Vector3.LEFT,
		"move_right": Vector3.RIGHT,
	}
	for action: String in wall_directions:
		await _reset_position()
		Input.action_press(action)
		await fixture.advance(120)
		Input.action_release(action)
		var wall_distance := player.position.dot(wall_directions[action])
		_check.call(wall_distance > 5.1 and wall_distance < 5.3 and player.is_on_wall(),
			"Wall blocks " + action, wall_distance)

	return true


func _distance(actions: Array[String]) -> float:
	await _reset_position()
	var start := player.position
	for action in actions:
		Input.action_press(action)
	await fixture.advance(30)
	for action in actions:
		Input.action_release(action)
	return player.position.distance_to(start)


func _reset_position() -> void:
	fixture.place_player(MovementRoomFixture.SPAWN)
	await fixture.advance(24)
