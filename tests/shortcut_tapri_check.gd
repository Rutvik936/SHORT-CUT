extends RefCounted

const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const Opening := preload("res://scripts/chapters/office_traffic.gd")
const TapriChapter := preload("res://scripts/chapters/shortcut_tapri.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const RunState := preload("res://scripts/state/run_state.gd")

var fixture: Fixture
var opening: Opening
var chapter: TapriChapter
var state: RunState
var check: Callable


func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	await _enter_from_opening()
	await _check_road(true)
	await _check_tapri()
	await _check_handoff(false)
	await fixture.cleanup()
	fixture.setup()
	await _enter_from_opening()
	await _check_road(false)
	await _check_handoff(true)
	return true


func _enter_from_opening() -> void:
	opening = fixture.room
	chapter = opening.get_node("ShortcutTapri")
	state = opening.run_state
	fixture.place_player(Vector3(0, 0.05, -3.55))
	await fixture.advance(18)
	opening.choose(0)
	_bike_key(KEY_E)
	await fixture.advance(5)
	await _ride_to(Vector3(0, 0.05, -11.7))
	await _ride_to(Vector3(0, 0.05, -20.1))
	opening.choose(0)
	state.grant_item(RunState.WATER, 1, &"test_before_shortcut")
	state.change_meter(&"health", -40.0)
	state.change_meter(&"fear", 25.0)
	state.change_meter(&"bladder", 35.0)
	state.change_meter(&"stamina", -13.0)
	opening.bike.drain_fuel(4.0)
	state.request_dialogue_once(&"test_prior_dialogue", "Prior event")
	var transferred: Array[Dictionary] = []
	opening.shortcut_reached.connect(func(payload): transferred.append(payload))
	await _ride_to(Vector3(0, 0.05, -36.5))
	check.call(chapter.active and opening.stage == Opening.Stage.HANDOFF and transferred.size() == 1
		and opening.interaction.vehicle == opening.bike and opening.bike.fuel == 16.0,
		"B06 handoff activates B07 with the same rider, motorcycle and remaining fuel")
	check.call(state.quantity(RunState.WATER) == 1 and state.snapshot().karma == 1
		and state.meter_value(&"health") == 60 and state.meter_value(&"fear") == 25
		and state.meter_value(&"bladder") == 35 and state.meter_value(&"stamina") < 100
		and state.snapshot().played_dialogue.has(&"test_prior_dialogue")
		and chapter.handoff_payload().flags.emergency_known and chapter.handoff_payload().flags.encounter_triggered,
		"Player meters, inventory, karma, one-shot history, and B06 flags carry into B07")
	check.call(opening.get_node("HandoffEnd/Collision").disabled and opening.bike.fuel_consumption_enabled,
		"Physical exit opens and normal burn is enabled")
	var fuel := opening.bike.fuel
	_bike_key(KEY_F)
	Input.action_press("move_forward")
	await fixture.advance(75)
	Input.action_release("move_forward")
	check.call(opening.bike.fuel < fuel and opening.bike.position.z < -38.5, "Riding crosses the road seam and consumes fuel")
	_bike_key(KEY_F)
	await fixture.advance(180)


func _check_road(crush: bool) -> void:
	var initial_karma: int = state.snapshot().karma
	if crush:
		await _ride_to(Vector3(0, 0.05, -53.36))
		check.call(chapter.road_item == TapriChapter.RoadItem.CRUSHED and state.meter_value(&"fear") == 35
			and chapter.cue.text.contains("whisper") and not chapter.marker.visible,
			"Wheel contact crushes the charm and applies fear and whisper")
		await fixture.advance(185)
		await _ride_to(Vector3(0, 0.05, -53.36))
		await _ride_to(Vector3(0, 0.05, -53.36))
		check.call(state.meter_value(&"fear") == 35 and not chapter.cue.text.contains("whisper"),
			"Revisiting the crushed charm cannot reapply fear or replay the whisper")
	else:
		await _ride_to(Vector3(2.3, 0.05, -56))
		check.call(chapter.road_item == TapriChapter.RoadItem.AVOIDED and state.meter_value(&"fear") == 25
			and not chapter.cue.text.contains("whisper"), "Avoiding the charm carries no penalty")
		await _ride_to(Vector3(0, 0.05, -53.36))
		check.call(chapter.road_item == TapriChapter.RoadItem.AVOIDED, "Avoid outcome remains latched on return")
	var camera: Camera3D = opening.player.get_node("Camera3D")
	var look := camera.rotation
	await _ride_to(Vector3(0, 0.05, -67))
	check.call(chapter.network_lost and chapter.signal_status.text == "Phone: No network"
		and opening.bike.get_node("Mirror/Silhouette").visible and chapter.mirror_seen,
		"Network drops and both routes trigger the brief mirror silhouette")
	check.call(state.snapshot().karma == initial_karma and state.meter_value(&"health") == 60
		and camera.rotation.is_equal_approx(look), "Road encounters leave health, karma and camera untouched")
	await fixture.advance(96)
	await _ride_to(Vector3(0, 0.05, -65))
	await _ride_to(Vector3(0, 0.05, -67))
	check.call(not opening.bike.get_node("Mirror/Silhouette").visible, "Mirror expires and cannot replay")


func _check_tapri() -> void:
	await _ride_to(Vector3(0, 0.05, -82))
	_bike_key(KEY_E)
	await fixture.advance()
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	check.call(chapter.seller_menu and opening.subtitle.text.contains("father is missing")
		and opening.choices.text.contains("Hug") and opening.choices.text.contains("Abuse"),
		"Existing E interaction opens the seller's choices and missing-father subtitle")
	_choice(KEY_1)
	check.call(state.snapshot().karma == 1 and chapter.seller_interacted, "Conversation is neutral")
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	_choice(KEY_4)
	check.call(state.snapshot().karma == 1 and not chapter.positive_claimed, "Ignore remains neutral and permits a return")
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	_choice(KEY_2)
	check.call(state.snapshot().karma == 2 and state.quantity(RunState.TAAVIZ) == 1
		and state.quantity(RunState.STICKER) == 1 and state.quantity(RunState.VIBHUTI) == 1,
		"Comfort after ignore grants karma and all three one-time rewards")
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	_choice(KEY_3)
	check.call(state.snapshot().karma == 2 and state.quantity(RunState.TAAVIZ) == 1
		and state.quantity(RunState.VIBHUTI) == 1, "Hug shares the same positive event")
	for attempt in range(2):
		await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
		_choice(KEY_5)
	check.call(state.snapshot().karma == 1 and state.quantity(RunState.TAAVIZ) == 1,
		"Abuse applies one provisional negative change without duplicating or removing rewards")

	for attempt in range(4):
		await _aim_and_interact(chapter.get_node("Water"), Vector3(4.95, 0.05, -82.4))
	check.call(state.quantity(RunState.WATER) == 4 and state.meter_value(&"health") == 60
		and state.meter_value(&"fear") == 35 and state.meter_value(&"bladder") == 35,
		"Water purchase adds inventory up to capacity without drinking")
	_choice(KEY_U)
	check.call(state.quantity(RunState.WATER) == 3 and state.meter_value(&"health") == 80
		and state.meter_value(&"fear") == 20 and state.meter_value(&"bladder") == 60,
		"Separate drink applies the existing configured effects")
	await _aim_and_interact(chapter.get_node("RestroomMarker"), Vector3(4.75, 0.05, -89.2))
	check.call(chapter.restroom_used and state.meter_value(&"bladder") == 0 and state.quantity(RunState.WATER) == 3
		and state.meter_value(&"health") == 80 and not chapter.finished, "Restroom resets bladder and retains inventory and health")


func _check_handoff(skipped: bool) -> void:
	var received: Array[Dictionary] = []
	chapter.chase_reached.connect(func(payload): received.append(payload))
	var before := state.snapshot()
	var fuel := opening.bike.fuel
	if skipped:
		await _ride_to(Vector3(2, 0.05, -104))
	else:
		fixture.place_player(Vector3(0, 0.05, -104))
		await fixture.advance(6)
	check.call(chapter.finished and received.size() == 1 and chapter.seller_interacted != skipped,
		"Tapri can be skipped or visited before B08 handoff")
	if received.size() != 1:
		return
	var result := received[0]
	check.call(result.run.inventory == before.inventory and result.run.karma == before.karma
		and result.bike_fuel == fuel and result.flags.shortcut_accepted
		and result.flags.shortcut.mirror_seen and result.flags.shortcut.completed
		and result.flags.shortcut.seller_interacted != skipped, "B08 payload retains run, bike fuel and story flags")
	await fixture.advance(8)
	check.call(received.size() == 1, "B08 handoff emits once")


func _ride_to(position: Vector3) -> void:
	opening.bike.global_position = position
	await fixture.advance(6)


func _aim_and_interact(target: Node3D, at: Vector3) -> void:
	fixture.place_player(at)
	await fixture.advance()
	var camera: Camera3D = opening.player.get_node("Camera3D")
	var aim := camera.global_position.direction_to(target.global_position)
	opening.player.rotation.y = atan2(-aim.x, -aim.z)
	camera.rotation.x = asin(aim.y)
	_bike_key(KEY_E)
	await fixture.advance()


func _choice(code: Key) -> void:
	chapter._unhandled_key_input(_key(code))


func _bike_key(code: Key) -> void:
	opening.interaction.queue_input(_key(code))


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event
