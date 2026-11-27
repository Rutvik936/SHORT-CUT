extends RefCounted

const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const Escape := preload("res://scripts/chapters/temple_escape.gd")
const Hunt := Escape.Hunt
const CP := Hunt.CP
const RunState := preload("res://scripts/state/run_state.gd")

var fixture: Fixture
var escape: Escape
var hunt: Hunt
var player
var safe
var store: CP
var check: Callable


func run(room: Fixture, report: Callable) -> bool:
	fixture = room
	check = report
	escape = fixture.room.get_node("TempleEscape")
	hunt = escape.hunt
	safe = hunt.safe
	player = hunt.player
	safe.jungle._begin({"flags": {}})
	safe.active = true
	safe.jungle.stage = safe.jungle.Stage.HANDOFF
	safe.bike.fuel = 0.0
	store = safe.jungle.checkpoint
	await _place(Vector2(-9, -1576))
	store.activate(CP.CP5)
	hunt.temple.loop.onward_seen = true
	await _place(Vector2(-10, -1583))
	check.call(store.has_checkpoint(CP.CP6), "CP6 still activates before the final approach")
	await _sprint()
	await _exhausted_escape()
	await _protection_and_state()
	await _defeat()
	return true


func _sprint() -> void:
	await _prepare(Hunt.State.PATROL, Vector2(-19, -1585))
	var fear: float = safe.state.meter_value(&"fear")
	await fixture.advance(6)
	check.call(not escape.started, "Standing behind final cover does not trigger the escape")
	var result := await _advance_to_sanctuary(true)
	check.call(escape.arrived and safe.state.meter_value(&"fear") == fear + 10,
		"Manual sprint from undetected state triggers one scream and fear penalty", result)
	check.call(not player.encounter_motion_locked and player.camera.current and player.camera.rotation == Vector3.ZERO,
		"Final chase and arrival preserve movement and mouse-look control")
	check.call(hunt.combat.last_cue == Hunt.Combat.Cue.SCREAM and _has_line(Escape.FINAL_SHOUT)
		and _has_line(Escape.FINAL_RESPONSE) and _has_line(Escape.ARRIVAL_LINE),
		"Scripted shout, reply and sanctuary gratitude are presented in order")


func _exhausted_escape() -> void:
	check.call(store.retry(CP.CP6), "A new attempt restores CP6")
	await _prepare(Hunt.State.DETECTED, Vector2(-19, -1589.55))
	safe.state.change_meter(&"health", 1 - safe.state.meter_value(&"health"))
	safe.state.change_meter(&"stamina", -safe.state.meter_value(&"stamina"))
	safe.state.update_sprint(true, true, 0.0)
	var fear: float = safe.state.meter_value(&"fear")
	check.call(safe.state.quantity(RunState.WATER) == 0 and safe.state.quantity(RunState.VIBHUTI) == 0
		and safe.state.quantity(RunState.TAAVIZ) == 0, "Exhaustion attempt starts item-free")
	var result := await _advance_to_sanctuary(true)
	check.call(escape.arrived and safe.state.meter_value(&"health") == 1 and safe.state.meter_value(&"fear") == fear,
		"Already-pursued player with zero initial stamina and one health can escape without items or duplicate detection", result)
	check.call(hunt.combat.last_cue == Hunt.Combat.Cue.STRIKE or hunt.combat.last_cue == Hunt.Combat.Cue.RECOIL,
		"Existing combat cues are possible, with no repeated scream")


func _protection_and_state() -> void:
	store.retry(CP.CP6)
	await _prepare(Hunt.State.DETECTED, Vector2(-19, -1592))
	hunt.set_physics_process(false)
	safe.state.grant_item(RunState.WATER, 1, &"temple_escape_water")
	safe.state.record_decision(RunState.Decision.GOOD)
	for change: Array in [[&"health", -33], [&"stamina", -23], [&"fear", 24], [&"bladder", 48]]:
		safe.state.change_meter(change[0], change[1])
	safe.interaction.pick_up(safe.jungle.canister)
	var world: Dictionary = safe.jungle._capture_world()
	var saved: Dictionary = safe.state.snapshot()
	var count := store._checkpoints.size()
	var loops := hunt.temple.loop.completed_loops
	escape._advance()
	check.call(not escape.started, "Cover retains normal stealth while holding the canister")
	var on_landing := Vector3(-19, Escape.Temple.LANDING_HEIGHT + 0.02, Escape.THRESHOLD - 0.15)
	check.call(not escape._inside_sanctuary(Vector3(on_landing.x, Escape.Temple.STAIR_GROUND, on_landing.z))
		and not escape._inside_sanctuary(on_landing + Vector3.RIGHT * 3), "Protection applies at the elevated threshold and within the doorway")
	player.global_position = escape.to_global(on_landing)
	hunt._start_telegraph()
	hunt.strike_left = 0.001
	hunt._physics_process(1.0 / 60.0)
	check.call(escape.arrived and hunt.hunt_finished and not hunt.actor.visible and not hunt.combat.silent_hunt_active
		and not hunt.final_pursuit and hunt.strike == Hunt.Strike.IDLE and hunt.combat.warning.text.is_empty(),
		"The sanctuary boundary stops pursuit and cancels a strike before its pending impact")
	check.call(safe.state.snapshot() == saved and safe.bike.capture_checkpoint() == world.bike
		and safe.jungle.canister.capture_checkpoint() == world.canister and safe.interaction.carried_prop == safe.jungle.canister,
		"Crossing preserves exact vitals, inventory, karma, motorcycle and original held canister")
	check.call(store._checkpoints.size() == count and store.has_checkpoint(CP.CP6)
		and hunt.temple.loop.onward_seen and hunt.temple.loop.completed_loops == loops and hunt.temple.sanctuary_bells,
		"Sanctuary keeps checkpoint and story state and transitions to quiet bells")
	var actor_at := hunt.actor.global_position
	hunt._on_bell()
	hunt._physics_process(1.0)
	player.global_position = hunt._ground(Vector2(-19, -1589))
	hunt._physics_process(1.0)
	check.call(hunt.actor.global_position == actor_at and not hunt.actor.visible and hunt.hunt_finished
		and not hunt.temple.loop.is_physics_processing() and not hunt.temple.loop.ending.running,
		"Neither the hunt nor jungle loop reactivates when retracing the route")
	hunt.set_physics_process(true)


func _defeat() -> void:
	store.retry(CP.CP6)
	await _prepare(Hunt.State.DETECTED, Vector2(-19, -1592.6))
	hunt.set_physics_process(false)
	player.global_position = hunt._ground(Vector2(-19, Escape.COVER_EXIT - 0.1)) + Vector3.UP * 0.03
	escape._advance()
	check.call(escape.started and not escape.arrived, "Final pursuit begins outside the sanctuary")
	var snapshot: Dictionary = store._checkpoints[CP.CP6].run.duplicate(true)
	var pose: Transform3D = store._checkpoints[CP.CP6].world.jungle.player
	safe.state.change_meter(&"health", 20 - safe.state.meter_value(&"health"))
	hunt._start_telegraph()
	hunt._tick_strike(Hunt.TELEGRAPH_TIME)
	check.call(safe.state.meter_value(&"health") == 0, "An in-range, unobstructed strike can defeat a player short of the boundary")
	safe.jungle._physics_process(0.0)
	check.call(safe.state.snapshot() == snapshot and player.global_transform.is_equal_approx(pose)
		and not escape.started and not escape.arrived and not hunt.hunt_finished and not hunt.actor.visible
		and not hunt.temple.sanctuary_bells and hunt.temple.loop.is_physics_processing(),
		"Defeat restores the exact CP6 snapshot and resets the final pursuit")


func _prepare(state: Hunt.State, actor: Vector2) -> void:
	hunt.set_physics_process(false)
	hunt.temple.bell.stop()
	hunt._enable_hunt()
	hunt.state = state
	hunt.actor.global_position = hunt._ground(actor)
	hunt.actor.global_rotation = Vector3.ZERO
	hunt.actor.show()
	player.rotation = Vector3.ZERO
	player.camera.rotation = Vector3.ZERO
	await _place(Vector2(-19, Escape.COVER_EXIT + 0.20))
	hunt.set_physics_process(true)


func _advance_to_sanctuary(sprint: bool) -> Dictionary:
	var initial_tick := Engine.get_physics_frames()
	var trigger_tick := -1
	var previous := player.global_position as Vector3
	var distance := 0.0
	var attempted := 0
	Input.action_press("move_forward")
	if sprint:
		Input.action_press("sprint")
	while attempted < 180 and not escape.arrived:
		await fixture.advance(1)
		attempted += 1
		var now := player.global_position as Vector3
		if escape.started:
			if trigger_tick == -1:
				trigger_tick = Engine.get_physics_frames() - 1
			distance += now.distance_to(previous)
		previous = now
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var end_tick := Engine.get_physics_frames()
	var seconds := float(end_tick - (trigger_tick if trigger_tick != -1 else initial_tick)) / Engine.physics_ticks_per_second
	return {"metres": snappedf(distance, 0.01), "simulated_seconds": snappedf(seconds, 0.001),
		"position": escape.to_local(player.global_position)}


func _has_line(line: String) -> bool:
	return safe.subtitle.text == line or safe.pending_lines.has(line)


func _place(at: Vector2) -> void:
	fixture.place_player(hunt._ground(at) + Vector3.UP * 0.045)
	await fixture.advance(8)
