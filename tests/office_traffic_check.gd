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
	await fixture.advance()
	check.call(chapter.stage == Chapter.Stage.PARKING and chapter.emergency_known
		and chapter.subtitle.text.contains("critically ill") and chapter.get_node("ParkingGate/Collision").disabled,
		"Answering the first call reveals the emergency and unlocks the parking exit")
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
		await fixture.advance()
	_choice_key(KEY_1 + choice)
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


func _check_phone_branches() -> void:
	# -1 lets the phone ring out. The other entries are the numbered choices.
	for branches in [[1, 0], [2, 1], [-1, 2], [1, -1], [-1, -1]]:
		await _fresh()
		chapter.ring_duration = 0.2
		chapter.retry_delay = 0.25
		fixture.place_player(Vector3(0, 0.05, -3.55))
		await fixture.advance(7)
		check.call(chapter.calls_received == 1 and not chapter.emergency_known, "First ring starts once")
		if branches[0] >= 0:
			chapter.choose(branches[0])
		else:
			await fixture.advance(12)
		check.call(chapter.phone == Chapter.Phone.WAITING and not chapter.emergency_known
			and not chapter.get_node("ParkingGate/Collision").disabled, "Missed first call waits without revealing emergency")
		await fixture.advance(16)
		check.call(chapter.phone == Chapter.Phone.SECOND and chapter.calls_received == 2
			and not chapter.emergency_known, "Retry rings exactly once after its delay")
		if branches[1] >= 0:
			chapter.choose(branches[1])
		else:
			await fixture.advance(14)
		await fixture.advance(3)
		var expected := Chapter.Phone.ANSWERED if branches[1] == 0 else Chapter.Phone.TEXT
		check.call(chapter.phone == expected and chapter.emergency_known and chapter.stage == Chapter.Stage.PARKING
			and chapter.subtitle.text.contains("critically ill") and chapter.get_node("ParkingGate/Collision").disabled,
			"Second call answer or text establishes emergency and releases parking gate")
		if expected == Chapter.Phone.TEXT:
			check.call(chapter.choose(0) and chapter.phone == Chapter.Phone.CALLBACK
				and not chapter.choose(0), "Emergency text allows exactly one callback")
		await fixture.advance(25)
		check.call(chapter.run_state.snapshot().karma == 0 and chapter.calls_received == 2,
			"No missed-call karma or duplicate rings")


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
