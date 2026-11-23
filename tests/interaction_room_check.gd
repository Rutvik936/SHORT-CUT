extends SceneTree

const ROOM = preload("res://scenes/prototypes/movement_room.tscn")

var player
var interaction
var camera: Camera3D
var prop
var spot
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var room := ROOM.instantiate()
	root.add_child(room)
	player = room.get_node("Player")
	interaction = player.get_node("Interaction")
	camera = player.get_node("Camera3D")
	prop = room.get_node("Prop")
	spot = room.get_node("HidingSpot")
	await _advance(30)

	await _aim(Vector3(2.5, 0.05, 1.5), prop.global_position)
	_check(interaction.prompt.text.is_empty(), "Out-of-range target clears prompt")
	_press(KEY_E)
	await _advance()
	_check(not prop.is_carried, "Out-of-range input does not interact")

	await _aim(Vector3(2.5, 0.05, -0.6), prop.global_position)
	_check(camera.global_position.distance_to(prop.global_position) < interaction.interaction_distance,
		"Occlusion fixture is inside interaction range")
	_press(KEY_E)
	await _advance()
	_check(interaction.prompt.text.is_empty() and not prop.is_carried, "Obstacle blocks prompt and action")

	await _aim(Vector3(2.5, 0.05, -1.95), prop.global_position)
	_check(interaction.prompt.text.contains("Pick up"), "Visible prop shows contextual pickup prompt")
	_press(KEY_E)
	await _advance()
	_check(prop.is_carried and prop.freeze and prop.collision_layer == 0 and prop.collision_mask == 0,
		"Pickup freezes prop and disables its collisions")
	camera.rotation.x = 0.0
	await _advance()
	var before: Vector3 = prop.position
	await _aim(Vector3(1.5, 0.05, -2.6), Vector3(1.5, 1.6, -5.0))
	_check(prop.position.distance_to(before) > 0.4, "Carried prop follows the player")

	var other = prop.duplicate()
	other.position = Vector3(0.0, 0.3, 2.0)
	room.add_child(other)
	interaction.pick_up(other)
	_check(interaction.carried_prop == prop and not other.is_carried, "Only one prop can be carried")
	other.queue_free()

	await _aim(Vector3(0.0, 0.05, -5.19), Vector3(0.0, 1.6, -7.0))
	_press(KEY_G)
	await _advance()
	_check(prop.is_carried and prop.position.z > -5.6, "Blocked release keeps prop on player's side")
	_check(not prop.visible and interaction.prompt.text.contains("Prop held"),
		"No room at wall temporarily suppresses mesh and reports held state")

	await _aim(Vector3(0.0, 0.05, -2.6), Vector3(0.0, 1.6, -5.0))
	_check(prop.visible and interaction.carried_prop == prop, "Same prop reappears in clear space")
	_press(KEY_G)
	await _advance()
	_check(not prop.is_carried and not prop.freeze and prop.collision_mask == 1
		and prop.collision_layer == 1 and prop.linear_velocity.y < 0.0, "Drop restores gravity and collision")
	interaction.pick_up(prop)
	await _advance()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	interaction.queue_input(click)
	await _advance()
	_check(not prop.is_carried and not prop.freeze and prop.linear_velocity.z < -5.0,
		"Throw restores physics and adds forward velocity")

	await _aim(Vector3(-2.7, 0.05, -0.8), spot.global_position + Vector3.UP)
	_check(interaction.prompt.text.contains("Hide"), "Hiding spot shows contextual prompt")
	_press(KEY_E)
	await _advance()
	_check(player.is_hiding() and player.position.is_equal_approx(spot.hide_position), "Enter hiding spot")
	var echo_queued := _press(KEY_E, true)
	Input.action_press("move_forward")
	await _advance(12)
	Input.action_release("move_forward")
	_check(not echo_queued and player.is_hiding() and player.position.is_equal_approx(spot.hide_position),
		"Hiding locks movement and held E does not dispatch again")

	prop.freeze = true
	prop.global_position = spot.exit_position + Vector3(0.0, 0.5, 0.0)
	await _advance()
	_press(KEY_E)
	await _advance()
	_check(player.is_hiding(), "Exit is rejected while its capsule space is blocked")
	prop.global_position = Vector3(0.0, 0.3, 2.0)
	await _advance()
	_press(KEY_E)
	await _advance()
	_check(not player.is_hiding() and player.position.distance_to(spot.exit_position) < 0.06,
		"New press exits at clear marker")
	var exit_position: Vector3 = player.position
	Input.action_press("move_back")
	await _advance(12)
	Input.action_release("move_back")
	_check(player.position.distance_to(exit_position) > 0.3, "Movement resumes after exit")

	await _check_hiding_with_prop(click)

	print("B02 interaction checks: %d passed, %d failed." % [checks - failures, failures])
	quit(0 if failures == 0 else 1)


func _check_hiding_with_prop(click: InputEventMouseButton) -> void:
	var prop_id: int = prop.get_instance_id()
	interaction.pick_up(prop)
	await _aim(Vector3(-2.7, 0.05, -0.8), spot.global_position + Vector3.UP)
	_check(interaction.prompt.text.contains("Hide with prop"), "Carrying shows the hide action")
	_press(KEY_E)
	await _advance()
	_check(player.is_hiding() and is_instance_id_valid(prop_id) and interaction.carried_prop == prop
		and prop.is_carried and prop.freeze, "Entry preserves the same held prop")

	# Face along the cover into open space, so release would otherwise be possible.
	player.rotation.y = -PI / 2.0
	camera.rotation.x = 0.0
	await _advance()
	_check(prop.visible, "Held prop can remain visible when there is room while hiding")
	_press(KEY_G)
	interaction.queue_input(click)
	var echo_queued := _press(KEY_E, true)
	await _advance()
	_check(not echo_queued and player.is_hiding() and interaction.carried_prop == prop
		and prop.freeze and prop.collision_layer == 0, "Hiding blocks drop, throw and held E repeat")

	# Aim directly into the back of the cover from just behind it.
	player.rotation.y = PI
	await _advance()
	_check(not prop.visible or prop.global_position.z < spot.global_position.z - 0.325,
		"Held mesh does not cross hiding cover")

	var blocker = prop.duplicate()
	blocker.set_script(null)
	blocker.collision_layer = 1
	blocker.position = spot.exit_position + Vector3(0.0, 0.5, 0.0)
	spot.get_parent().add_child(blocker)
	await _advance()
	_press(KEY_E)
	await _advance()
	_check(player.is_hiding() and interaction.carried_prop == prop, "Blocked exit preserves hiding and prop")
	blocker.queue_free()
	await _advance()

	player.rotation.y = 0.0
	_press(KEY_E)
	await _advance()
	_check(not player.is_hiding() and interaction.carried_prop == prop
		and prop.get_instance_id() == prop_id, "Clear exit retains exactly the same prop")
	player.rotation.y = PI
	await _advance()
	_press(KEY_G)
	await _advance()
	_check(not prop.is_carried and not prop.freeze and prop.collision_layer == 1,
		"Drop works again after exiting")


func _aim(position: Vector3, target: Vector3) -> void:
	player.global_position = position
	player.velocity = Vector3.ZERO
	await _advance()
	var direction := camera.global_position.direction_to(target)
	player.rotation.y = atan2(-direction.x, -direction.z)
	camera.rotation.x = asin(direction.y)
	await _advance()


func _press(key: Key, echo: bool = false) -> bool:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = echo
	return interaction.queue_input(event)


func _advance(ticks: int = 4) -> void:
	for tick in range(ticks):
		await physics_frame


func _check(passed: bool, label: String) -> void:
	checks += 1
	if passed:
		print("PASS: " + label)
	else:
		failures += 1
		printerr("FAIL: " + label)
