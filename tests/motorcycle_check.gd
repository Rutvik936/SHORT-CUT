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
	Input.action_press("move_back")
	var reached_stop := false
	for tick in range(30):
		await fixture.advance(1)
		if bike.speed() < 0.01:
			reached_stop = true
			break
	Input.action_release("move_back")
	check.call(reached_stop, "Brake stops bike before reverse begins")
	await fixture.advance()

	await _check_exits()
	await _check_fuel_and_collision()
	await _check_pushing()
	await _check_reverse()
	await _check_backward_pulling()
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
		"All blocked exits prevent dismount")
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
	await fixture.advance(35)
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
	await fixture.advance(36)
	check.call(run_state.meter_value(&"stamina") > 0.0, "Resting in push mode recovers shared stamina")
	await _press(KEY_G)
	check.call(bike.mode == Motorcycle.Mode.PARKED and not interaction.has_vehicle(), "G releases the bike")


func _check_reverse() -> void:
	bike.position = Vector3(0, 0.05, -4)
	bike.rotation.y = 0.0
	fixture.place_player(Vector3(0, 0.05, -1.5))
	run_state.start_new_run()
	await fixture.advance(12)
	await _aim_at_bike()
	await _press(KEY_E)
	run_state.change_meter(&"stamina", -50.0)
	await _check_recovery(12, "Stationary mounted recovery works with the engine off")
	var initial_stamina := run_state.meter_value(&"stamina")
	Input.action_press("move_back")
	await fixture.advance(12)
	check.call(bike.position.z > -4.0 and bike.speed() < bike.max_reverse_speed,
		"Engine-off empty bike ramps up reverse")
	await fixture.advance(40)
	check.call(is_equal_approx(bike.speed(), bike.max_reverse_speed) and bike.fuel == 0.0
		and run_state.meter_value(&"stamina") < initial_stamina, "Reverse reaches cap using stamina and no fuel")
	var before_drain := run_state.meter_value(&"stamina")
	await fixture.advance(12)
	check.call(is_equal_approx(run_state.meter_value(&"stamina"),
		before_drain - bike.reverse_stamina_per_second * 12 / Engine.physics_ticks_per_second),
		"Steady reverse uses only its stamina drain")
	Input.action_press("move_right")
	await fixture.advance(10)
	Input.action_release("move_right")
	var heading := bike.rotation.y
	player.apply_mouse_look(Vector2(100, 0))
	check.call(heading > 0.1 and is_equal_approx(bike.rotation.y, heading) and absf(camera.rotation.y) > 0.2,
		"Reverse steers and mouse look stays independent")
	await _press(KEY_E)
	check.call(bike.mode == Motorcycle.Mode.RIDING, "Dismount is blocked in reverse")
	Input.action_release("move_back")
	await fixture.advance(35)
	check.call(bike.speed() < 0.01, "Releasing S smoothly stops reverse")
	await _check_recovery(12, "Recovery resumes after reverse stops")

	bike.refuel(10.0)
	await _press(KEY_F)
	await _check_recovery(12, "Stationary mounted recovery works with the engine on")
	var fuel_before := bike.fuel
	Input.action_press("move_forward")
	Input.action_press("move_back")
	await fixture.advance(60)
	check.call(bike.engine_running and is_equal_approx(fuel_before - bike.fuel, bike.idle_fuel_per_second)
		and bike.get_real_velocity().dot(bike.global_basis.z) > 0.8,
		"Engine-on reverse with W held burns only baseline idle fuel")
	Input.action_release("move_back")
	await fixture.advance(10)
	check.call(bike.get_real_velocity().dot(bike.global_basis.z) > 0.0, "Forward throttle first slows reverse")
	await fixture.advance(40)
	await _check_recovery(12, "Forward riding recovers stamina at the shared rate")
	Input.action_release("move_forward")
	check.call(bike.get_real_velocity().dot(bike.global_basis.z) < 0.0, "Forward drive begins after reverse stops")
	Input.action_press("move_back")
	await _check_recovery(4, "Braking forward movement recovers stamina")
	await fixture.advance(60)
	run_state.change_meter(&"stamina", -1000.0)
	await fixture.advance(4)
	check.call(bike.speed() < 0.01, "Zero stamina stops reverse while S is held")
	await _check_recovery(36, "Reverse depletion recovers while mounted without restarting reverse")
	check.call(bike.speed() < 0.01, "Held S does not restart reverse after depletion")
	Input.action_release("move_back")
	await fixture.advance(2)
	Input.action_press("move_back")
	await fixture.advance(10)
	check.call(bike.get_real_velocity().dot(bike.global_basis.z) > 0.0, "A fresh S press can reverse after recovery")
	Input.action_release("move_back")

	bike.position = Vector3(0, 0.05, -12.5)
	bike.rotation.y = 0.0
	run_state.start_new_run()
	await fixture.advance()
	await _drive("move_back", 140)
	check.call(bike.position.z < -11.25 and bike.position.z > -11.4 and bike.speed() < 0.05,
		"Reverse collision stops at the physical barrier")
	Input.action_press("move_back")
	await _check_recovery(4, "A barrier that stops reverse allows mounted recovery")
	Input.action_release("move_back")
	await _check_recovery(60, "Mounted recovery clamps at the stamina maximum")

	bike.position = Vector3(0, 0.05, -4)
	await fixture.advance()
	Input.action_press("move_back")
	await fixture.advance(8)
	Input.action_release("move_back")
	await fixture.advance(12)
	var before_exit := run_state.meter_value(&"stamina")
	var delay_before: float = run_state.snapshot().stamina_delay_remaining
	await _press(KEY_E)
	check.call(bike.mode == Motorcycle.Mode.PARKED and run_state.meter_value(&"stamina") == before_exit
		and run_state.snapshot().stamina_delay_remaining > 0.0
		and run_state.snapshot().stamina_delay_remaining < delay_before,
		"Reverse cooldown survives dismount and ticks on foot")
	fixture.place_player(Vector3(0, 0.05, -1.5))
	await _aim_at_bike()
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await fixture.advance(4)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var before_mount := run_state.meter_value(&"stamina")
	await _press(KEY_E)
	check.call(bike.mode == Motorcycle.Mode.RIDING and run_state.meter_value(&"stamina") == before_mount
		and run_state.snapshot().stamina_delay_remaining > 0.0,
		"Sprint cooldown survives mounting")


func _check_backward_pulling() -> void:
	await _press(KEY_E)
	bike.position = Vector3(0, 0.05, -4)
	bike.rotation.y = 0.0
	fixture.place_player(Vector3(0, 0.05, -1.55))
	run_state.start_new_run()
	bike.drain_fuel(bike.fuel)
	await fixture.advance(12)
	await _aim_at_bike()
	await _press(KEY_G)
	check.call(bike.mode == Motorcycle.Mode.PUSHING, "G engages manual bike handling")
	Input.action_press("move_forward")
	await fixture.advance(18)
	Input.action_release("move_forward")
	Input.action_press("move_back")
	await fixture.advance(1)
	check.call(bike.get_real_velocity().dot(bike.global_basis.z) < 0.0,
		"Changing to S first slows forward motion")
	await fixture.advance(25)
	check.call(absf(bike.speed() - bike.pull_speed) < 0.01
		and bike.get_real_velocity().dot(bike.global_basis.z) > 0.0 and bike.fuel == 0.0
		and not bike.engine_running, "S pulls an empty bike backward at the configured cap", bike.speed())
	var stamina := run_state.meter_value(&"stamina")
	await fixture.advance(12)
	check.call(is_equal_approx(run_state.meter_value(&"stamina"),
		stamina - bike.pull_stamina_per_second * 12 / Engine.physics_ticks_per_second),
		"Pulling applies only the backward stamina cost")
	var yaw := bike.rotation.y
	Input.action_press("move_right")
	await fixture.advance(12)
	Input.action_release("move_right")
	player.apply_mouse_look(Vector2(100, 0))
	check.call(bike.rotation.y > yaw + 0.1 and absf(camera.rotation.y) > 0.2,
		"Backward pull steers while camera look remains independent")
	Input.action_press("move_forward")
	var stopped := bike.position
	await fixture.advance(10)
	check.call(bike.position.distance_to(stopped) < 0.02, "Simultaneous W and S produce no travel")
	Input.action_release("move_forward")
	var player_height: float = player.global_position.y
	Input.action_press("jump")
	await fixture.advance(12)
	Input.action_release("jump")
	check.call(is_equal_approx(player.global_position.y, player_height), "Jump is disabled while pulling")

	var label: Label = fixture.room.get_node("StatusHUD/OptionalSubtitle")
	var lines: Array[String] = []
	run_state.dialogue_requested.connect(func(line): lines.append(line))
	bike.allow_pull_humor = false
	run_state.change_meter(&"stamina", 20.2 - run_state.meter_value(&"stamina"))
	await fixture.advance(8)
	check.call(lines.is_empty() and label.text.is_empty(), "Unsafe context suppresses low-stamina humor")
	bike.allow_pull_humor = true
	await fixture.advance(5)
	check.call(lines == [Motorcycle.PULL_LINE] and label.text == Motorcycle.PULL_LINE,
		"Safe low-stamina pull displays the approved subtitle once")
	run_state.change_meter(&"stamina", 0.01 - run_state.meter_value(&"stamina"))
	await fixture.advance(15)
	check.call(bike.speed() < 0.01 and run_state.meter_value(&"stamina") == 0.0,
		"Exhausted pull stops and held input does not resume movement")
	Input.action_release("move_back")
	await fixture.advance(12)
	check.call(run_state.meter_value(&"stamina") == 0.0, "Pull depletion honors the shared half-second recovery delay")
	await fixture.advance(12)
	check.call(run_state.meter_value(&"stamina") > 0.0, "Neutral input allows recovery after the delay")
	Input.action_press("move_back")
	await fixture.advance(6)
	check.call(bike.speed() > 0.0 and lines.size() == 1, "New press resumes pull without replaying dialogue")
	Input.action_release("move_back")
	await fixture.advance(12)

	# Pull toward the back of the existing barrier using the same bike and player.
	bike.position = Vector3(0, 0.05, -12.5)
	bike.rotation.y = 0.0
	run_state.change_meter(&"stamina", 100.0)
	await fixture.advance(8)
	await _drive("move_back", 140)
	check.call(bike.position.z < -11.25 and bike.position.z > -11.4 and bike.speed() < 0.05
		and player.global_position.z < -10.6, "Barrier stops backward pull and attached player stays on the safe side")
	var contact := bike.position
	await _drive("move_forward", 35)
	check.call(bike.position.z < contact.z - 0.5, "Forward pushing frees the bike after blocked pulling")
	await _press(KEY_G)
	check.call(bike.mode == Motorcycle.Mode.PARKED and not interaction.has_vehicle(),
		"G safely releases the bike after pulling")
	run_state.start_new_run()
	run_state.request_dialogue_once(&"motorcycle_pull_low_stamina", Motorcycle.PULL_LINE)
	check.call(lines.size() == 2, "A new run clears one-shot dialogue history")


func _check_recovery(ticks: int, label: String) -> void:
	var before := run_state.meter_value(&"stamina")
	var pending: float = run_state.snapshot().stamina_delay_remaining
	await fixture.advance(ticks)
	var elapsed := float(ticks) / Engine.physics_ticks_per_second
	var expected := minf(run_state.meter_bounds(&"stamina").y,
		before + run_state.balance.stamina_recovery_per_second * maxf(0.0, elapsed - pending))
	check.call(is_equal_approx(run_state.meter_value(&"stamina"), expected), label)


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
