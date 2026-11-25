extends RefCounted

const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const RunState := preload("res://scripts/state/run_state.gd")
const Taaviz := RunState.TAAVIZ
const Water := RunState.WATER
const Vibhuti := RunState.VIBHUTI
const Sticker := RunState.STICKER


func run(fixture: Fixture, check: Callable) -> bool:
	var state: RunState = fixture.room.get_node("RunState")
	_check_initialization(state, check)
	_check_karma(state, fixture, check)
	_check_inventory_and_damage(state, check)
	_check_water_and_vibhuti(state, check)
	_check_stamina_delay(state, check)
	await _check_movement(state, fixture, check)
	return true


func _check_initialization(state: RunState, check: Callable) -> void:
	check.call(state.meter_value(&"health") == 100.0 and state.meter_value(&"stamina") == 100.0
		and state.meter_value(&"fear") == 0.0 and state.meter_value(&"bladder") == 0.0,
		"New run initializes all four meters")
	check.call(state.quantity(Water) == 0 and state.quantity(Taaviz) == 0
		and state.quantity(Vibhuti) == 0 and state.quantity(Sticker) == 0, "New run starts empty")
	var changes: Array[float] = []
	state.meter_changed.connect(func(_meter, value): changes.append(value), CONNECT_ONE_SHOT)
	state.change_meter(&"fear", 900.0)
	check.call(state.meter_value(&"fear") == 100.0 and changes == [100.0],
		"Meter clamps at maximum and signals the actual value")
	state.change_meter(&"fear", -900.0)
	state.change_meter(&"fear", INF)
	state.change_meter(&"fear", NAN)
	check.call(state.meter_value(&"fear") == 0.0, "Meter clamps at minimum and rejects nonfinite deltas")
	state.balance.fear = Vector3(10, 60, 999)
	state.start_new_run()
	check.call(state.meter_value(&"fear") == 60.0 and state.meter_bounds(&"fear") == Vector2(10, 60),
		"Configured limits and initial clamping apply on reset")
	state.change_meter(&"fear", -100.0)
	check.call(state.meter_value(&"fear") == 10.0, "Configured nonzero minimum is enforced")
	state.balance.fear = Vector3(0, 100, 0)
	state.start_new_run()


func _check_karma(state: RunState, fixture: Fixture, check: Callable) -> void:
	var notices: Array[bool] = []
	var listener := func(improved): notices.append(improved)
	state.karma_notice.connect(listener)
	var hud: Label = fixture.room.get_node("RunStateHUD/Panel/Notice")
	state.record_decision(RunState.Decision.IGNORE)
	check.call(state.snapshot().karma == 0 and notices.is_empty(), "Ignoring is neutral and silent")
	state.record_decision(RunState.Decision.ABUSE)
	var abuse: int = state.snapshot().karma
	state.start_new_run()
	state.record_decision(RunState.Decision.PUNCH)
	var punch: int = state.snapshot().karma
	check.call(punch < abuse and abuse < 0 and hud.text == "Karma worsened", "Punch is worse than abuse")
	for decision in range(3):
		state.record_decision(RunState.Decision.GOOD)
	check.call(state.snapshot().karma > 0 and notices == [false, false, true, true, true],
		"Later good decisions recover karma and emit qualitative notices")
	check.call(hud.text == "Karma improved" and not hud.text.contains(str(state.snapshot().karma)),
		"Prototype HUD shows direction and hides score")
	state.karma_notice.disconnect(listener)
	state.start_new_run()
	check.call(state.snapshot().karma == 0 and hud.text.is_empty(), "New run clears karma and notice")


func _check_inventory_and_damage(state: RunState, check: Callable) -> void:
	var changes: Array[int] = []
	state.inventory_changed.connect(func(_item, count): changes.append(count), CONNECT_ONE_SHOT)
	check.call(state.grant_item(Water, 2, &"water_source") and changes == [2],
		"Inventory acquisition signals quantity")
	check.call(not state.grant_item(Water, 2, &"water_source") and state.quantity(Water) == 2,
		"Duplicate source cannot grant twice")
	check.call(not state.grant_item(Water, 3, &"overflow") and not state.consume_item(Water, 3)
		and not state.grant_item(Water, -1, &"invalid") and not state.consume_item(Water, -1),
		"Inventory rejects overflow, overconsumption, and invalid quantities")
	check.call(state.consume_item(Water, 2) and not state.grant_item(Water, 1, &"water_source"),
		"Consumption does not reopen source")
	check.call(state.grant_item(Sticker, 1, &"sticker_source") and state.quantity(Sticker) == 1
		and not state.grant_item(Sticker, 1, &"another_sticker"), "Sticker acquisition has one slot")
	var snapshot := state.snapshot()
	snapshot.inventory[Sticker] = 0
	snapshot.claimed_sources.clear()
	check.call(state.quantity(Sticker) == 1 and state.snapshot().claimed_sources.has(&"sticker_source"),
		"Snapshot maps are detached")

	check.call(state.grant_item(Taaviz, 1, &"tapri") and state.grant_item(Taaviz, 1, &"temple"),
		"Two distinct taaviz sources can be earned")
	check.call(not state.apply_damage(25.0) and state.meter_value(&"health") == 75.0
		and state.quantity(Taaviz) == 2, "Ordinary damage leaves taaviz intact")
	check.call(not state.apply_damage(5.0, true) and state.meter_value(&"health") == 70.0
		and state.quantity(Taaviz) == 2, "Nonfatal supernatural damage leaves taaviz intact")
	var protections: Array[bool] = []
	var listener := func(): protections.append(true)
	state.taaviz_triggered.connect(listener)
	check.call(state.apply_damage(70.0, true) and state.quantity(Taaviz) == 1
		and state.meter_value(&"health") == 50.0 and protections.size() == 1,
		"An eligible fatal hit consumes exactly one, restores health and emits protection")
	check.call(state.grant_item(Taaviz, 1, &"third_taaviz") and state.quantity(Taaviz) == 2
		and not state.grant_item(Taaviz, 1, &"fourth_taaviz"), "Taaviz capacity counts current charges")
	state.consume_item(Taaviz)
	state.advance_damage_immunity(2.0)
	var protected_again := state.apply_damage(100.0, true)
	state.advance_damage_immunity(2.0)
	check.call(protected_again and state.quantity(Taaviz) == 0
		and protections.size() == 2 and not state.apply_damage(100.0, true)
		and state.meter_value(&"health") == 0.0, "Each taaviz works once, then fatal damage applies")
	state.taaviz_triggered.disconnect(listener)
	state.start_new_run()
	check.call(state.quantity(Sticker) == 0 and state.grant_item(Taaviz, 1, &"tapri"),
		"New run resets quantities and acquisition history")
	check.call(not state.apply_damage(100.0) and state.quantity(Taaviz) == 1
		and state.meter_value(&"health") == 0.0, "Ordinary fatal damage never spends taaviz")


func _check_water_and_vibhuti(state: RunState, check: Callable) -> void:
	state.start_new_run()
	state.apply_damage(40.0)
	state.change_meter(&"fear", 60.0)
	state.grant_item(Water, 1, &"one_water")
	check.call(state.drink_water() and state.meter_value(&"health") == 80.0
		and state.meter_value(&"fear") == 45.0 and state.meter_value(&"bladder") == 25.0
		and state.quantity(Water) == 0 and not state.drink_water(), "Water applies all three effects once")
	state.grant_item(Vibhuti, 2, &"one_vibhuti_reward")
	check.call(state.apply_vibhuti() and state.meter_value(&"fear") == 20.0
		and state.quantity(Vibhuti) == 1, "Forehead vibhuti reduces fear and consumes one")
	var durations: Array[float] = []
	state.stun_requested.connect(func(duration): durations.append(duration), CONNECT_ONE_SHOT)
	check.call(state.throw_vibhuti() and durations == [2.0] and state.quantity(Vibhuti) == 0
		and not state.throw_vibhuti() and not state.apply_vibhuti(),
		"Thrown vibhuti requests only a temporary stun and consumes a limited charge")


func _check_stamina_delay(state: RunState, check: Callable) -> void:
	state.start_new_run()
	state.change_meter(&"stamina", -40.0)
	state.recover_stamina(0.25)
	check.call(state.meter_value(&"stamina") == 60.0, "Rest within half-second delay does not recover")
	state.change_meter(&"stamina", -5.0)
	state.recover_stamina(0.5)
	check.call(state.meter_value(&"stamina") == 55.0, "New consumption restarts the full delay")
	state.recover_stamina(0.1)
	state.recover_stamina(0.1)
	check.call(is_equal_approx(state.meter_value(&"stamina"), 59.0),
		"Continuous rest recovers at 20 per second without resetting delay")
	state.change_meter(&"stamina", -1000.0)
	state.change_meter(&"stamina", -1.0)
	state.recover_stamina(0.6)
	check.call(is_equal_approx(state.meter_value(&"stamina"), 2.0),
		"Depletion clamps and a failed spend does not restart the delay")
	state.change_meter(&"stamina", -1.0)
	state.recover_stamina(0.6, false)
	check.call(is_equal_approx(state.meter_value(&"stamina"), 1.0)
		and state.snapshot().stamina_delay_remaining == 0.0, "Hiding advances time without restoring stamina")


func _check_movement(state: RunState, fixture: Fixture, check: Callable) -> void:
	state.start_new_run()
	state.change_meter(&"bladder", 1000.0)
	await fixture.advance(30)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await fixture.advance(12)
	check.call(state.meter_value(&"bladder") == 100.0 and fixture.player.position.z < -1.1
		and state.meter_value(&"stamina") < 100.0, "Full bladder permits movement and sprint drains stamina")
	state.change_meter(&"stamina", -1000.0)
	await fixture.advance(2)
	check.call(is_equal_approx(fixture.player.velocity.z, -3.5), "Exhausted Shift falls back to walking")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var stamina_before := state.meter_value(&"stamina")
	await fixture.advance(36)
	check.call(state.meter_value(&"stamina") > stamina_before, "Stamina recovers when sprint is released")
	Input.action_press("move_back")
	Input.action_press("sprint")
	await fixture.advance(2)
	check.call(is_equal_approx(fixture.player.velocity.z, 6.0), "Recovered player can sprint again")
	Input.action_release("move_back")
	Input.action_release("sprint")

	fixture.place_player(Vector3(-2.7, 0.05, -0.8))
	await fixture.advance()
	var interact := InputEventKey.new()
	interact.physical_keycode = KEY_E
	interact.pressed = true
	fixture.player.get_node("Interaction").queue_input(interact)
	await fixture.advance()
	check.call(fixture.player.is_hiding() and state.meter_value(&"bladder") == 100.0,
		"Full bladder permits interaction and does not force exit")

	var notice: Label = fixture.room.get_node("RunStateHUD/Panel/Notice")
	var timer: Timer = fixture.room.get_node("RunStateHUD/NoticeTimer")
	state.record_decision(RunState.Decision.GOOD)
	await timer.timeout
	check.call(notice.text.is_empty(), "Karma notice expires")
