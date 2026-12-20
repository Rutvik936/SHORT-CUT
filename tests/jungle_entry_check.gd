extends RefCounted

const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const Opening := preload("res://scripts/chapters/office_traffic.gd")
const Jungle := preload("res://scripts/chapters/jungle_entry.gd")
const RunState := preload("res://scripts/state/run_state.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")

var fixture: Fixture
var opening: Opening
var jungle: Jungle
var state: RunState
var bike: Motorcycle
var check: Callable


func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	opening = fixture.room
	jungle = opening.get_node("JungleEntry")
	state = opening.run_state
	bike = opening.bike
	await _enter_jungle()
	await _check_entry_retry()
	if not await _ride_to_exhaustion():
		return false
	await _check_cp1()
	if not await _walk_to_jeep():
		return false
	await _check_canister()
	await _check_handoff()
	return true


func _enter_jungle() -> void:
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
	state.change_meter(&"health", -43.0)
	state.change_meter(&"fear", 12.0)
	state.change_meter(&"bladder", 18.0)
	state.grant_item(RunState.STICKER, 1, &"test_earlier_sticker")
	state.grant_item(RunState.WATER, 1, &"test_earlier_water")
	bike.drain_fuel(8.0)
	var handoffs: Array[Dictionary] = []
	opening.get_node("ShortcutTapri").chase_reached.connect(func(payload): handoffs.append(payload))
	var player_id := opening.player.get_instance_id()
	var bike_id := bike.get_instance_id()
	await _move_bike_to(-103.2)
	check.call(jungle.stage == Jungle.Stage.RIDING and handoffs.size() == 1
		and opening.player.get_instance_id() == player_id and bike.get_instance_id() == bike_id
		and opening.interaction.vehicle == bike, "B07 feeds one jungle handoff with the same player and motorcycle")
	check.call(handoffs.size() == 1 and jungle.entry_fuel == 12.0 and bike.fuel == handoffs[0].bike_fuel
		and state.snapshot() == handoffs[0].run and jungle._flags == handoffs[0].flags
		and jungle._flags.shortcut.mirror_seen, "Entry preserves fuel, meters, karma, inventory and story flags")
	check.call(opening.get_node("ShortcutTapri/EndBoundary/Collision").disabled,
		"The B07 end wall opens without a scene reload")


func _check_entry_retry() -> void:
	var before := state.snapshot()
	var pose := bike.global_transform
	var player_pose := opening.player.global_transform
	var identity := jungle.canister.get_instance_id()
	check.call(not jungle.checkpoint.capture_entry() and not jungle.cp1_active,
		"Jungle entry saves once, separately from CP1")
	await _move_bike_to(-130.0)
	bike.drain_fuel(3.0)
	state.consume_item(RunState.WATER)
	state.record_decision(RunState.Decision.ABUSE)
	state.apply_damage(100.0)
	await fixture.advance(4)
	check.call(state.snapshot() == before and bike.global_transform.is_equal_approx(pose)
		and opening.player.global_transform.is_equal_approx(player_pose) and bike.fuel == 12.0
		and opening.interaction.vehicle == bike and not bike.engine_running,
		"Defeat before CP1 restores the entry snapshot, including mounted pose, fuel and reward ledger")
	check.call(jungle._flags.shortcut.mirror_seen and not jungle.fuel_warned and not jungle.cp1_active
		and jungle.canister.get_instance_id() == identity and not jungle.canister.pickup_enabled,
		"Entry retry preserves story flags and resets fuel cues and the same unclaimed canister")


func _ride_to_exhaustion() -> bool:
	_key(KEY_F)
	await fixture.advance(6)
	check.call(bike.engine_running and bike.fuel < 12.0 and bike.fuel > 11.9,
		"Engine starts normally at the seam and fuel remains near its entry quantity")
	Input.action_press("move_forward")
	var ticks := 0
	while jungle.stage == Jungle.Stage.RIDING and ticks < 60 * 60:
		await fixture.advance(10)
		ticks += 10
	Input.action_release("move_forward")
	check.call(ticks >= 45 * 60 and ticks <= 60 * 60 and jungle.stage == Jungle.Stage.EMPTY,
		"Held throttle reaches first exhaustion in 45–60 simulated seconds", ticks / 60.0)
	if jungle.stage != Jungle.Stage.EMPTY:
		return false
	var stop_position := jungle.to_local(bike.global_position)
	check.call(jungle.fuel_warned and jungle.engine_sputtered and bike.fuel == 0.0 and not bike.engine_running
		and stop_position.z <= -400.0 and stop_position.z > -402.0,
		"Fuel warning and sputter precede a dry tank in the authored stopping segment", stop_position)
	return true


func _check_cp1() -> void:
	state.change_meter(&"health", 15 - state.meter_value(&"health"))
	state.change_meter(&"stamina", -100)
	await fixture.advance(190)
	check.call(jungle.cp1_active and jungle.stage == Jungle.Stage.EXPLORING and bike.is_stopped()
		and state.meter_value(&"health") == 30 and state.meter_value(&"stamina") == 100,
		"CP1 activates on a grounded, stationary, empty motorcycle and applies the recovery")
	check.call(state.meter_value(&"fear") == 12 and state.meter_value(&"bladder") == 18
		and state.quantity(RunState.WATER) == 1 and state.snapshot().karma == 1 and bike.fuel == 0,
		"CP1 preserves non-recovery meters, inventory, karma and empty fuel")
	var before := state.snapshot()
	var pose := bike.global_transform
	state.change_meter(&"health", -10)
	check.call(not jungle.checkpoint.activate(Checkpoints.CP1) and state.meter_value(&"health") == 20,
		"Reactivating CP1 cannot apply checkpoint healing again")
	_key(KEY_E)
	await fixture.advance(5)
	check.call(bike.mode == Motorcycle.Mode.PARKED and not opening.interaction.has_vehicle(),
		"The dry bike can be dismounted safely")
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_G)
	await fixture.advance(4)
	var attached := bike.mode == Motorcycle.Mode.PUSHING
	var push_origin := bike.position
	var push_axis := bike.global_basis.z
	Input.action_press("move_back")
	await fixture.advance(34)
	Input.action_release("move_back")
	var pulled_at := bike.position
	var pull_speed := bike._speed
	Input.action_press("move_forward")
	await fixture.advance(54)
	Input.action_release("move_forward")
	await fixture.advance(15)
	_key(KEY_G)
	await fixture.advance(4)
	check.call(attached and (pulled_at - push_origin).dot(push_axis) > 0.15
		and (bike.position - pulled_at).dot(push_axis) < -0.30
		and bike.fuel == 0.0 and bike.mode == Motorcycle.Mode.PARKED,
		"An empty bike can still be pulled backward, pushed forward and released",
		{"attached": attached, "start": push_origin, "axis": push_axis, "pulled": pulled_at,
			"pull_speed": pull_speed, "end": bike.position, "mode": bike.mode})
	state.consume_item(RunState.WATER)
	state.grant_item(RunState.VIBHUTI, 1, &"test_after_cp1")
	state.apply_damage(100.0)
	await fixture.advance(4)
	check.call(state.snapshot() == before and bike.fuel == 0 and bike.global_transform.is_equal_approx(pose)
		and opening.interaction.vehicle == bike and jungle.canister.pickup_enabled,
		"Defeat after CP1 restores the saved bike, rider and inventory at CP1")
	_key(KEY_E)
	await fixture.advance(5)


func _walk_to_jeep() -> bool:
	var space := opening.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(bike.global_position + Vector3.UP * 1.6,
		jungle.jeep.global_position + Vector3.UP, 1, [bike.get_rid(), opening.player.get_rid()])
	var occluded := not space.intersect_ray(ray).is_empty()
	check.call(occluded, "The Jeep clearing is occluded from the motorcycle stop")
	var path := [Vector3(-3.8, 0, -406), Vector3(-27, 0, -406), Vector3(-27, 0, -378),
		Vector3(-44.9, 0, -378.4)]
	var meters := 0.0
	var last := jungle.to_local(opening.player.global_position)
	var reached := true
	for point: Vector3 in path:
		meters += Vector2(last.x, last.z).distance_to(Vector2(point.x, point.z))
		last = point
		if not await _walk_to(point):
			reached = false
			break
	check.call(reached and jungle.jeep_seen and meters >= 60.0 and meters <= 80.0,
		"The connected trail can be walked to the hidden Jeep in roughly 60–80 metres", meters)
	return reached


func _check_canister() -> void:
	var item := jungle.canister
	var identity := item.get_instance_id()
	await _aim_and_pickup()
	check.call(opening.interaction.carried_prop == item and item.is_carried and item.FUEL_UNITS == 5,
		"E picks up the unique five-unit physical petrol canister")
	var before := opening.player.global_position
	await _face(opening.player.global_position + Vector3.BACK * 3)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	Input.action_press("jump")
	await fixture.advance(13)
	Input.action_release("jump")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	check.call(opening.player.global_position.y > 0.15 and opening.player.global_position.z - before.z > 0.95
		and item.is_carried and state.meter_value(&"stamina") < 100,
		"Carrying preserves sprint speed and grounded jumping")
	await fixture.advance(34)
	await _face(opening.player.global_position + Vector3.FORWARD * 3)
	_key(KEY_G)
	await fixture.advance(50)
	check.call(not item.is_carried and opening.interaction.carried_prop == null
		and item.global_position.distance_to(opening.player.global_position) < 2,
		"G leaves the canister at a nearby physical drop point")
	var drop := item.global_position
	await fixture.advance(30)
	check.call(item.global_position.distance_to(drop) < 0.2, "A normal drop is not relocated")
	item.relocate(Transform3D(Basis.IDENTITY, jungle.to_global(Vector3(-34, -3, -378))))
	await fixture.advance(25)
	check.call(item.get_instance_id() == identity and jungle.terrain.contains_ground(item.global_position)
		and item.global_position.distance_to(jungle.to_global(Vector3(-34, 0, -378))) < 3,
		"An inaccessible canister returns to nearby safe ground as the same object")
	check.call(jungle.retry_jungle(), "CP1 retry is available after canister recovery")
	await fixture.advance(3)
	check.call(item.get_instance_id() == identity and not item.is_carried and item.pickup_enabled
		and item.global_position.distance_to(jungle.to_global(Vector3(-45.2, 0.25, -379.8))) < 0.2,
		"CP1 restores the original canister location with no duplication")


func _check_handoff() -> void:
	_key(KEY_E)
	await fixture.advance(5)
	fixture.place_player(jungle.to_global(Vector3(-44.9, 0.05, -378.4)))
	await fixture.advance(4)
	await _aim_and_pickup()
	var item := jungle.canister
	var payloads: Array[Dictionary] = []
	jungle.confrontation_reached.connect(func(payload): payloads.append(payload))
	var returned := true
	for point: Vector3 in [Vector3(-27, 0, -378.5), Vector3(-27, 0, -406), Vector3(-7, 0, -406)]:
		if not await _walk_to(point):
			returned = false
			break
	await fixture.advance(5)
	check.call(returned and jungle.stage == Jungle.Stage.HANDOFF and payloads.size() == 1 and item.is_carried,
		"Returning through the trail mouth with the canister emits one B08.3 handoff")
	if payloads.size() == 1:
		check.call(payloads[0].canister.held and payloads[0].bike.fuel == 0
			and payloads[0].run.inventory == state.snapshot().inventory and payloads[0].flags.shortcut.mirror_seen,
			"Handoff preserves canister, fuel, inventory and story flags")
	fixture.place_player(bike.global_position + Vector3(-1.55, 0.05, 0))
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(4)
	check.call(not item.refuelling_enabled and not item.try_refuel(bike, opening.interaction)
		and bike.fuel == 0 and item.is_carried and not item.spent and not opening.interaction.has_vehicle(),
		"Refuelling remains locked even at the stopped bike with the canister in hand")
	# Only the test unlocks the future integration hook.
	item.refuelling_enabled = true
	check.call(item.try_refuel(bike, opening.interaction) and bike.fuel == 5.0 and item.spent
		and opening.interaction.carried_prop == null and not item.try_refuel(bike, opening.interaction),
		"The future refuelling hook transfers five units exactly once after it is enabled")


func _move_bike_to(z: float) -> void:
	bike.global_position = Vector3(0, 0.05, z)
	await fixture.advance(6)


func _walk_to(local_target: Vector3) -> bool:
	var target := jungle.to_global(local_target)
	var player := opening.player
	var start := player.global_position
	var distance := Vector2(target.x - start.x, target.z - start.z).length()
	await _face(Vector3(target.x, start.y + 1.6, target.z))
	Input.action_press("move_forward")
	await fixture.advance(ceili(distance / 3.5 * 60.0))
	Input.action_release("move_forward")
	return Vector2(player.position.x - target.x, player.position.z - target.z).length() < 0.45


func _face(target: Vector3) -> void:
	var camera: Camera3D = opening.player.get_node("Camera3D")
	var direction := camera.global_position.direction_to(target)
	opening.player.rotation.y = atan2(-direction.x, -direction.z)
	camera.rotation.x = asin(direction.y)
	await fixture.advance()


func _aim_and_pickup() -> void:
	await _face(jungle.canister.global_position)
	_key(KEY_E)
	await fixture.advance(3)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	opening.interaction.queue_input(event)
