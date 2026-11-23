extends RefCounted

const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const RunState := preload("res://scripts/state/run_state.gd")

var fixture: Fixture
var bike: Motorcycle
var run_state: RunState
var player
var interaction
var camera: Camera3D
var check: Callable


func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	bike = fixture.room.get_node("Motorcycle")
	run_state = fixture.room.get_node("RunState")
	player = fixture.player
	interaction = player.get_node("Interaction")
	camera = player.get_node("Camera3D")
	await fixture.advance(30)

	fixture.place_player(Vector3(0, 0.05, 4))
	await fixture.advance()
	await _press(KEY_E)
	check.call(bike.mode == Motorcycle.Mode.PARKED, "Mount requires a bike in interaction range")
	fixture.place_player(Vector3.ZERO)
	await fixture.advance()
	var prop = fixture.room.get_node("Prop")
	interaction.pick_up(prop)
	await fixture.advance()
	await _press(KEY_E)
	check.call(prop.is_carried and bike.mode == Motorcycle.Mode.PARKED, "Mount does not release a held prop")
	await _press(KEY_G)
	check.call(not prop.is_carried and bike.mode == Motorcycle.Mode.PARKED, "G drops the prop without starting push")
	prop.queue_free()
	await fixture.advance()

	await _press(KEY_E)
	check.call(bike.mode == Motorcycle.Mode.RIDING and interaction.vehicle == bike
		and player.collision_layer == 0, "E mounts the same player and bike")
	var initial_heading := bike.rotation.y
	player.apply_mouse_look(Vector2(100, 20))
	await fixture.advance()
	check.call(is_equal_approx(bike.rotation.y, initial_heading) and absf(camera.rotation.y) > 0.2
		and camera.rotation.x < 0.0, "Rider look changes camera without steering")
	camera.rotation = Vector3.ZERO
	await _press(KEY_G)
	check.call(bike.mode == Motorcycle.Mode.RIDING, "G cannot switch mounted controls to pushing")
	await _press(KEY_F)
	check.call(bike.engine_running and bike.fuel < bike.initial_fuel, "F starts engine and idle uses fuel")

	Input.action_press("move_forward")
	await fixture.advance(30)
	check.call(bike.speed() > 1.5, "Throttle accelerates")
	await _press(KEY_E)
	check.call(bike.mode == Motorcycle.Mode.RIDING, "Dismount is blocked while moving")
	Input.action_press("move_right")
	await fixture.advance(15)
	Input.action_release("move_right")
	Input.action_release("move_forward")
	check.call(bike.rotation.y < initial_heading - 0.2, "Steering changes heading")
	await _drive("move_back", 30)
	check.call(bike.speed() < 0.01, "Brake stops bike")

	await _check_exits()
	await _check_fuel_and_collision()
	await _check_pushing()
	return true


func _check_exits() -> void:
	var blockers: Array[StaticBody3D] = []
	for marker: Marker3D in bike.exits.get_children():
		var blocker := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.65, 1.8, 0.65)
		collision.shape = box
		blocker.position = marker.global_position + Vector3.UP * 0.9
		blocker.add_child(collision)
		fixture.room.add_child(blocker)
		blockers.append(blocker)
	await fixture.advance()
	await _press(KEY_E)
	check.call(bike.mode == Motorcycle.Mode.RIDING and interaction.prompt.text.contains("Exit blocked"),
		"Both blocked exits prevent dismount")
	for blocker in blockers:
		blocker.queue_free()
	await fixture.advance()
	await _press(KEY_E)
	check.call(bike.mode == Motorcycle.Mode.PARKED and not interaction.has_vehicle()
		and player.collision_layer == 1 and player.collision_mask == 1 and not bike.engine_running,
		"Clear dismount restores player collision and parks the bike")

	var exit_position: Vector3 = player.position
	await _drive("move_back", 12)
	check.call(player.position.distance_to(exit_position) > 0.5, "Dismounted player walks away")
	await _aim_at_bike()
	await _press(KEY_E)
	check.call(bike.mode == Motorcycle.Mode.RIDING and interaction.vehicle == bike, "Return and remount")


func _check_fuel_and_collision() -> void:
	check.call(not bike.blocks_interference(Motorcycle.DIRECT_SUPERNATURAL), "No sticker means no protection")
	run_state.grant_item(RunState.STICKER, 1, &"b05_test")
	check.call(bike.blocks_interference(Motorcycle.DIRECT_SUPERNATURAL)
		and not bike.blocks_interference(&"physical") and not bike.blocks_interference(&"fuel_depletion")
		and bike.blocks_interference(Motorcycle.DIRECT_SUPERNATURAL)
		and run_state.quantity(RunState.STICKER) == 1, "Sticker blocks only eligible interference and is reusable")
	bike.position = Vector3(0, 0.05, -3)
	bike.rotation.y = 0.0
	await fixture.advance(12)
	await _press(KEY_F)
	await _drive("move_forward", 155)
	check.call(bike.position.z > -8.8 and bike.position.z < -8.6 and bike.speed() < 0.05,
		"Barrier stops the bike even with sticker")
	bike.drain_fuel(bike.fuel)
	await _press(KEY_F)
	check.call(bike.fuel == 0.0 and not bike.engine_running, "Empty fuel shuts off engine and prevents restart")
	bike.refuel(bike.fuel_capacity * 2.0)
	await _press(KEY_F)
	check.call(bike.engine_running and bike.fuel > 0.0 and bike.fuel <= bike.fuel_capacity,
		"Refuel caps at capacity and permits restart")
	await _press(KEY_F)
	check.call(not bike.engine_running, "F turns off a running engine")
	await _press(KEY_E)


func _check_pushing() -> void:
	bike.position = Vector3(0, 0.05, -3)
	fixture.place_player(Vector3(0, 0.05, -0.5))
	bike.drain_fuel(bike.fuel - 0.04)
	await fixture.advance(12)
	await _aim_at_bike()
	await _press(KEY_E)
	await _press(KEY_F)
	await _drive("move_forward", 12)
	check.call(bike.fuel == 0.0 and not bike.engine_running, "Configured riding burn naturally runs the tank dry")
	await _drive("move_back", 18)
	await _press(KEY_E)
	await _aim_at_bike()
	await _press(KEY_G)
	check.call(bike.mode == Motorcycle.Mode.PUSHING and bike.fuel == 0.0, "Empty bike can be pushed")
	await _press(KEY_F)
	check.call(not bike.engine_running, "Push context rejects engine input")
	var start := bike.position
	var starting_stamina := run_state.meter_value(&"stamina")
	var heading := bike.rotation.y
	Input.action_press("move_left")
	await _drive("move_forward", 30)
	Input.action_release("move_left")
	check.call(bike.position.distance_to(start) > 0.6 and bike.rotation.y > heading + 0.3
		and run_state.meter_value(&"stamina") < starting_stamina, "Push moves, steers, and drains shared stamina")
	run_state.change_meter(&"stamina", -1000.0)
	await _drive("move_forward", 8)
	check.call(bike.speed() < 0.01 and bike.fuel == 0.0, "Depleted stamina stops pushing")
	await fixture.advance(12)
	check.call(run_state.meter_value(&"stamina") > 0.0, "Resting in push mode recovers shared stamina")
	await _press(KEY_G)
	check.call(bike.mode == Motorcycle.Mode.PARKED and not interaction.has_vehicle(), "G releases the bike")


func _aim_at_bike() -> void:
	var direction := camera.global_position.direction_to(bike.global_position + Vector3.UP)
	player.rotation.y = atan2(-direction.x, -direction.z)
	camera.rotation.x = asin(direction.y)
	await fixture.advance()


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	interaction.queue_input(event)
	await fixture.advance()


func _drive(action: StringName, ticks: int) -> void:
	Input.action_press(action)
	await fixture.advance(ticks)
	Input.action_release(action)
	await fixture.advance()
