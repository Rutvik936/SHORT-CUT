extends "res://tests/temple_religious_check.gd"

const Seva := preload("res://scripts/chapters/temple_seva.gd")
var seva: Seva

func _run() -> void:
	fixture = Fixture.new(self, Chapter)
	fixture.setup()
	escape = fixture.room.get_node("TempleEscape")
	sanctuary = fixture.room.get_node("SacredSanctuary")
	pandit = sanctuary.pandit
	religious = fixture.room.get_node("TempleReligiousInteractions")
	seva = fixture.room.get_node("TempleSeva")
	safe = escape.safe
	placement = fixture.room.get_node("IntegratedTemple")
	camera = escape.player.camera
	safe.jungle._begin({"flags": {}})
	safe.active = true
	safe.jungle.stage = safe.jungle.Stage.HANDOFF
	var store = safe.jungle.checkpoint
	store.activate(Escape.CP.CP5)
	escape.temple.loop.onward_seen = true
	fixture.place_player(escape.hunt._ground(Vector2(-10, -1583)) + Vector3.UP * 0.045)
	await fixture.advance(10)
	var baseline: Dictionary = safe.state.snapshot()
	escape.hunt.set_physics_process(false)

	escape.temple._ring()
	_check(escape.temple.bell.playing, "Automatic bell works before sanctuary")
	_enter()
	_check(sanctuary.active and not escape.temple.bell.playing, "Doorway stops automatic bell")
	var flame_nodes: Array[Node] = fixture.room.get_node("TempleLighting/DiyaFlames").get_children()
	_check(seva.diya_targets.size() == 10
		and flame_nodes.filter(func(flame: MeshInstance3D) -> bool: return flame.visible).size() == 11,
		"Exactly ten task diyas start unlit and eleven decorative flames remain")
	await _place(Vector3(0, 0, 4))
	escape.temple.bell_in = -1.0
	await fixture.advance(2)
	_check(not escape.temple.bell.playing and sanctuary.active, "Returning to courtyard leaves automatic bell off")
	await _face_target("MainBell", Vector3(0, 0.6, -1))
	await _press_interact()
	_check(religious.bell.playing and not escape.temple.bell.playing, "Manual temple bell remains playable")

	safe.subtitle.duration = 0.06
	await _open_topics()
	_check(_quantity() == 0 and seva.initial_reward == Seva.Reward.UNRESOLVED,
		"Main dialogue leaves first taaviz unresolved")
	await _topic(3)
	_check(_quantity() == 0 and seva.initial_reward == Seva.Reward.WITHHELD and _karma() == -1,
		"Distrust withholds initial taaviz and applies −1 karma")
	await _topic(3)
	_check(_karma() == -1, "Distrust cannot farm karma")
	await _topic(1)
	await _look_at(seva.phone, Vector3(-6.75, 0.6, -1.22))
	_clear_lines()
	await _press_interact()
	_check(seva.phone_available and safe.subtitle.text == "No Signal", "Keypad phone displays No Signal")
	await _topic(2)
	_check(seva.rest_permitted and not seva.accepted, "Rest permission is independent of seva")
	await _topic(0)
	_check(seva.accepted and seva.objective.text == Seva.COLLECT_SUPPLIES and _quantity() == 0,
		"Seva remains available after distrust")

	var fixture_positions := {
		"MandapEastMiddle": Vector3(3.65, 0.6, -4.5), "MandapWestMiddle": Vector3(-3.65, 0.6, -3.975),
		"MandapEastRear": Vector3(3.65, 0.6, -6.9), "MandapWestRear": Vector3(-3.65, 0.6, -6.9),
		"ShrineNortheast": Vector3(0.68, 0.6, -11.7), "ShrineNorthwest": Vector3(-0.72, 0.6, -11.7),
		"TulsiDiya": Vector3(6.06, 0, 5.5),
		"DeepstambhMiddle2": Vector3(-5.56, 0, 2.80),
		"DeepstambhMiddle4": Vector3(-6.90, 0, 4.05),
		"DeepstambhMiddle6": Vector3(-5.56, 0, 5.35),
	}
	var first := seva.get_node("MandapEastMiddle") as Node3D
	await _look_at(first, fixture_positions.MandapEastMiddle)
	await _press_interact()
	_check(seva.lit.is_empty() and not seva.flames[first.name].visible, "Task diya is unavailable before supplies")
	await _look_at(seva.oil, Vector3(-7.17, 0.6, -0.73))
	await _press_interact()
	_check(seva.has_oil and not seva.has_wicks and seva.objective.text == Seva.COLLECT_SUPPLIES,
		"Oil alone is a quest item and does not unlock lighting")
	await _look_at(seva.wicks, Vector3(-7.17, 0.6, -1.387))
	await _press_interact()
	_check(seva.has_wicks and seva.objective.text == "Light the diyas — 0/10", "Collecting both supplies unlocks the diyas")
	var diya_index := 0
	for name: String in fixture_positions:
		var lamp := seva.get_node(name) as Node3D
		await _look_at(lamp, fixture_positions[name])
		_check(_target() == lamp and safe.interaction._current_prompt(false) == "E — Light diya",
			name + " accessible through normal E")
		await _check_obstruction(lamp)
		await _press_interact()
		diya_index += 1
		_check(seva.lit.size() == diya_index and seva.flames[lamp.name].is_visible_in_tree(), name + " lights visibly and increments once")
		await _press_interact()
		_check(seva.lit.size() == diya_index, name + " cannot be counted twice")
		if diya_index == 9:
			_check(seva.objective.text == "Light the diyas — 9/10" and not seva._pandit_follow_up(),
				"Nine diyas cannot complete seva")
	_check(seva.objective.text == Seva.RETURN and not seva.completed and _karma() == -1,
		"All ten require returning to Pandit ji before rewards")
	safe.state.grant_item(State.TAAVIZ, 2, &"test_full_seva")
	await _face_pandit()
	await _press_interact()
	_check(seva.completed and seva.seva_reward == Seva.Reward.PENDING and _quantity() == 2 and _karma() == 0
		and safe.pending_lines.has(Seva.SEVA_DONE.back()), "Turn-in applies +1 karma and banks the full-inventory seva reward")
	await _press_interact()
	_check(_karma() == 0 and _quantity() == 2, "Revisiting Pandit ji cannot farm karma or rewards")
	safe.state.consume_item(State.TAAVIZ)
	await _press_interact()
	_check(seva.seva_reward == Seva.Reward.CLAIMED and _quantity() == 2, "Freeing space allows the banked seva taaviz to be collected")

	_check(store.retry(Escape.CP.CP6) and safe.state.snapshot() == baseline and not escape.temple.sanctuary_bells
		and not seva.accepted and not seva.completed and not seva.phone_available and not seva.rest_permitted
		and not seva.has_oil and not seva.has_wicks and seva.lit.is_empty()
		and seva.initial_reward == Seva.Reward.UNRESOLVED and seva.seva_reward == Seva.Reward.UNRESOLVED
		and seva.flames.values().all(func(flame: MeshInstance3D) -> bool: return not flame.visible),
		"CP6 restores stats, quest state, ten unlit flames and navigation bell eligibility")
	escape.temple._ring()
	_check(escape.temple.bell.playing, "CP6 restored navigation bell playback")
	_enter()
	await _open_topics()
	safe.state.grant_item(State.TAAVIZ, 2, &"test_full_initial")
	await _topic(2)
	_check(seva.initial_reward == Seva.Reward.PENDING and _quantity() == 2, "Respectful reply banks initial reward when full")
	safe.state.consume_item(State.TAAVIZ)
	await _press_interact()
	_check(seva.initial_reward == Seva.Reward.CLAIMED and _quantity() == 2
		and (safe.pending_lines.has(Seva.INITIAL_TAAVIZ) or safe.subtitle.text == Seva.INITIAL_TAAVIZ),
		"Collecting the initial reward grants one taaviz with approved dialogue")
	await _topic(3)
	_check(_quantity() == 2 and _karma() == -1, "Later distrust retains previously earned items")
	await _topic(1)
	_check(_quantity() == 2 and seva.initial_reward == Seva.Reward.CLAIMED, "Repeated respectful conversation cannot duplicate reward")
	_check(store.retry(Escape.CP.CP6), "Another attempt restores CP6")
	_enter()
	await _open_topics()
	await _topic(0)
	_check(_quantity() == 1 and seva.initial_reward == Seva.Reward.CLAIMED and _karma() == 0,
		"First respectful reply grants exactly one taaviz when there is space")
	if DisplayServer.get_name() != "headless":
		_check(root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility",
			"1280 × 720 Compatibility startup")
	await fixture.cleanup()
	print("B10.3: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _look_at(target: Node3D, from: Vector3) -> void:
	await _place(from)
	camera.look_at(target.global_position)


func _face_pandit() -> void:
	await _place(Vector3(-1.55, 0.6, -10.5))
	_aim()


func _open_topics() -> void:
	_clear_lines()
	await _face_pandit()
	await _press_interact()
	for tick in 65:
		if pandit.main_complete:
			break
		await fixture.advance(1)


func _topic(index: int) -> void:
	await _face_pandit()
	if not pandit.choices.visible:
		await _press_interact()
	var topic: StringName = pandit.TOPICS[index]
	_key(KEY_1 + index)
	var replied := false
	for tick in 120:
		if safe.subtitle.text == Seva.REPLIES[topic]:
			replied = true
		if not seva.selected_queue.has(topic):
			break
		await fixture.advance(1)
	_check(replied and not seva.selected_queue.has(topic), String(topic) + " plays the approved reply")


func _quantity() -> int:
	return safe.state.quantity(State.TAAVIZ)


func _karma() -> int:
	return safe.state.snapshot().karma
