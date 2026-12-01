extends "res://tests/temple_haveli_check.gd"

var wada: Node3D


func _run() -> void:
	if not await _setup_chapter():
		return
	var args := OS.get_cmdline_user_args()
	for selected: StringName in Haveli.ROUTES:
		if "--inspect-" + String(selected).replace("_", "-") in args:
			var ready := await _reach_arrival(selected)
			print("Haveli approach ", selected, " ready=", ready)
			if not ready:
				await fixture.cleanup()
				quit(1)
			return
	for selected: StringName in Haveli.ROUTES:
		await _check_wada_arrival(selected)
	await fixture.cleanup()
	print("B11.1 architecture: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _setup_chapter() -> bool:
	fixture = Fixture.new(self, Chapter)
	fixture.setup()
	escape = fixture.room.get_node("TempleEscape")
	camera = escape.player.camera
	safe = escape.safe
	haveli = fixture.room.get_node("TempleHaveli")
	safe.bike.fuel = 0.0
	safe.jungle._begin({"flags": {}})
	safe.active = true
	safe.jungle.stage = safe.jungle.Stage.HANDOFF
	store = safe.jungle.checkpoint
	store.activate(Escape.CP.CP5)
	escape.temple.loop.onward_seen = true
	fixture.place_player(escape.hunt._ground(Vector2(-10, -1583)) + Vector3.UP * 0.045)
	await fixture.advance(10)
	if not store.has_checkpoint(Escape.CP.CP6):
		printerr("Cannot establish CP6 for the Haveli inspection.")
		await fixture.cleanup()
		quit(1)
		return false
	return true


func _reach_arrival(selected: StringName) -> bool:
	if not store.retry(Escape.CP.CP6):
		return false
	await fixture.advance()
	# Skip the temple decisions while keeping the route's original arrival and return seal.
	haveli._build_route(selected)
	haveli._reveal_room()
	if is_instance_valid(haveli.silhouette):
		haveli.silhouette.hide()
	if selected == Sleep.TOILET_ROUTE:
		haveli.toilet_used = true
		haveli.exit_open = true
		haveli.door.hide()
		haveli.door.collision_layer = 0
	var depth := haveli._arrival_depth()
	fixture.place_player(haveli.room.to_global(Vector3(0, 0.025, depth - 0.46)))
	await fixture.advance(6)
	var crossed := await _walk_toward(haveli.room.to_global(Vector3(0, 0, depth + 0.20)), 75)
	if not (crossed and haveli.arrival_reached and not store.has_checkpoint(Escape.CP.CP7)):
		return false
	wada = haveli.wada_approach.wada
	return is_instance_valid(wada)


func _check_wada_arrival(selected: StringName) -> void:
	var ready := await _reach_arrival(selected)
	_check(ready, "Original arrival reaches the Wada connection for " + String(selected))
	if not ready:
		return
	var entered := await _walk_to_blackout()
	_check(entered, "Continuous walk reaches the actual Wada entrance for " + String(selected))
	if not entered:
		return
	await fixture.advance(132)
	_check(haveli.completed and store.has_checkpoint(Escape.CP.CP7), "Wake completion creates CP7 for " + String(selected))
	if not haveli.completed:
		return
	var source: Transform3D = store._checkpoints[Escape.CP.CP7].world.jungle.player
	if entered and selected == Sleep.HOME_ROUTE:
		# Isolate dimensions and walkability from the approved door and sound events.
		haveli.exploration.set_physics_process(false)
		haveli.exploration.investigation.unlocked.assign([true, true])
		for door in haveli.exploration.investigation.doors:
			door.restore_open(true)
		fixture.place_player(wada.to_global(Vector3(6.5, 0.03, 0.9)))
		await fixture.advance(8)
		await _check_floor_plan()
		haveli.exploration.set_physics_process(true)
	_check(safe.jungle.retry_jungle() and escape.player.global_transform.is_equal_approx(source)
		and haveli.wada_approach.wada == wada and haveli.completed,
		"Retry from exploration restores the revised CP7 wake pose")
	_check(is_instance_valid(haveli.arrival_gate) and haveli.arrival_gate.collision_layer == 1,
		"Return seal stays solid after Retry for " + String(selected))


func _walk_local(path: Array[Vector2], height: float, action: StringName = &"") -> bool:
	if action != &"":
		Input.action_press(action)
	var reached := true
	for point: Vector2 in path:
		if not await _walk_toward(wada.to_global(Vector3(point.x, height, point.y)), 480):
			reached = false
			break
	if action != &"":
		Input.action_release(action)
	return reached


func _level(height: float) -> bool:
	return escape.player.is_on_floor() and absf(wada.to_local(escape.player.global_position).y - height) < 0.07


func _check_floor_plan() -> void:
	_check(await _walk_local([Vector2(6.5, 2.5), Vector2(0, 2.5), Vector2(0, 8.1)], 0.0)
		and _level(0.0), "Entrance hall opens directly into the double-height central hall")
	_check(await _walk_local([Vector2(8.4, 8.1), Vector2(0, 8.1), Vector2(-8.65, 8.1), Vector2(-8.65, 10.8)], 0.0)
		and _level(0.0), "Side corridor and reserved Old Bedroom connect to the hall")
	_check(not await _walk_toward(wada.to_global(Vector3(-13, 0, 10.8)), 95, false)
		and wada.to_local(escape.player.global_position).x > -11.76 and _level(0.0),
		"The Old Bedroom exterior wall and ground floor are solid")
	_check(await _walk_local([Vector2(-8.65, 8.1), Vector2(0, 8.1), Vector2(0, 17.3),
			Vector2(-8.5, 17.3), Vector2(0, 17.3), Vector2(8.5, 17.3), Vector2(0, 17.3)], 0.0)
		and _level(0.0), "Rear passage gives physical access to the ritual and storage rooms")
	_check(await _walk_local([Vector2(0, 6.0), Vector2(-3.9, 6.0), Vector2(-3.9, 12.55), Vector2(0, 12.55)], 0.0, &"sprint")
		and _level(0.0), "Central hall has open sprinting clearance")
	_check(await _walk_local([Vector2(0, 2.55), Vector2(-4.7, 2.55), Vector2(-4.7, 1.52)], 0.0, &"temple_crouch")
		and escape.player.crouched and _level(0.0), "Crouching clears the hall opening and stair approach")
	await fixture.advance(4)
	_check(await _walk_local([Vector2(-9.1, 1.52), Vector2(-9.1, 3.17), Vector2(-4.65, 3.17)], 3.5)
		and _level(3.5), "Both stair flights and the landing are walkable upstairs")
	_check(await _walk_local([Vector2(6.21, 3.17), Vector2(6.21, 8.12), Vector2(9.45, 8.12),
			Vector2(6.21, 8.12), Vector2(6.21, 15.46), Vector2(6, 15.46), Vector2(6, 18.2)], 3.5)
		and _level(3.5), "Upper gallery leads to the future locked room and Bhakshi's room")
	_check(await _walk_local([Vector2(6, 15.53), Vector2(-6, 15.53), Vector2(-6, 18.2), Vector2(-6, 15.53),
			Vector2(-6.2, 8.12), Vector2(-9.5, 8.12), Vector2(-6.2, 8.12), Vector2(-6.2, 10.7)], 3.5)
		and _level(3.5), "Study and guest rooms are physically accessible from the gallery")
	_check(not await _walk_toward(wada.to_global(Vector3(-3.0, 3.5, 10.7)), 100, false)
		and wada.to_local(escape.player.global_position).x < -5.06 and _level(3.5),
		"The gallery railing prevents an accidental fall into the hall")
	_check(await _walk_local([Vector2(-6.2, 15.53), Vector2(6.21, 15.53), Vector2(6.21, 3.17),
			Vector2(-9.1, 3.17), Vector2(-9.1, 1.52), Vector2(-4.72, 1.52)], 0.0)
		and _level(0.0), "Both stair flights can be walked back to the ground floor")
