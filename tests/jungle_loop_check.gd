extends "res://tests/safe_jungle_check.gd"

const Loop := preload("res://scripts/chapters/jungle_loop.gd")
const Layout := Loop.Layout
const REFERENCE := Vector2(-5.5, 1488)
var approaches: Array = []
var onward: Array = []
var loop: Loop

func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	await _prepare(false)
	finale = opening.get_node("JungleFinalPursuit")
	safe = opening.get_node("SafeJungle")
	loop = opening.get_node("JungleLoop")
	_build_routes()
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
	await _phase_b_spatial_contract()
	await _bike_on_grade()
	if not await _onward_and_partial():
		return false
	if not await _five_loops():
		return false
	if not await _repeat_one_road():
		return false
	await _sprint_through_crossing()
	await _jump_through_crossing()
	await _transition_retest()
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

func _build_routes() -> void:
	var a: Array = _waypoints(loop.ghat.roads[1], 0, -1577)
	var b: Array = _waypoints(loop.ghat.roads[2], 0, -1558)
	var c: Array = _waypoints(loop.ghat.roads[3], 0, -1490, 52.7)
	var trunk_c := _waypoints(loop.ghat.roads[1], 0, -1513)
	var trunk_true := _waypoints(loop.ghat.roads[1], 0, -1542)
	approaches = [a, b, trunk_c + c]
	onward = trunk_true + _waypoints(loop.ghat.roads[4], 0, -1578)

func _waypoints(path: PackedVector3Array, start: int, target_z: float, target_x := INF) -> Array:
	var end := start
	for index in range(start, path.size()):
		var offset := absf(path[index].z - target_z)
		var best := absf(path[end].z - target_z)
		if not is_inf(target_x):
			offset += absf(path[index].x - target_x)
			best += absf(path[end].x - target_x)
		if offset < best:
			end = index
	var points: Array = []
	for index in range(start, end + 1):
		var point := Vector2(path[index].x, -path[index].z)
		if points.is_empty() or point.distance_to(points[-1]) >= 2.1 or index == end:
			points.append(point)
	return points

func _place(x: float, depth: float) -> void:
	var ghat = opening.get_node("JungleLoop").ghat
	fixture.place_player(chase.road.to_global(ghat.standing_position(Vector2(x, -depth))) + Vector3.UP * 0.035)
	await fixture.advance(7)

func _terrain_checks() -> void:
	for index in loop.ghat.roads.size():
		var route: PackedVector3Array = loop.ghat.roads[index]
		var valid := true
		var distance := 0.0
		var previous := Vector3.ZERO
		var obstructions: Array = []
		var floor_samples: Array[Vector3] = []
		for spot: Vector3 in route:
			if not floor_samples.is_empty() and Vector2(spot.x - previous.x, spot.z - previous.z).length() < 0.46:
				continue
			var hit := _ground_at(Vector2(spot.x, -spot.z))
			if (hit.is_empty() or not loop.ghat.walkable(Vector2(spot.x, spot.z)) or hit.normal.y < 0.84
					or (hit.collider != loop.ghat.surface and spot.z < -1440.01)):
				valid = false
				if obstructions.size() < 5:
					obstructions.append([spot, hit.get("normal"), hit.get("collider")])
				continue
			if not floor_samples.is_empty():
				distance += floor_samples[-1].distance_to(hit.position)
			floor_samples.append(hit.position)
			previous = spot
		check.call(valid, "%s has continuous grounded collision along the approved centreline" % loop.ghat.ROAD_KEYS[index], str(obstructions))
		var high := -INF
		var low := INF
		var steep := Vector3.ZERO
		for n in range(6, floor_samples.size()):
			var change := floor_samples[n] - floor_samples[n - 6]
			var grade := 100.0 * change.y / Vector2(change.x, change.z).length()
			if grade > high:
				high = grade
				steep = floor_samples[n]
			low = minf(low, grade)
		print("B09.2 %s collision centreline %.2f m; grade min %.2f%%; max %.2f%% near %s" % [loop.ghat.ROAD_KEYS[index], distance, low, high, chase.road.to_local(steep)])
		var approved_up: float = [18.0, 21.0, 22.0, 20.0, 15.0][index]
		var approved_down: float = [0.0, 16.0, 18.0, 14.0, 0.0][index]
		check.call(high <= approved_up + 1.0 and low >= -approved_down - 1.0,
			"%s collision grade matches the approved envelope within one percentage point" % loop.ghat.ROAD_KEYS[index],
			str([low, high]))
	var hill := _ground_at(Vector2(-8, 1522), 34.0)
	check.call(not hill.is_empty() and hill.position.y > 23.0 and not loop.ghat.walkable(Vector2(-8, -1522)),
		"Central hill occupies the approved position and rises between the wrong roads")
	var trace := PhysicsRayQueryParameters3D.create(
		chase.road.to_global(loop.ghat.standing_position(Vector2(-30, -1510))) + Vector3.UP * 1.64,
		chase.road.to_global(loop.ghat.standing_position(Vector2(27, -1521))) + Vector3.UP * 1.64, 1)
	check.call(not chase.road.get_world_3d().direct_space_state.intersect_ray(trace).is_empty(),
		"Central landform occludes the west and east routes at eye height")
	var entry_local: Vector3 = chase.road.to_local(entry.player.origin)
	var entry_floor := _ground_at(Vector2(entry_local.x, -entry_local.z))
	check.call(not entry_floor.is_empty() and absf(entry_floor.position.y - entry.player.origin.y) < 0.09,
		"Continuous arrival creates a grounded CP5")
	for point: Vector2 in [safe.parking_area.get_center(), safe.relief_areas[0].get_center(), safe.relief_areas[1].get_center()]:
		var level := _ground_at(Vector2(point.x, -point.y))
		check.call(not level.is_empty() and level.normal.y > 0.98,
			"Parking or relief %s has level collision" % point)
	for pocket: Array in Layout.CLEARINGS:
		var point: Vector2 = pocket[0]
		var ground := _ground_at(Vector2(point.x, -point.y))
		check.call(not ground.is_empty() and ground.normal.y > 0.97 and loop.ghat.walkable(point),
			"Off-road pocket %s has reachable ground and stays outside the loop counter" % point)
	await _place(-29, 1513)
	await _face(opening.player.global_position + Vector3.RIGHT * 12 + Vector3.UP * 1.6)
	Input.action_press("move_forward")
	for attempt in 4:
		Input.action_press("jump")
		await fixture.advance(32)
		Input.action_release("jump")
		await fixture.advance(20)
	Input.action_release("move_forward")
	check.call(chase.road.to_local(opening.player.global_position).x < -14.0 and loop.completed_loops == 0,
		"Repeated walking jumps cannot bypass the central slope or count")
	await _place(REFERENCE.x, REFERENCE.y)

func _phase_b_spatial_contract() -> void:
	var ghat := loop.ghat
	var j2 := Layout.JUNCTIONS[1] as Vector2
	var stop := Layout.ONWARD
	var return_length := _surface_distance(ghat.roads[0], Vector2(0, -1476), Vector2(-5.5, -1488))
	var main_to_j2 := _surface_distance(ghat.roads[1], Vector2(-5.5, -1488), j2)
	var visibility_samples := 0
	var seeing_all: Array[Vector2] = []
	for index in ghat.roads.size():
		var rib := ghat.roads[index]
		for sample in range(0, rib.size(), 17):
			var site := Vector2(rib[sample].x, rib[sample].z)
			var visible := 0
			for junction: Vector2 in Layout.JUNCTIONS:
				if _eye_line_clear(site, junction):
					visible += 1
			visibility_samples += 1
			if visible == 3:
				seeing_all.append(site)
	check.call(seeing_all.is_empty(), "Standing-height samples do not expose all three junctions together",
		str([visibility_samples, seeing_all]))
	for index in 3:
		var port: Vector3 = Layout.PORTS[index]
		var route := ghat.roads[index + 1]
		var from := Vector2(route[0].x, route[0].z)
		var seam := Vector2(port.x, port.z)
		var lap_distance := _surface_distance(route, from, seam) + return_length + (main_to_j2 if index == 2 else 0.0)
		print("B09.2 Road %s actual lap centreline %.2f m, including %.2f m after translation" % ["ABC"[index], lap_distance, return_length])
		check.call(lap_distance >= 105.0 and lap_distance <= 157.5, "Road %s grounded lap distance supports the approved timing range" % "ABC"[index])
		for other in 3:
			if other != index:
				var neighbor: Vector3 = Layout.PORTS[other]
				check.call(not _eye_line_clear(seam + Vector2(-0.3, 3.2), Vector2(neighbor.x, neighbor.z)),
					"Road %s terminal approach cannot directly see Road %s seam" % ["ABC"[index], "ABC"[other]])
	check.call(not _eye_line_clear(Layout.JUNCTIONS[2], Vector2(-19, -1595)) and ghat.walkable(stop),
		"Genuine path exists while an intervening landform occludes the temple reserve")
	await _place(-46.4, 1546)
	await _face(opening.player.global_position + Vector3.LEFT * 10 + Vector3.UP * 1.6)
	Input.action_press("move_forward")
	for index in 3:
		Input.action_press("jump")
		await fixture.advance(31)
		Input.action_release("jump")
		await fixture.advance(20)
	Input.action_release("move_forward")
	check.call(chase.road.to_local(opening.player.global_position).x > -54.0 and loop.completed_loops == 0,
		"Western shoulder blocks an off-road boundary bypass")
	for pocket in safe.relief_areas:
		var center: Vector2 = pocket.get_center()
		await _place(center.x, -center.y)
		_bladder(50)
		_press_e()
		await fixture.advance(45)
		Input.action_release("interact")
		check.call(state.meter_value(&"bladder") < 50 and loop.completed_loops == 0,
			"Each relocated relief pocket accepts the existing interaction")
	await _place(REFERENCE.x, REFERENCE.y)

func _eye_line_clear(from: Vector2, to: Vector2) -> bool:
	if from.distance_to(to) < 0.6:
		return true
	var start := chase.road.to_global(loop.ghat.standing_position(from) + Vector3.UP * 1.64)
	var finish := chase.road.to_global(loop.ghat.standing_position(to) + Vector3.UP * 1.64)
	var ray := PhysicsRayQueryParameters3D.create(start, finish, 1, [opening.player.get_rid(), bike.get_rid()])
	return chase.road.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _surface_distance(path: PackedVector3Array, from: Vector2, to: Vector2) -> float:
	var started := false
	var distance := 0.0
	var previous := Vector3.ZERO
	for spot in path:
		var plan := Vector2(spot.x, spot.z)
		if not started and plan != from:
			continue
		var floor := loop.ghat.standing_position(plan)
		if started:
			distance += previous.distance_to(floor)
		if plan == to:
			return distance
		started = true
		previous = floor
	return distance

func _ground_at(point: Vector2, from_height := 31.0) -> Dictionary:
	var local := Vector3(point.x, 0, -point.y)
	var world := chase.road.to_global(local)
	var ray := PhysicsRayQueryParameters3D.create(world + Vector3.UP * from_height, world - Vector3.UP * 9.0, 1,
		[opening.player.get_rid(), bike.get_rid()])
	var space := chase.road.get_world_3d().direct_space_state
	var result := space.intersect_ray(ray)
	if result.is_empty():
		# A ray exactly on a shared Jolt triangle edge can miss both triangles.
		ray.from.x += 0.012
		ray.to.x += 0.012
		result = space.intersect_ray(ray)
	return result

func _bike_on_grade() -> void:
	var bike_floor := _ground_at(Vector2(32.5, 1505.8))
	var player_floor := _ground_at(Vector2(31.6, 1507.2))
	if bike_floor.is_empty() or player_floor.is_empty():
		check.call(false, "Sloped bike road has reachable floor for both actors")
		return
	bike.global_position = bike_floor.position + Vector3.UP * 0.16
	bike.rotation.y = -2.53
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
	check.call(bike.mode == Motorcycle.Mode.PUSHING and downhill.x > initial.x + 0.8
		and downhill.y < initial.y - 0.09 and opening.interaction.vehicle == bike,
		"Original motorcycle pushes downhill and follows the continuous grade")
	Input.action_press("move_back")
	await fixture.advance(90)
	Input.action_release("move_back")
	await fixture.advance(20)
	check.call(bike.global_position.x < downhill.x - 0.32 and bike.global_position.y > downhill.y + 0.06,
		"Pulling the same motorcycle back up the grade keeps traction")
	_key(KEY_G)
	await fixture.advance(8)
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(8)
	check.call(opening.interaction.vehicle == bike and bike.mode == Motorcycle.Mode.RIDING and bike.fuel == 0,
		"The original empty bike can be released and remounted on the slope")
	_key(KEY_E)
	await fixture.advance(32)
	check.call(not opening.interaction.has_vehicle() and opening.player.is_on_floor() and _identities_match(),
		"Existing exit clearance finds ground when dismounting on the slope",
		str([bike.mode, opening.player.is_on_floor(), opening.interaction.prompt.text]))
	jungle.retry_jungle()
	await _leave_bike()
	await _place(REFERENCE.x, REFERENCE.y)

func _jump_through_crossing() -> void:
	await _leave_bike()
	await _arm_a(0.58)
	await fixture.advance(9)
	var camera: Camera3D = opening.player.get_node("Camera3D")
	await _face(opening.player.global_position + Vector3.FORWARD * 5 + Vector3.UP * 1.6)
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
	check.call(loop.completed_loops == 1 and opening.player.global_position.y > chase.road.global_position.y + Layout.PORTS[3].y + 0.15 and camera.current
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
	await _place(REFERENCE.x, REFERENCE.y)
	state.change_meter(meter, 100)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _follow_rocky(60)
	check.call(absf(state.meter_value(meter) - 90.0) < 0.25
		and absf(Vector2(opening.player.velocity.x, opening.player.velocity.z).length() - 6.0) < 0.1, "Safe sprint spends 10 stamina per second at unchanged sprint speed")
	var ticks := 60
	while not state.snapshot().sprint_exhausted and ticks < 620:
		await _follow_rocky(1)
		ticks += 1
	check.call(ticks >= 598 and ticks <= 602 and state.meter_value(meter) < 0.01,
		"Full stamina supports about ten seconds of continuous sprint", ticks / 60.0)
	await _follow_rocky(24)
	check.call(state.meter_value(meter) < 0.01 and absf(Vector2(opening.player.velocity.x, opening.player.velocity.z).length() - 3.5) < 0.1,
		"Exhaustion falls back to walking during the unchanged recovery delay")
	await _follow_rocky(36)
	check.call(absf(state.meter_value(meter) - 10) < 0.5 and absf(Vector2(opening.player.velocity.x, opening.player.velocity.z).length() - 3.5) < 0.1,
		"Held sprint remains exhausted while stamina recovers at 20 per second")
	Input.action_release("sprint")
	await _follow_rocky(2)
	Input.action_press("sprint")
	var recovered := state.meter_value(meter)
	await _follow_rocky(6)
	check.call(state.meter_value(meter) < recovered and absf(Vector2(opening.player.velocity.x, opening.player.velocity.z).length() - 6.0) < 0.1,
		"A fresh sprint press after recovery restores sprinting")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _place(REFERENCE.x, REFERENCE.y)

func _follow_rocky(frames: int) -> void:
	var path: PackedVector3Array = loop.ghat.roads[1]
	for tick in frames:
		var local := chase.road.to_local(opening.player.global_position)
		var center: Vector3 = loop.ghat._sample_road(Vector2(local.x, local.z), 1)
		var look := path[mini(path.find(center) + 8, path.size() - 1)] - local
		opening.player.rotation.y = atan2(-look.x, -look.z)
		await fixture.advance(1)

func _arm_a(distance_to_seam: float) -> void:
	var port: Vector3 = Layout.PORTS[0]
	await _place(port.x - 0.42, -port.z - 3.2)
	await _walk_segment(port.x - 0.04, -port.z - distance_to_seam)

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
		"Walkable route waypoint (%s, %s)" % [x, depth],
		"" if arrived else str(chase.road.to_local(opening.player.global_position)))
	return arrived

func _onward_and_partial() -> bool:
	var parked := bike.global_transform
	if not await _walk_waypoints(onward):
		return false
	check.call(loop.onward_seen and loop.completed_loops == 0 and bike.global_transform.is_equal_approx(parked),
		"Reserved onward branch is reachable with zero loops and the parked bike stays put")
	if not await _walk_waypoints(_reversed(onward)):
		return false
	for route in range(3):
		# Go far enough to traverse a genuine branch, then return without its terminal.
		var portion: Array = approaches[route].slice(0, approaches[route].size() - 7)
		if not await _walk_waypoints(portion):
			return false
		await fixture.advance(30)
		check.call(loop.completed_loops == 0 and loop.armed_port < 0, "Partial road %s and waiting leave the counter zero" % "ABC"[route])
		if not await _walk_waypoints(_reversed(portion)):
			return false
	if not await _approach(0) or not await _walk_segment(29.98, 1579.0):
		return false
	await fixture.advance(75)
	check.call(loop.armed_port == 0 and loop.completed_loops == 0 and not loop.ending.running,
		"An armed partial traversal and waiting near the seam cannot count", str([loop.armed_port, opening.player.global_position]))
	return await _walk_waypoints(_reversed(approaches[0]))

func _approach(route: int) -> bool:
	return await _walk_waypoints(approaches[route])

func _walk_waypoints(points: Array) -> bool:
	for point: Vector2 in points:
		if not await _walk_segment(point.x, point.y):
			return false
	return true

func _reversed(points: Array) -> Array:
	var reversed := points.duplicate()
	reversed.reverse()
	return reversed

func _finish_lap(route := 0, view := 0) -> bool:
	var port: Vector3 = Layout.PORTS[route]
	return await _walk_segment(port.x - 0.05, -port.z - 0.65) and await _walk_segment(port.x, -port.z + 0.65, true, view)

func _return_to_landmark() -> bool:
	var road_path: PackedVector3Array = loop.ghat.roads[0]
	return await _walk_waypoints(_waypoints(road_path, road_path.find(Layout.PORTS[3]), -1488))

func _five_loops() -> bool:
	# Park the original bike in the landmark area. Use a separate ordinary held object.
	bike.global_position = chase.road.to_global(loop.ghat.standing_position(Vector2(2.3, -1489.0))) + Vector3.UP * 0.04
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
		if not await _approach(route) or not await _finish_lap(route, route if count < 4 else 0):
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
				and absf(chase.road.to_local(opening.player.global_position).z + 1476) < 0.7,
				"Loop %d plays the approved line once and returns in the original view" % count)
			if not await _return_to_landmark():
				return false
			if count <= 3:
				var seconds := (Engine.get_physics_frames() - start_tick - 5) / 60.0
				print("B09.2 Road %s normal walking simulated duration: %.2f s" % ["ABC"[route], seconds])
				check.call(seconds >= 30 and seconds <= 45, "Road %s meets the 30–45 s target for a full landmark-to-landmark lap" % "ABC"[route], seconds)
			if count == 4:
				if not await _walk_waypoints(onward):
					return false
				check.call(loop.completed_loops == 4 and not loop.ending.running, "Correct onward branch remains available after loop four")
				if not await _walk_waypoints(_reversed(onward)) or not await _walk_segment(REFERENCE.x, REFERENCE.y):
					return false
	check.call(loop.ending.running and loop.ending.near_motorcycle and bike.global_transform.is_equal_approx(bike_pose)
		and safe.subtitle.text == Loop.Ending.REALIZATION and not camera.current and not opening.interaction.is_physics_processing(),
		"Fifth completed loop begins once and stages by the actual nearby parked motorcycle")
	await _ending_and_retry(true)
	prop.queue_free()
	return true

func _repeat_one_road() -> bool:
	await _leave_bike()
	var start := chase.road.to_local(opening.player.global_position)
	if not await _walk_segment(start.x, 1467.5):
		return false
	if not await _walk_waypoints(_waypoints(loop.ghat.roads[0], 0, -1488).filter(func(point): return point.y > 1466)):
		return false
	for count in range(1, 6):
		if not await _approach(0) or not await _finish_lap():
			return false
		if count < 5 and not await _return_to_landmark():
			return false
	check.call(loop.completed_loops == 5 and loop.ending.running, "Five input-driven repetitions of Road A alone still reach the ending")
	jungle.retry_jungle()
	check.call(loop.completed_loops == 0 and loop.armed_port < 0 and not loop.northbound and not loop.ending.running,
		"CP5 clears the shared approach and ending state for all routes")
	return true

func _sprint_through_crossing() -> void:
	await _leave_bike()
	await _arm_a(0.85)
	await _face(opening.player.global_position + Vector3.FORWARD * 5 + Vector3.UP * 1.6)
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
	check.call(loop.completed_loops == 1 and loop.armed_port < 0 and not loop.northbound,
		"Standing in the arrival span cannot trigger a second crossing or ping-pong")
	await _place(-17.5, 1491.4)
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
	bike.global_position = chase.road.to_global(loop.ghat.standing_position(Vector2(0, -1476.35))) + Vector3.UP * 0.05
	await _arm_a(0.25)
	var original := bike.global_transform
	await _face(opening.player.global_position + Vector3.FORWARD * 2 + Vector3.UP * 1.6)
	Input.action_press("move_forward")
	await fixture.advance(11)
	Input.action_release("move_forward")
	check.call(loop.completed_loops == 0 and loop.northbound and bike.global_transform.is_equal_approx(original),
		"Blocked arrival does not count, overlap the bike or relocate it")
	await _place(31.68, 1580.42)
	check.call(loop.completed_loops == 1 and bike.global_transform.is_equal_approx(original),
		"An adjacent clear arrival lane completes the same pending crossing once")
	jungle.retry_jungle()

func _transition_retest() -> void:
	var bearings := [
		["forward", 0.0, 0.0, 0.0],
		["left", PI / 2.0, 0.0, 0.0],
		["right", -PI / 2.0, 0.0, 0.0],
		["rear", PI, 0.0, 0.0],
		["up", 0.0, 0.82, 0.0],
		["down", 0.0, -0.73, 0.0],
		["free look", 0.0, 0.0, 0.0],
		["left edge", 0.0, 0.0, -1.65],
		["right edge", 0.0, 0.0, 1.65],
		["held object", 0.0, 0.0, 0.0],
		["sprint", 0.0, 0.0, 0.0],
		["jump", 0.0, 0.0, 0.0],
	]
	for route in 3:
		var port: Vector3 = Layout.PORTS[route]
		var destination: Vector3 = Layout.PORTS[3]
		var deviation := 0.0
		for x: float in [-1.8, -0.9, 0.0, 0.9, 1.8]:
			for z: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var a := loop.ghat.grade(Vector2(port.x + x, port.z + z)) - port.y
				var b := loop.ghat.grade(Vector2(destination.x + x, destination.z + z)) - destination.y
				deviation = maxf(deviation, absf(a - b))
		check.call(deviation < 0.005, "%s floor profile matches its receiving zone across the supported lane" % "ABC"[route], deviation)
		for bearing: Array in bearings:
			await _retest_view(route, bearing)
		for mode: String in ["push", "pull", "mounted reverse"]:
			await _retest_attached(route, mode)
	await _parked_sightline_test()
	jungle.retry_jungle()

func _ready_crossing(route: int, offset: float) -> Vector3:
	jungle.retry_jungle()
	await _leave_bike()
	var port: Vector3 = Layout.PORTS[route]
	var center: Vector3 = loop.ghat._cut_center(3.32)
	await _place(port.x + center.x + offset, -port.z - center.z)
	return port

func _retest_view(route: int, bearing: Array) -> void:
	var name: String = bearing[0]
	var yaw: float = bearing[1]
	var pitch: float = bearing[2]
	var port := await _ready_crossing(route, bearing[3])
	var camera: Camera3D = opening.player.camera
	var original_bike := bike.global_transform
	var prop: RigidBody3D
	if name == "held object":
		prop = PROP.instantiate()
		fixture.room.add_child(prop)
		opening.interaction.pick_up(prop)
	if name == "sprint":
		Input.action_press("sprint")
	var crossing_is_continuous := false
	var jumped := false
	for tick in 115:
		if name == "free look":
			opening.player.apply_mouse_look(Vector2(-40, 13.0 * sin(tick * 0.25)))
			yaw = opening.player.rotation.y
		else:
			opening.player.rotation.y = yaw
			camera.rotation.x = pitch
		var local := chase.road.to_local(opening.player.global_position)
		var center: Vector3 = loop.ghat._cut_center(local.z - port.z - 0.55)
		var lateral := clampf(port.x + center.x + float(bearing[3]) - local.x, -0.85, 0.85)
		_walk_north(yaw, lateral)
		if name == "jump" and not jumped and chase.road.to_local(opening.player.global_position).z - port.z < 0.92:
			Input.action_press("jump")
			jumped = true
		var before := camera.global_transform
		var move := opening.player.velocity as Vector3
		var before_prop := camera.to_local(prop.global_position) if prop != null else Vector3.ZERO
		await fixture.advance(1)
		if loop.completed_loops != 0:
			var offset: Vector3 = chase.road.global_basis * (Layout.PORTS[3] - port)
			var relative_change := camera.global_position - before.origin - offset
			var pose_ok: bool = prop == null or (
				opening.interaction.carried_prop == prop and prop.visible
				and camera.to_local(prop.global_position).distance_to(before_prop) < 0.025)
			crossing_is_continuous = (
				camera.global_basis.is_equal_approx(before.basis)
				and relative_change.length() < 0.15 and relative_change.z < -0.015
				and opening.player.velocity.distance_to(move) < 0.26
				and (not jumped or not opening.player.is_on_floor()) and pose_ok)
			break
	_release_north()
	await fixture.advance(4)
	check.call(crossing_is_continuous and loop.completed_loops == 1 and bike.global_transform.is_equal_approx(original_bike),
		"%s crossing keeps camera, velocity and parked identity with %s" % ["ABC"[route], name],
		str([loop.completed_loops, chase.road.to_local(opening.player.global_position), loop.armed_port]))
	if prop != null:
		jungle.retry_jungle()
		prop.queue_free()

func _walk_north(yaw: float, lateral: float) -> void:
	var direction := Vector2(lateral, -1.0).normalized()
	var forward := direction.dot(Vector2(-sin(yaw), -cos(yaw)))
	var side := direction.dot(Vector2(cos(yaw), -sin(yaw)))
	for key: String in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(key)
	if absf(forward) > 0.001:
		Input.action_press("move_forward" if forward > 0.0 else "move_back", absf(forward))
	if absf(side) > 0.001:
		Input.action_press("move_right" if side > 0.0 else "move_left", absf(side))

func _release_north() -> void:
	for key: String in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump"]:
		Input.action_release(key)

func _retest_attached(route: int, mode: String) -> void:
	var port := await _ready_crossing(route, 0.0)
	var center: Vector3 = loop.ghat._cut_center(3.32)
	var point := Vector2(port.x + center.x, port.z + center.z)
	var operator_start := point + Vector2(2.6, 1.25)
	fixture.place_player(chase.road.to_global(loop.ghat.standing_position(operator_start)) + Vector3.UP * 0.06)
	bike.global_position = chase.road.to_global(loop.ghat.standing_position(point)) + Vector3.UP * 0.06
	bike.rotation.y = 0.0 if mode == "push" else PI
	await fixture.advance(9)
	var pushing := mode != "mounted reverse"
	var mounted := bike.begin_use(opening.interaction, pushing)
	var view := opening.player.camera as Camera3D
	view.rotation.y += 0.31
	var camera_basis := view.global_basis
	var relation: Vector3 = opening.player.global_position - bike.global_position
	var fuel_left := bike.fuel
	Input.action_press("move_forward" if mode == "push" else "move_back")
	for tick in 320:
		await fixture.advance(1)
		if loop.completed_loops != 0:
			break
	_release_north()
	check.call(mounted and loop.completed_loops == 1
		and view.global_basis.is_equal_approx(camera_basis) and opening.interaction.vehicle == bike
		and (opening.player.global_position - bike.global_position).is_equal_approx(relation)
		and bike.fuel == fuel_left and _identities_match(),
		"%s crossing retains camera and the same attached bike during %s" % ["ABC"[route], mode],
		str([mounted, loop.completed_loops, chase.road.to_local(bike.global_position)]))

func _parked_sightline_test() -> void:
	jungle.retry_jungle()
	await _leave_bike()
	var port: Vector3 = Layout.PORTS[3]
	var no_view := true
	var samples: Array = []
	for x: float in [-1.65, 0.0, 1.65]:
		var eye := chase.road.to_global(loop.ghat.standing_position(Vector2(port.x + x, port.z)) + Vector3.UP * 1.62)
		for site: Vector2 in [Vector2(-4.49, -1463.9), safe.parking_area.get_center()]:
			var parked := chase.road.to_global(loop.ghat.standing_position(site) + Vector3.UP)
			var ray := PhysicsRayQueryParameters3D.create(eye, parked, 1, [opening.player.get_rid(), bike.get_rid()])
			if chase.road.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				samples.append([x, site])
				no_view = false
	check.call(no_view, "Static scenery screens the original stop and pull-off at the crossing plane", str(samples))

func _push_pull() -> void:
	await _leave_bike()
	for pulling in [false, true]:
		var initial_loops := 4 if pulling else 0
		loop.completed_loops = initial_loops
		bike.global_position = chase.road.to_global(loop.ghat.standing_position(Vector2(-43.40, -1557.37))) + Vector3.UP * 0.03
		bike.rotation.y = PI if pulling else 0
		await _place(-43.40, 1555.55)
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
	await _place(-17.5, 1491.4)
	_press_e()
	await fixture.advance(45)
	Input.action_release("interact")
	state.drink_water()
	await _arm_a(0.65)
	if not await _finish_lap():
		return
	check.call(loop.ending.running and not loop.ending.near_motorcycle and not opening.interaction.has_vehicle()
		and bike.global_transform.is_equal_approx(entry.bike.pose), "Fallback ending uses the rock with the original bike elsewhere")
	await _ending_and_retry(false)
	check.call(await _walk_waypoints(_waypoints(loop.ghat.roads[0], 0, -1488).filter(func(point): return point.y > 1466)) and await _walk_waypoints(onward)
		and loop.onward_seen and loop.completed_loops == 0, "Correct onward route works after dismounted ending retry")
