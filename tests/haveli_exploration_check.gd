extends "res://tests/haveli_architecture_check.gd"

const Exploration := Haveli.Exploration
const Events := Exploration.Events
const Prop := preload("res://scenes/props/carryable_prop.tscn")

var chapter: Exploration


func _run() -> void:
	if not await _setup_chapter():
		return
	var args := OS.get_cmdline_user_args()
	var startup := "--startup-check" in args
	for selected: StringName in Haveli.ROUTES:
		if "--inspect-arrival-" + String(selected).replace("_", "-") in args:
			if await _reach_arrival(selected):
				root.window_input.connect(_inspection_key)
				print("B11.2 original arrival: ", selected, ". Follow the gallery. F9: Retry.")
			else:
				await fixture.cleanup()
				quit(1)
			return
	if startup or "--inspect-old-bedroom" in args:
		var ready := await _reach_arrival(Sleep.HOME_ROUTE)
		if ready:
			# Stage the doorway directly for inspection. Playable routes still walk the galleries.
			await _place_wada(Vector3(6.5, 0, 0.60), 2)
			ready = haveli.wake_elapsed >= 0.0
		if ready:
			await fixture.advance(132)
			ready = haveli.completed and store.has_checkpoint(Escape.CP.CP7) and haveli.exploration.active
		var canvas := root.get_visible_rect()
		var curtain_fills_canvas := haveli.blackout.get_rect().is_equal_approx(canvas)
		var compatibility := root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility"
		print("B11.2 Old Bedroom ready=", ready, " window=", root.size, " renderer=", RenderingServer.get_current_rendering_method(),
			" blackout covers canvas=", curtain_fills_canvas)
		if startup or not ready:
			await fixture.cleanup()
			quit(0 if ready and compatibility and curtain_fills_canvas else 1)
		else:
			root.window_input.connect(_inspection_key)
			print("L: lighter. T: switch after flashlight collection. F9: Retry at CP7 in this inspection fixture.")
		return
	if await _check_wake():
		chapter = haveli.exploration
		await _check_lights()
		await _check_darkness()
		await _check_furniture()
		await _check_events()
	await fixture.cleanup()
	print("B11.2: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _inspection_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F9:
		safe.jungle.retry_jungle()


func _check_wake() -> bool:
	var entered := await _reach_arrival(Sleep.TOILET_ROUTE) and await _walk_to_blackout()
	_check(entered and haveli.blackout.visible and not store.has_checkpoint(Escape.CP.CP7),
		"Toilet side doorway starts the blackout without a CP7 save")
	if not entered:
		return false
	await fixture.advance(35)
	var bedroom: Marker3D = wada.get_node("ArrivalMarkers/OldBedroom_WakeUp")
	_check(haveli.wake_placed and haveli.blackout.color.a > 0.95
		and escape.player.global_position.distance_to(bedroom.global_position) < 0.05
		and not escape.player.is_physics_processing() and not escape.player.is_processing_unhandled_input()
		and not store.has_checkpoint(Escape.CP.CP7), "Rutvik is moved while fully black with no premature CP7")
	var stage := haveli.stage
	_check(safe.jungle.retry_jungle(), "Before wake completion Retry selects CP6")
	await fixture.advance(3)
	_check(not is_instance_valid(stage) and not haveli.blackout.visible and not store.has_checkpoint(Escape.CP.CP7)
		and not safe.jungle.daylight_active and escape.temple.loop.is_physics_processing()
		and escape.player.is_physics_processing() and escape.player.is_processing_unhandled_input()
		and safe.interaction.is_physics_processing() and safe.jungle.is_processing_unhandled_key_input(),
		"CP6 Retry clears the blackout, restores controls and returns to nighttime")
	entered = await _reach_arrival(Sleep.HOME_ROUTE) and await _walk_to_blackout(true)
	_check(entered and Haveli.MAIN_ENTRY.has_point(_player_plan()) and wada.to_local(escape.player.global_position).y > 0.05,
		"The main doorway also triggers the fade when crossed in a jump")
	if not entered:
		return false
	await fixture.advance(132)
	var ready: bool = haveli.completed and haveli.exploration.active and store.has_checkpoint(Escape.CP.CP7)
	_check(ready and not haveli.blackout.visible and escape.player.is_physics_processing()
		and escape.player.is_processing_unhandled_input() and safe.interaction.is_physics_processing(),
		"Completing the fade saves CP7 and restores movement, camera and interaction")
	if not ready:
		return false
	await fixture.advance(10)
	var saved: Dictionary = store._checkpoints[Escape.CP.CP7].duplicate(true)
	_check(not store.activate(Escape.CP.CP7) and store._checkpoints[Escape.CP.CP7] == saved,
		"The initial wake-up cannot overwrite CP7")
	return true


func _check_lights() -> void:
	_check(not chapter.switched_on and not chapter.flashlight_selected and chapter.rig.get_parent() == camera,
		"Rutvik wakes with the pocket lighter ready and switched off")
	await _press(KEY_T)
	_check(not chapter.flashlight_selected and not chapter.flashlight.visible, "T cannot select an undiscovered flashlight")
	var prop: RigidBody3D = Prop.instantiate()
	fixture.room.add_child(prop)
	prop.global_position = escape.player.global_position + Vector3.UP
	safe.interaction.pick_up(prop)
	await _press(KEY_L)
	_check(chapter.lighter.visible and chapter.lighter_model.visible and not chapter.flashlight.visible
		and safe.interaction.carried_prop == prop and safe.subtitle.text == Exploration.LIGHTER_LINE,
		"The first L press lights the lighter and uses the approved subtitle while a prop stays held")
	var before := escape.player.global_position
	var pitch := camera.rotation.x
	escape.player.apply_mouse_look(Vector2(3, 9))
	Input.action_press("move_forward")
	await fixture.advance(16)
	Input.action_release("move_forward")
	_check(escape.player.global_position.distance_to(before) > 0.35 and not is_equal_approx(pitch, camera.rotation.x)
		and safe.subtitle.text == Exploration.LIGHTER_LINE, "Movement and mouse look remain available throughout the line")
	safe.interaction.clear_carried_prop()
	prop.queue_free()
	safe.subtitle.clear()
	await _press(KEY_L)
	await _press(KEY_L)
	_check(chapter.lighter.visible and not chapter.first_lighter_queued and safe.subtitle.text.is_empty(),
		"The lighter subtitle plays once per CP7 attempt")
	Input.action_press("interact")
	await _place_wada(Vector3(10.16, 0, 17.57))
	camera.look_at(chapter.flashlight_pickup.target_shape.global_position)
	_check(safe.interaction._target(-1.0, true) == chapter.flashlight_pickup, "Storage flashlight uses the existing interaction ray")
	await _press_interact()
	Input.action_release("interact")
	_check(chapter.flashlight_collected and not chapter.flashlight_pickup.visible and chapter.flashlight_pickup.collision_layer == 0,
		"One E interaction collects the flashlight and removes its pickup target")
	chapter.flashlight_pickup.interact(safe.interaction)
	_check(chapter.flashlight_collected and not chapter.flashlight_pickup.visible, "A second access cannot collect another flashlight")
	await _press(KEY_T)
	_check(chapter.flashlight.visible and chapter.flashlight_model.visible and not chapter.lighter.visible,
		"T transfers active lighting to the longer directional flashlight")
	await _press(KEY_L)
	_check(not chapter.lighter.visible and not chapter.flashlight.visible, "L switches the selected source off")
	await _press(KEY_T)
	_check(not chapter.switched_on and not chapter.flashlight_selected, "Changing selection while off leaves both lights off")
	await _press(KEY_L)
	await _place_wada(Vector3(-8.2, 0, 11.7))
	await fixture.advance(720)
	_check(chapter.lighter.visible, "The lighter stays active through prolonged use")
	await _press(KEY_T)
	await fixture.advance(720)
	_check(chapter.flashlight.visible and not chapter.lighter.visible, "The flashlight stays active without a battery timer")
	safe.state.grant_item(State.WATER, 1, &"b112_water_probe")
	safe.state.change_meter(&"health", -10.0)
	var health: float = safe.state.meter_value(&"health")
	await _press(KEY_U)
	_check(safe.state.quantity(State.WATER) == 0 and safe.state.meter_value(&"health") > health
		and chapter.flashlight.visible, "The existing water input works with the flashlight active")
	safe.subtitle.clear()


func _check_darkness() -> void:
	await _place_wada(Vector3(-8.2, 0, 11.7))
	await _press(KEY_L)
	var initial: float = safe.state.meter_value(&"fear")
	await fixture.advance(290)
	_check(not chapter.environmentally_lit and is_equal_approx(safe.state.meter_value(&"fear"), initial),
		"The Old Bedroom dark corner has a full five-second fear grace period")
	await fixture.advance(70)
	_check(absf(safe.state.meter_value(&"fear") - initial - 0.5) < 0.035, "Dark fear rises at 0.5 points per second after grace")
	var before_toggle: float = safe.state.meter_value(&"fear")
	await _press(KEY_L)
	var feared: float = safe.state.meter_value(&"fear")
	await fixture.advance(65)
	_check(chapter.dark_time == 0.0 and feared >= before_toggle \
		and is_equal_approx(safe.state.meter_value(&"fear"), feared),
		"Active handheld light resets the grace period without removing fear")
	await _place_wada(Vector3(-10.3, 0, 7.25))
	await _press(KEY_L)
	await fixture.advance(360)
	_check(chapter.environmentally_lit and chapter.dark_time == 0.0 and is_equal_approx(safe.state.meter_value(&"fear"), feared),
		"An unobstructed environmental lamp prevents darkness fear")
	await _place_wada(Vector3(6.5, 0, -0.7))
	await fixture.advance(360)
	_check(chapter.dark_time == 0.0 and is_equal_approx(safe.state.meter_value(&"fear"), feared),
		"Darkness fear does not run on the exterior approach")
	await _place_wada(Vector3(-8.2, 0, 11.7))
	safe.state.change_meter(&"fear", 99.8 - safe.state.meter_value(&"fear"))
	var health: float = safe.state.meter_value(&"health")
	await fixture.advance(382)
	_check(is_equal_approx(safe.state.meter_value(&"fear"), 100.0)
		and safe.state.meter_value(&"health") == health and haveli.completed, "Fear clamps at 100 without dealing damage or triggering Retry")
	_check(safe.jungle.retry_jungle() and chapter.dark_time == 0.0 and not chapter.flashlight_collected
		and chapter.flashlight_pickup.visible and not chapter.first_lighter_spoken, "CP7 Retry resets the light, pickup, dialogue and fear grace")
	await fixture.advance()


func _check_furniture() -> void:
	await _place_wada(Vector3(-10.35, 0, 10.12))
	camera.look_at(chapter.inspectable.target_shape.global_position)
	await _press_interact()
	_check(safe.subtitle.text == "An empty earthen bowl.", "E inspects the Old Bedroom object through subtitles")
	safe.subtitle.clear()
	await _place_wada(Vector3(-10.4, 0, 10.68))
	camera.look_at(chapter.cupboard.target_shape.global_position)
	await _press_interact()
	_check(chapter.cupboard.open, "E opens the cupboard")
	await fixture.advance(16)
	await _press_interact()
	_check(not chapter.cupboard.open, "E closes the cupboard")
	await _place_wada(Vector3(-9.35, 3.5, 18.01))
	camera.look_at(chapter.drawer.target_shape.global_position)
	await _press_interact()
	_check(chapter.drawer.open, "E opens the study drawer")
	await fixture.advance(16)
	await _press_interact()
	_check(not chapter.drawer.open, "E closes the study drawer")
	await _place_wada(Vector3(5.35, 0, 17.22))
	camera.look_at(chapter.storage_door.target_shape.global_position)
	await _press_interact()
	_check(chapter.storage_door.open, "Door refuses to close on a player in its clearance volume")
	await _place_wada(Vector3(5.84, 0, 17.45))
	camera.look_at(chapter.storage_door.target_shape.global_position)
	await _press_interact()
	_check(not chapter.storage_door.open and chapter.storage_door.solid_leaf.collision_layer == 1,
		"E closes a door when its threshold is clear")
	camera.look_at(chapter.storage_door.target_shape.global_position)
	await _press_interact()
	_check(chapter.storage_door.open and chapter.storage_door.solid_leaf.collision_layer == 0,
		"E immediately reopens the solid door")


func _check_events() -> void:
	_check(safe.jungle.retry_jungle(), "Restore a fresh attempt for the five event checks")
	await fixture.advance()
	await _press(KEY_L)
	_check(chapter.first_lighter_spoken and safe.subtitle.text == Exploration.LIGHTER_LINE,
		"First lighter dialogue returns after CP7 Retry")
	await _place_wada(Vector3(0, 0, 8.0))
	_check(not chapter.events.playing() and chapter.events.occurred.is_empty(), "The first lighter subtitle defers an eligible door slam")
	safe.subtitle.clear()
	await fixture.advance(3)
	var director := chapter.events
	_check(director.current == Events.Event.DOOR_SLAM and not chapter.bedroom_door.open,
		"The Old Bedroom door slams from the central hall")
	_check(escape.player.is_physics_processing() and escape.player.is_processing_unhandled_input(),
		"The horror event leaves player controls unchanged")
	await _place_wada(Vector3(-4.27, 0, 8.1), 2)
	camera.look_at(chapter.bedroom_door.target_shape.global_position)
	await _press_interact()
	_check(chapter.bedroom_door.open, "The slammed bedroom door is immediately reopenable by E")
	await _wait_event(Events.Event.DOOR_SLAM, 0.6)
	await _place_wada(Vector3(0, 0, 17.5))
	_check(director.current == Events.Event.NONE and not director.occurred.has(Events.Event.FOOTSTEPS),
		"Rear passage does not start a second event during spacing")
	await fixture.advance(400)
	_check(director.current == Events.Event.NONE and director.rest_left > 0.0,
		"Spacing is at least eight seconds from the preceding event's end")
	Input.action_press("interact")
	await fixture.advance(95)
	_check(not director.occurred.has(Events.Event.FOOTSTEPS), "An active interaction defers an eligible event")
	Input.action_release("interact")
	await fixture.advance(3)
	_check(director.current == Events.Event.FOOTSTEPS and director.sound.stream == director.footstep,
		"Rear passage triggers the positional footsteps once")
	await _wait_event(Events.Event.FOOTSTEPS, 2.0)
	await fixture.advance(485)
	_check(director.occurred.size() == 2 and not director.playing(), "Remaining inside the rear passage does not repeat the footsteps")
	await _place_wada(Vector3(8.5, 0, 17.45))
	_check(director.current == Events.Event.MOVING_OBJECT, "Storage Room triggers the shelf object's movement")
	await _wait_event(Events.Event.MOVING_OBJECT, 1.4)
	_check(chapter.sliding_object.position.distance_to(director.object_start) > 0.35, "The object visibly changes position on the shelf")
	await fixture.advance(485)
	await _place_wada(Vector3(6.2, 3.5, 11.0))
	_check(director.current == Events.Event.SILHOUETTE and director.silhouette.visible and director._silhouette_clear(),
		"Bhakshi appears on the opposite gallery with clear space around the silhouette")
	await _wait_event(Events.Event.SILHOUETTE, 1.2)
	_check(not director.silhouette.visible, "The gallery silhouette disappears at the end of its cue")
	await fixture.advance(485)
	await _press(KEY_L)
	await _place_wada(Vector3(0, 3.5, 15.5))
	_check(not director.occurred.has(Events.Event.FLICKER), "Without an active light, flicker is deferred and remains available")
	await _press(KEY_L)
	await fixture.advance(3)
	_check(director.current == Events.Event.FLICKER and not chapter.lighter.visible, "An active handheld light flickers in the upper corridor")
	var found_light := false
	var found_dark := false
	for i in 18:
		await fixture.advance(4)
		found_light = found_light or chapter.lighter.visible
		found_dark = found_dark or not chapter.lighter.visible
	_check(found_light and found_dark, "Flicker alternates actual light emission using the selected source")
	await _wait_event(Events.Event.FLICKER, 2.0)
	_check(chapter.lighter.visible and not chapter.interference and director.occurred.size() == 5,
		"Flicker ends automatically and exactly five event flags remain set")
	_check(safe.state.meter_value(&"health") == 100.0 and safe.state.meter_value(&"fear") == 0.0
		and escape.hunt.hunt_finished and not escape.hunt.actor.visible,
		"The events cause no direct health or fear changes and never restart the pursuit")
	_check(safe.jungle.retry_jungle() and director.occurred.is_empty() and not director.playing()
		and director.rest_left == 0.0 and not director.silhouette.visible and chapter.bedroom_door.open
		and chapter.sliding_object.position.is_equal_approx(director.object_start) and not chapter.switched_on
		and not haveli.blackout.visible, "CP7 Retry resets all five events, their visuals, and the light without replaying the blackout")
	await _place_wada(Vector3(0, 0, 8.0))
	await _press(KEY_L)
	_check(director.playing() and chapter.first_lighter_queued and safe.subtitle.text.is_empty(),
		"First lighter activation queues the line if an event is already running")
	await fixture.advance(38)
	_check(not director.playing() and chapter.first_lighter_spoken and safe.subtitle.text == Exploration.LIGHTER_LINE,
		"The queued lighter line plays once the existing cue ends")


func _wait_event(event: Events.Event, expected: float) -> void:
	var tick_limit := ceili(expected * 60.0) + 4
	for i in tick_limit:
		if chapter.events.current != event:
			break
		await fixture.advance(1)
	_check(not chapter.events.playing() and absf(chapter.events.elapsed - expected) <= 1.1 / 60.0,
		"Event duration is %.1f seconds" % expected)


func _place_wada(local: Vector3, ticks := 8) -> void:
	fixture.place_player(wada.to_global(local + Vector3.UP * 0.035))
	await fixture.advance(ticks)


func _player_plan() -> Vector2:
	var at := wada.to_local(escape.player.global_position)
	return Vector2(at.x, at.z)


func _press(keycode: Key) -> void:
	var pressed := InputEventKey.new()
	pressed.physical_keycode = keycode
	pressed.pressed = true
	Input.parse_input_event(pressed)
	var released: InputEventKey = pressed.duplicate()
	released.pressed = false
	Input.parse_input_event(released)
	await fixture.advance(3)
