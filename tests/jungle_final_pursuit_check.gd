extends "res://tests/jungle_pursuit_check.gd"

const Finale := preload("res://scripts/chapters/jungle_final_pursuit.gd")
const Phase := Finale.Phase
var finale: Finale
var safe_handoffs: Array[Dictionary] = []
var cp4: Dictionary

func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	await _prepare(false)
	finale = opening.get_node("JungleFinalPursuit")
	finale.safe_jungle_ready.connect(func(payload): safe_handoffs.append(payload))
	check.call(is_equal_approx(chase.road.end_depth, 1600.0), "Final scene extends the existing forest road")
	if not await _ride(true):
		return false
	await _brake_and_detour()
	if not check_cp4():
		return false
	await _normal_route()
	await _retry_and_collision()
	await _brake_stop_and_retrieve()
	await _depletion_variants()
	return true

func _enter_jungle() -> void:
	# Use the opening fixture's route markers, with no tapri interaction or test rewards.
	opening.conversation_seconds = 0.05
	fixture.place_player(Vector3(0, 0.05, -3.55))
	await fixture.advance(18)
	opening.choose(0)
	await fixture.advance(50)
	_key(KEY_E)
	await fixture.advance(5)
	await _move_bike_to(-11.7)
	await _move_bike_to(-20.1)
	opening.choose(0)
	await fixture.advance(50)
	await _move_bike_to(-36.5)
	await _move_bike_to(-67.0)
	await _move_bike_to(-103.2)
	check.call(jungle.stage == Jungle.Stage.RIDING and opening.interaction.vehicle == bike
		and state.snapshot().inventory.values().all(func(quantity): return quantity == 0)
		and state.snapshot().claimed_sources.is_empty(), "Office and tapri skip fixture enters Jungle Road without optional rewards")

func check_cp4() -> bool:
	if handoffs.size() != 1 or not jungle.checkpoint.has_checkpoint(Checkpoints.CP4):
		return false
	cp4 = handoffs[0]
	check.call(finale.phase == Phase.APPROACH and opening.interaction.vehicle == bike and bike.engine_running
		and bike.fuel == cp4.bike.fuel and jungle._flags == cp4.flags and state.snapshot().inventory == cp4.run.inventory,
		"CP4 starts B08.6 with the attached same bike, flags, inventory and actual petrol")
	check.call(chase.tree_state == Pursuit.TreeState.DOWN and chase.complete and not ghost.escape_combat
		and escape.phase == Escape.Phase.COMPLETE and ghost.attack == Bhakshi.Attack.NONE,
		"Fallen tree stays down with prior countdown and pursuit ended")
	return true

func _drive_until(goal: int, x: float, max_ticks := 3500) -> int:
	var ticks := 0
	Input.action_press("move_forward")
	while finale.phase < goal and ticks < max_ticks:
		_steer_to(x)
		await fixture.advance(1)
		ticks += 1
	_release_drive()
	return ticks

func _normal_route() -> void:
	var marks := {}
	var last := finale.phase
	var rain_tick := -1
	var empty_tick := -1
	var zero_at := 0.0
	var elapsed := 0
	var hp := state.meter_value(&"health")
	var fear := state.meter_value(&"fear")
	var cp4_position: Vector3 = cp4.bike.pose.origin
	var bike_id := bike.get_instance_id()
	var player_id := opening.player.get_instance_id()
	var canister_id := jungle.canister.get_instance_id()
	var initial_view := opening.player.get_node("Camera3D").rotation as Vector3
	var last_fuel := bike.fuel
	var monotonic := true
	Input.action_press("move_forward")
	while finale.phase < Phase.COMPLETE and elapsed < 3100:
		var x := -4.5 if finale.phase >= Phase.WARNING else 3.6
		_steer_to(x)
		await fixture.advance(1)
		elapsed += 1
		if finale.phase != last:
			marks[finale.phase] = elapsed
			last = finale.phase
			if last == Phase.WARNING:
				check.call(finale.track.visible and finale.boulder.visible and not ghost.warning.text.is_empty()
					and ghost.last_cue == Pursuit.Cue.ROCK and state.meter_value(&"health") == hp and finale.boulder.collision_layer == 0,
					"Boulder route trigger shows advance warning, visible sphere and marked lanes before contact")
			if last == Phase.SCARE:
				check.call(state.meter_value(&"health") == hp and state.meter_value(&"fear") == minf(100, fear + 15)
					and finale.swing.visible and bike.engine_running and opening.interaction.vehicle == bike
					and opening.player.get_node("Camera3D").rotation == initial_view and bike.fuel_floor > 0,
					"Swing is fear-only with reserve, rider controls and camera retained")
			if last == Phase.CLEARING:
				check.call(opening.get_node("HUD/OptionalSubtitle").text == Finale.SCARE_LINE and not finale.swing.visible,
					"Approved reaction follows the single upside-down scream")
			if last == Phase.DEPLETING:
				check.call(bike.fuel == last_fuel and bike.fuel_floor == 0 and not chase.reserve,
					"Valid safe entry releases reserve without changing the actual remaining petrol")
		monotonic = monotonic and bike.fuel <= last_fuel
		last_fuel = bike.fuel
		if rain_tick < 0 and finale.rain_elapsed == finale.rain_fade_seconds:
			rain_tick = elapsed
		if empty_tick < 0 and bike.fuel == 0:
			empty_tick = elapsed
			zero_at = bike.global_position.z
			check.call(not bike.engine_running and opening.get_node("HUD/OptionalSubtitle").text == Finale.EMPTY_LINE,
				"Zero fuel genuinely switches the engine off and plays the approved line")
	_release_drive()
	check.call(marks.has(Phase.COMPLETE) and elapsed >= 1800 and elapsed <= 2700, "Continuous CP4 route completes in 30–45 simulated seconds")
	if not marks.has(Phase.COMPLETE):
		return
	print("B08.6 timed route from %s: warning %.2f, rolling %.2f, relief %.2f, scare %.2f, dry weather %.2f, safe entry %.2f, zero %.2f, complete %.2f, stopping distance %.2f m" %
		[cp4_position, marks[Phase.WARNING] / 60.0, marks[Phase.BOULDER] / 60.0, marks[Phase.RELIEF] / 60.0,
		marks[Phase.SCARE] / 60.0, rain_tick / 60.0, marks[Phase.DEPLETING] / 60.0, empty_tick / 60.0, elapsed / 60.0,
		zero_at - bike.global_position.z])
	check.call(marks[Phase.BOULDER] - marks[Phase.WARNING] in range(155, 158)
		and marks[Phase.SCARE] - marks[Phase.RELIEF] >= 300 and not finale.boulder_hit and not finale.boulder.visible
		and state.meter_value(&"health") == hp, "Steering around the boulder avoids damage and leaves a distinct relief interval")
	check.call(rain_tick - marks[Phase.SCARE] in range(238, 242) and not chase.road.rain.emitting
		and not chase.road.lightning.visible and jungle.ambience.volume_db == finale.forest_volume,
		"Four-second drizzle fade clears lightning and restores natural ambience gain")
	check.call(monotonic and empty_tick - marks[Phase.DEPLETING] in range(480, 721) and bike.is_stopped()
		and opening.interaction.vehicle == bike and not chase.reserve, "Gradual fuel burn takes 8–12 seconds and coasts to a mounted stop")
	check.call(safe_handoffs.size() == 1 and opening.player.get_instance_id() == player_id and bike.get_instance_id() == bike_id
		and jungle.canister.get_instance_id() == canister_id and safe_handoffs[0].safe_jungle.ready
		and safe_handoffs[0].flags == cp4.flags and safe_handoffs[0].run.inventory.values().all(func(quantity): return quantity == 0),
		"Same actor identities and story flags reach one handoff without optional items")
	_key(KEY_F)
	await fixture.advance(2)
	check.call(not bike.engine_running, "Empty motorcycle cannot be started")
	_key(KEY_E)
	await fixture.advance(4)
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_G)
	await fixture.advance(3)
	var old := bike.global_position
	Input.action_press("move_forward")
	await fixture.advance(42)
	_release_drive()
	check.call(bike.mode == Motorcycle.Mode.PUSHING and bike.global_position.distance_to(old) > 0.6
		and safe_handoffs.size() == 1 and ghost.attack == Bhakshi.Attack.NONE and not chase.road.lightning.visible,
		"After the handoff the safe jungle keeps normal empty-bike pushing and no new attack or handoff")
	await fixture.advance(30)
	old = bike.global_position
	Input.action_press("move_back")
	await fixture.advance(60)
	_release_drive()
	check.call(bike.global_position.z > old.z + 0.5 and finale.phase == Phase.COMPLETE
		and ghost.attack == Bhakshi.Attack.NONE and not chase.road.rain.emitting and not ghost.sound.playing,
		"Pulling the empty bike back leaves the forest quiet and the handoff complete")

func _stage_approach(offset: float, x := 0.0) -> void:
	bike.global_position = chase.road.to_global(Vector3(x, 0.05, -finale.origin - offset))
	bike.rotation.y = 0.0
	await fixture.advance(5)

func _retry_and_collision() -> void:
	_release_drive()
	jungle.retry_jungle()
	check.call(finale.phase == Phase.APPROACH and bike.global_transform.is_equal_approx(cp4.bike.pose)
		and opening.player.global_transform.is_equal_approx(cp4.player) and state.snapshot() == cp4.run
		and bike.fuel == cp4.bike.fuel and bike.fuel_floor == cp4.pursuit.floor and chase.reserve == cp4.pursuit.reserve
		and jungle.canister.capture_checkpoint() == cp4.canister and jungle._flags == cp4.flags and chase.road.intensity == 5,
		"Exact CP4 retry restores world, player orientation and saved run, not an extra reward or immunity")
	state.grant_item(RunState.STICKER, 1, &"sticker_probe")
	state.grant_item(RunState.TAAVIZ, 1, &"taaviz_probe")
	state.change_meter(&"fear", -100)
	var hp := state.meter_value(&"health")
	await _stage_approach(62)
	await _drive_until(Phase.RELIEF, 0, 520)
	check.call(finale.boulder_hit and not finale.boulder.visible and finale.boulder.collision_layer == 0
		and state.meter_value(&"health") == hp - 20 and state.meter_value(&"fear") == 15
		and state.quantity(RunState.TAAVIZ) == 1 and state.quantity(RunState.STICKER) == 1,
		"Real boulder contact applies exactly one physical hit despite sticker or taaviz")
	jungle.retry_jungle()
	state.grant_item(RunState.TAAVIZ, 1, &"fatal_boulder_probe")
	state.change_meter(&"health", 10 - state.meter_value(&"health"))
	var fatal_taaviz := []
	bike.obstacle_hit.connect(func(body):
		if body == finale.boulder and state.meter_value(&"health") == 0.0:
			fatal_taaviz.append(state.quantity(RunState.TAAVIZ)))
	await _stage_approach(62)
	await _drive_until(Phase.RELIEF, 0, 460)
	check.call(fatal_taaviz == [1] and finale.phase == Phase.APPROACH and not finale.boulder.visible
		and chase.tree_state == Pursuit.TreeState.DOWN and state.snapshot().inventory == cp4.run.inventory,
		"Fatal physical contact keeps the taaviz at impact and automatically resets B08.6 from CP4")
	jungle.retry_jungle()

func _brake_stop_and_retrieve() -> void:
	var hp := state.meter_value(&"health")
	var reserve := bike.fuel_floor
	await fixture.advance(660)
	check.call(finale.phase == Phase.APPROACH and bike.fuel >= reserve and not finale.boulder.visible,
		"Idling before the route warning preserves the live reserve without advancing the event")
	await _stage_approach(61)
	await _drive_until(Phase.WARNING, 0, 210)
	Input.action_press("move_back")
	await fixture.advance(18)
	_release_drive()
	await fixture.advance(380)
	check.call(finale.phase == Phase.RELIEF and not finale.boulder_hit and state.meter_value(&"health") == hp
		and bike.is_stopped() and bike.fuel >= bike.fuel_floor and bike.engine_running,
		"Safe braking resolves the boulder without damage or permanent blockage")
	var wait_distance := bike.global_position.z
	await fixture.advance(660)
	check.call(finale.phase == Phase.RELIEF and bike.global_position.z == wait_distance
		and bike.fuel >= bike.fuel_floor and not chase.road.lightning.visible,
		"Extended idling preserves fuel reserve and does not trigger the scare")
	Input.action_press("move_back")
	await fixture.advance(270)
	_release_drive()
	await fixture.advance(60)
	check.call(chase._depth(bike) < finale.origin + finale.warning_distance and finale.phase == Phase.RELIEF
		and not finale.boulder.visible, "Backtracking past the warning marker does not repeat the boulder")
	_key(KEY_E)
	await fixture.advance(6)
	var at := opening.player.global_position
	await _face(at + Vector3.FORWARD * 15 + Vector3.UP * 1.6)
	Input.action_press("move_forward")
	await fixture.advance(300)
	_release_drive()
	check.call(finale.reminded and opening.player.global_position.z < at.z - 14 and finale.phase == Phase.RELIEF,
		"On-foot movement and contextual reminder leave the scare waiting for mounted progression")
	fixture.place_player(bike.global_position + Vector3.LEFT * 1.65 + Vector3.UP * 0.06)
	await _mount()
	check.call(opening.interaction.vehicle == bike and bike.engine_running, "Original motorcycle can be retrieved, mounted and restarted")

func _depletion_variants() -> void:
	bike.refuel(5.0)
	state.change_meter(&"fear", 98 - state.meter_value(&"fear"))
	await _stage_approach(162, 2)
	await _drive_until(Phase.DEPLETING, 2, 580)
	var initial := finale.entry_fuel
	check.call(initial > 2 and state.meter_value(&"fear") == 100 and finale.phase == Phase.DEPLETING,
		"Scare respects the fear cap and safe depletion accepts a larger actual fuel quantity",
		"fuel %.2f, fear %.0f" % [initial, state.meter_value(&"fear")])
	# Release W and stop, then switch seats without applying artificial movement.
	Input.action_press("move_back")
	await fixture.advance(36)
	_release_drive()
	await fixture.advance(40)
	var fuel := bike.fuel
	await fixture.advance(360)
	check.call(bike.fuel < fuel and bike.fuel > 0 and not chase.reserve and finale.phase == Phase.DEPLETING,
		"Stopped engine burns fuel slowly without re-enabling reserve or prematurely completing")
	_key(KEY_F)
	await fixture.advance(3)
	fuel = bike.fuel
	await fixture.advance(120)
	check.call(bike.fuel == fuel and not bike.engine_running, "Turning the engine off suspends depletion")
	_key(KEY_F)
	await fixture.advance(3)
	_key(KEY_E)
	await fixture.advance(6)
	var detached_fuel := bike.fuel
	await fixture.advance(90)
	check.call(not opening.interaction.has_vehicle() and bike.engine_running and bike.fuel < detached_fuel,
		"Voluntary dismount leaves the original bike idling during safe depletion")
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(4)
	check.call(opening.interaction.vehicle == bike and bike.engine_running, "Can remount the idling motorcycle normally")
	_key(KEY_E)
	await fixture.advance(6)
	var ticks := 0
	while finale.phase < Phase.COMPLETE and ticks < 3100:
		await fixture.advance(5)
		ticks += 5
	check.call(ticks < 3100 and bike.fuel == 0 and not bike.engine_running and not opening.interaction.has_vehicle()
		and safe_handoffs.size() == 2, "Larger entry tank can finish at idle with the rider on foot, without forced remount")
	print("B08.6 higher-fuel fixture: %.2f units at entry, %.2f s remaining parked idle to handoff" % [initial, ticks / 60.0])
	jungle.retry_jungle()
	check.call(finale.phase == Phase.APPROACH and not finale.boulder_hit and not finale.empty_announced
		and finale.rain_elapsed == 0 and safe_handoffs.size() == 2,
		"Repeated retry resets one-time events without duplicate signals or rewards")
