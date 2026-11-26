extends "res://tests/jungle_entry_check.gd"

const Escape := preload("res://scripts/chapters/jungle_escape.gd")
const Bhakshi := preload("res://scripts/chapters/bhakshi_encounter.gd")

var escape: Escape
var ghost: Bhakshi
var _route_sprint := true


func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	await _setup_escape()
	await _timer_and_retry()
	await _partial_refuel()
	await _timed_route(true)
	await fixture.cleanup()
	fixture.setup()
	await _setup_escape()
	for item in state.item_ids():
		state.consume_item(item, state.quantity(item))
	await _timed_route(false)
	await fixture.cleanup()
	fixture.setup()
	await _setup_escape()
	await _early_ignition()
	return true


func _setup_escape() -> void:
	opening = fixture.room
	jungle = opening.get_node("JungleEntry")
	escape = opening.get_node("JungleEscape")
	ghost = opening.get_node("BhakshiEncounter")
	state = opening.run_state
	bike = opening.bike
	await _enter_jungle()
	bike.global_position = jungle.fuel_stop.global_position + Vector3(0, 0.05, -0.3)
	bike.engine_running = true
	await fixture.advance(18)
	_key(KEY_E)
	await fixture.advance(5)
	fixture.place_player(jungle.to_global(Vector3(-61.25, 0.05, -454.2)))
	await fixture.advance(12)
	state.change_meter(&"health", 100)
	jungle.stage = Jungle.Stage.HANDOFF
	ghost._release_rutvik()
	check.call(jungle.checkpoint.has_checkpoint(Checkpoints.CP2) and escape.phase == Escape.Phase.PREPARE
		and not jungle.canister.refuelling_enabled, "CP2 precedes pickup and escape starts prepared with refuelling locked")


func _timer_and_retry() -> void:
	await fixture.advance(30)
	check.call(escape.phase == Escape.Phase.PREPARE and escape.remaining == 30 and escape.timer.text.is_empty(),
		"No countdown while waiting in the release area")
	fixture.place_player(jungle.to_global(Vector3(-56, 0.05, -454.5)))
	await fixture.advance(4)
	check.call(escape.phase == Escape.Phase.COUNTING and escape.remaining > 29.9 and not jungle.canister.is_carried,
		"Leaving the area without petrol starts the 30-second clock")
	var before := escape.remaining
	fixture.place_player(jungle.to_global(Vector3(-61.25, 0.05, -454.2)))
	await fixture.advance(64)
	escape._start_countdown()
	check.call(escape.remaining < before - 1 and escape.remaining > before - 1.12, "Backtracking, standing and repeated start cannot pause or reset the clock")
	var health := state.meter_value(&"health")
	var fear := state.meter_value(&"fear")
	escape._tick_countdown(3.0)
	check.call(escape._next_cue == 1, "Early whispers begin in the 30–20 second phase")
	escape._tick_countdown(9.0)
	check.call(escape._next_cue >= 3 and ghost.ghost.visible, "Tree-side appearance begins in the 20–10 second phase")
	escape._tick_countdown(9.0)
	check.call(escape._next_cue == 5 and state.meter_value(&"fear") > fear, "Late hallucination raises fear")
	escape._tick_countdown(4.0)
	escape._update_hud()
	check.call(escape.remaining <= 5 and escape.timer.modulate.g < 0.3 and escape._next_cue == 6,
		"The final-five timer turns red and selects the aggressive cue")
	check.call(escape.attack_interval(0) == 5 and escape.attack_interval(10) == 4 and escape.attack_interval(20) == 3,
		"Post-expiration attack interval is 5, 4 and 3 seconds across the approved thresholds")
	escape._tick_countdown(5.0)
	check.call(escape.phase == Escape.Phase.EXPIRED and state.meter_value(&"health") == health
		and escape._attack_index == 0, "Countdown progression and expiration cannot damage or kill Rutvik")
	escape._tick_attacks(5)
	check.call(ghost.attack == Bhakshi.Attack.ROCK and not ghost.warning.text.is_empty(),
		"Expiration schedules a telegraphed rock rather than an instant hit")
	await _defeat_and_check("Defeat during an expired escape restores CP2")
	await _aim_and_pickup()
	check.call(escape.phase == Escape.Phase.COUNTING and escape.remaining > 29.85,
		"Picking up the canister starts the clock without leaving the clearing")
	var original_remaining := escape.remaining
	_key(KEY_G)
	await fixture.advance(24)
	await _aim_and_pickup()
	check.call(escape.remaining < original_remaining and jungle.canister.is_carried,
		"Dropping and retrieving petrol does not reset the timer")
	await _defeat_and_check("Defeat during the running countdown restores CP2")


func _partial_refuel() -> void:
	await _aim_and_pickup()
	fixture.place_player(bike.global_position + Vector3(-1.65, 0.05, 0))
	await fixture.advance(12)
	var original := escape.remaining
	Input.action_press("interact")
	await fixture.advance(60)
	Input.action_release("interact")
	var partial := bike.fuel
	check.call(partial > 1.6 and partial < 1.75 and escape.remaining < original - 0.98
		and escape.remaining > original - 1.02, "One second of held E transfers one third of the fuel at normal countdown speed")
	await fixture.advance(12)
	check.call(bike.fuel == partial, "Releasing E pauses the transfer")
	fixture.place_player(bike.global_position + Vector3(-4.0, 0.05, 0))
	Input.action_press("interact")
	await fixture.advance(20)
	Input.action_release("interact")
	check.call(bike.fuel == partial, "Holding E out of range does not transfer fuel")
	await _face(opening.player.global_position + Vector3.FORWARD * 2)
	_key(KEY_G)
	await fixture.advance(25)
	await _aim_and_pickup()
	check.call(jungle.canister.is_carried and is_equal_approx(jungle.canister.remaining_fuel + partial, 5.0),
		"A partially used canister keeps its remaining quantity across drop and pickup")
	state.apply_damage(10)
	check.call(state.meter_value(&"health") == 90, "Refuelling grants no damage protection")
	await _defeat_and_check("Defeat after a partial pour restores the original zero fuel and full canister")
	await _aim_and_pickup()
	opening.interaction.clear_carried_prop()
	fixture.place_player(bike.global_position + Vector3(-1.65, 0.05, 0))
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(5)
	bike.refuel(1.0)
	_key(KEY_F)
	await fixture.advance(5)
	check.call(opening.interaction.vehicle == bike and escape.attempts == 0 and not bike.engine_running,
		"Mounted ignition rejects partially transferred fuel")
	bike.refuel(4.0)
	_key(KEY_F)
	await fixture.advance(6)
	check.call(escape.attempts == 1 and escape.acceleration_started and not bike.engine_running,
		"First valid mounted F fails and activates acceleration above ten seconds")
	escape.remaining = 10.5
	escape._tick_countdown(0.25)
	check.call(is_equal_approx(escape.remaining, 10.0), "The clock runs twice as fast above the exact threshold")
	escape._tick_countdown(0.5)
	check.call(is_equal_approx(escape.remaining, 9.5), "The clock resumes normal speed at ten seconds")
	await _defeat_and_check("Defeat during ignition restores CP2 and clears acceleration and attempts")
	await _aim_and_pickup()
	opening.interaction.clear_carried_prop()
	fixture.place_player(bike.global_position + Vector3(-1.65, 0.05, 0))
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(5)
	bike.refuel(5.0)
	escape.remaining = 9.0
	_key(KEY_F)
	await fixture.advance(20)
	check.call(escape.attempts == 1 and not escape.acceleration_started and escape.remaining > 8.6,
		"First ignition below the threshold leaves the clock at normal speed")
	await _defeat_and_check("Low-time ignition retry also restores the full unstarted clock")


func _defeat_and_check(label: String) -> void:
	state.apply_damage(150)
	await fixture.advance(8)
	check.call(escape.phase == Escape.Phase.PREPARE and escape.remaining == 30 and escape.attempts == 0
		and not escape.acceleration_started and not bike.engine_running and bike.fuel == 0
		and jungle.canister.remaining_fuel == 5.0 and not jungle.canister.is_carried, label)


func _timed_route(efficient: bool) -> void:
	_route_sprint = efficient
	await _face(jungle.canister.global_position)
	var start := Engine.get_physics_frames()
	_key(KEY_E)
	await fixture.advance(3)
	var payloads: Array[Dictionary] = []
	escape.chase_ready.connect(func(payload): payloads.append(payload))
	if not efficient:
		await fixture.advance(240)
	var path_ok := true
	var local_bike := jungle.to_local(bike.global_position)
	for point: Vector3 in [Vector3(-16, 0, -454.2), Vector3(-16, 0, -406), Vector3(-6, 0, -406),
		local_bike + Vector3(-1.8, 0, 0)]:
		var reached := await _travel(point, efficient)
		path_ok = path_ok and reached
	check.call(path_ok and jungle.canister.is_carried and escape._optional_index > 0
		and not ghost._player().encounter_motion_locked, "Real route reaches the bike with petrol and context-based running dialogue")
	var arrived := Engine.get_physics_frames()
	var remaining_at_bike := escape.remaining
	var on_foot_attempts := escape.attempts
	_key(KEY_F)
	await fixture.advance(2)
	check.call(escape.attempts == on_foot_attempts, "F cannot start the sequence on foot")
	var pour_start := Engine.get_physics_frames()
	Input.action_press("interact")
	var pours := 0
	while jungle.canister.is_carried and pours < 185:
		await fixture.advance(1)
		pours += 1
	Input.action_release("interact")
	var poured := Engine.get_physics_frames()
	check.call(pours >= 179 and pours <= 181 and jungle.canister.spent and not jungle.canister.is_carried
		and is_equal_approx(bike.fuel, 5.0) and jungle.terrain.contains_ground(jungle.canister.global_position),
		"Three seconds transfers exactly five units and puts the empty canister on reachable ground", pours)
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(3)
	var mounted := Engine.get_physics_frames()
	check.call(opening.interaction.vehicle == bike, "The original motorcycle can be mounted after pouring")
	for attempt in range(1, 4):
		_key(KEY_F)
		if attempt == 1:
			_key(KEY_F)
			Input.action_press("bike_engine")
		await fixture.advance(22)
		Input.action_release("bike_engine")
		check.call(escape.attempts == attempt and not bike.engine_running, "Fresh press %d fails without held or duplicate input advancing it" % attempt)
	var prayed := Engine.get_physics_frames()
	check.call(escape.attempts == 3 and escape.instruction.text.contains("Hold [F]"),
		"Third failure exposes the fourth hold instruction after the prayer")
	var success_start := Engine.get_physics_frames()
	Input.action_press("bike_engine")
	_key(KEY_F)
	await fixture.advance(61)
	Input.action_release("bike_engine")
	var finished := Engine.get_physics_frames()
	var results := {"route": "efficient" if efficient else "slower", "running": (arrived - start) / 60.0,
		"refuelling": (poured - pour_start) / 60.0, "mounting": (mounted - poured) / 60.0,
		"three_attempts": (prayed - mounted) / 60.0, "fourth_hold": (finished - success_start) / 60.0,
		"elapsed": (finished - start) / 60.0, "remaining_at_bike": remaining_at_bike,
		"countdown_consumed": 30.0 - escape.remaining, "remaining_at_start": escape.remaining}
	print("B08.4 TIMING ", results)
	check.call(bike.engine_running and escape.phase == Escape.Phase.COMPLETE and escape.attempts == 4
		and ghost.attack == Bhakshi.Attack.NONE and payloads.size() == 1,
		"Successful hold stops the encounter and emits the single mounted CP3 handoff")
	if payloads.size() != 1:
		return
	if efficient:
		check.call(not escape.acceleration_started and escape.remaining > 0,
			"Efficient route can start before expiration, without accelerating below ten seconds")
	else:
		check.call(not escape.acceleration_started and escape.remaining == 0,
			"Ignition after expiration never reaccelerates or extends the timer")
	var saved := payloads[0]
	var health := state.meter_value(&"health")
	state.apply_damage(1)
	check.call(health == state.meter_value(&"health") and saved.run.damage_immunity_remaining > 2.9,
		"Successful ignition grants three seconds of temporary damage protection")
	state.advance_damage_immunity(3.0)
	state.apply_damage(1)
	check.call(state.meter_value(&"health") == health - 1, "Temporary protection expires")
	var id := bike.get_instance_id()
	check.call(jungle.retry_jungle() and jungle.retry_jungle() and bike.get_instance_id() == id
		and opening.interaction.vehicle == bike and bike.engine_running and is_equal_approx(bike.fuel, 5.0)
		and jungle.canister.spent and jungle.canister.remaining_fuel == 0
		and state.snapshot().damage_immunity_remaining == 0 and state.meter_value(&"health") == health
		and state.meter_value(&"stamina") == 100 and payloads.size() == 1,
		"Repeated CP3 retries restore exact saved fuel and attachment without renewing the grace period")


func _early_ignition() -> void:
	await _aim_and_pickup()
	fixture.place_player(bike.global_position + Vector3(-1.65, 0.05, 0))
	await fixture.advance(8)
	Input.action_press("interact")
	await fixture.advance(180)
	Input.action_release("interact")
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(5)
	_key(KEY_F)
	await fixture.advance(22)
	var accelerated_time := escape.remaining
	_key(KEY_E)
	await fixture.advance(5)
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(5)
	check.call(escape.attempts == 1 and escape.acceleration_started and escape.remaining < accelerated_time
		and opening.interaction.vehicle == bike, "Dismount and remount retain the sequence and drain the same accelerated clock")
	for index in 2:
		_key(KEY_F)
		await fixture.advance(22)
	Input.action_press("bike_engine")
	_key(KEY_F)
	await fixture.advance(12)
	Input.action_release("bike_engine")
	await fixture.advance(2)
	check.call(not bike.engine_running and escape.hold_progress == 0, "Early release cancels the fourth hold")
	state.change_meter(&"health", 20 - state.meter_value(&"health"))
	var start := escape.remaining
	Input.action_press("bike_engine")
	_key(KEY_F)
	await fixture.advance(61)
	Input.action_release("bike_engine")
	check.call(escape.phase == Escape.Phase.COMPLETE and escape.remaining > 10.0
		and start - escape.remaining > 1.95 and start - escape.remaining < 2.05
		and state.meter_value(&"health") == 30 and bike.engine_running,
		"Successful early ignition finishes the accelerated clock immediately and CP3 applies the health floor")
	print("B08.4 EARLY FIXTURE remaining at start: ", escape.remaining)


func _travel(point: Vector3, efficient: bool) -> bool:
	var target := jungle.to_global(point)
	var ticks := 0
	await _face(Vector3(target.x, 1.6, target.z))
	Input.action_press("move_forward")
	while opening.player.global_position.distance_to(target) > 0.27 and ticks < 1000:
		if efficient and state.meter_value(&"stamina") <= 8.0:
			_route_sprint = false
		elif efficient and state.meter_value(&"stamina") >= 70.0:
			_route_sprint = true
		if _route_sprint:
			Input.action_press("sprint")
		else:
			Input.action_release("sprint")
		await fixture.advance(2)
		ticks += 2
	Input.action_release("sprint")
	Input.action_release("move_forward")
	return ticks < 1000
