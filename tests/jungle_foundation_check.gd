extends RefCounted

const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const RunState := preload("res://scripts/state/run_state.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")


func run(fixture: Fixture, check: Callable) -> bool:
	var state: RunState = fixture.room.get_node("RunState")
	_check_protection(state, check)
	_check_checkpoints(fixture, state, check)
	return true


func _check_protection(state: RunState, check: Callable) -> void:
	state.grant_item(RunState.TAAVIZ, 2, &"test_protection")
	state.change_meter(&"health", -80.0)
	state.change_meter(&"fear", 15.0)
	state.change_meter(&"stamina", -33.0)
	state.change_meter(&"bladder", 20.0)
	var before := state.snapshot()
	var attempts: Array[bool] = []
	var during_activation := func(item: StringName, _count: int) -> void:
		if item == RunState.TAAVIZ:
			attempts.append(state.apply_damage(90.0, true))
	state.inventory_changed.connect(during_activation)
	check.call(state.apply_damage(20.0, true) and attempts == [false] and state.quantity(RunState.TAAVIZ) == 1,
		"Fatal supernatural hit spends exactly one even when an inventory listener reenters")
	state.inventory_changed.disconnect(during_activation)
	check.call(state.meter_value(&"health") == 50.0 and state.meter_value(&"fear") == before.meters.fear
		and state.meter_value(&"stamina") == before.meters.stamina
		and state.meter_value(&"bladder") == before.meters.bladder,
		"Taaviz sets health to 50 and leaves other meters unchanged")
	check.call(not state.apply_damage(100.0, true) and not state.apply_damage(100.0)
		and state.quantity(RunState.TAAVIZ) == 1 and state.meter_value(&"health") == 50.0,
		"Immediate duplicate and ordinary damage are blocked during immunity")
	state.advance_damage_immunity(1.99)
	state.apply_damage(10.0)
	check.call(state.meter_value(&"health") == 50.0, "Damage stays blocked just before two seconds")
	state.advance_damage_immunity(0.01)
	state.apply_damage(10.0, true)
	check.call(state.meter_value(&"health") == 40.0 and state.quantity(RunState.TAAVIZ) == 1,
		"At two seconds immunity expires and nonfatal supernatural damage leaves the taaviz intact")
	state.apply_damage(40.0)
	check.call(state.meter_value(&"health") == 0.0 and state.quantity(RunState.TAAVIZ) == 1,
		"Ordinary fatal damage after immunity does not spend the taaviz")


func _check_checkpoints(fixture: Fixture, state: RunState, check: Callable) -> void:
	var player := fixture.player
	var bike: Motorcycle = fixture.room.get_node("Motorcycle")
	var encounter := {"flags": {"contact": true}, "canister": {"picked_up": false},
		"countdown": 12.0, "obstacle": {"fallen": false}}
	var checkpoints := Checkpoints.new(state)
	check.call(not checkpoints.activate(Checkpoints.CP1) and not checkpoints.retry(Checkpoints.CP1),
		"Defeated player cannot activate a checkpoint or retry an unsaved checkpoint")
	state.start_new_run()
	checkpoints.register_participant(&"player", func() -> Dictionary:
		return {"pose": player.global_transform},
		func(saved: Dictionary) -> void:
			player.global_transform = saved.pose)
	checkpoints.register_participant(&"bike", func() -> Dictionary:
		return {"pose": bike.global_transform, "fuel": bike.fuel, "engine": bike.engine_running},
		func(saved: Dictionary) -> void:
			bike.global_transform = saved.pose
			bike.fuel = saved.fuel
			bike.engine_running = saved.engine)
	checkpoints.register_participant(&"encounter", func() -> Dictionary: return encounter,
		func(saved: Dictionary) -> void:
			encounter.assign(saved)
			# Deliberately change the callback's copy to test isolation on the next retry.
			saved.flags = {})
	state.change_meter(&"health", -85.0)
	state.change_meter(&"stamina", -80.0)
	state.change_meter(&"fear", 31.0)
	state.change_meter(&"bladder", 22.0)
	state.record_decision(RunState.Decision.GOOD)
	state.grant_item(RunState.VIBHUTI, 2, &"saved_reward")
	state.consume_item(RunState.VIBHUTI)
	state.grant_item(RunState.STICKER, 1, &"saved_sticker")
	state.request_dialogue_once(&"saved_line", "Test")
	bike.drain_fuel(5.0)
	bike.engine_running = true
	var player_pose := player.global_transform.rotated_local(Vector3.UP, 0.3)
	player.global_transform = player_pose
	var bike_pose := bike.global_transform.rotated_local(Vector3.UP, 0.5)
	bike.global_transform = bike_pose
	var fuel := bike.fuel
	check.call(not checkpoints.activate(&"unknown") and checkpoints.activate(Checkpoints.CP1)
		and state.meter_value(&"health") == 30.0 and state.meter_value(&"stamina") == 100.0,
		"First valid activation raises low health to 30 and stamina to 100")
	var saved_run := state.snapshot()
	check.call(saved_run.meters.fear == 31.0 and saved_run.meters.bladder == 22.0 and saved_run.karma == 1
		and state.quantity(RunState.VIBHUTI) == 1 and bike.fuel == fuel,
		"Checkpoint leaves fear, bladder, inventory, karma and fuel intact")
	state.change_meter(&"health", -13.0)
	state.change_meter(&"stamina", -8.0)
	check.call(not checkpoints.activate(Checkpoints.CP1) and state.meter_value(&"health") == 17.0
		and state.meter_value(&"stamina") == 92.0, "Repeat activation cannot heal or restore stamina")
	state.change_meter(&"health", 60.0)
	check.call(checkpoints.activate(Checkpoints.CP2) and state.meter_value(&"health") == 77.0,
		"A separate checkpoint does not lower health above 30")
	check.call(checkpoints.activate(Checkpoints.CP3) and checkpoints.activate(Checkpoints.CP4),
		"Ignition and beyond-tree IDs are supported independently")
	player.position += Vector3.ONE
	bike.position += Vector3.ONE
	bike.drain_fuel(1.0)
	bike.engine_running = false
	encounter.flags.contact = false
	encounter.canister.picked_up = true
	encounter.countdown = 0.0
	encounter.obstacle.fallen = true
	state.consume_item(RunState.VIBHUTI)
	state.consume_item(RunState.STICKER)
	state.grant_item(RunState.VIBHUTI, 1, &"later_reward")
	state.record_decision(RunState.Decision.PUNCH)
	state.apply_damage(100.0)
	var retried := checkpoints.retry(Checkpoints.CP1)
	check.call(retried and state.snapshot() == saved_run and player.global_transform == player_pose
		and bike.global_transform == bike_pose and bike.fuel == fuel and bike.engine_running
		and state.quantity(RunState.STICKER) == 1,
		"Retry restores the same player and motorcycle, poses, fuel, engine, sticker and saved run values")
	check.call(encounter.flags.contact and not encounter.canister.picked_up and encounter.countdown == 12.0
		and not encounter.obstacle.fallen, "Retry restores nested story, quest, countdown and obstacle state")
	check.call(not state.grant_item(RunState.VIBHUTI, 1, &"saved_reward")
		and state.quantity(RunState.VIBHUTI) == 1, "Retry preserves earlier consumption and the claimed reward ID")
	state.consume_item(RunState.VIBHUTI)
	encounter.flags.contact = false
	check.call(checkpoints.retry(Checkpoints.CP1) and encounter.flags.contact and state.snapshot() == saved_run
		and not checkpoints.activate(Checkpoints.CP2), "Retries are independent, idempotent and retain the activation ledger")
	state.start_new_run()
	check.call(not checkpoints.retry(Checkpoints.CP1) and checkpoints.activate(Checkpoints.CP1),
		"New run clears checkpoint snapshots and the activation ledger")
