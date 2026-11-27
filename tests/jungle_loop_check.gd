extends "res://tests/safe_jungle_check.gd"

const Loop := preload("res://scripts/chapters/jungle_loop.gd")
const APPROACHES := [
	[Vector2(5, 1495), Vector2(1, 1537), Vector2(2, 1547), Vector2(6, 1554), Vector2(13, 1559), Vector2(22, 1562), Vector2(33, 1563), Vector2(39.5, 1561)],
	[Vector2(9, 1533), Vector2(18, 1532), Vector2(26, 1535), Vector2(33, 1533), Vector2(39.5, 1530)],
	[Vector2(9, 1512), Vector2(18, 1512), Vector2(26, 1509), Vector2(33, 1509), Vector2(39.5, 1515)],
]
const ONWARD := [Vector2(0, 1543), Vector2(-11, 1543), Vector2(-16, 1546), Vector2(-21, 1552), Vector2(-28, 1556), Vector2(-35, 1553)]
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
	await _sprint_policy()
	await _terrain_checks()
	await _bike_on_grade()
	if not await _onward_and_partial():
		return false
	if not await _five_loops():
		return false
	if not await _repeat_one_road():
		return false
	await _sprint_through_crossing()
	await _jump_through_crossing()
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

func _terrain_checks() -> void:
	for index in APPROACHES.size():
		var points: Array = APPROACHES[index]
		var valid := true
		for segment in range(1, points.size()):
			var from: Vector2 = points[segment - 1]
			var to: Vector2 = points[segment]
			var samples := ceili(from.distance_to(to))
			for sample in range(samples + 1):
				var point := from.lerp(to, float(sample) / samples)
				var hit := _ground_at(point)
				if hit.is_empty() or not loop.ghat.walkable(Vector2(point.x, -point.y)) or hit.normal.y < 0.79:
					valid = false
		check.call(valid, "Road %s has a continuous traversable collision surface along its surveyed centre" % "ABC"[index])
	var uphill := _ground_at(Vector2(-35, 1553))
	var downhill := _ground_at(Vector2(29, 1510))
	check.call(not uphill.is_empty() and not downhill.is_empty() and uphill.position.y > 2.6 and downhill.position.y < -1.2,
		"Genuine path rises over 2.6 m and the ghat road descends over 1.2 m")
	var hill := _ground_at(Vector2(26, 1545), 20)
	check.call(not hill.is_empty() and hill.position.y >= 8 and not loop.ghat.walkable(Vector2(26, -1545)),
		"The hill separating the forest cut from the main road has physical height")
	var entry_floor := _ground_at(Vector2(entry.player.origin.x, -chase.road.to_local(entry.player.origin).z))
	check.call(not entry_floor.is_empty() and absf(entry_floor.position.y - entry.player.origin.y) < 0.09,
		"The original CP5 location continues to have grounded collision")
	for point: Vector2 in [Vector2(10.5, 1480), Vector2(11, 1523), Vector2(11, 1555)]:
		var flat := _ground_at(point)
		check.call(not flat.is_empty() and absf(flat.position.y) < 0.04 and flat.normal.y > 0.98,
			"Parking and relief point %s retains level collision" % point)

	var forest_entry := _ground_at(Vector2(26, 1535))
	if not forest_entry.is_empty():
		fixture.place_player(forest_entry.position + Vector3.UP * 0.05)
		await fixture.advance(12)
		await _face(opening.player.global_position + Vector3.FORWARD * 12 + Vector3.UP * 1.6)
		Input.action_press("move_forward")
		for attempt in 3:
			Input.action_press("jump")
			await fixture.advance(32)
			Input.action_release("jump")
			await fixture.advance(20)
		Input.action_release("move_forward")
		check.call(chase.road.to_local(opening.player.global_position).z > -1544 and loop.completed_loops == 0,
			"Walking and repeated jumps into the central hillside cannot bypass the road or count as a loop")
		await _walk_segment(23, 1533)
		check.call(await _walk_segment(23, 1525.5) and loop.completed_loops == 0,
			"The timber road's forest pocket is walkable and stays outside loop progression")
	await _place(9, 1495)

func _ground_at(point: Vector2, from_height := 6.6) -> Dictionary:
	var local := Vector3(point.x, 0, -point.y)
	var world := chase.road.to_global(local)
	var ray := PhysicsRayQueryParameters3D.create(world + Vector3.UP * from_height, world - Vector3.UP * 4, 1,
		[opening.player.get_rid(), bike.get_rid()])
	return chase.road.get_world_3d().direct_space_state.intersect_ray(ray)

func _bike_on_grade() -> void:
	var bike_floor := _ground_at(Vector2(22, 1510))
	var player_floor := _ground_at(Vector2(22, 1512))
	if bike_floor.is_empty() or player_floor.is_empty():
		check.call(false, "Sloped bike road has reachable floor for both actors")
		return
	bike.global_position = bike_floor.position + Vector3.UP * 0.16
	bike.rotation.y = -PI / 2.0
	fixture.place_player(player_floor.position + Vector3.UP * 0.08)
	await fixture.advance(70)
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_G)
	await fixture.advance(5)
	var initial := bike.global_position
	Input.action_press("move_forward")
	await fixture.advance(105)
	Input.action_release("move_forward")
	await fixture.advance(20)
	var downhill := bike.global_position
	check.call(bike.mode == Motorcycle.Mode.PUSHING and downhill.x > initial.x + 2
		and downhill.y < initial.y - 0.16 and opening.interaction.vehicle == bike,
		"Original motorcycle pushes downhill and follows the continuous grade")
	Input.action_press("move_back")
	await fixture.advance(90)
	Input.action_release("move_back")
	await fixture.advance(20)
	check.call(bike.global_position.x < downhill.x - 0.65 and bike.global_position.y > downhill.y + 0.06,
		"Pulling the same motorcycle back up the grade keeps traction")
	_key(KEY_G)
	await fixture.advance(8)
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(8)
	check.call(opening.interaction.vehicle == bike and bike.mode == Motorcycle.Mode.RIDING and bike.fuel == 0,
		"The original empty bike can be released and remounted on the slope")
	_key(KEY_E)
	await fixture.advance(14)
	check.call(not opening.interaction.has_vehicle() and opening.player.is_on_floor() and _identities_match(),
		"Existing exit clearance finds ground when dismounting on the slope",
		str([bike.mode, opening.player.is_on_floor(), opening.interaction.prompt.text]))
	jungle.retry_jungle()
	await _leave_bike()
	await _place(9, 1495)

func _jump_through_crossing() -> void:
	await _leave_bike()
	await _place(34.0, 1574)
	await _place(25.65, 1574)
	await fixture.advance(9)
	var camera: Camera3D = opening.player.get_node("Camera3D")
	await _face(opening.player.global_position + Vector3.LEFT * 5 + Vector3.UP * 1.6)
	var prop := PROP.instantiate()
	fixture.room.add_child(prop)
	opening.interaction.pick_up(prop)
	Input.action_press("move_forward")
	Input.action_press("jump")
	var ticks := 0
	while loop.completed_loops == 0 and ticks < 25:
		opening.player.apply_mouse_look(Vector2(8, 0))
		await fixture.advance(1)
		ticks += 1
	Input.action_release("jump")
	Input.action_release("move_forward")
	check.call(loop.completed_loops == 1 and opening.player.global_position.y > 0.15 and camera.current
		and opening.interaction.carried_prop == prop and prop.is_carried,
		"Jumping and rotating the view mid-crossing preserves height, camera and held identity")
	await fixture.advance(44)
	check.call(loop.completed_loops == 1 and opening.player.is_on_floor(),
		"Jump arrival lands without penetration or repeated progression")
	jungle.retry_jungle()
	prop.queue_free()

func _sprint_policy() -> void:
	var meter := &"stamina"
	var safe_start := finale.origin + finale.clearing_distance
	await _place(0, safe_start - 12)
	await _face(opening.player.global_position + Vector3.BACK * 10 + Vector3.UP * 1.6)
	state.change_meter(meter, 100)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await fixture.advance(60)
	var earlier_spent := 100.0 - state.meter_value(meter)
	check.call(absf(earlier_spent - state.balance.sprint_drain_per_second) < 0.55,
		"Leaving the safe region restores the original sprint drain", earlier_spent)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _place(0, safe_start + 22)
	await _face(opening.player.global_position + Vector3.FORWARD * 10 + Vector3.UP * 1.6)
	state.change_meter(meter, 100)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await fixture.advance(60)
	check.call(absf(state.meter_value(meter) - 90.0) < 0.25
		and absf(opening.player.velocity.z + 6.0) < 0.1, "Safe sprint spends 10 stamina per second at unchanged sprint speed")
	var ticks := 60
	while not state.snapshot().sprint_exhausted and ticks < 620:
		await fixture.advance(1)
		ticks += 1
	check.call(ticks >= 598 and ticks <= 602 and state.meter_value(meter) < 0.01,
		"Full stamina supports about ten seconds of continuous sprint", ticks / 60.0)
	await fixture.advance(24)
	check.call(state.meter_value(meter) < 0.01 and absf(opening.player.velocity.z + 3.5) < 0.1,
		"Exhaustion falls back to walking during the unchanged recovery delay")
	await fixture.advance(36)
	check.call(absf(state.meter_value(meter) - 10) < 0.5 and absf(opening.player.velocity.z + 3.5) < 0.1,
		"Held sprint remains exhausted while stamina recovers at 20 per second")
	Input.action_release("sprint")
	await fixture.advance(2)
	Input.action_press("sprint")
	var recovered := state.meter_value(meter)
	await fixture.advance(6)
	check.call(state.meter_value(meter) < recovered and absf(opening.player.velocity.z + 6.0) < 0.1,
		"A fresh sprint press after recovery restores sprinting")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _place(0, 1495)

func _walk_segment(x: float, depth: float, crossover := false, view := 0) -> bool:
	var target := chase.road.to_global(Vector3(x, 0, -depth))
	var origin_count := loop.completed_loops
	await _face(target + Vector3.UP * opening.player.get_node("Camera3D").position.y)
	opening.player.rotate_y(view * PI / 2.0)
	var movement: String = ["move_forward", "move_right", "move_back"][view]
	var camera: Camera3D = opening.player.get_node("Camera3D")
	var heading := camera.global_basis
	Input.action_press(movement)
	var ticks := 0
	while ticks < 1700:
		var offset: Vector3 = opening.player.global_position - target
		offset.y = 0
		if offset.length() < 0.23 or loop.completed_loops != origin_count:
			break
		await fixture.advance(3)
		ticks += 3
	Input.action_release(movement)
	var arrived := ticks < 1700 and (not crossover or loop.completed_loops == origin_count + 1)
	check.call(arrived and (not crossover or view == 0 and loop.ending.running or camera.global_basis.is_equal_approx(heading)),
		"Walkable route waypoint (%s, %s)" % [x, depth])
	return arrived

func _onward_and_partial() -> bool:
	var parked := bike.global_transform
	if not await _walk_waypoints(ONWARD):
		return false
	check.call(loop.onward_seen and loop.completed_loops == 0 and bike.global_transform.is_equal_approx(parked),
		"Reserved onward branch is reachable with zero loops and the parked bike stays put")
	if not await _walk_waypoints(_reversed(ONWARD)):
		return false
	for route in range(3):
		var portion: Array = APPROACHES[route].slice(0, 3)
		if not await _walk_waypoints(portion):
			return false
		await fixture.advance(30)
		check.call(loop.completed_loops == 0 and not loop.armed, "Partial road %s and waiting leave the counter zero" % "ABC"[route])
		if not await _walk_waypoints(_reversed(portion)):
			return false
	if not await _approach(0) or not await _walk_segment(27.5, 1574):
		return false
	await fixture.advance(75)
	check.call(loop.armed and loop.completed_loops == 0 and not loop.ending.running,
		"An armed partial traversal and waiting near the seam cannot count")
	return await _walk_segment(35.3, 1576.6) and await _walk_segment(39.5, 1576.6) \
		and await _walk_segment(39.5, 1515) and await _walk_waypoints(_reversed(APPROACHES[2])) and await _walk_segment(9, 1495)

func _approach(route: int) -> bool:
	return await _walk_waypoints(APPROACHES[route]) and await _walk_segment(39.5, 1576.6) \
		and await _walk_segment(35.3, 1576.6)

func _walk_waypoints(points: Array) -> bool:
	for point: Vector2 in points:
		if not await _walk_segment(point.x, point.y):
			return false
	return true

func _reversed(points: Array) -> Array:
	var reversed := points.duplicate()
	reversed.reverse()
	return reversed

func _finish_lap(view := 0) -> bool:
	return await _walk_segment(28, 1574) and await _walk_segment(19, 1574, true, view)

func _return_to_landmark() -> bool:
	return await _walk_segment(18.1, 1491.4) and await _walk_segment(14.6, 1491.4) \
		and await _walk_segment(14.6, 1495.0) and await _walk_segment(9, 1495.0)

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
		var route := [0, 1, 2, 0, 1][count - 1] as int
		var start_tick := Engine.get_physics_frames()
		if not await _approach(route) or not await _finish_lap(route if count < 4 else 0):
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
			if not await _return_to_landmark():
				return false
			if count <= 3:
				var seconds := (Engine.get_physics_frames() - start_tick - 5) / 60.0
				print("B09.2 Road %s normal walking simulated duration: %.2f s" % ["ABC"[route], seconds])
				check.call(seconds >= 30 and seconds <= 45, "Road %s meets the 30–45 s target for a full landmark-to-landmark lap" % "ABC"[route], seconds)
			if count == 4:
				if not await _walk_waypoints(ONWARD):
					return false
				check.call(loop.completed_loops == 4 and not loop.ending.running, "Correct onward branch remains available after loop four")
				if not await _walk_waypoints(_reversed(ONWARD)) or not await _walk_segment(9, 1495):
					return false
	check.call(loop.ending.running and loop.ending.near_motorcycle and bike.global_transform.is_equal_approx(bike_pose)
		and safe.subtitle.text == Loop.Ending.REALIZATION and not camera.current and not opening.interaction.is_physics_processing(),
		"Fifth completed loop begins once and stages by the actual nearby parked motorcycle")
	await _ending_and_retry(true)
	prop.queue_free()
	return true

func _repeat_one_road() -> bool:
	await _leave_bike()
	var dismount_lane: float = opening.player.global_position.x
	if not await _walk_segment(dismount_lane, 1482) or not await _walk_segment(9, 1495):
		return false
	for count in range(1, 6):
		if not await _approach(0) or not await _finish_lap():
			return false
		if count < 5 and not await _return_to_landmark():
			return false
	check.call(loop.completed_loops == 5 and loop.ending.running, "Five input-driven repetitions of Road A alone still reach the ending")
	jungle.retry_jungle()
	check.call(loop.completed_loops == 0 and not loop.armed and not loop.westbound and not loop.ending.running,
		"CP5 clears the shared approach and ending state for all routes")
	return true

func _sprint_through_crossing() -> void:
	await _leave_bike()
	await _place(34.0, 1574)
	await _place(26.0, 1574)
	await _face(opening.player.global_position + Vector3.LEFT * 5 + Vector3.UP * 1.6)
	state.change_meter(&"stamina", 52 - state.meter_value(&"stamina"))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await fixture.advance(25)
	var stamina := state.meter_value(&"stamina")
	check.call(loop.completed_loops == 1 and absf(stamina - (52 - 25.0 / 6.0)) < 0.25,
		"A sprint through the seam spends its normal 10/s without refilling stamina", stamina)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await fixture.advance(65)
	check.call(loop.completed_loops == 1 and not loop.armed and not loop.westbound,
		"Standing in the arrival span cannot trigger a second crossing or ping-pong")
	await _place(11.3, 1523)
	_bladder(25)
	state.grant_item(RunState.WATER, 1, &"route_counter_water")
	var water := InputEventKey.new()
	water.physical_keycode = KEY_U
	water.pressed = true
	jungle._unhandled_key_input(water)
	check.call(loop.completed_loops == 1 and state.meter_value(&"bladder") == 50,
		"Drinking water after a loop preserves the shared count")
	_press_e()
	await fixture.advance(60)
	Input.action_release("interact")
	check.call(loop.completed_loops == 1 and state.meter_value(&"bladder") < 50,
		"Contextual relief after a loop preserves the shared count")
	jungle.retry_jungle()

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
	await _place(34, 1574)
	await _place(24.95, 1574)
	var original := bike.global_transform
	await _face(opening.player.global_position + Vector3.LEFT * 2 + Vector3.UP * 1.6)
	Input.action_press("move_forward")
	await fixture.advance(3)
	Input.action_release("move_forward")
	check.call(loop.completed_loops == 0 and loop.westbound and bike.global_transform.is_equal_approx(original),
		"Blocked arrival does not count, overlap the bike or relocate it")
	await _place(24.7, 1576)
	check.call(loop.completed_loops == 1 and bike.global_transform.is_equal_approx(original),
		"An adjacent clear arrival lane completes the same pending crossing once")
	jungle.retry_jungle()

func _push_pull() -> void:
	await _leave_bike()
	for pulling in [false, true]:
		var initial_loops := 4 if pulling else 0
		loop.completed_loops = initial_loops
		bike.global_position = chase.road.to_global(Vector3(34.2, 0.05, -1574))
		bike.rotation.y = -PI / 2 if pulling else PI / 2
		await _place(34.2, 1576)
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
		await fixture.advance(60)
		var expected_cost := bike.pull_stamina_per_second if pulling else bike.push_stamina_per_second
		check.call(absf((stamina - state.meter_value(&"stamina")) - expected_cost) < 0.6,
			"Motorcycle %s keeps its existing per-second stamina cost" % ("pulling" if pulling else "pushing"))
		var ticks := 60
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
	await _place(34, 1574)
	if not await _walk_segment(19, 1574, true):
		return
	check.call(loop.ending.running and not loop.ending.near_motorcycle and not opening.interaction.has_vehicle()
		and bike.global_transform.is_equal_approx(entry.bike.pose), "Fallback ending uses the rock with the original bike elsewhere")
	await _ending_and_retry(false)
	check.call(await _walk_segment(0, 1482) and await _walk_waypoints(ONWARD)
		and loop.onward_seen and loop.completed_loops == 0, "Correct onward route works after dismounted ending retry")
