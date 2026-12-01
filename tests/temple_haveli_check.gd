extends "res://tests/temple_sleep_check.gd"

const Haveli := preload("res://scripts/chapters/temple_haveli.gd")
const HeldProp := preload("res://scenes/props/carryable_prop.tscn")

var haveli: Haveli
var held_item: RigidBody3D


func _run() -> void:
	fixture = Fixture.new(self, Chapter)
	fixture.setup()
	escape = fixture.room.get_node("TempleEscape")
	sanctuary = fixture.room.get_node("SacredSanctuary")
	pandit = sanctuary.pandit
	religious = fixture.room.get_node("TempleReligiousInteractions")
	seva = fixture.room.get_node("TempleSeva")
	mother = fixture.room.get_node("TempleMotherIllusion")
	rest = fixture.room.get_node("TempleSleep")
	haveli = fixture.room.get_node("TempleHaveli")
	safe = escape.safe
	placement = fixture.room.get_node("IntegratedTemple")
	camera = escape.player.camera
	var args := OS.get_cmdline_user_args()
	if "--startup-check" in args:
		var ok := root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility" \
			and haveli.route == &"" and haveli.stage == null
		print("B10.7 startup window=", root.size, " renderer=", RenderingServer.get_current_rendering_method(), " ready=", ok)
		await fixture.cleanup()
		quit(0 if ok else 1)
		return
	safe.bike.fuel = 0.0
	safe.jungle._begin({"flags": {}})
	safe.active = true
	safe.jungle.stage = safe.jungle.Stage.HANDOFF
	store = safe.jungle.checkpoint
	store.activate(Escape.CP.CP5)
	escape.temple.loop.onward_seen = true
	fixture.place_player(escape.hunt._ground(Vector2(-10, -1583)) + Vector3.UP * 0.045)
	if "--inspect-toilet-trap" in args:
		_pressure(65.0)
	elif "--inspect-mother-illusion" in args or "--inspect-fake-escape" in args:
		_pressure(30.0)
	await fixture.advance(10)
	if not store.has_checkpoint(Escape.CP.CP6):
		printerr("B10.7 could not establish CP6")
		await fixture.cleanup()
		quit(1)
		return
	for selected: StringName in Haveli.ROUTES:
		if "--inspect-" + String(selected).replace("_", "-") in args:
			_enter()
			await _face_pandit()
			print("B10.7 inspection at Pandit ji for ", selected)
			return
	safe.subtitle.duration = 0.12
	await _check_incomplete_retry()
	for selected: StringName in Haveli.ROUTES:
		await _check_route(selected)
	await _check_dawn()
	await fixture.cleanup()
	print("B10.7: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _prepare_route(selected: StringName) -> void:
	_enter()
	if selected == Mother.MOTHER_ROUTE:
		await _open_topics()
		await _topic(1)
		_clear_lines()
		await _place(Vector3(0, 0, 5.95))
		await fixture.advance(12)
		_check(mother.illusion_active and mother.figure.visible, "Approved courtyard interaction exposes mother illusion")
	else:
		_pressure(65.0 if selected == Sleep.TOILET_ROUTE else 30.0)
		await _grant_rest()
		await _sleep_once()
		if selected == Sleep.TOILET_ROUTE:
			await _ask_toilet()
			_check(rest.toilet_asked and not rest.concern_interrupted, "Completed toilet topic makes only the toilet route eligible")
		else:
			_check(rest.concern_interrupted and not rest.toilet_asked, "Low-pressure concern makes only the fake escape eligible")
		await _dismiss_mother()
		await _place(Vector3(0, 0, 6.1))
	_face_gate()
	_check(haveli.route == &"" and haveli.stage == null and not store.has_checkpoint(Escape.CP.CP7),
		"Eligibility inside the courtyard does not launch a transition")
	if selected == Mother.MOTHER_ROUTE:
		safe.subtitle.duration = 0.75
	await _walk_to(8.25)
	safe.subtitle.duration = 0.12
	_check(haveli.route == selected and rest.get_selected_haveli_route() == selected and not haveli.completed,
		"Voluntary gate crossing activates only " + String(selected))


func _check_incomplete_retry() -> void:
	await _prepare_route(Sleep.HOME_ROUTE)
	if haveli.route != Sleep.HOME_ROUTE:
		return
	var stage := haveli.stage
	var returned := await _walk_toward(placement.to_global(Vector3(0, 0, 7.0)))
	_check(returned and sanctuary.protects(escape.player.global_position) and not haveli.completed,
		"Turning around before arrival permits a physical return to the temple")
	mother._follow()
	_check(haveli.route == Mother.MOTHER_ROUTE and haveli.stage != stage and not stage.visible,
		"An authoritative mother-route selection takes priority over an incomplete fallback route")
	_check(safe.jungle.retry_jungle(), "Normal Retry uses CP6 before Haveli arrival")
	await fixture.advance(3)
	_check(not is_instance_valid(stage) and haveli.route == &"" and not haveli.completed
		and not safe.jungle.daylight_active and escape.temple.loop.is_physics_processing()
		and rest.get_selected_haveli_route() == &"" and not store.has_checkpoint(Escape.CP.CP7),
		"CP6 clears the incomplete route, its geometry and nighttime selection")


func _check_route(selected: StringName) -> void:
	await _prepare_route(selected)
	if haveli.route != selected:
		return
	var stage := haveli.stage
	var start_tick := Engine.get_physics_frames()
	haveli._route_selected(selected)
	haveli._route_selected(Sleep.TOILET_ROUTE if selected != Sleep.TOILET_ROUTE else Sleep.HOME_ROUTE)
	_check(haveli.stage == stage and haveli.route == selected, "A second route signal cannot replace or duplicate the active route")
	var pitch := camera.rotation.x
	escape.player.apply_mouse_look(Vector2(14.0, 12.0))
	_check(not is_equal_approx(camera.rotation.x, pitch) and escape.player.is_physics_processing()
		and escape.player.is_processing_unhandled_input() and safe.interaction.is_physics_processing(),
		"Route retains first-person movement, look and interaction")
	var guide_start := Vector3.ZERO
	if selected == Mother.MOTHER_ROUTE:
		guide_start = haveli.silhouette.position
		_check(haveli.silhouette.visible and not haveli.room.visible, "Moving silhouette leads before the Haveli is revealed")
	for index in haveli.walk_points.size():
		var point := haveli.walk_points[index]
		if index == 0:
			continue
		if not await _walk_toward(haveli.to_global(point)):
			break
		if index == 4 and selected == Mother.MOTHER_ROUTE:
			_check(haveli.silhouette.position.distance_to(guide_start) > 3.0 and haveli.silhouette.visible,
				"Mother silhouette moves ahead along the existing path")
	if selected == Mother.MOTHER_ROUTE:
		_check(not haveli.silhouette.visible and haveli.room.visible and haveli.revealed,
			"Silhouette disappears and reveals the main entrance")
	if selected == Sleep.TOILET_ROUTE:
		await _check_toilet()
	safe.state.change_meter(&"health", -23.0)
	safe.state.change_meter(&"fear", 17.0)
	safe.state.record_decision(State.Decision.GOOD)
	safe.state.grant_item(State.TAAVIZ, 1, &"b107_checkpoint_probe")
	safe.bike.refuel(3.0)
	var before: Dictionary = safe.state.snapshot()
	var original_bike: Dictionary = safe.bike.capture_checkpoint()
	var original_flags: Dictionary = safe.jungle._flags.duplicate(true)
	held_item = HeldProp.instantiate()
	fixture.room.add_child(held_item)
	held_item.global_position = escape.player.global_position + Vector3.UP
	safe.interaction.pick_up(held_item)
	var crossed := await _walk_toward(haveli.room.to_global(Vector3(0, 0, haveli._arrival_depth() + 0.15)))
	var travel_seconds := float(Engine.get_physics_frames() - start_tick) / 60.0
	var arrived: bool = crossed and haveli.arrival_reached and not store.has_checkpoint(Escape.CP.CP7)
	print("B10.7 ", selected, " elapsed=", travel_seconds, " s arrival=", haveli.room.to_local(escape.player.global_position))
	_check(arrived and travel_seconds >= 20.0 and travel_seconds <= 30.0,
		"Original arrival occurs in 20–30 seconds with normal walking before CP7")
	if not arrived:
		safe.interaction.clear_carried_prop()
		held_item.queue_free()
		store.retry(Escape.CP.CP6)
		await fixture.advance(2)
		return
	var local := haveli.room.to_local(escape.player.global_position)
	_check(haveli.route == selected and absf(local.z - haveli._arrival_depth()) <= 0.17,
		"The selected route reaches its original main entrance or corridor arrival")
	_check(haveli.arrival_gate != null and escape.hunt.hunt_finished and not escape.temple.loop.is_physics_processing(),
		"Completed arrival seals the return and keeps the finished chase inactive")
	var outside := haveli.room.to_global(Vector3(0, 0, -1.0))
	await _walk_toward(outside, 110, false)
	var locked_at := haveli.room.to_local(escape.player.global_position)
	var seal := Haveli.TOILET_DOOR if selected == Sleep.TOILET_ROUTE else 0.05
	_check(locked_at.z > seal and not sanctuary.protects(escape.player.global_position),
		"Walking back after arrival is stopped by the physical return seal")
	var at_wake := await _walk_to_blackout()
	_check(at_wake and not store.has_checkpoint(Escape.CP.CP7), "Blackout starts at the connected Wada doorway before saving CP7")
	if at_wake:
		await fixture.advance(132)
	_check(store.has_checkpoint(Escape.CP.CP7), "The wake sequence creates CP7")
	if not store.has_checkpoint(Escape.CP.CP7):
		safe.interaction.clear_carried_prop()
		held_item.queue_free()
		store.retry(Escape.CP.CP6)
		return
	var checkpoint: Dictionary = store._checkpoints[Escape.CP.CP7]
	var wake: Marker3D = haveli.wada_approach.wada.get_node("ArrivalMarkers/OldBedroom_WakeUp")
	_check(checkpoint.world.haveli_arrival.route == selected
		and checkpoint.world.jungle.player.origin.distance_to(wake.global_position) < 0.05,
		"CP7 saves the selected route and the Old Bedroom wake pose")
	_check(checkpoint.run == before and checkpoint.world.jungle.bike == original_bike
		and checkpoint.world.jungle.flags == original_flags and safe.interaction.carried_prop == held_item,
		"Wake checkpoint preserves health, fear, stamina, bladder, inventory, karma, held item, motorcycle and flags")
	safe.interaction.clear_carried_prop()
	safe.state.change_meter(&"health", -7.0)
	safe.state.change_meter(&"fear", 9.0)
	safe.bike.drain_fuel(2.0)
	safe.bike.global_position += Vector3.BACK * 3.0
	_check(safe.jungle.retry_jungle() and haveli.stage == stage and haveli.completed and haveli.route == selected
		and safe.state.snapshot() == checkpoint.run and safe.interaction.carried_prop == held_item
		and escape.player.global_transform.is_equal_approx(checkpoint.world.jungle.player)
		and safe.bike.global_transform.is_equal_approx(original_bike.pose) and safe.bike.fuel == original_bike.fuel,
		"CP7 Retry restores the wake pose, route, exact stats, held item and motorcycle without replay")
	_check(store.retry(Escape.CP.CP6), "Fixture resets to CP6 for checking another route")
	await fixture.advance(3)
	held_item.queue_free()
	_check(not store.has_checkpoint(Escape.CP.CP7) and haveli.route == &"" and haveli.stage == null,
		"Earlier checkpoint clears the route-specific CP7 for the next attempt")


func _check_toilet() -> void:
	var ready := await _walk_toward(haveli.room.to_global(Vector3(0, 0, 1.55)))
	if not ready:
		_check(false, "Public toilet is accessible")
		return
	var before := float(safe.state.meter_value(&"bladder"))
	_check(before > 0 and not haveli.toilet_used and not haveli.exit_open and haveli.door.collision_layer == 1,
		"Toilet is unused and its exit obscures the interior corridor")
	camera.look_at(haveli.toilet.global_position)
	_check(_target() == haveli.toilet, "Toilet is found by the normal look interaction")
	await _press_interact()
	_check(haveli.toilet_used and haveli.flicker_left > 0.0 and not haveli.exit_open
		and is_zero_approx(safe.state.meter_value(&"bladder")), "Using the toilet resets bladder pressure and starts the flicker")
	await fixture.advance(55)
	camera.look_at(haveli.door.global_position)
	await _press_interact()
	await fixture.advance(2)
	_check(haveli.exit_open and haveli.door.collision_layer == 0 and not haveli.completed
		and not store.has_checkpoint(Escape.CP.CP7), "Opening the exit reveals a corridor that still requires voluntary entry")


func _check_dawn() -> void:
	await _prepare_route(Sleep.HOME_ROUTE)
	await _place(Vector3(0, 0, 6.0))
	await _sleep_once()
	_check(rest.dawn_ready and safe.jungle.daylight_active and haveli.route == &"" and haveli.stage == null
		and not store.has_checkpoint(Escape.CP.CP7), "Dawn removes the pending nighttime transition")
	for selected: StringName in Haveli.ROUTES:
		haveli._route_selected(selected)
	_check(haveli.route == &"" and haveli.stage == null, "All three nighttime signals are rejected after dawn")


func _walk_to_blackout(jump_at_door := false) -> bool:
	for point: Vector3 in haveli.wada_approach.course:
		if not await _walk_toward(haveli.to_global(point), 480):
			return false
	var building := haveli.wada_approach.wada
	var side := haveli.route == Sleep.TOILET_ROUTE
	var door_marker: Marker3D = building.get_node("ArrivalMarkers/ToiletSideCorridor" if side else "ArrivalMarkers/MainEntrance")
	var inward := -building.global_basis.x if side else building.global_basis.z
	if jump_at_door:
		Input.action_press("jump")
	var crossed := await _walk_toward(door_marker.global_position + inward * 0.3, 90, true,
		func(): return haveli.wake_elapsed >= 0.0)
	if jump_at_door:
		Input.action_release("jump")
	return crossed


func _walk_toward(point: Vector3, ticks := 390, report := true, until := Callable()) -> bool:
	Input.action_press("move_forward")
	for tick in ticks:
		if until.is_valid() and until.call():
			Input.action_release("move_forward")
			return true
		var offset: Vector3 = point - escape.player.global_position
		offset.y = 0
		if offset.length() < 0.13:
			Input.action_release("move_forward")
			return true
		escape.player.rotation.y = atan2(-offset.x, -offset.z)
		camera.rotation = Vector3.ZERO
		await fixture.advance(1)
	Input.action_release("move_forward")
	if report:
		printerr("Walk did not reach world target ", point, " from ", escape.player.global_position)
	return false
