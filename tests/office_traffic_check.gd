extends RefCounted

const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const Chapter := preload("res://scripts/chapters/office_traffic.gd")
const RunState := preload("res://scripts/state/run_state.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

var fixture: Fixture
var chapter: Chapter
var check: Callable


func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	chapter = fixture.room
	chapter.conversation_seconds = 0.1
	await _check_opening_route()
	await _check_response_and_handoff()
	for choice in [RunState.Decision.IGNORE, RunState.Decision.ABUSE, RunState.Decision.PUNCH]:
		await _fresh()
		await _check_alternate_response(choice)
	await _check_phone_branches()
	await _fresh()
	await _check_collision_and_jump()
	return true


func _check_opening_route() -> void:
	await fixture.advance(20)
	check.call(chapter.stage == Chapter.Stage.OFFICE and not chapter.call_triggered
		and not chapter.get_node("ParkingGate/Collision").disabled,
		"Start in office with call pending and parking exit closed")
	check.call(not chapter.choose(0), "Choice input cannot advance before the call")
	var walk := _key(KEY_W)
	Input.parse_input_event(walk)
	Input.flush_buffered_events()
	check.call(Input.is_action_pressed("move_forward"), "Workspace keyboard event maps to W movement")
	await fixture.advance(198)
	walk.pressed = false
	Input.parse_input_event(walk)
	Input.flush_buffered_events()
	check.call(chapter.stage == Chapter.Stage.CALL and chapter.call_triggered and not chapter.departed
		and chapter.phone == Chapter.Phone.FIRST and not chapter.subtitle.text.contains("critically ill"),
		"Approaching the bike rings the phone without revealing the emergency")
	check.call(not chapter.get_node("ParkingGate/Collision").disabled, "Call blocks departure until the emergency is known")
	_choice_key(KEY_1)
	check.call(chapter.phone_event_state == Chapter.PhoneEventState.CALLING_SISTER
		and not chapter.emergency_known and not chapter.get_node("ParkingGate/Collision").disabled,
		"Answer begins a non-blocking callback conversation while the parking gate remains closed")
	await fixture.advance(60)
	check.call(chapter.stage == Chapter.Stage.PARKING and chapter.emergency_known
		and chapter.phone_event_state == Chapter.PhoneEventState.CONVERSATION_COMPLETED
		and chapter.subtitle.text.contains("critically ill") and chapter.get_node("ParkingGate/Collision").disabled,
		"Completed answer conversation reveals the emergency and unlocks the parking exit")
	check.call(not chapter.choose(0), "Call cannot trigger again in parking")

	_bike_key(KEY_E)
	await fixture.advance()
	check.call(chapter.bike.mode == Motorcycle.Mode.RIDING, "Office route leads to a mountable bike")
	_bike_key(KEY_F)
	Input.action_press("move_forward")
	await fixture.advance(200)
	Input.action_release("move_forward")
	await fixture.advance()
	check.call(chapter.departed and chapter.encounter_triggered and chapter.stage == Chapter.Stage.RESPONSE,
		"Riding through parking and traffic triggers the encounter in order")
	check.call(is_equal_approx(chapter.bike.fuel, chapter.bike.initial_fuel)
		and not chapter.bike.fuel_consumption_enabled, "Opening ride preserves fuel")
	check.call(chapter.subtitle.text.contains("bumps the bike") and chapter.response == -1
		and chapter.run_state.snapshot().karma == 0 and not chapter.get_node("TrafficGate/Collision").disabled,
		"Bump opens response choices with traffic exit gated and karma unchanged")
	check.call(not chapter.get_node("BackgroundCarA").has_method("interact")
		and not chapter.get_node("BackgroundCarB").has_method("interact"),
		"Background cars provide no interaction")


func _check_response_and_handoff() -> void:
	var state := chapter.run_state
	var notices: Array[bool] = []
	state.karma_notice.connect(func(improved): notices.append(improved))
	_choice_key(KEY_1, true)
	check.call(chapter.response == -1, "Held number key does not dispatch an echo")
	_choice_key(KEY_4)
	check.call(chapter.response == -1 and state.snapshot().karma == 0, "Mounted rider cannot punch")
	_choice_key(KEY_1)
	check.call(chapter.stage == Chapter.Stage.CHOICE and state.snapshot().karma == 1
		and notices == [true] and chapter.karma.text == "Karma improved", "Calm resolves once and shows qualitative karma")
	check.call(not chapter.choose(3) and state.snapshot().karma == 1, "Resolved response cannot be applied again")
	# Stop the bike before direct fixture placement to isolate route detection.
	if chapter.bike.engine_running:
		_bike_key(KEY_F)
	await fixture.advance(180)
	state.grant_item(RunState.WATER, 1, &"b06_test_reward")
	state.change_meter(&"fear", 17.0)
	var fuel := chapter.bike.fuel
	_choice_key(KEY_2)
	check.call(chapter.stage == Chapter.Stage.CHOICE and chapter.refusals == 0,
		"Numbered dialogue keys cannot select either road")
	await _place_bike(Vector3(8, 0.05, -29.5))
	check.call(chapter.stage == Chapter.Stage.LOOP and chapter.refusals == 1, "Riding into the main road starts the detour")
	await _place_bike(Vector3(0, 0.05, -27))
	check.call(chapter.stage == Chapter.Stage.LOOP, "Junction cannot skip the detour")
	await _place_bike(Vector3(0, 0.05, -36.5))
	check.call(chapter.stage == Chapter.Stage.LOOP and not chapter.shortcut_accepted, "Committed detour cannot bypass its return")
	await _place_bike(Vector3(8, 0.05, -16.4))
	await _place_bike(Vector3(0, 0.05, -27))
	check.call(chapter.stage == Chapter.Stage.CHOICE and chapter.completed_detours == 1 and notices.size() == 1
		and chapter.call_triggered and chapter.encounter_triggered,
		"Detour returns to choice without replaying call, bump, or karma")
	var received: Array[Dictionary] = []
	chapter.shortcut_reached.connect(func(payload): received.append(payload))
	await _place_bike(Vector3(8, 0.05, -29.5))
	await _place_bike(Vector3(8, 0.05, -16.4))
	await _place_bike(Vector3(0, 0.05, -27))
	check.call(chapter.stage == Chapter.Stage.CHOICE and chapter.completed_detours == 2
		and chapter.subtitle.text.contains("frustrated"), "Second completed detour raises narrative pressure")
	await _place_bike(Vector3(0, 0.05, -36.5))
	check.call(chapter.stage == Chapter.Stage.HANDOFF and received.size() == 1,
		"Crossing the shortcut threshold emits exactly one handoff")
	var payload := chapter.handoff_payload()
	check.call(payload.run.karma == 1 and payload.run.inventory[RunState.WATER] == 1
		and payload.run.meters[&"fear"] == 17.0 and is_equal_approx(payload.bike_fuel, fuel)
		and payload.bike_mode == Motorcycle.Mode.RIDING and payload.flags.refusals == 2
		and payload.flags.completed_detours == 2
		and payload.flags.emergency_known and payload.flags.departed and payload.flags.response == 0
		and payload.flags.shortcut_accepted and (received.is_empty() or received[0].flags == payload.flags),
		"Handoff retains meters, inventory, karma, fuel, mounted state, and story flags")
	await _place_bike(Vector3(0, 0.05, -31))
	await _place_bike(Vector3(0, 0.05, -36.5))
	check.call(received.size() == 1, "Reentering the handoff zone is inert")
	_bike_key(KEY_F)
	await fixture.advance(12)
	check.call(chapter.bike.fuel_consumption_enabled and chapter.bike.fuel < fuel,
		"Normal engine fuel use resumes at handoff")


func _check_alternate_response(choice: int) -> void:
	fixture.place_player(Vector3(0, 0.05, -3.55))
	await fixture.advance(16)
	_choice_key(KEY_1)
	await fixture.advance(50)
	_bike_key(KEY_E)
	await fixture.advance(8)
	await _place_bike(Vector3(0, 0.05, -11.7))
	await _place_bike(Vector3(0, 0.05, -20.1))
	var state := chapter.run_state
	if choice == RunState.Decision.PUNCH:
		_choice_key(KEY_4)
		check.call(chapter.stage == Chapter.Stage.RESPONSE and state.snapshot().karma == 0,
			"Punch rejection leaves the response unresolved while mounted")
		_bike_key(KEY_E)
		await fixture.advance()
		_choice_key(KEY_4)
		check.call(chapter.stage == Chapter.Stage.RESPONSE, "Punch requires approaching the designated driver")
		fixture.place_player(Vector3(1.2, 0.05, -20.25))
		chapter.player.rotation.y = -PI/2
		chapter.player.camera.rotation.x = -.3
		await fixture.advance()
	_choice_key(KEY_1 + choice)
	if choice == RunState.Decision.PUNCH: await fixture.advance(12)
	var expected: int = [1, 0, -1, -2][choice]
	var label: String = ["Calm", "Ignore", "Abuse", "Dismounted punch"][choice]
	check.call(chapter.stage == Chapter.Stage.CHOICE and chapter.response == choice
		and state.snapshot().karma == expected, label + " resolves with its provisional karma effect")
	if expected < 0:
		check.call(chapter.karma.text == "Karma worsened", label + " shows qualitative feedback only")
		for step in range(3):
			state.record_decision(RunState.Decision.GOOD)
		check.call(state.snapshot().karma > 0, label + " still allows later recovery")
	else:
		check.call(chapter.karma.text.is_empty(), "Ignore produces no karma notice")


func _fresh() -> void:
	await fixture.cleanup()
	fixture.setup()
	chapter = fixture.room
	chapter.conversation_seconds = 0.1


func _check_phone_branches() -> void:
	await _fresh()
	check.call(chapter.ring_duration == 5.0, "Incoming ringtone defaults to five seconds")
	chapter.ring_duration = 0.2
	fixture.place_player(Vector3(0, 0.05, -3.55))
	await fixture.advance(8)
	check.call(chapter.phone_event_state == Chapter.PhoneEventState.INCOMING_CALL and chapter.calls_received == 1
		and chapter.phone_notification_history == ["Sister — Incoming call"], "Proximity triggers one incoming call notification")
	await fixture.advance(15)
	check.call(chapter.phone_event_state == Chapter.PhoneEventState.MESSAGE_SEQUENCE and chapter.phone == Chapter.Phone.TEXT,
		"Five-second ringtone window expiry enters the ignored-call message sequence")
	check.call(chapter.phone_notification_history.size() >= 2 and chapter.phone_notification_history[1] == "Sister — Called you",
		"First ignored-call message appears immediately")
	check.call(chapter.bike.begin_use(chapter.interaction, false), "Player can mount the Bullet during the message sequence")
	await fixture.advance()
	chapter.bike.handle_action(&"bike_engine")
	check.call(chapter.bike.mode == Motorcycle.Mode.RIDING and chapter.bike.engine_running and chapter.phone_event_state == Chapter.PhoneEventState.MESSAGE_SEQUENCE,
		"Player can mount and start the Bullet during the message sequence")
	await fixture.advance(120)
	check.call(chapter.phone_event_state == Chapter.PhoneEventState.CALLBACK_AVAILABLE
		and chapter.phone_notification_history.slice(1) == ["Sister — Called you", "Sister — Abe gadhe !!!!",
		"Sister — Phone utha", "Sister — Mummy ki tabyat bahot kharab hogai hai"],
		"All four notifications display separately with exact copy and no duplicates")
	check.call(chapter.phone_message_times_usec.size() == 4
		and absf(float(chapter.phone_message_times_usec[1] - chapter.phone_message_times_usec[0]) / 1000000.0 - 0.7) < 0.12
		and absf(float(chapter.phone_message_times_usec[2] - chapter.phone_message_times_usec[0]) / 1000000.0 - 1.1) < 0.12
		and absf(float(chapter.phone_message_times_usec[3] - chapter.phone_message_times_usec[0]) / 1000000.0 - 1.6) < 0.12,
		"Message sequence uses the requested 0.0, 0.7, 1.1 and 1.6 second offsets")
	check.call(not chapter.get_node("ParkingGate/Collision").disabled and chapter._phone_prompt.text == "[P] Call Sister",
		"Callback prompt appears while the parking exit remains gated")
	chapter.bike.global_position = Vector3(0, chapter.bike.global_position.y, -9.4)
	await fixture.advance(2)
	check.call(chapter.stage == Chapter.Stage.PARKING and chapter.subtitle.text == "Ek minute, pehle isko call kar leta hu."
		and chapter._phone_prompt.visible and not chapter.get_node("ParkingGate/Collision").disabled,
		"Attempting to leave before callback displays the exact reminder and repeats the prompt")
	chapter.bike.global_position = Vector3(0, chapter.bike.global_position.y, -5.3)
	await fixture.advance(2)
	# Call back with P while mounted and engine running; conversation must not lock movement or controls.
	var p_event := InputEventKey.new()
	p_event.pressed = true
	p_event.physical_keycode = KEY_P
	p_event.keycode = KEY_P
	var p_binding_conflict := false
	for action in InputMap.get_actions():
		for binding in InputMap.action_get_events(action):
			if binding is InputEventKey and (binding.keycode == KEY_P or binding.physical_keycode == KEY_P):
				p_binding_conflict = true
	check.call(not p_binding_conflict, "P is not assigned to another configured action")
	chapter._unhandled_key_input(p_event)
	check.call(chapter.phone_event_state in [Chapter.PhoneEventState.CALLING_SISTER, Chapter.PhoneEventState.CONVERSATION_ACTIVE]
		and chapter.phone == Chapter.Phone.CALLBACK and chapter.bike.engine_running,
		"P starts the Sister callback while the player remains mounted and the bike stays running")
	var conversation_start := chapter.bike.global_position
	Input.action_press("move_forward")
	await fixture.advance(12)
	Input.action_release("move_forward")
	check.call(chapter.phone_event_state in [Chapter.PhoneEventState.CALLING_SISTER, Chapter.PhoneEventState.CONVERSATION_ACTIVE]
		and chapter.bike.global_position.distance_to(conversation_start) > 0.05,
		"Movement remains responsive during the Sister conversation")
	await fixture.advance(60)
	check.call(chapter.phone_event_state == Chapter.PhoneEventState.CONVERSATION_COMPLETED
		and chapter.emergency_known and chapter.get_node("ParkingGate/Collision").disabled,
		"Conversation completion records the emergency and opens the parking exit")
	chapter.bike.global_position = Vector3(0, chapter.bike.global_position.y, -12.0)
	await fixture.advance(8)
	chapter._physics_process(0.0)
	check.call(chapter.stage == Chapter.Stage.ROAD, "Parking exit opens after the required conversation")
	check.call(chapter.run_state.snapshot().karma == 0 and chapter.calls_received == 1,
		"Phone flow does not repeat or affect karma")


func _check_collision_and_jump() -> void:
	await fixture.advance(16)
	var walk_peak := await _jump_peak()
	check.call(walk_peak > 0.36 and walk_peak < 0.55 and chapter.player.is_on_floor(),
		"Grounded jump is low and holding Space does not auto-jump")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var sprint_peak := await _jump_peak()
	Input.action_release("move_forward")
	Input.action_release("sprint")
	check.call(sprint_peak > 0.36 and chapter.player.position.z < 5.0, "Jump preserves sprint traversal")
	fixture.place_player(Vector3(0, 0.05, -9))
	await fixture.advance()
	Input.action_press("move_forward")
	await _jump_peak()
	Input.action_release("move_forward")
	check.call(chapter.player.position.z > -10.0 and not chapter.departed
		and not chapter.get_node("ParkingGate/Collision").disabled, "Jump cannot cross closed parking boundary")

	for x in [-1.55, 1.55]:
		var wall := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.4, 2.5, 4)
		collider.shape = box
		wall.add_child(collider)
		wall.position = chapter.bike.position + Vector3(x, 1.25, 0)
		chapter.add_child(wall)
	check.call(chapter.bike.begin_use(chapter.interaction, false), "Mount inside tight parking fixture")
	chapter.bike.drain_fuel(chapter.bike.fuel)
	var bike_y := chapter.bike.position.y
	var mounted_peak := await _jump_peak()
	check.call(absf(mounted_peak - bike_y) < 0.05, "Jump is disabled while mounted")
	var start := chapter.bike.position
	Input.action_press("move_back")
	await fixture.advance(22)
	Input.action_release("move_back")
	await fixture.advance(35)
	check.call(chapter.bike.position.z > start.z + 0.1 and chapter.bike.fuel == 0.0, "Empty bike reverses along the narrow bay")
	_bike_key(KEY_E)
	await fixture.advance()
	check.call(chapter.bike.mode == Motorcycle.Mode.PARKED and absf(chapter.player.position.x) < 0.1
		and chapter.player.position.z > chapter.bike.position.z + 1.2, "Blocked sides select a clear rear dismount")
	check.call(chapter.bike.begin_use(chapter.interaction, true), "Empty bike can enter push mode after dismount")
	start = chapter.bike.position
	Input.action_press("move_forward")
	var pushing_peak := await _jump_peak()
	Input.action_release("move_forward")
	check.call(chapter.bike.position.z < start.z - 0.2 and absf(pushing_peak - bike_y) < 0.05,
		"Empty bike pushes clear and pushing prevents jumping")
	chapter.run_state.change_meter(&"stamina", 20.2 - chapter.run_state.meter_value(&"stamina"))
	Input.action_press("move_back")
	await fixture.advance(20)
	Input.action_release("move_back")
	check.call(chapter.stage == Chapter.Stage.CALL and not chapter.bike.allow_pull_humor
		and chapter.run_state.snapshot().played_dialogue.is_empty()
		and chapter.get_node("HUD/OptionalSubtitle").text.is_empty(),
		"Chapter phone context blocks pulling humor without consuming it")


func _jump_peak() -> float:
	var peak := chapter.player.position.y
	Input.action_press("jump")
	for tick in range(61):
		await fixture.advance(1)
		peak = maxf(peak, chapter.player.position.y)
		if tick == 6:
			Input.action_release("jump")
		elif tick == 8:
			Input.action_press("jump")
	Input.action_release("jump")
	return peak


func _place_bike(position: Vector3) -> void:
	chapter.bike.global_position = position
	await fixture.advance(6)


func _choice_key(code: Key, echo: bool = false) -> void:
	var event := _key(code)
	event.echo = echo
	chapter._unhandled_key_input(event)


func _bike_key(code: Key) -> void:
	chapter.interaction.queue_input(_key(code))


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event
