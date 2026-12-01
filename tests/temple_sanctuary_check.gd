extends SceneTree
## B10.1 probe and development-only start just before the final pursuit.

const Chapter := preload("res://scenes/chapters/office_to_temple_escape.tscn")
const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const Escape := preload("res://scripts/chapters/temple_escape.gd")

var fixture: Fixture
var escape: Escape
var sanctuary
var pandit
var safe
var placement: Node3D
var camera: Camera3D
var failures := 0
var passes := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	fixture = Fixture.new(self, Chapter)
	fixture.setup()
	escape = fixture.room.get_node("TempleEscape")
	sanctuary = fixture.room.get_node("SacredSanctuary")
	pandit = sanctuary.pandit
	safe = escape.safe
	placement = fixture.room.get_node("IntegratedTemple")
	camera = escape.player.camera
	safe.jungle._begin({"flags": {}})
	safe.active = true
	safe.jungle.stage = safe.jungle.Stage.HANDOFF
	safe.bike.fuel = 0.0
	await _place(Vector3(10, -1.0, 21.0))
	var store = safe.jungle.checkpoint
	store.activate(Escape.CP.CP5)
	escape.temple.loop.onward_seen = true
	# The same grounded entry coordinates used by the normal approach fixture.
	fixture.place_player(escape.hunt._ground(Vector2(-10, -1583)) + Vector3.UP * 0.045)
	await fixture.advance(10)
	if not store.has_checkpoint(Escape.CP.CP6):
		printerr("Could not establish the normal CP6 checkpoint.")
		quit(1)
		return
	var plaza := Vector3(0, 0, 5.35)
	await _place(plaza)
	if "--inspect" in OS.get_cmdline_user_args():
		escape.player.rotation = Vector3.ZERO
		camera.rotation = Vector3.ZERO
		print("B10.1 inspection: start in the courtyard just before final pursuit. Run toward the temple.")
		return
	escape.hunt.set_physics_process(false)
	_check(not sanctuary.protects(placement.to_global(plaza)) and not escape.arrived, "Courtyard begins unprotected")
	await _place(Vector3(0, 0, 4.7))
	escape._advance()
	_check(escape.started and escape.hunt.final_pursuit and not sanctuary.active, "Final chase remains active in the courtyard")
	await _place(Vector3(0, 0.6, 0.025))
	escape._advance()
	_check(not sanctuary.active, "No protection just before the doorway")
	var before: Dictionary = safe.state.snapshot()
	var count: int = store._checkpoints.size()
	escape.hunt.actor.global_position = placement.to_global(Vector3(0, 0.6, 0.9))
	escape.hunt._start_telegraph()
	fixture.place_player(placement.to_global(Vector3(0, 0.61, -0.025)))
	escape._advance()
	_check(sanctuary.active and escape.arrived and escape.hunt.hunt_finished
		and escape.hunt.strike == Escape.Hunt.Strike.IDLE and not escape.hunt.actor.visible
		and not sanctuary.contains_point(escape.hunt.actor.global_position),
		"Doorway activates sanctuary, cancels attack, and keeps Bhakshi outside")
	_check(before == safe.state.snapshot() and count == store._checkpoints.size(), "Arrival grants no rewards and preserves run state")
	_check(pandit.introduction_started and _ends_with(safe.pending_lines, pandit.INTRO)
		and not escape.player.encounter_motion_locked and camera.current,
		"Approved introduction queues once with player and camera controls intact")
	var queue_size: int = safe.pending_lines.size()
	sanctuary._activate()
	escape._advance()
	_check(safe.pending_lines.size() == queue_size, "Repeated activation does not repeat the introduction")
	for point: Vector3 in [plaza, Vector3(5.9, 0.8, 4.3), Vector3(-5.7, 1.6, 4.05),
			Vector3(0, 0.6, -6), Vector3(0, 0.6, -11), Vector3(-7, 0.6, -1.6),
			Vector3(7, 0.6, -1.6), Vector3(-8, 0.6, -1.2)]:
		_check(sanctuary.protects(placement.to_global(point)), "Protected premises sample " + str(point))
	_check(not sanctuary.protects(placement.to_global(Vector3(0, 0, 8.4))), "Ground beyond the premises is outside")
	await _place(plaza)
	escape.hunt._on_bell()
	escape.hunt._physics_process(1.0)
	_check(sanctuary.active and escape.hunt.hunt_finished and not escape.hunt.actor.visible, "Returning to the courtyard cannot reactivate the hunt")

	safe.subtitle.duration = 0.15
	await _place(Vector3(-1.55, 0.6, -8.9))
	_aim()
	await _press_interact()
	_check(not pandit.main_started, "E cannot start conversation outside normal distance")
	await _place(Vector3(-3.6, 0, -11.98))
	_aim()
	await _press_interact()
	_check(not pandit.main_started and safe.interaction._target() != pandit, "Shrine wall obstructs the stock interaction ray")
	await _place(Vector3(-1.55, 0.6, -10.5))
	_aim()
	await fixture.advance(1)
	var lighting = fixture.room.get_node("TempleLighting")
	_check(escape.player.is_on_floor() and absf(placement.to_local(escape.player.global_position).y - 0.6) < 0.012
		and lighting.get_node("WarmLights/ShrineKey").is_visible_in_tree()
		and lighting.get_node("DiyaFlames/ShrineWestSamai").is_visible_in_tree(),
		"Existing shrine floor, warm light and lamp flame remain functional")
	var conversation_before: Dictionary = safe.state.snapshot()
	_check(safe.interaction._current_prompt(false) == "E  Talk to Pandit ji", "Existing look and proximity prompt appears")
	camera.rotation.y += PI
	await _press_interact()
	_check(not pandit.main_started, "Looking away prevents E interaction")
	_aim()
	await _press_interact()
	_check(pandit.main_started and _ends_with(safe.pending_lines, pandit.MAIN), "E queues the six supplied lines in order")
	safe.subtitle.clear()
	var printed: Array[String] = []
	for tick in 140:
		await fixture.advance(1)
		var current: String = safe.subtitle.text
		if pandit.MAIN.has(current) and not printed.has(current):
			printed.append(current)
		if pandit.main_complete:
			break
	_check(printed == pandit.MAIN and pandit.choices.visible, "The existing subtitle system plays the full conversation and opens choices")
	for i in pandit.TOPICS.size():
		_check(pandit.choices.get_node("Text").text.contains(pandit.QUESTIONS[i]), "Approved choice %d stays available" % (i + 1))
		_key(KEY_1 + i)
		_check(not pandit.choices.visible and pandit.selected_topics.has(pandit.TOPICS[i]), "Choice %d records selection and closes" % (i + 1))
		await _press_interact()
		_check(pandit.choices.visible, "E reopens choices without replaying main dialogue")
	_key(KEY_ESCAPE)
	_check(not pandit.choices.visible and pandit.selected_topics == pandit.TOPICS, "Esc closes and all four topic records persist")
	_check(conversation_before == safe.state.snapshot(), "Conversation and choices grant no stats, karma or inventory changes")
	_check(store.retry(Escape.CP.CP6) and not sanctuary.active and not escape.arrived
		and not pandit.introduction_started and not pandit.main_started and not pandit.main_complete
		and pandit.selected_topics.is_empty() and not pandit.choices.visible,
		"CP6 Retry clears sanctuary and conversation state")
	_check(store._checkpoints.size() == count and not escape.hunt.hunt_finished, "Retry preserves starting checkpoint and restores the hunt")
	fixture.place_player(placement.to_global(Vector3(0, 0.61, -0.025)))
	escape._advance()
	_check(sanctuary.active and pandit.introduction_started and _ends_with(safe.pending_lines, pandit.INTRO),
		"A valid entry after Retry queues a fresh introduction")
	if DisplayServer.get_name() != "headless":
		_check(root.size == Vector2i(1280, 720)
			and RenderingServer.get_current_rendering_method() == "gl_compatibility",
			"1280 × 720 Compatibility startup")
	await fixture.cleanup()
	print("B10.1: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _place(at: Vector3) -> void:
	fixture.place_player(placement.to_global(at + Vector3.UP * 0.02))
	await fixture.advance(8)


func _aim() -> void:
	camera.look_at(pandit.interaction_point.global_position)


func _press_interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	safe.interaction.queue_input(event)
	await fixture.advance(2)


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	pandit._input(event)


func _ends_with(queue: Array, lines: Array) -> bool:
	return queue.size() >= lines.size() and queue.slice(queue.size() - lines.size()) == lines


func _check(ok: bool, label: String) -> void:
	if ok:
		passes += 1
		print("PASS " + label)
	else:
		failures += 1
		printerr("FAIL " + label)
