extends "res://tests/jungle_final_pursuit_check.gd"

const Safe := preload("res://scripts/chapters/safe_jungle.gd")
const COVER := preload("res://scenes/props/hiding_spot.tscn")
const PROP := preload("res://scenes/props/carryable_prop.tscn")
var safe: Safe
var entry: Dictionary
var entries := 0
var actor_ids: Array[int]

func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	await _prepare(false)
	finale = opening.get_node("JungleFinalPursuit")
	safe = opening.get_node("SafeJungle")
	finale.safe_jungle_ready.connect(func(payload): safe_handoffs.append(payload))
	safe.foundation_ready.connect(_record_entry)
	actor_ids = [opening.player.get_instance_id(), bike.get_instance_id(), jungle.canister.get_instance_id()]
	if not await _ride(true):
		return false
	await _brake_and_detour()
	if not check_cp4():
		return false
	check.call(not safe.active and not jungle.checkpoint.has_checkpoint(Checkpoints.CP5),
		"CP4 cannot activate CP5 during active pursuit")
	await _normal_route()
	if not safe.active:
		return false
	check.call(entries == 1 and _identities_match() and entry.run == safe_handoffs[0].run
		and entry.bike.fuel == 0 and not entry.bike.engine,
		"Continuous item-free mounted ride creates one exact CP5 entry with the same actors")
	await _restart_and_parking()
	await _relief()
	await _conflicting_actions()
	await _dismounted_entry()
	return true

func _record_entry() -> void:
	entries += 1
	entry = jungle._capture_world()
	entry.run = state.snapshot()

func _identities_match() -> bool:
	return actor_ids == [opening.player.get_instance_id(), bike.get_instance_id(), jungle.canister.get_instance_id()]

func _place(x: float, depth: float) -> void:
	fixture.place_player(chase.road.to_global(Vector3(x, 0.06, -depth)))
	await fixture.advance(5)

func _press_e() -> void:
	Input.action_press("interact")
	_key(KEY_E)

func _bladder(value: float) -> void:
	state.change_meter(&"bladder", value - state.meter_value(&"bladder"))

func _restart_and_parking() -> void:
	check.call(jungle.retry_jungle() and finale.phase == Phase.COMPLETE and chase.road.intensity == 0
		and opening.interaction.vehicle == bike and bike.global_transform.is_equal_approx(entry.bike.pose)
		and state.snapshot() == entry.run and safe.restart_attempts == 0,
		"CP5 retries the exact mounted ending pose without restarting rain, pursuit or rewards")
	await fixture.advance(6)
	var first := InputEventKey.new()
	first.physical_keycode = KEY_F
	first.pressed = true
	first.echo = true
	_key(KEY_F)
	await fixture.advance(4)
	for index in 10:
		opening.interaction.queue_input(first)
		await fixture.advance(2)
	check.call(safe.restart_attempts == 1 and safe.subtitle.text == Safe.RESTART_LINES[0],
		"Fresh F plays the first line and repeated key echoes cannot advance progression", str([safe.restart_attempts, safe.subtitle.text]))
	_key(KEY_F)
	_key(KEY_F)
	await fixture.advance(4)
	check.call(safe.restart_attempts == 2 and safe.subtitle.text == Safe.RESTART_LINES[0]
		and safe.pending_lines == [Safe.RESTART_LINES[1]] and bike.fuel == 0 and not bike.engine_running
		and escape.attempts == 4, "Second fresh attempt queues its line without overlapping or repeating ignition")
	safe.subtitle.clear()
	await fixture.advance(3)
	check.call(safe.subtitle.text == Safe.RESTART_LINES[1], "Second no-fuel line plays after the first clears")
	_key(KEY_E)
	await fixture.advance(5)
	_key(KEY_F)
	await fixture.advance(3)
	check.call(safe.restart_attempts == 2 and not opening.interaction.has_vehicle(),
		"On-foot F is ignored and the rider can leave immediately")
	bike.global_position = chase.road.to_global(Vector3(8.3, 0.05, -1480))
	bike.rotation.y = -PI / 2
	await _place(6.5, 1480)
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_G)
	await fixture.advance(8)
	var stamina := state.meter_value(&"stamina")
	var start_x := bike.global_position.x
	Input.action_press("move_forward")
	await fixture.advance(100)
	_release_drive()
	check.call(bike.mode == Motorcycle.Mode.PUSHING and bike.global_position.x > start_x + 1.5
		and state.meter_value(&"stamina") < stamina, "Existing push rolls the bike over the shoulder seam with stamina cost")
	var before := bike.global_position.x
	await fixture.advance(30)
	Input.action_press("move_back")
	await fixture.advance(120)
	_release_drive()
	_key(KEY_G)
	await fixture.advance(8)
	var parked := bike.global_position
	check.call(bike.mode == Motorcycle.Mode.PARKED and parked.x < before - 0.5 and safe.parking_noted,
		"Pull, release and contextual parking work without forced alignment", str([bike.mode, parked.x, before, safe.parking_noted]))
	await _place(11, 1522)
	check.call(bike.global_position.distance_to(parked) < 0.03 and safe.active,
		"Exploring without the motorcycle preserves its actual parked position")
	await _place(parked.x + 1.8, -chase.road.to_local(parked).z)
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(5)
	check.call(opening.interaction.vehicle == bike, "Parked motorcycle can be retrieved and mounted")
	jungle.retry_jungle()

func _relief() -> void:
	_key(KEY_E)
	await fixture.advance(5)
	await _place(0, 1522)
	_bladder(50)
	_press_e()
	await fixture.advance(20)
	Input.action_release("interact")
	check.call(state.meter_value(&"bladder") == 50 and not safe.relief_active,
		"Road center does not allow relief")
	await _place(11.3, 1522)
	await _face(opening.player.global_position + Vector3.BACK * 4 + Vector3.UP * 1.6)
	_bladder(24)
	_press_e()
	await fixture.advance(20)
	Input.action_release("interact")
	check.call(state.meter_value(&"bladder") == 24 and not safe.relief_active,
		"Fresh relief rejects pressure below 25")
	_bladder(25)
	var baseline := state.snapshot()
	_press_e()
	await fixture.advance(60)
	Input.action_release("interact")
	await fixture.advance(3)
	var remaining := state.meter_value(&"bladder")
	check.call(is_equal_approx(remaining, 20) and not safe.relief_active and safe.relief_pocket == 0,
		"Threshold hold reduces pressure gradually and release retains the below-threshold remainder", remaining)
	_press_e()
	await fixture.advance(60)
	Input.action_press("move_forward")
	await fixture.advance(2)
	_release_drive()
	Input.action_release("interact")
	await fixture.advance(8)
	check.call(not safe.relief_active and state.meter_value(&"bladder") < remaining and state.meter_value(&"bladder") > 0,
		"Fresh E resumes in the same pocket and movement safely interrupts")
	_press_e()
	await fixture.advance(186)
	Input.action_release("interact")
	await fixture.advance(3)
	var after := state.snapshot()
	check.call(state.meter_value(&"bladder") == 0 and not safe.relief_active
		and after.inventory == baseline.inventory and after.karma == baseline.karma
		and after.meters.health == baseline.meters.health and after.meters.fear == baseline.meters.fear,
		"Completing interrupted relief lowers only bladder and produces no attack")
	_bladder(50)
	_press_e()
	await fixture.advance(299)
	check.call(state.meter_value(&"bladder") > 0, "Continuous relief has not completed before five seconds")
	await fixture.advance(2)
	Input.action_release("interact")
	check.call(state.meter_value(&"bladder") == 0, "Uninterrupted five-second relief reaches exactly zero")
	await _place(11.3, 1554)
	_bladder(25)
	_press_e()
	await fixture.advance(42)
	Input.action_release("interact")
	await _place(8, 1554)
	await _place(11.3, 1554)
	_press_e()
	await fixture.advance(10)
	Input.action_release("interact")
	check.call(not safe.relief_active and state.meter_value(&"bladder") < 25,
		"Leaving a pocket clears below-threshold continuation")
	_bladder(50)
	_press_e()
	await fixture.advance(20)
	check.call(safe.relief_active, "Relief in progress before retry")
	check.call(jungle.retry_jungle() and not safe.relief_active and safe.relief_pocket == -1
		and state.snapshot() == entry.run and safe.restart_attempts == 0 and _identities_match()
		and entries == 1 and finale.ghost.attack == Bhakshi.Attack.NONE,
		"Retry clears transient relief, restores bladder, restart flags and actors without repeating entry")
	Input.action_release("interact")

func _conflicting_actions() -> void:
	await fixture.advance(6)
	_key(KEY_E)
	await fixture.advance(5)
	await _place(11.3, 1522)
	_bladder(50)
	var cover := COVER.instantiate() as Node3D
	fixture.room.add_child(cover)
	cover.global_position = chase.road.to_global(Vector3(11.3, 0, -1523.6))
	await _face(cover.global_position + Vector3.UP)
	await fixture.advance(6)
	var targeted: bool = opening.interaction._target() == cover
	_press_e()
	await fixture.advance(15)
	Input.action_release("interact")
	check.call(opening.interaction.is_hiding() and not safe.relief_active and state.meter_value(&"bladder") == 50,
		"Targeted E dispatches hiding rather than relief", str([targeted, opening.interaction.is_hiding(), state.meter_value(&"bladder")]))
	_press_e()
	await fixture.advance(10)
	Input.action_release("interact")
	check.call(not opening.interaction.is_hiding() and not safe.relief_active,
		"Leaving hiding with E cannot also begin relief")
	cover.queue_free()
	await _place(11.3, 1522)
	bike.global_position = opening.player.global_position + Vector3.RIGHT * 1.8
	await fixture.advance(6)
	await _face(bike.global_position + Vector3.UP)
	_press_e()
	await fixture.advance(10)
	Input.action_release("interact")
	check.call(opening.interaction.vehicle == bike and not safe.relief_active and state.meter_value(&"bladder") == 50,
		"Targeted E mounts normally and mounted relief stays unavailable")
	_key(KEY_E)
	await fixture.advance(5)
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_G)
	await fixture.advance(5)
	_press_e()
	await fixture.advance(10)
	Input.action_release("interact")
	check.call(bike.mode == Motorcycle.Mode.PUSHING and not safe.relief_active and state.meter_value(&"bladder") == 50,
		"Relief is unavailable while attached to the bike in push or pull mode")
	jungle.retry_jungle()
	await fixture.advance(6)
	_key(KEY_E)
	await fixture.advance(5)
	await _place(11.3, 1522)
	_bladder(50)
	var prop := PROP.instantiate()
	fixture.room.add_child(prop)
	opening.interaction.pick_up(prop)
	_press_e()
	await fixture.advance(15)
	Input.action_release("interact")
	check.call(opening.interaction.carried_prop == prop and state.meter_value(&"bladder") == 50
		and not safe.relief_active, "Held object excludes relief and remains held")
	jungle.retry_jungle()

func _dismounted_entry() -> void:
	await fixture.cleanup()
	fixture.setup()
	await _prepare(false)
	finale = opening.get_node("JungleFinalPursuit")
	safe = opening.get_node("SafeJungle")
	safe.foundation_ready.connect(_record_entry)
	actor_ids = [opening.player.get_instance_id(), bike.get_instance_id(), jungle.canister.get_instance_id()]
	# Stage beyond the tree and save via the existing CP4 activation path.
	chase.tree_state = Pursuit.TreeState.DOWN
	chase.road.set_tree(chase.origin_depth + chase.tree_distance, 1)
	chase.road.set_weather(5)
	bike.global_position = chase.road.to_global(Vector3(5, 0.04, -chase.origin_depth - chase.tree_distance - 16))
	await fixture.advance(8)
	await _stage_approach(162, 3.6)
	await _drive_until(Phase.RELIEF, 3.6, 380)
	await _drive_until(Phase.DEPLETING, 3.6, 500)
	if finale.phase != Phase.DEPLETING:
		check.call(false, "Dismounted scenario reached valid depletion")
		return
	Input.action_press("move_back")
	await fixture.advance(40)
	_release_drive()
	await fixture.advance(45)
	_key(KEY_E)
	await fixture.advance(8)
	check.call(not opening.interaction.has_vehicle() and bike.engine_running and bike.fuel > 0,
		"Voluntary dismount preserves the live, parked depletion state", str([bike.mode, bike.engine_running, bike.fuel, bike._speed]))
	check.call(not safe.active and not jungle.checkpoint.has_checkpoint(Checkpoints.CP5), "Idling with fuel cannot activate CP5")
	state.change_meter(&"health", 17 - state.meter_value(&"health"))
	state.grant_item(RunState.WATER, 1, &"cp5_water_probe")
	_bladder(25)
	var ticks := 0
	while not safe.active and ticks < 3100:
		if bike.fuel < 0.04:
			state.change_meter(&"stamina", 31 - state.meter_value(&"stamina"))
		await fixture.advance(1)
		ticks += 1
	check.call(safe.active and entries == 2 and entry.bike.mode == Motorcycle.Mode.PARKED
		and entry.run.meters.health == 17 and entry.run.meters.stamina < 32
		and entry.run.damage_immunity_remaining == 0 and entry.run.meters.bladder == 25,
		"Parked CP5 preserves low health, stamina and bladder without bonuses", str([safe.active, entries, entry.bike.mode, entry.run.meters]))
	if not safe.active:
		return
	var drink := InputEventKey.new()
	drink.physical_keycode = KEY_U
	drink.pressed = true
	jungle._unhandled_key_input(drink)
	check.call(state.quantity(RunState.WATER) == 0 and state.meter_value(&"bladder") == 50
		and state.meter_value(&"health") > 17 and not safe.relief_active,
		"Existing U interaction consumes water and raises bladder normally after CP5")
	bike.global_position += Vector3.RIGHT * 3
	opening.player.global_position += Vector3.BACK * 3
	check.call(jungle.retry_jungle() and bike.global_transform.is_equal_approx(entry.bike.pose)
		and opening.player.global_transform.is_equal_approx(entry.player) and not opening.interaction.has_vehicle()
		and state.snapshot() == entry.run and jungle.canister.capture_checkpoint() == entry.canister
		and _identities_match() and entries == 2,
		"Dismounted CP5 retry restores consumed inventory, moved actors, bladder and exact snapshot")
