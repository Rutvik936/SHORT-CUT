extends SceneTree

const Chapter := preload("res://scenes/chapters/office_to_temple_escape.tscn")
const Journey := preload("res://tests/safe_jungle_check.gd")
const Exit := preload("res://scripts/chapters/temple_daylight_exit.gd")
const Dawn := preload("res://scripts/chapters/temple_dawn.gd")

var journey: Journey
var dawn: Dawn
var camera: Camera3D
var assertions := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	journey = Journey.new()
	journey.fixture = Journey.Fixture.new(self, Chapter)
	journey.fixture.setup()
	if "--startup-check" in OS.get_cmdline_user_args():
		await journey.fixture.advance(12)
		var system: Dawn = journey.fixture.room.get_node("TempleDawn")
		var ok := root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility" \
			and system.route.night_mesh != null and not system.active and system.canister == null
		print("B10.6 startup window=", root.size, " renderer=", RenderingServer.get_current_rendering_method(), " ready=", ok)
		await journey.fixture.cleanup()
		quit(0 if ok else 1)
		return
	journey.check = _check
	await journey._prepare(false)
	journey.finale = journey.opening.get_node("JungleFinalPursuit")
	journey.finale.safe_jungle_ready.connect(func(payload): journey.safe_handoffs.append(payload))
	if not await journey._ride(true):
		quit(1)
		return
	await journey._brake_and_detour()
	if not journey.check_cp4():
		quit(1)
		return
	await journey._normal_route()
	if not journey.jungle.retry_jungle():
		quit(1)
		return
	await journey.fixture.advance(4)
	var loop = journey.opening.get_node("JungleLoop")
	dawn = journey.opening.get_node("TempleDawn")
	camera = journey.opening.player.camera
	journey._key(KEY_E)
	await journey.fixture.advance(45)
	if journey.opening.interaction.has_vehicle() or journey.bike.fuel != 0.0:
		printerr("Original Bullet did not stay parked and empty.")
		quit(1)
		return
	var start: Vector3 = journey.chase.road.to_local(journey.bike.global_position)
	var original_pose := journey.bike.global_transform
	print("Actual empty Bullet stop:", start, " fuel=", journey.bike.fuel)
	var arrival := _distance(loop.ghat.roads[0], start.z)
	var approaches := [arrival, arrival, arrival + _distance(loop.ghat.roads[1], -INF, -1513.0)]
	for i in range(3):
		print("From stop through ", loop.ghat.ROAD_KEYS[i + 1], " to existing tip: ",
			approaches[i] + _distance(loop.ghat.roads[i + 1]))
	var saved := await _enter_temple(loop)
	if saved.is_empty():
		quit(1)
		return
	if "--inspect" in OS.get_cmdline_user_args():
		print("B10.6 inspection starts at Pandit ji with the actual Bullet still empty at its original stop.")
		print("Talk, select Rest, then use the mattress. At dawn talk to Pandit ji again.")
		print("Window=", root.size, " renderer=", RenderingServer.get_current_rendering_method())
		journey.check = Callable()
		return
	var finished := await _play_dawn(loop, saved, original_pose, start)
	journey.check = Callable()
	await journey.fixture.cleanup()
	print("B10.6: ", assertions - failures, " passed, ", failures, " failed")
	quit(0 if finished and failures == 0 else 1)


func _distance(path: PackedVector3Array, start := INF, end := -INF) -> float:
	if start == -INF:
		start = INF
	var distance := 0.0
	for i in range(1, path.size()):
		if path[i - 1].z <= start and path[i].z >= end:
			distance += path[i - 1].distance_to(path[i])
	return distance


func _ride(loop, start: Vector3, with_detour: bool) -> bool:
	var path := PackedVector2Array([Vector2(start.x, start.z)])
	for point: Vector3 in loop.ghat.roads[0]:
		if point.z < start.z - 0.7 and point.z >= -1483.5:
			var planar := Vector2(point.x, point.z)
			if path[-1].distance_to(planar) >= 0.6:
				path.append(planar)
	path.append_array(PackedVector2Array([Vector2(-3.6, -1485.1), Vector2(-5.3, -1486.9),
		Vector2(-7.3, -1488.55), Vector2(-9.45, -1489.7)]))
	for point: Vector3 in loop.ghat.roads[2]:
		if point.x < -10.0 and point.z > Exit.APPROACH.y:
			var planar := Vector2(point.x, point.z)
			if path[-1].distance_to(planar) >= 0.6:
				path.append(planar)
	path.append(Exit.APPROACH)
	path.append(Exit.BEND)
	if with_detour:
		path.append_array(PackedVector2Array([Vector2(-37.0, Exit.EXIT_Z + 0.7),
			Vector2(-42.0, Exit.EXIT_Z + 0.7), Vector2(-47.0, Exit.EXIT_Z)]))
	path.append(Vector2(-62, Exit.EXIT_Z))
	var bike := journey.bike
	var road := journey.chase.road
	journey._key(KEY_F)
	await journey.fixture.advance(2)
	var index := 1
	var distance := 0.0
	var restarts := 0
	var backtrack := 0.0
	var reached := false
	var last := road.to_local(bike.global_position)
	for tick in 1700:
		var local := road.to_local(bike.global_position)
		var point := Vector2(local.x, local.z)
		if dawn.ending_started:
			reached = true
			distance += last.distance_to(local)
			break
		distance += last.distance_to(local)
		last = local
		var first_stop := restarts == 0 and local.z < -1481.5
		var second_stop := with_detour and restarts == 1 and local.x < -39.0
		if first_stop or second_stop:
			Input.action_release("move_forward")
			if second_stop:
				Input.action_release("move_left")
				Input.action_release("move_right")
			Input.action_press("move_back")
			await journey.fixture.advance(42)
			if second_stop:
				var before_reverse := road.to_local(bike.global_position)
				distance += last.distance_to(before_reverse)
				await journey.fixture.advance(132)
				last = road.to_local(bike.global_position)
				backtrack = before_reverse.distance_to(last)
				distance += backtrack
			Input.action_release("move_back")
			if with_detour:
				await journey.fixture.advance(300 if first_stop else 180)
			journey._key(KEY_F)
			await journey.fixture.advance(240 if with_detour else 90)
			var engine_was_off := not bike.engine_running
			journey._key(KEY_F)
			await journey.fixture.advance(2)
			if not engine_was_off or not bike.engine_running:
				break
			restarts += 1
		while index < path.size() - 1:
			var offset := point - path[index]
			var segment := (path[index] - path[index - 1]).normalized()
			if offset.length() >= maxf(1.4, bike.speed() * 0.32) and (offset.length() > 4.0 or offset.dot(segment) < 0.1):
				break
			index += 1
		var to_target := (path[index] - point).normalized()
		var forward := -bike.global_basis.z
		var angle := Vector2(forward.x, forward.z).angle_to(to_target)
		Input.action_release("move_left")
		Input.action_release("move_right")
		if absf(angle) > 0.01:
			Input.action_press("move_right" if angle > 0 else "move_left", minf(absf(angle) * 3.0, 1.0))
		Input.action_press("move_forward")
		if absf(angle) > 0.37 and bike.speed() > 5.2:
			Input.action_release("move_forward")
		await journey.fixture.advance(1)
	journey._release_drive()
	print("Day route ", "detour" if with_detour else "direct", " reached=", reached,
		" restarts=", restarts, " reverse metres=", backtrack, " distance=", distance,
		" fuel=", bike.fuel, " at=", road.to_local(bike.global_position))
	return reached and restarts == (2 if with_detour else 1) and bike.fuel >= 2.0 \
		and (not with_detour or backtrack >= 1.5)


func _enter_temple(loop) -> Dictionary:
	var road := journey.chase.road
	loop.onward_seen = true
	journey.fixture.place_player(road.to_global(loop.ghat.standing_position(Vector2(-10, -1583))) + Vector3.UP * 0.05)
	journey.state.change_meter(&"bladder", 30.0 - journey.state.meter_value(&"bladder"))
	await journey.fixture.advance(12)
	var store := journey.jungle.checkpoint
	if not store.has_checkpoint(Dawn.Escape.CP.CP6):
		printerr("Failed to establish CP6 at existing approach")
		return {}
	var checkpoint: Dictionary = store._checkpoints[Dawn.Escape.CP.CP6]
	journey.fixture.place_player(dawn.to_global(Vector3(0, 0.61, -0.025)))
	dawn.escape._advance()
	await _place_at(Vector3(-1.55, 0.6, -10.5), dawn.pandit.interaction_point.global_position)
	if not dawn.escape.arrived:
		printerr("Could not activate sanctuary at the actual threshold.")
		return {}
	return checkpoint


func _play_dawn(loop, saved: Dictionary, original_pose: Transform3D, start: Vector3) -> bool:
	var safe := dawn.safe
	var rest := dawn.rest
	safe.subtitle.duration = 0.12
	safe.subtitle.clear()
	dawn.escape._advance()
	await _interact()
	await journey.fixture.advance(140)
	var select := InputEventKey.new()
	select.pressed = true
	select.physical_keycode = KEY_3
	dawn.pandit._input(select)
	await journey.fixture.advance(35)
	_check(rest.seva.rest_permitted, "Ordinary conversation grants Rest", str([dawn.pandit.main_started,
		dawn.pandit.main_complete, dawn.pandit.choices.visible, safe.subtitle.text, safe.pending_lines, dawn.interaction._target()]))
	await _sleep()
	await journey.fixture.advance(605)
	_check(rest.concern_interrupted and not rest.dawn_ready and not journey.jungle.daylight_active,
		"First low-pressure sleep interrupts without changing nighttime state")
	await _sleep()
	await journey.fixture.advance(565)
	_check(rest.sleeping and not rest.dawn_ready and rest.blackout.color.a > 0.0
		and journey.jungle.daylight_active and dawn.world.environment.ambient_light_energy > dawn.night.ambient_energy,
		"Morning light blends during final sleep fade")
	await journey.fixture.advance(45)
	_check(rest.dawn_ready and dawn.active and journey.opening.player.is_physics_processing()
		and journey.opening.player.is_processing_unhandled_input() and dawn.interaction.is_physics_processing(),
		"Dawn wakes the player with controls and interactions")
	_check(not loop.is_physics_processing() and not rest.mother.is_physics_processing()
		and rest.get_selected_haveli_route() == &"" and dawn.escape.hunt.hunt_finished
		and not dawn.escape.hunt.combat.ghost.visible and not dawn.escape.temple.bell.playing,
		"Nighttime loop, route, ghost and mother processes are suppressed at dawn")
	_check(dawn.route.visual.mesh == dawn.route.day_mesh and dawn.route.collision.shape == dawn.route.day_shape
		and dawn.route.apron.collision_layer == 1 and not dawn.ending_started, "Only the daytime road is opened")
	var before: Dictionary = journey.state.snapshot()
	var original_canister: Dictionary = journey.jungle.canister.capture_checkpoint()
	await _place_at(Vector3(-1.55, 0.6, -10.5), dawn.pandit.interaction_point.global_position)
	await _interact()
	var spoken: Array[String] = []
	for tick in 100:
		var line: String = safe.subtitle.text
		if Dawn.FAREWELL.has(line) and not spoken.has(line):
			spoken.append(line)
		if dawn.reward_given:
			break
		await journey.fixture.advance(1)
	_check(spoken == Dawn.FAREWELL and dawn.reward_given and before == journey.state.snapshot()
		and not rest.seva.accepted and dawn.canister.remaining_fuel == 20.0,
		"E plays all six farewell lines, then grants exactly 20 fuel independent of optional seva and rewards")
	if not dawn.reward_given:
		return false
	var reward := dawn.canister
	await _interact()
	_check(dawn.canister == reward and journey.bike.fuel == 0 and journey.jungle.canister.capture_checkpoint() == original_canister,
		"Repeat E keeps the same reward, original canister and empty tank")
	await journey.fixture.advance(15)
	await _aim_and_interact(reward.global_position)
	_check(dawn.interaction.carried_prop == reward, "Standard look and E picks up the morning canister")
	camera.look_at(camera.global_position + Vector3(1, -0.24, 0))
	await journey.fixture.advance(4)
	journey._key(KEY_G)
	await journey.fixture.advance(22)
	_check(not reward.is_carried and not reward.spent, "G drops a recoverable canister")
	await _aim_and_interact(reward.global_position)
	_check(reward.is_carried, "Dropped canister is recoverable with E")
	var walked := await _walk_back(loop, start)
	_check(walked > 0.0 and reward.is_carried and journey.bike.global_transform.is_equal_approx(original_pose),
		"Carrying route reaches the same parked Bullet, unchanged since parking", str([walked, original_pose.origin, journey.bike.global_position]))
	if walked <= 0.0:
		return false
	_check(dawn.last_objective == "Refuel your motorcycle." and not dawn.ending_started, "Bike proximity requests manual refuelling",
		str([dawn.last_objective, journey.opening.player.global_position.distance_to(journey.bike.global_position)]))
	Input.action_press("interact")
	await journey.fixture.advance(60)
	Input.action_release("interact")
	var partial := journey.bike.fuel
	await journey.fixture.advance(15)
	_check(partial > 6.5 and partial < 6.8 and journey.bike.fuel == partial and reward.is_carried
		and is_equal_approx(partial + reward.remaining_fuel, 20.0),
		"Interrupted refuelling preserves transferred fuel and the remaining supply")
	var remaining := reward.remaining_fuel
	journey.bike.fuel = journey.bike.fuel_capacity - 0.25
	var accepted := reward.transfer_fuel(journey.bike, remaining)
	_check(is_equal_approx(accepted, 0.25) and is_equal_approx(journey.bike.fuel, journey.bike.fuel_capacity)
		and is_equal_approx(reward.remaining_fuel, remaining - 0.25), "Capacity stops transfer and leaves surplus in the canister")
	journey.bike.fuel = partial
	reward.remaining_fuel = remaining
	Input.action_press("interact")
	await journey.fixture.advance(125)
	Input.action_release("interact")
	_check(is_equal_approx(journey.bike.fuel, 20.0) and is_equal_approx(journey.bike.fuel, journey.bike.fuel_capacity)
		and reward.spent and not reward.is_carried and dawn.refuelled
		and not journey.bike.engine_running and journey.opening.interaction.vehicle == null,
		"Hold E resumes transfer without auto-mounting, starting or creating fuel")
	var previous_loops: int = loop.completed_loops
	await _aim_and_interact(journey.bike.global_position + Vector3.UP * 1.45)
	_check(journey.opening.interaction.vehicle == journey.bike and not dawn.ending_started, "Normal E mounts the original Bullet",
		str([dawn.interaction._target(), journey.bike.is_on_floor(), journey.bike.mode]))
	var with_detour := "--fuel-detour" in OS.get_cmdline_user_args()
	var reached := await _ride(loop, start, with_detour)
	_check(reached and dawn.ending_started and loop.completed_loops == previous_loops and not loop.ending.running,
		"Full day ride reaches the exit with at least 2 fuel after the required stops, restarts and selected route")
	if not dawn.ending_started:
		return false
	var reunion := dawn.reunion
	var lines: Array[String] = []
	for tick in 1310:
		var line := reunion.subtitles.text
		if not line.is_empty() and not lines.has(line):
			lines.append(line)
		if reunion.card.is_visible_in_tree():
			break
		await journey.fixture.advance(1)
	var labels := reunion.card.get_child(0).get_children()
	_check(lines == Dawn.Reunion.LINES and reunion.card.is_visible_in_tree() and reunion.camera.current
		and labels[0].is_visible_in_tree() and labels[1].is_visible_in_tree()
		and labels[0].text == "SURVIVED" and labels[1].text == "You survived the night.\nBut the curse still lives on."
		and dawn.reunion == reunion and journey.jungle._flags == saved.world.jungle.flags,
		"Hospital subtitle sequence and single SURVIVED card preserve unresolved story flags")
	var store := journey.jungle.checkpoint
	_check(store.retry(Dawn.Escape.CP.CP6), "Existing CP6 retries after the ending")
	await journey.fixture.advance(3)
	var canister_at_retry: Dictionary = journey.jungle.canister.capture_checkpoint()
	var saved_canister: Dictionary = saved.world.jungle.canister
	_check(not dawn.active and not rest.dawn_ready and not dawn.ending_started and dawn.canister == null
		and not journey.jungle.daylight_active and loop.is_physics_processing() and rest.mother.is_physics_processing()
		and dawn.route.visual.mesh == dawn.route.night_mesh and dawn.route.collision.shape == dawn.route.night_shape
		and dawn.route.apron.collision_layer == 0 and not dawn.route.apron.visible and camera.current
		and journey.state.snapshot() == saved.run and journey.bike.global_transform.is_equal_approx(original_pose),
		"Retry restores original terrain, nighttime triggers, camera, parked Bullet and CP6 snapshot")
	_check(not is_instance_valid(reward) and not dawn.reward_given and not dawn.farewell_started and not dawn.refuelled
		and is_zero_approx(journey.bike.fuel) and canister_at_retry.remaining_fuel == saved_canister.remaining_fuel
		and canister_at_retry.spent == saved_canister.spent and canister_at_retry.pickup_enabled == saved_canister.pickup_enabled
		and canister_at_retry.refuelling_enabled == saved_canister.refuelling_enabled,
		"CP6 clears the 20-unit morning reward and restores the original nighttime fuel state")
	await _check_farewell_after_retry()
	await _check_exit_recovery()
	return true


func _check_farewell_after_retry() -> void:
	dawn._fade_to_dawn(1.0)
	dawn._wake()
	await _place_at(Vector3(-1.55, 0.6, -10.5), dawn.pandit.interaction_point.global_position)
	await _interact()
	for tick in 100:
		if dawn.reward_given:
			break
		await journey.fixture.advance(1)
	var new_reward := dawn.canister
	_check(is_instance_valid(new_reward) and new_reward.remaining_fuel == 20.0 and is_zero_approx(journey.bike.fuel),
		"A fresh farewell after Retry gives one new full 20-unit morning canister")
	await _interact()
	_check(is_instance_valid(new_reward) and dawn.canister == new_reward and new_reward.remaining_fuel == 20.0,
		"Repeated morning interaction after Retry cannot create another reward")
	_check(journey.jungle.checkpoint.retry(Dawn.Escape.CP.CP6), "CP6 retries after the second farewell")
	await journey.fixture.advance(3)


func _check_exit_recovery() -> void:
	var store := journey.jungle.checkpoint
	var bike := journey.bike
	var road := journey.chase.road
	var center := Vector3(Exit.EXIT_X - 0.8, dawn.route._road_level(Exit.EXIT_X - 0.8), Exit.EXIT_Z)
	# Use the live chapter gate and original bike for rejection probes, then drive both recovery cases.
	bike.global_position = road.to_global(center)
	dawn.previous_bike = center + Vector3.RIGHT
	_check(not dawn._try_daylight_exit() and dawn.reunion == null, "Nighttime rejects the Road B exit even at valid coordinates")
	dawn._fade_to_dawn(1.0)
	dawn._wake()
	dawn.refuelled = true
	journey.fixture.place_player(road.to_global(center))
	dawn.previous_bike = center + Vector3.RIGHT
	_check(not dawn._try_daylight_exit() and dawn.reunion == null, "An on-foot attempt cannot activate the exit")
	_check(dawn.route.exit_position_rejection(Vector3(center.x, center.y, -1573.0)) == "outside the Road B lane"
		and not dawn.route.exit_position_rejection(Vector3(28.0, 5.0, -1580.0)).is_empty()
		and not dawn.route.exit_position_rejection(Vector3(53.0, 2.4, -1493.0)).is_empty()
		and not dawn.route.exit_position_rejection(center + 3.0 * Vector3.UP).is_empty()
		and not dawn.route.exit_position_rejection(Vector3(Exit.ROAD_END - 0.1, center.y, center.z)).is_empty(),
		"Unrelated roads, wrong height and positions beyond the runout are rejected")
	var ready := await _stage_exit_bike(Exit.EXIT_X + 0.035, Exit.EXIT_Z)
	_check(ready, "Slow-crossing probe mounts the original Bullet on the road")
	if not ready:
		return
	dawn.refuelled = false
	bike._speed = 1.5
	Input.action_press("move_forward")
	await journey.fixture.advance(6)
	Input.action_release("move_forward")
	_check(road.to_local(bike.global_position).x < Exit.EXIT_X and not dawn.ending_started,
		"A moving original Bullet cannot exit before morning refuelling")
	_check(store.retry(Dawn.Escape.CP.CP6), "CP6 resets after an invalid exit attempt")
	dawn._fade_to_dawn(1.0)
	dawn._wake()
	dawn.refuelled = true
	ready = await _stage_exit_bike(Exit.EXIT_X + 0.035, Exit.EXIT_Z)
	if not ready:
		_check(false, "Slow-crossing probe can mount after CP6")
		return
	bike._speed = 0.18
	var started_east := road.to_local(bike.global_position).x > Exit.EXIT_X
	Input.action_press("move_forward", 0.001)
	for tick in 480:
		if road.to_local(bike.global_position).x < Exit.EXIT_X:
			break
		await journey.fixture.advance(1)
	var slow_position := road.to_local(bike.global_position)
	_check(started_east and slow_position.x < Exit.EXIT_X and bike.speed() <= Dawn.MIN_EXIT_SPEED and not dawn.ending_started,
		"Slow crossing leaves the rider in control beyond the old trigger plane", str([slow_position, bike.speed()]))
	Input.action_press("move_forward")
	await journey.fixture.advance(12)
	Input.action_release("move_forward")
	_check(dawn.ending_started and dawn.reunion != null, "Accelerating west after a slow crossing starts the hospital")
	_check(store.retry(Dawn.Escape.CP.CP6), "CP6 clears the slow-crossing hospital sequence")
	dawn._fade_to_dawn(1.0)
	dawn._wake()
	dawn.refuelled = true
	ready = await _stage_exit_bike(Exit.EXIT_X + 0.22, Exit.EXIT_Z + Exit.HALF_WIDTH + 0.3)
	if not ready:
		_check(false, "Off-center probe can mount on the rideable shoulder")
		return
	bike._speed = 1.1
	Input.action_press("move_forward")
	await journey.fixture.advance(12)
	var shoulder := road.to_local(bike.global_position)
	_check(shoulder.x < Exit.EXIT_X and absf(shoulder.z - Exit.EXIT_Z) >= Exit.HALF_WIDTH and not dawn.ending_started,
		"An off-center crossing misses the initial boundary and stays in gameplay", str(shoulder))
	Input.action_press("move_right")
	await journey.fixture.advance(29)
	Input.action_release("move_right")
	Input.action_release("move_forward")
	_check(dawn.ending_started and dawn.reunion != null, "Steering westward into the lane recovers the missed crossing",
		str(road.to_local(bike.global_position)))
	var instance := dawn.reunion
	_check(instance != null and not dawn._try_daylight_exit() and dawn.reunion == instance,
		"An accepted exit cannot create a duplicate hospital or ending")
	_check(store.retry(Dawn.Escape.CP.CP6), "CP6 retries after a recovered exit")
	await journey.fixture.advance(3)
	_check(dawn.reunion == null and not dawn.ending_started and not dawn.refuelled
		and not journey.jungle.daylight_active and dawn.route.collision.shape == dawn.route.night_shape
		and dawn.route.apron.collision_layer == 0 and camera.current, "Retry restores nighttime and clears recovered exit state")


func _stage_exit_bike(x: float, z: float) -> bool:
	var bike := journey.bike
	var road := journey.chase.road
	var ground := road.to_global(Vector3(x, dawn.route._road_level(x), z))
	journey.fixture.place_player(ground + Vector3.RIGHT * 2.0 + Vector3.UP)
	bike.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), ground + Vector3.UP * 0.3)
	bike.velocity = Vector3.ZERO
	await journey.fixture.advance(24)
	if not bike.begin_use(dawn.interaction, false):
		return false
	bike.refuel(10.0)
	bike.handle_action(&"bike_engine")
	return true


func _sleep() -> void:
	await _place_at(Vector3(7.02, 0.6, -1.53), dawn.rest.mattress.global_position)
	await _interact()


func _walk_back(loop, start: Vector3) -> float:
	var path: Array[Vector3] = []
	for point: Vector3 in [Vector3(0, 0.6, -10.4), Vector3(0, 0.6, -8.95), Vector3(0, 0.6, 0),
			Vector3(0, 0, 7.85), Vector3(0, 0, 10.0)]:
		path.append(dawn.to_global(point))
	var road := journey.chase.road
	for point: Vector2 in [Vector2(-19, -1586.25), Vector2(-16, -1585), Vector2(-12, -1584),
			Vector2(-10.25, -1582.3), Vector2(-9.7, -1580.2)]:
		path.append(road.to_global(loop.ghat.standing_position(point)))
	for route in [4, 1, 0]:
		var points: PackedVector3Array = loop.ghat.roads[route]
		for index in range(points.size() - 1, -1, -1):
			var point := points[index]
			if (route == 1 and point.z < -1542.05) or (route == 0 and point.z > start.z - 3.5):
				continue
			var global_point := road.to_global(point)
			if path[-1].distance_to(global_point) >= 1.0:
				path.append(global_point)
	path.append(road.to_global(start + Vector3.FORWARD * 1.75))
	var player := journey.opening.player
	var last := player.global_position
	var distance := 0.0
	Input.action_press("move_forward")
	for index in path.size():
		var point := path[index]
		var reach := 0.42 if index == path.size() - 1 else 0.27
		var reached := false
		for tick in 430:
			var here := player.global_position
			var offset := point - here
			offset.y = 0.0
			distance += here.distance_to(last)
			last = here
			if offset.length() < reach:
				reached = true
				break
			player.rotation.y = atan2(-offset.x, -offset.z)
			camera.rotation = Vector3.ZERO
			await journey.fixture.advance(1)
		if not reached:
			Input.action_release("move_forward")
			printerr("Walking route blocked from ", road.to_local(player.global_position), " to ", road.to_local(point))
			return -1.0
	Input.action_release("move_forward")
	await journey.fixture.advance(4)
	print("Continuous walking distance with canister: ", distance)
	return distance


func _place_at(local: Vector3, target: Vector3) -> void:
	journey.fixture.place_player(dawn.to_global(local + Vector3.UP * 0.025))
	await journey.fixture.advance(10)
	camera.look_at(target)


func _aim_and_interact(target: Vector3) -> void:
	camera.look_at(target)
	await _interact()


func _interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	dawn.interaction.queue_input(event)
	await journey.fixture.advance(3)


func _check(ok: bool, label: String, details := "") -> void:
	assertions += 1
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label, " ", details)
