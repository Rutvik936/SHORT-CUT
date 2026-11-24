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
		await fixture.cleanup()
		fixture.setup()
		chapter = fixture.room
		await _check_alternate_response(choice)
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
		and chapter.subtitle.text.contains("critically ill"), "Walking to the bike triggers the emergency call")
	check.call(not chapter.get_node("ParkingGate/Collision").disabled, "Call blocks departure until acknowledged")
	_choice_key(KEY_1)
	await fixture.advance()
	check.call(chapter.stage == Chapter.Stage.PARKING and chapter.call_acknowledged
		and chapter.get_node("ParkingGate/Collision").disabled, "Acknowledgment unlocks the parking exit")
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
	check.call(chapter.stage == Chapter.Stage.LOOP and chapter.refusals == 1, "Refusal opens the traffic detour")
	await _place_bike(Vector3(0, 0.05, -27))
	check.call(chapter.stage == Chapter.Stage.LOOP, "Junction cannot skip the detour")
	await _place_bike(Vector3(8, 0.05, -29.5))
	await _place_bike(Vector3(8, 0.05, -16.4))
	await _place_bike(Vector3(0, 0.05, -27))
	check.call(chapter.stage == Chapter.Stage.CHOICE and notices.size() == 1
		and chapter.call_triggered and chapter.encounter_triggered,
		"Detour returns to choice without replaying call, bump, or karma")
	var received: Array[Dictionary] = []
	chapter.shortcut_reached.connect(func(payload): received.append(payload))
	_choice_key(KEY_1)
	check.call(chapter.stage == Chapter.Stage.SHORTCUT_OPEN and chapter.shortcut_accepted,
		"Acceptance opens the shortcut handoff")
	await _place_bike(Vector3(0, 0.05, -36.5))
	check.call(chapter.stage == Chapter.Stage.HANDOFF and received.size() == 1,
		"Crossing the shortcut threshold emits exactly one handoff")
	var payload := chapter.handoff_payload()
	check.call(payload.run.karma == 1 and payload.run.inventory[RunState.WATER] == 1
		and payload.run.meters[&"fear"] == 17.0 and is_equal_approx(payload.bike_fuel, fuel)
		and payload.bike_mode == Motorcycle.Mode.RIDING and payload.flags.refusals == 1
		and payload.flags.call_acknowledged and payload.flags.departed and payload.flags.response == 0
		and payload.flags.shortcut_accepted and (received.is_empty() or received[0].flags == payload.flags),
		"Handoff retains meters, inventory, karma, fuel, mounted state, and story flags")
	await _place_bike(Vector3(0, 0.05, -31))
	await _place_bike(Vector3(0, 0.05, -36.5))
	check.call(received.size() == 1, "Reentering the handoff zone is inert")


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
