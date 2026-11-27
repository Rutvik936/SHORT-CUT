extends RefCounted

const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const Hunt := preload("res://scripts/chapters/silent_hunt.gd")
const CP := Hunt.CP
const RunState := preload("res://scripts/state/run_state.gd")

var room: Fixture
var hunt: Hunt
var safe
var player
var check: Callable


func run(fixture: Fixture, report: Callable) -> bool:
	room = fixture
	hunt = room.room.get_node("SilentHunt")
	safe = hunt.safe
	player = hunt.player
	check = report
	hunt.set_physics_process(false)
	hunt.temple.set_physics_process(false)
	safe.jungle._begin({"flags": {}})
	safe.active = true
	safe.jungle.stage = safe.jungle.Stage.HANDOFF
	safe.bike.fuel = 0.0
	var store: CP = safe.jungle.checkpoint
	await _place(Vector2(-9, -1576))
	store.activate(CP.CP5)
	await _place(Vector2(-17, -1586))
	hunt._on_bell()
	check.call(hunt.reveal == Hunt.Reveal.WAITING and not hunt.actor.visible, "Reveal stays off before CP6")
	hunt.temple.loop.onward_seen = true
	await _place(Vector2(-10, -1583))
	safe.state.change_meter(&"health", -8)
	safe.state.change_meter(&"fear", 5)
	safe.state.grant_item(RunState.WATER, 1, &"silent_hunt_test")
	safe.state.record_decision(RunState.Decision.GOOD)
	check.call(store.activate(CP.CP6), "Saved CP6 with live state")
	var snapshot: Dictionary = store._checkpoints[CP.CP6].run.duplicate(true)
	var world: Dictionary = store._checkpoints[CP.CP6].world.jungle.duplicate(true)
	hunt.temple._ring()
	check.call(hunt.reveal == Hunt.Reveal.WAITING, "Bell alone cannot trigger the reveal before the marker")
	await _place(Vector2(-17, -1586))
	hunt.temple._ring()
	check.call(hunt.reveal == Hunt.Reveal.RUTVIK and safe.pending_lines.has(Hunt.APPROACH_LINE),
		"Audible bell begins the sequence past the CP6 marker")
	_finish_line()
	hunt._tick_reveal(0.0)
	check.call(hunt.reveal == Hunt.Reveal.APPROACH and not hunt.actor.visible and hunt.combat.last_cue == Hunt.Combat.Cue.TWIG,
		"Rustle and footsteps precede the visible reveal")
	hunt._tick_reveal(1.0)
	check.call(hunt.actor.visible and safe.pending_lines.has(Hunt.BHAKSHI_LINE) and not player.encounter_motion_locked,
		"Bhakshi appears unaware without locking the controls")
	_finish_line()
	hunt._tick_reveal(0.0)
	check.call(safe.pending_lines.has(Hunt.REACTION_LINE), "Rutvik reacts after Bhakshi's line")
	_finish_line()
	hunt._tick_reveal(0.0)
	check.call(hunt.reveal == Hunt.Reveal.HUNT and hunt.state == Hunt.State.PATROL, "Reveal hands off to Patrol")

	await _perception()
	await _bush()
	await _attacks()
	await _items()
	await _defeat(store, snapshot, world)
	return true


func _perception() -> void:
	await _place(Vector2(-17, -1589))
	_actor_at(Vector2(-17, -1585))
	check.call(hunt._can_see(), "Facing player on an open lane permits vision")
	hunt.actor.rotation.y = PI
	check.call(not hunt._can_see(), "Player behind Bhakshi is outside the vision cone")
	hunt.actor.rotation.y = 0.0
	var wall := _wall(Vector2(-17, -1587))
	await room.advance(2)
	check.call(not hunt._can_see(), "Solid obstruction blocks vision")
	wall.queue_free()
	await room.advance(2)

	Input.action_press("move_forward")
	await room.advance(5)
	check.call(hunt._noise_radius() == 3.0, "Walking produces 3 m movement noise")
	Input.action_press("sprint")
	await room.advance(5)
	check.call(hunt._noise_radius() == 8.0, "Sprinting produces 8 m movement noise")
	Input.action_press(player.CROUCH)
	await room.advance(5)
	check.call(hunt._noise_radius() == 1.0 and hunt._can_see(), "Crouching is quieter and does not grant invisibility")
	Input.action_release(player.CROUCH)
	Input.action_release("sprint")
	await _place(Vector2(-17, -1587))
	hunt.actor.rotation.y = PI
	await room.advance(4)
	hunt._tick_hunt(0.1)
	check.call(hunt.state == Hunt.State.SUSPICIOUS and hunt.visible_for == 0.0, "Noise causes suspicion without detection")
	Input.action_release("move_forward")
	await room.advance(4)
	_finish_line()
	hunt._tick_hunt(0.0)
	check.call(hunt.state == Hunt.State.INVESTIGATING and hunt.investigation_left >= 4.0 and hunt.investigation_left <= 6.0,
		"Suspicion becomes a 4–6 second investigation of the last known position")
	hunt.actor.rotation.y = PI
	hunt._tick_hunt(6.0)
	check.call(hunt.state == Hunt.State.PATROL, "Failed investigation returns to patrol")

	await _place(Vector2(-17, -1590))
	_actor_at(Vector2(-17, -1585))
	hunt.visible_for = 0.0
	var fear: float = safe.state.meter_value(&"fear")
	hunt._tick_hunt(0.5)
	check.call(hunt.state != Hunt.State.DETECTED, "Sight under one second does not detect the player")
	hunt._tick_hunt(0.5)
	check.call(hunt.state == Hunt.State.DETECTED and hunt.combat.last_cue == Hunt.Combat.Cue.SCREAM
		and safe.state.meter_value(&"fear") == fear + 10, "Continuous sight detects, screams and adds ten fear")
	var before: Vector3 = hunt.actor.global_position
	hunt._tick_hunt(0.1)
	check.call(hunt.actor.global_position.distance_to(player.global_position) < before.distance_to(player.global_position)
		and hunt._plan(hunt.actor.global_position).distance_to(hunt._plan(before)) <= 0.471,
		"Pursuit closes distance at the approved speed without teleporting",
		str([hunt._plan(before), hunt._plan(hunt.actor.global_position), hunt.path]))
	wall = _wall(Vector2(-17, -1588))
	await room.advance(2)
	hunt._tick_hunt(0.05)
	check.call(hunt.state == Hunt.State.INVESTIGATING, "Breaking line of sight returns pursuit to investigation")
	wall.queue_free()
	await room.advance(2)


func _bush() -> void:
	var bush: Hunt.Temple.Bush = hunt.temple.bushes[2]
	await _place(Vector2(-11, -1584.7))
	_actor_at(Vector2(-11, -1583))
	hunt.actor.rotation.y = PI
	safe.interaction.enter_hiding_spot(bush)
	check.call(player.is_hiding() and hunt.observed_bush == null and not hunt._can_see() and hunt._noise_radius() == 0,
		"Unseen bush entry conceals the player without a discovery")
	safe.interaction._leave_hiding_spot()
	_actor_at(Vector2(-11, -1583))
	safe.interaction.enter_hiding_spot(bush)
	check.call(player.is_hiding() and hunt.observed_bush == bush, "Observed entry preserves the bush location")
	_actor_at(Vector2(-10, -1587))
	hunt._tick_hunt(0.0)
	check.call(hunt.strike == Hunt.Strike.BUSH_WARNING and safe.pending_lines.has(Hunt.BUSH_LINE),
		"An approaching Bhakshi warns before attacking the observed bush")
	hunt._tick_strike(5.0)
	check.call(hunt.strike == Hunt.Strike.BUSH_WARNING, "Queued warning does not start the escape clock")
	_finish_line()
	safe.subtitle.show_line(Hunt.BUSH_LINE)
	hunt._tick_strike(5.0)
	check.call(hunt.strike == Hunt.Strike.BUSH_WARNING, "Visible warning also holds the escape clock")
	_finish_line()
	hunt._tick_strike(1.0)
	check.call(hunt.strike == Hunt.Strike.ESCAPE and hunt.strike_left == 1.5, "Warning completion starts the full 1.5 s escape window")
	safe.interaction._leave_hiding_spot()
	check.call(not player.is_hiding(), "E can exit in the escape window")
	hunt._tick_strike(1.49)
	check.call(hunt.strike == Hunt.Strike.ESCAPE, "Escape window is separate from the telegraph")
	hunt._tick_strike(0.01)
	check.call(hunt.strike == Hunt.Strike.TELEGRAPH and hunt.strike_left == 1.5, "Full 1.5 s telegraph follows the escape window")
	var health: float = safe.state.meter_value(&"health")
	await _place(Vector2(-17, -1586))
	hunt._tick_strike(1.5)
	check.call(safe.state.meter_value(&"health") == health, "Item-free escape before impact avoids damage")
	hunt.observed_bush = null


func _attacks() -> void:
	await _place(Vector2(-17, -1588))
	_actor_at(Vector2(-17, -1585))
	var health: float = safe.state.meter_value(&"health")
	var fear: float = safe.state.meter_value(&"fear")
	hunt._start_telegraph()
	hunt._tick_strike(1.49)
	check.call(safe.state.meter_value(&"health") == health and not hunt.combat.warning.text.is_empty(),
		"Warning displays before any damage")
	hunt._tick_strike(0.01)
	check.call(safe.state.meter_value(&"health") == health - 30 and safe.state.meter_value(&"fear") == fear + 20,
		"Clear in-range impact applies exactly 30 health damage and 20 fear")
	check.call(hunt.cooldown == 4.0 and hunt.strike == Hunt.Strike.IDLE, "Impact clears the telegraph and starts a four-second cooldown")
	hunt.state = Hunt.State.DETECTED
	hunt._tick_hunt(0.5)
	check.call(hunt.strike == Hunt.Strike.IDLE and hunt.cooldown == 3.5, "Cooldown prevents overlapping attacks")

	hunt._start_telegraph()
	var wall := _wall(Vector2(-17, -1586.5))
	await room.advance(2)
	hunt._tick_strike(1.5)
	check.call(safe.state.meter_value(&"health") == health - 30, "Solid obstruction at impact blocks the direct attack")
	wall.queue_free()
	await room.advance(2)
	await _place(Vector2(-17, -1588.35))
	hunt._start_telegraph()
	hunt._tick_strike(1.5)
	check.call(safe.state.meter_value(&"health") == health - 30, "Impact beyond 3.25 m misses on clear ground")


func _items() -> void:
	var health: float = safe.state.meter_value(&"health")
	var fear: float = safe.state.meter_value(&"fear")
	var bladder: float = safe.state.meter_value(&"bladder")
	hunt._item_input(_key(KEY_U))
	hunt.combat._tick_items(0.0)
	hunt.combat._tick_items(hunt.combat.water_duration)
	check.call(safe.state.meter_value(&"health") == health + 20 and safe.state.meter_value(&"fear") == fear - 15
		and safe.state.meter_value(&"bladder") == bladder + 25 and safe.state.quantity(RunState.WATER) == 0,
		"U consumes water with the existing three effects")
	safe.state.grant_item(RunState.VIBHUTI, 2, &"silent_hunt_vibhuti")
	fear = safe.state.meter_value(&"fear")
	hunt._item_input(_key(KEY_V))
	hunt.combat._tick_items(0.0)
	check.call(safe.state.meter_value(&"fear") == maxf(0.0, fear - 25) and safe.state.quantity(RunState.VIBHUTI) == 1,
		"V consumes one vibhuti and reduces fear")
	await _place(Vector2(-17, -1588))
	_actor_at(Vector2(-17, -1589.2))
	player.rotation.y = 0.0
	player.camera.rotation = Vector3(-0.25, 0, 0)
	await room.advance(2)
	hunt._item_input(_key(KEY_B))
	hunt.combat._tick_items(0.0)
	check.call(hunt.combat.stun_left == 1.0 and hunt.combat.vulnerable_left == 4.0, "Aimed B starts the existing stun and vulnerability")
	hunt._primary(&"punch")
	check.call(hunt.combat.stagger_left == 2.0 and hunt.combat.stagger_used and hunt.actor.visible,
		"First valid punch staggers without defeating Bhakshi")
	hunt.combat._tick_items(0.5)
	hunt._primary(&"punch")
	check.call(hunt.combat.stagger_left == 1.5, "Second punch does not extend stagger")
	check.call(not hunt._primary(&"throw_prop"), "Existing ordinary held-object throwing remains available")


func _defeat(store: CP, snapshot: Dictionary, world: Dictionary) -> void:
	await _place(Vector2(-17, -1588))
	_actor_at(Vector2(-17, -1585))
	var health: float = safe.state.meter_value(&"health")
	safe.state.change_meter(&"health", 20.0 - health)
	safe.state.grant_item(RunState.TAAVIZ, 1, &"silent_hunt_taaviz")
	hunt._start_telegraph()
	hunt._tick_strike(1.5)
	check.call(safe.state.meter_value(&"health") == 50 and safe.state.quantity(RunState.TAAVIZ) == 0,
		"Taaviz is consumed only on the eligible lethal strike and restores health to 50")
	hunt._start_telegraph()
	hunt._tick_strike(1.5)
	check.call(safe.state.meter_value(&"health") == 50, "Taaviz grace blocks follow-up damage")
	safe.bike.global_position += Vector3.RIGHT
	safe.jungle.canister.global_position += Vector3.RIGHT
	safe.pending_lines.append(Hunt.BUSH_LINE)
	safe.state.change_meter(&"health", -50)
	safe.jungle._physics_process(0.0)
	check.call(safe.state.snapshot() == snapshot and player.global_transform.is_equal_approx(world.player)
		and safe.bike.global_transform.is_equal_approx(world.bike.pose)
		and safe.jungle.canister.capture_checkpoint() == world.canister, "Defeat restores exact CP6 state, actors and inventory")
	check.call(hunt.reveal == Hunt.Reveal.WAITING and not hunt.actor.visible and hunt.state == Hunt.State.PATROL
		and hunt.strike == Hunt.Strike.IDLE and hunt.cooldown == 0.0 and safe.pending_lines.is_empty()
		and not player.encounter_motion_locked, "Retry clears detection, attacks, dialogue and restores normal controls")
	check.call(store.retry(CP.CP5) and not store.has_checkpoint(CP.CP6), "CP5 still invalidates CP6")
	# The dummy audio driver can hold the bell playback while the fixture is freed.
	await room._tree.create_timer(0.10, true, false, true).timeout


func _place(at: Vector2) -> void:
	room.place_player(hunt._ground(at) + Vector3.UP * 0.035)
	await room.advance(6)


func _actor_at(at: Vector2) -> void:
	hunt.actor.global_position = hunt._ground(at)
	hunt.actor.rotation.y = 0.0
	hunt.path.clear()


func _finish_line() -> void:
	safe.pending_lines.clear()
	safe.subtitle.clear()


func _wall(at: Vector2) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 3.0, 0.35)
	collider.shape = shape
	wall.add_child(collider)
	hunt.add_child(wall)
	wall.global_position = hunt._ground(at) + Vector3.UP * 1.5
	return wall


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	return event
