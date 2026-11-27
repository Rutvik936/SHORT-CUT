extends "res://tests/safe_jungle_check.gd"

const Loop := preload("res://scripts/chapters/jungle_loop.gd")
var loop: Loop

func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	await _prepare(false)
	finale = opening.get_node("JungleFinalPursuit")
	safe = opening.get_node("SafeJungle")
	loop = opening.get_node("JungleLoop")
	finale.safe_jungle_ready.connect(func(payload): safe_handoffs.append(payload))
	safe.foundation_ready.connect(_record_entry)
	actor_ids = [opening.player.get_instance_id(), bike.get_instance_id(), jungle.canister.get_instance_id()]
	if not await _ride(true):
		return false
	await _brake_and_detour()
	if not check_cp4():
		return false
	check.call(not safe.active and loop.completed_loops == 0, "Loop is inactive before CP5")
	await _normal_route()
	if not safe.active or not jungle.retry_jungle():
		return false
	check.call(_identities_match() and loop.completed_loops == 0 and opening.interaction.vehicle == bike
		and state.snapshot() == entry.run and finale.phase == Phase.COMPLETE, "Item-free B08.6 handoff reaches the same mounted CP5 with zero loops")
	await _leave_bike()
	if not await _onward_and_partial():
		return false
	if not await _five_loops():
		return false
	await _blocked_destination()
	await _push_pull()
	await _dismounted_entry()
	loop = opening.get_node("JungleLoop")
	if not safe.active:
		return false
	await _detached_ending()
	return true

func _leave_bike() -> void:
	await fixture.advance(8)
	_key(KEY_E)
	await fixture.advance(5)

func _walk_segment(x: float, depth: float, crossover := false) -> bool:
	var target := chase.road.to_global(Vector3(x, 0, -depth))
	var origin_count := loop.completed_loops
	await _face(target + Vector3.UP * opening.player.get_node("Camera3D").position.y)
	Input.action_press("move_forward")
	var ticks := 0
	while ticks < 1700:
		var offset: Vector3 = opening.player.global_position - target
		offset.y = 0
		if offset.length() < 0.23 or loop.completed_loops != origin_count:
			break
		await fixture.advance(3)
		ticks += 3
	Input.action_release("move_forward")
	check.call(ticks < 1700 and (not crossover or loop.completed_loops == origin_count + 1),
		"Walkable route waypoint (%s, %s)" % [x, depth])
	return ticks < 1700 and (not crossover or loop.completed_loops == origin_count + 1)

func _onward_and_partial() -> bool:
	var parked := bike.global_transform
	if not await _walk_segment(0, 1554) or not await _walk_segment(-29, 1554):
		return false
	check.call(loop.onward_seen and loop.completed_loops == 0 and bike.global_transform.is_equal_approx(parked),
		"Reserved onward branch is reachable with zero loops and the parked bike stays put")
	if not await _walk_segment(0, 1554) or not await _walk_segment(0, 1574) or not await _approach():
		return false
	if not await _walk_segment(27.5, 1624):
		return false
	await fixture.advance(75)
	check.call(loop.armed and loop.completed_loops == 0 and not loop.ending.running,
		"An armed partial traversal and waiting near the seam cannot count")
	return await _walk_segment(35.3, 1626.6) and await _walk_segment(39.5, 1626.6)

func _approach() -> bool:
	return await _walk_segment(39.5, 1574) and await _walk_segment(39.5, 1626.6) \
		and await _walk_segment(35.3, 1626.6)

func _lap_from_return() -> bool:
	return await _return_to_road() and await _walk_segment(0, 1574) \
		and await _approach() and await _finish_lap()

func _finish_lap() -> bool:
	return await _walk_segment(28, 1624) and await _walk_segment(19, 1624, true)

func _return_to_road() -> bool:
	return await _walk_segment(18.1, 1491.4) and await _walk_segment(14.6, 1491.4) \
		and await _walk_segment(14.6, 1495.0) and await _walk_segment(0, 1495.0)

func _five_loops() -> bool:
	# Park the original bike in the landmark area. Use a separate ordinary held object.
	bike.global_position = chase.road.to_global(Vector3(10.6, 0.03, -1483))
	await fixture.advance(8)
	var bike_pose := bike.global_transform
	var canister_pose := jungle.canister.capture_checkpoint()
	var prop := PROP.instantiate()
	fixture.room.add_child(prop)
	opening.interaction.pick_up(prop)
	safe.restart_attempts = 2
	state.grant_item(RunState.WATER, 1, &"loop_probe")
	state.consume_item(RunState.WATER)
	state.record_decision(RunState.Decision.GOOD)
	_bladder(34)
	var saved := state.snapshot()
	var camera: Camera3D = opening.player.get_node("Camera3D")
	for count in range(1, 6):
		var start_tick := Engine.get_physics_frames()
		var success: bool
		if count == 1:
			success = await _walk_segment(35.3, 1626.6) and await _finish_lap()
		else:
			success = await _lap_from_return()
		if not success:
			return false
		await fixture.advance(5)
		var updated := state.snapshot()
		check.call(loop.completed_loops == count and _identities_match()
			and bike.global_transform.is_equal_approx(bike_pose) and bike.fuel == 0 and not bike.engine_running
			and opening.interaction.carried_prop == prop and prop.is_carried
			and jungle.canister.capture_checkpoint() == canister_pose
			and updated.inventory == saved.inventory and updated.karma == saved.karma
			and updated.meters.health == saved.meters.health and updated.meters.fear == saved.meters.fear
			and updated.meters.bladder == saved.meters.bladder and safe.restart_attempts == 2,
			"Loop %d preserves held object, parked bike, canister, items and run state" % count)
		if count < 5:
			check.call(not loop.ending.running and safe.subtitle.text == Loop.LINES[count - 1]
				and camera.current and opening.player.is_physics_processing()
				and absf(chase.road.to_local(opening.player.global_position).z + 1494) < 0.7,
				"Loop %d plays the approved line once and returns in the original view" % count)
			if count == 2:
				print("B09.2 walk-input lap simulated duration: %.2f s" % ((Engine.get_physics_frames() - start_tick) / 60.0))
			if count == 4:
				if not await _return_to_road() or not await _walk_segment(0, 1554) or not await _walk_segment(-29, 1554):
					return false
				check.call(loop.completed_loops == 4 and not loop.ending.running, "Correct onward branch remains available after loop four")
				if not await _walk_segment(0, 1554) or not await _walk_segment(0, 1495) \
						or not await _walk_segment(14.6, 1495) or not await _walk_segment(14.6, 1491.4) \
						or not await _walk_segment(18.1, 1491.4) or not await _walk_segment(25, 1494):
					return false
	check.call(loop.ending.running and loop.ending.near_motorcycle and bike.global_transform.is_equal_approx(bike_pose)
		and safe.subtitle.text == Loop.Ending.REALIZATION and not camera.current and not opening.interaction.is_physics_processing(),
		"Fifth completed loop begins once and stages by the actual nearby parked motorcycle")
	await _ending_and_retry(true)
	prop.queue_free()
	return true

func _ending_and_retry(mounted: bool) -> void:
	var ending := loop.ending
	var count := ending.get_child_count()
	var health := state.meter_value(&"health")
	state.grant_item(RunState.WATER, 1, &"ending_input_probe")
	var drink := InputEventKey.new()
	drink.physical_keycode = KEY_U
	drink.pressed = true
	jungle._unhandled_key_input(drink)
	check.call(state.quantity(RunState.WATER) == 1 and state.meter_value(&"health") == health,
		"Cinematic suspends item input while retaining the actual inventory")
	await fixture.advance(620)
	check.call(ending.phone.visible and ending.phone.text.contains("No Signal") and safe.subtitle.text == Loop.Ending.FAILED_CALL,
		"Sitting and failed call show No Signal and the approved line")
	await fixture.advance(290)
	check.call(not ending.phone.visible and safe.subtitle.text == Loop.Ending.KEEP_WALKING and ending.stage == 3,
		"Rutvik gets up and delivers the approved decision to keep walking")
	await fixture.advance(780)
	check.call(ending.stage == 5 and is_equal_approx(ending.elapsed, 28.0)
		and ending.card.visible and ending.curtain.color.a == 1 and ending.get_child_count() == count
		and state.meter_value(&"health") == health and not finale.ghost.ghost.visible,
		"Single 28-second sequence ends in black without death or Bhakshi")
	var title: Label = ending.card.get_child(0)
	var description: Label = ending.card.get_child(1)
	check.call(title.text == Loop.Ending.TITLE and description.text == Loop.Ending.DESCRIPTION
		and ending.retry_button.visible, "Ending presents the exact title, description and Retry control")
	print("B09.2 cinematic simulated duration: %.2f s" % ending.elapsed)
	ending.retry_button.pressed.emit()
	check.call(loop.completed_loops == 0 and not loop.onward_seen and not ending.running and not ending.card.visible
		and (opening.interaction.vehicle == bike) == mounted and opening.player.get_node("Camera3D").current
		and opening.interaction.is_physics_processing() and state.snapshot() == entry.run and _identities_match()
		and bike.global_transform.is_equal_approx(entry.bike.pose) and opening.player.global_transform.is_equal_approx(entry.player)
		and jungle.canister.capture_checkpoint() == entry.canister and safe.restart_attempts == 0 and safe.relief_pocket == -1
		and finale.phase == Phase.COMPLETE and chase.road.intensity == 0,
		"Retry restores exact CP5 attachment, poses, stats, inventory, controls and clear weather")

func _blocked_destination() -> void:
	await _leave_bike()
	bike.global_position = chase.road.to_global(Vector3(24.95, 0.05, -1494))
	await _place(34, 1624)
	await _place(24.95, 1624)
	var original := bike.global_transform
	await _face(opening.player.global_position + Vector3.LEFT * 2 + Vector3.UP * 1.6)
	Input.action_press("move_forward")
	await fixture.advance(3)
	Input.action_release("move_forward")
	check.call(loop.completed_loops == 0 and loop.westbound and bike.global_transform.is_equal_approx(original),
		"Blocked arrival does not count, overlap the bike or relocate it")
	await _place(24.7, 1626)
	check.call(loop.completed_loops == 1 and bike.global_transform.is_equal_approx(original),
		"An adjacent clear arrival lane completes the same pending crossing once")
	jungle.retry_jungle()

func _push_pull() -> void:
	await _leave_bike()
	for pulling in [false, true]:
		var initial_loops := 4 if pulling else 0
		loop.completed_loops = initial_loops
		bike.global_position = chase.road.to_global(Vector3(34.2, 0.05, -1624))
		bike.rotation.y = -PI / 2 if pulling else PI / 2
		await _place(34.2, 1626)
		await _face(bike.global_position + Vector3.UP)
		_key(KEY_G)
		await fixture.advance(8)
		var camera: Camera3D = opening.player.get_node("Camera3D")
		camera.rotate_y(0.27)
		var view := camera.rotation
		var pose_before: Vector3 = opening.player.global_position - bike.global_position
		var stamina := state.meter_value(&"stamina")
		var input := "move_back" if pulling else "move_forward"
		Input.action_press(input)
		var ticks := 0
		while loop.completed_loops == initial_loops and ticks < 1400:
			if state.meter_value(&"stamina") < 12:
				Input.action_release(input)
				await fixture.advance(315)
				Input.action_press(input)
			await fixture.advance(2)
			ticks += 2
		Input.action_release(input)
		check.call(loop.completed_loops == initial_loops + 1 and opening.interaction.vehicle == bike and bike.mode == Motorcycle.Mode.PUSHING
			and (opening.player.global_position - bike.global_position).is_equal_approx(pose_before)
			and camera.rotation.is_equal_approx(view) and state.meter_value(&"stamina") < stamina and _identities_match(),
			"Same bike, push pose, camera and stamina behavior survive %s crossing" % ("pulling" if pulling else "pushing"))
		if pulling and loop.ending.running:
			check.call(not loop.ending.near_motorcycle and not bike.is_physics_processing(),
				"Fifth loop while pulling safely suspends the attached original bike")
			await _ending_and_retry(true)
		else:
			jungle.retry_jungle()
		if not pulling:
			await _leave_bike()

func _detached_ending() -> void:
	# Stage approach into the fifth crossing. Full traversal and all five counters are covered above.
	loop.completed_loops = 4
	state.change_meter(&"health", 7 - state.meter_value(&"health"))
	_bladder(50)
	await _place(11.3, 1523)
	_press_e()
	await fixture.advance(45)
	Input.action_release("interact")
	state.drink_water()
	await _place(34, 1624)
	if not await _walk_segment(19, 1624, true):
		return
	check.call(loop.ending.running and not loop.ending.near_motorcycle and not opening.interaction.has_vehicle()
		and bike.global_transform.is_equal_approx(entry.bike.pose), "Fallback ending uses the rock with the original bike elsewhere")
	await _ending_and_retry(false)
	check.call(await _walk_segment(0, 1482) and await _walk_segment(0, 1554) and await _walk_segment(-29, 1554)
		and loop.onward_seen and loop.completed_loops == 0, "Correct onward route works after dismounted ending retry")
