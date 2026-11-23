extends SceneTree

const ROOM = preload("res://scenes/prototypes/movement_room.tscn")
const SPAWN := Vector3(0.0, 0.15, 0.0)

var player: CharacterBody3D
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var room := ROOM.instantiate()
	root.add_child(room)
	player = room.get_node("Player")
	_check(ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility",
		"Compatibility renderer configured")
	_check(player.global_position.is_equal_approx(SPAWN), "Player spawns at the intended position")
	await _advance(24)
	_check(player.is_on_floor() and absf(player.position.y) < 0.02, "Gravity lands player on floor")

	var walk_distance := await _distance(["move_forward"])
	var diagonal_distance := await _distance(["move_forward", "move_right"])
	var sprint_distance := await _distance(["move_forward", "sprint"])
	_check(absf(walk_distance - 3.5 / 2.0) < 0.02, "Walk covers 1.75 m in 30 ticks", walk_distance)
	_check(absf(diagonal_distance - walk_distance) < 0.02, "Diagonal and forward distances match",
		diagonal_distance)
	_check(absf(sprint_distance - 6.0 / 2.0) < 0.02, "Sprint covers 3 m in 30 ticks", sprint_distance)

	var wall_directions := {
		"move_forward": Vector3.FORWARD,
		"move_back": Vector3.BACK,
		"move_left": Vector3.LEFT,
		"move_right": Vector3.RIGHT,
	}
	for action: String in wall_directions:
		await _reset_position()
		Input.action_press(action)
		await _advance(120)
		Input.action_release(action)
		var wall_distance := player.position.dot(wall_directions[action])
		_check(wall_distance > 5.1 and wall_distance < 5.3 and player.is_on_wall(),
			"Wall blocks " + action, wall_distance)

	print("B01 movement checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func _distance(actions: Array[String]) -> float:
	await _reset_position()
	var start := player.position
	for action in actions:
		Input.action_press(action)
	await _advance(30)
	for action in actions:
		Input.action_release(action)
	return player.position.distance_to(start)


func _reset_position() -> void:
	player.position = SPAWN
	player.velocity = Vector3.ZERO
	await _advance(24)


func _advance(ticks: int) -> void:
	for tick in range(ticks):
		await physics_frame


func _check(passed: bool, label: String, detail: Variant = null) -> void:
	var suffix := " (%s)" % detail if detail != null else ""
	if passed:
		print("PASS: " + label + suffix)
	else:
		failures += 1
		printerr("FAIL: " + label + suffix)
