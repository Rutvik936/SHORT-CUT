extends "res://tests/temple_mother_illusion_check.gd"

const Sleep := preload("res://scripts/chapters/temple_sleep.gd")
var rest: Sleep
const BED_STAND := Vector3(7.02, 0.6, -1.53)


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
	safe = escape.safe
	placement = fixture.room.get_node("IntegratedTemple")
	camera = escape.player.camera
	safe.jungle._begin({"flags": {}})
	safe.active = true
	safe.jungle.stage = safe.jungle.Stage.HANDOFF
	store = safe.jungle.checkpoint
	store.activate(Escape.CP.CP5)
	escape.temple.loop.onward_seen = true
	fixture.place_player(escape.hunt._ground(Vector2(-10, -1583)) + Vector3.UP * 0.045)
	var args := OS.get_cmdline_user_args()
	_pressure(30.0 if "--inspect-low" in args else 60.0)
	await fixture.advance(10)
	if not store.has_checkpoint(Escape.CP.CP6):
		printerr("Could not establish CP6.")
		quit(1)
		return
	escape.hunt.set_physics_process(false)
	_enter()
	if "--inspect-high" in args or "--inspect-low" in args:
		escape.hunt.set_physics_process(true)
		await _face_pandit()
		print("B10.5 inspection: sanctuary active. Bladder=", safe.state.meter_value(&"bladder"),
			". Talk to Pandit ji and select Rest.")
		if DisplayServer.get_name() != "headless":
			var compatibility := root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility"
			print("1280 × 720 Compatibility: ", compatibility)
		return
	safe.subtitle.duration = 0.12
	var checkpoint: Dictionary = store._checkpoints[Escape.CP.CP6].run
	await _face_bed()
	await _press_interact()
	_check(not rest.sleeping and rest.mattress.collision_layer == 0, "Rest permission required")
	await _grant_rest()
	_check(seva.rest_permitted and not seva.accepted, "Rest permission does not require seva")
	await _face_bed()
	_check(_target() == rest.mattress and safe.interaction._current_prompt(false) == "E — Sleep", "Mattress uses standard E prompt")
	await _check_obstruction(rest.mattress)
	_check(_target(0.1) != rest.mattress, "Mattress respects interaction distance")

	var before: Dictionary = safe.state.snapshot()
	var original_pose: Vector3 = escape.player.global_position
	var original_basis: Basis = camera.global_basis
	_clear_lines()
	var first_sleep_frame := Engine.get_physics_frames()
	await _press_interact()
	await _press_interact()
	var elapsed_before := rest.elapsed
	var look := InputEventMouseMotion.new()
	look.relative = Vector2(80, 20)
	Input.parse_input_event(look)
	Input.action_press("move_forward")
	await fixture.advance(30)
	Input.action_release("move_forward")
	_check(rest.sleeping and rest.blackout.visible
		and rest.blackout.color.a > 0 and rest.blackout.color.a < 1 and rest.elapsed > elapsed_before
		and escape.player.global_position.is_equal_approx(original_pose) and camera.global_basis.is_equal_approx(original_basis)
		and not escape.player.is_physics_processing() and not safe.interaction.is_physics_processing(),
		"Sleep fades in, blocks movement/look/E, and cannot restart")
	await fixture.advance(35)
	_check(rest.blackout.color.a == 1.0, "Blackout reaches full opacity during sleep")
	while rest.sleeping and rest.elapsed < 9.5:
		await fixture.advance(1)
	_check(rest.blackout.color.a > 0 and rest.blackout.color.a < 1 and rest.sleeping, "Fade-out is part of the same sleep")
	await _finish_sleep()
	var sleep_frames := Engine.get_physics_frames() - first_sleep_frame
	_check(sleep_frames >= 600 and sleep_frames <= 603 and rest.elapsed == 10.0
		and rest.bladder_interruptions == 1 and safe.subtitle.text == Sleep.BLADDER_LINES[0],
		"Exactly 60 pressure gives first interruption at ten seconds")
	_check(safe.state.snapshot() == before and not rest.blackout.visible and escape.player.is_physics_processing()
		and escape.player.is_processing_unhandled_input() and safe.interaction.is_physics_processing()
		and escape.player.global_position.distance_to(rest.wake_point.global_position) < 0.03,
		"Wake restores normal controls beside mattress and preserves all run state")
	_check(pandit.toilet_topic_available and pandit.choices.get_node("Text").text.contains(Sleep.Pandit.TOILET_QUESTION),
		"First interruption unlocks additional toilet dialogue")
	await _ask_toilet()
	await _dismiss_mother()
	await _walk_to(8.2)
	_check(rest.selected_haveli_route == Sleep.TOILET_ROUTE and fixture.room.is_inside_tree(), "Deliberate front exit records toilet route only")
	for index in range(1, 5):
		await _sleep_once()
		_check(rest.bladder_interruptions == index + 1 and safe.subtitle.text == Sleep.BLADDER_LINES[index],
			"Approved bladder interruption %d increments exactly once" % (index + 1))
	await _sleep_once()
	_check(rest.dawn_ready and rest.bladder_interruptions == 5 and safe.jungle.opening.objective.text == "Speak with Pandit ji."
		and rest.mattress.collision_layer == 0 and fixture.room.is_inside_tree(),
		"Sixth high-pressure sleep reaches dawn once without an ending")
	await _face_bed()
	await _press_interact()
	_check(not rest.sleeping and rest.dawn_ready, "Dawn-ready state prevents duplicate sleep progression")

	_retry(checkpoint)
	_enter()
	await _grant_rest()
	_pressure(59.0)
	await _sleep_once()
	_check(rest.concern_interrupted and rest.bladder_interruptions == 0 and safe.subtitle.text == Sleep.CONCERN,
		"Below 60 plays mother's concern once")
	await _dismiss_mother()
	await _walk_to(8.2)
	_check(rest.selected_haveli_route == Sleep.HOME_ROUTE, "Deliberate front exit after concern records fake escape")
	await _sleep_once()
	_check(rest.dawn_ready and rest.bladder_interruptions == 0 and safe.jungle.opening.objective.text == "Speak with Pandit ji.",
		"Next low-pressure sleep reaches dawn without repeating concern")

	_retry(checkpoint)
	_enter()
	await _grant_rest()
	_pressure(30.0)
	await _sleep_once()
	_pressure(60.0)
	await _sleep_once()
	await _ask_toilet()
	await _dismiss_mother()
	await _retreat()
	await _walk_to(7.30)
	_check(pandit.exit_choice.is_valid() and rest.selected_haveli_route == &""
		and sanctuary.protects(escape.player.global_position), "Two eligible routes show the shared dialogue panel inside the gate")
	_key(KEY_3)
	await _walk_to(7.7)
	_check(not pandit.exit_choice.is_valid() and rest.armed_route == &"" and rest.selected_haveli_route == &"",
		"Stay cancels and does not reopen during the same approach")
	await _retreat()
	await _walk_to(7.30)
	_key(KEY_ESCAPE)
	_check(not pandit.exit_choice.is_valid() and rest.armed_route == &"", "Escape cancels route selection")
	await _retreat()
	await _walk_to(7.30)
	_key(KEY_1)
	_check(rest.armed_route == Sleep.TOILET_ROUTE and rest.selected_haveli_route == &"", "Choosing toilet waits for a voluntary crossing")
	await _retreat()
	await _walk_to(7.30)
	_key(KEY_2)
	_check(rest.armed_route == Sleep.HOME_ROUTE and rest.selected_haveli_route == &"", "Choosing home waits for a voluntary crossing")
	await _walk_to(8.2)
	_check(rest.selected_haveli_route == Sleep.HOME_ROUTE, "Chosen route records on crossing")
	mother.selected_haveli_route = Mother.MOTHER_ROUTE
	_check(rest.get_selected_haveli_route() == Mother.MOTHER_ROUTE, "Recorded mother illusion route retains priority")

	_retry(checkpoint)
	_enter()
	await _grant_rest()
	await _face_bed()
	await _press_interact()
	await fixture.advance(30)
	_check(rest.sleeping and rest.blackout.visible, "Sleep is active before Retry")
	_retry(checkpoint)
	_check(escape.player.is_physics_processing() and escape.player.is_processing_unhandled_input()
		and safe.interaction.is_physics_processing() and not rest.blackout.visible, "Retry during sleep restores visibility and input")
	await fixture.cleanup()
	print("B10.5: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _pressure(value: float) -> void:
	safe.state.change_meter(&"bladder", value - safe.state.meter_value(&"bladder"))


func _grant_rest() -> void:
	await _open_topics()
	await _topic(2)


func _face_bed() -> void:
	await _look_at(rest.mattress, BED_STAND)


func _sleep_once() -> void:
	_clear_lines()
	await _face_bed()
	await _press_interact()
	await _finish_sleep()


func _finish_sleep() -> void:
	for tick in 605:
		if not rest.sleeping:
			break
		await fixture.advance(1)
	await fixture.advance(1)


func _ask_toilet() -> void:
	_clear_lines()
	await _face_pandit()
	if not pandit.choices.visible:
		await _press_interact()
	var state_before: Dictionary = safe.state.snapshot()
	_key(KEY_5)
	var reply_seen := false
	for tick in 65:
		if safe.subtitle.text == Sleep.TOILET_REPLY:
			reply_seen = true
		if rest.toilet_asked:
			break
		await fixture.advance(1)
	_check(reply_seen and rest.toilet_asked and safe.state.snapshot() == state_before,
		"Toilet reply resolves without altering rewards or karma")


func _dismiss_mother() -> void:
	_clear_lines()
	await _place(Vector3(0, 0, 6))
	await fixture.advance(30)
	_face_gate()
	await _walk_to(7.3)
	await fixture.advance(35)
	_check(mother.dismissed and mother.selected_haveli_route == &"", "Mother illusion dismissed from inside the gate")


func _retreat() -> void:
	await _place(Vector3(0, 0, 6))
	_face_gate()


func _retry(checkpoint: Dictionary) -> void:
	_check(store.retry(Escape.CP.CP6) and safe.state.snapshot() == checkpoint and not rest.sleeping
		and rest.bladder_interruptions == 0 and not rest.concern_interrupted and not rest.toilet_asked
		and not rest.dawn_ready and rest.get_selected_haveli_route() == &"" and not pandit.toilet_topic_available,
		"CP6 restores checkpoint and clears sleep, dialogue unlock and route state")
