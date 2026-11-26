extends "res://tests/jungle_escape_check.gd"

const Pursuit := preload("res://scripts/chapters/jungle_pursuit.gd")
var chase: Pursuit
var seam: Dictionary
var handoffs: Array[Dictionary] = []

func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	await _prepare(true)
	await _scheduler_and_retry()
	await _cover_and_backtrack()
	if not await _ride(false):
		return false
	await _lift_and_return()
	await _verify_cp4(true)
	await fixture.cleanup()
	fixture.setup()
	await _prepare(false)
	await _unprotected_stall()
	await _fatal_collision()
	_check_cp4_gates()
	await _steering_dodge()
	if not await _ride(true):
		return false
	await _brake_and_detour()
	await _verify_cp4(false)
	return true

func _prepare(sticker: bool) -> void:
	await _setup_escape()
	chase = opening.get_node("JunglePursuit")
	handoffs.clear()
	chase.pursuit_completed.connect(func(payload): handoffs.append(payload))
	escape.chase_ready.connect(func(payload): seam = payload)
	if not sticker:
		for item in state.item_ids():
			state.consume_item(item, state.quantity(item))
	await _aim_and_pickup()
	fixture.place_player(bike.global_position + Vector3.LEFT * 1.65 + Vector3.UP * 0.05)
	await fixture.advance(10)
	Input.action_press("interact")
	await fixture.advance(181)
	Input.action_release("interact")
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(4)
	for attempt in 3:
		_key(KEY_F)
		await fixture.advance(23)
	Input.action_press("bike_engine")
	_key(KEY_F)
	await fixture.advance(61)
	Input.action_release("bike_engine")
	check.call(chase.active and bike.engine_running and opening.interaction.vehicle == bike
		and seam.canister == jungle.canister.capture_checkpoint() and seam.flags == jungle._flags
		and is_equal_approx(seam.bike.fuel, 5) and seam.run.inventory == state.snapshot().inventory,
		"Real CP3 ignition starts pursuit in place with the saved petrol, canister and inventory")
	var pose := bike.global_position
	await fixture.advance(12)
	check.call(bike.global_position.distance_to(pose) < 0.01 and bike.speed() < 0.01
		and escape.phase == Escape.Phase.COMPLETE and chase.phase == 0 and chase.road.intensity == 1,
		"Relief starts in drizzle with no forced throttle or countdown")

func _scheduler_and_retry() -> void:
	var hp := state.meter_value(&"health")
	ghost._apply_hit(Bhakshi.Attack.ROCK)
	check.call(state.meter_value(&"health") == hp, "A pursuit rock cannot damage the rider during CP3 grace")
	await fixture.advance(182)
	ghost._apply_hit(Bhakshi.Attack.ROCK)
	check.call(state.meter_value(&"health") == hp - 10, "The same hit damages after three seconds")
	for kind: int in [Bhakshi.Attack.DIRECT, Bhakshi.Attack.ROCK, Bhakshi.Attack.BRANCH, Bhakshi.Attack.TELEPORT, Bhakshi.Attack.SCREAM]:
		state.change_meter(&"health", 100)
		state.change_meter(&"fear", -100)
		ghost._apply_hit(kind)
		var expected: Vector2 = {Bhakshi.Attack.DIRECT: Vector2(30,20), Bhakshi.Attack.ROCK: Vector2(10,5),
			Bhakshi.Attack.BRANCH: Vector2(15,10), Bhakshi.Attack.TELEPORT: Vector2(0,15), Bhakshi.Attack.SCREAM: Vector2(0,10)}[kind]
		check.call(state.meter_value(&"health") == 100 - expected.x and state.meter_value(&"fear") == expected.y,
			"Health and fear for " + Bhakshi.Attack.keys()[kind])
	chase.phase = 3
	var observed := {}
	for index in 55:
		chase._clear_hazards()
		chase.cooldown = 0
		chase._tick_threats(0.01)
		observed[ghost.attack] = true
		if ghost.attack != Bhakshi.Attack.NONE:
			var first := ghost.attack
			chase._tick_threats(0.25)
			if ghost.attack != first or ghost._warning_left < 1.5:
				check.call(false, "Concurrent or short attack warning")
				return
	check.call(observed.has(Bhakshi.Attack.ROCK) and observed.has(Bhakshi.Attack.BRANCH)
		and not observed.has(Bhakshi.Attack.GRAB) and not observed.has(Bhakshi.Attack.DIRECT),
		"Mounted schedule includes physical warnings, never a grab or direct hit")
	check.call(chase.cooldown >= 3.75 and chase.cooldown <= 6, "Aggressive schedule uses the approved interval")
	ghost._arm(Bhakshi.Attack.ROCK, 1.8)
	chase._interfere(false)
	check.call(ghost.attack == Bhakshi.Attack.NONE and bike.drive_power == 1 and bike.engine_running
		and chase.blackout_left == chase.flicker_seconds, "Sticker flicker clears pending impact and preserves engine power")
	chase._interfere(true)
	check.call(bike.engine_running and chase.safe_left == 0, "Sticker prevents supernatural stall")
	check.call(jungle.retry_jungle() and chase.phase == 0 and chase.road.intensity == 1 and chase.tree_state == Pursuit.TreeState.STANDING
		and not chase.stall_seen and not chase.reserve and state.snapshot().damage_immunity_remaining == 0
		and bike.fuel == seam.bike.fuel and state.snapshot().inventory == seam.run.inventory,
		"CP3 retry resets weather, warnings, reserve and events without renewing grace")

func _cover_and_backtrack() -> void:
	_key(KEY_E)
	await fixture.advance(4)
	var spot := chase.road.get_node("Cover1080") as StaticBody3D
	fixture.place_player(spot.global_position + Vector3(0, 0.05, 1.35))
	await _face(spot.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(5)
	ghost._arm(Bhakshi.Attack.ROCK, 1.8)
	await fixture.advance(2)
	check.call(opening.player.is_hiding() and ghost.attack == Bhakshi.Attack.NONE,
		"Roadside cover accepts the normal E interaction and temporarily clears a marked attack")
	await fixture.advance(250)
	chase.cooldown = 0
	chase._tick_threats(0.01)
	check.call(chase.hidden_time > 4 and chase.cooldown >= 4,
		"Cover stops suppressing the scheduler after four seconds")
	_key(KEY_E)
	await fixture.advance(4)
	var furthest := chase.progress
	await _face(opening.player.global_position + Vector3.BACK * 8 + Vector3.UP * 1.6)
	Input.action_press("move_forward")
	await fixture.advance(60)
	Input.action_release("move_forward")
	check.call(not opening.player.is_hiding() and chase.progress == furthest and chase.phase == 3
		and not chase.complete, "Backtracking on foot preserves route beats and pursuit pressure")
	jungle.retry_jungle()

func _steer_to(x: float) -> void:
	var desired := clampf((x - bike.global_position.x) * 0.25, -0.65, 0.65)
	var error := wrapf(-desired - bike.rotation.y, -PI, PI)
	Input.action_release("move_left")
	Input.action_release("move_right")
	if absf(error) > 0.006:
		Input.action_press("move_left" if error > 0 else "move_right", minf(1, absf(error) * 5))

func _unprotected_stall() -> void:
	ghost._arm(Bhakshi.Attack.ROCK, 1.8)
	chase._interfere(false)
	chase.phase = 2
	var fuel := bike.fuel
	await fixture.advance(144)
	check.call(not jungle.tapri.headlight.visible and chase.blackout_left > 0 and bike.drive_power == 0.6
		and bike.fuel < fuel and ghost.attack == Bhakshi.Attack.NONE, "Blackout cancels an armed rock and allows normal fuel burn at 60 percent power")
	await fixture.advance(40)
	check.call(jungle.tapri.headlight.visible and bike.drive_power == 1.0, "Headlight and power return after the temporary interference")
	ghost._arm(Bhakshi.Attack.BRANCH, 1.8)
	chase._interfere(true)
	await fixture.advance(350)
	check.call(not bike.engine_running and chase.safe_left > 0 and ghost.attack == Bhakshi.Attack.NONE
		and ghost._branch_left <= 0, "Waiting with the engine stalled cancels the earlier branch and protects for six seconds")
	await fixture.advance(12)
	var rock_scheduled := false
	var hallucination := false
	for i in 40:
		chase.cooldown = 0
		chase._clear_hazards()
		state.change_meter(&"fear", -100)
		chase._tick_threats(0.01)
		rock_scheduled = rock_scheduled or ghost.attack == Bhakshi.Attack.ROCK
		hallucination = hallucination or (ghost.attack == Bhakshi.Attack.NONE and state.meter_value(&"fear") == 10)
	check.call(chase.safe_left == 0 and not bike.engine_running and rock_scheduled and hallucination,
		"Refusing to restart permits fresh warned damaging attacks and fear-only hallucinations")
	_key(KEY_F)
	await fixture.advance(4)
	check.call(bike.engine_running and chase.stall_seen and escape.attempts == 4, "Fresh F restarts without repeating the four-attempt escape ignition")
	jungle.retry_jungle()

func _release_drive() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(action)

func _ride(stop_before_tree: bool) -> bool:
	var ticks := 0
	var stages := {}
	var blackout_observed := false
	var restarted := false
	var attacks_clear := true
	Input.action_press("move_forward")
	while chase.tree_state == Pursuit.TreeState.STANDING and ticks < 7150:
		stages[chase.phase] = chase.road.intensity
		if chase.blackout_left > 0:
			blackout_observed = not jungle.tapri.headlight.visible
			attacks_clear = attacks_clear and ghost.attack == Bhakshi.Attack.NONE and ghost._branch_left <= 0
		if not bike.engine_running and chase.stall_seen and not restarted:
			check.call(chase.safe_left > 5.8 and bike.fuel > 0 and ghost.attack == Bhakshi.Attack.NONE,
				"Unprotected scripted stall grants a finite warning-free restart window")
			_key(KEY_F)
			restarted = true
		var target_x := 0.0
		if ghost.attack in [Bhakshi.Attack.ROCK, Bhakshi.Attack.BRANCH]:
			target_x = -3.6 if ghost._target.x > 0 else 3.6
		_steer_to(target_x)
		await fixture.advance(3)
		ticks += 3
	print("B08.5 input ride CP3 to tree warning: %.2f s; progress %.2f m" % [ticks / 60.0, chase.progress])
	check.call(ticks >= 5400 and ticks < 7150 and chase.tree_state == Pursuit.TreeState.FALLING,
		"Normal input ride reaches the one-time cracking tree in 90–120 simulated seconds")
	check.call(stages == {0:1, 1:2, 2:3, 3:4} and chase.road.intensity == 5,
		"Route locations advance drizzle, lightning, pursuit and heavy rain in order")
	check.call(blackout_observed and attacks_clear and bike.drive_power == 1 and chase.stall_seen
		and restarted == stop_before_tree and bike.engine_running, "Interference ends safely and only the sticker-free ride needs a fresh restart")
	check.call(chase.reserve and bike.fuel == bike.fuel_capacity * 0.05 and not jungle.checkpoint.has_checkpoint(Checkpoints.CP4),
		"Actual riding reaches the hidden reserve without fuel exhaustion or early CP4")
	if ticks >= 7150:
		_release_drive()
		return false
	if stop_before_tree:
		_release_drive()
		var hp := state.meter_value(&"health")
		Input.action_press("move_back")
		await fixture.advance(38)
		_release_drive()
		await fixture.advance(135)
		check.call(chase.tree_state == Pursuit.TreeState.DOWN and not chase.crashed and state.meter_value(&"health") == hp
			and bike.global_position.z > chase.road.trunk.global_position.z + 2, "Braking before impact avoids physical damage")
	else:
		state.change_meter(&"fear", -100)
		var hp := state.meter_value(&"health")
		while not chase.crashed and ticks < 7300:
			_steer_to(0)
			await fixture.advance(1)
			ticks += 1
		_release_drive()
		check.call(chase.crashed and bike.fallen and not bike.engine_running and not opening.interaction.has_vehicle()
			and state.meter_value(&"health") == hp - 25 and state.meter_value(&"fear") == 20,
			"Real trunk collision dismounts, stops and applies 25 physical damage and 20 fear")
	return true

func _lift_and_return() -> void:
	var crash_tick := Engine.get_physics_frames()
	var bike_id := bike.get_instance_id()
	check.call(chase.safe_left > 4.9 and not bike.begin_use(opening.interaction, false), "Five-second crash window starts once and mounting a fallen bike fails")
	await _face(bike.global_position + Vector3.UP * 0.8)
	Input.action_press("interact")
	await fixture.advance(40)
	var partial := chase.lift_time
	Input.action_release("interact")
	await fixture.advance(2)
	check.call(partial > 0.5 and chase.lift_time == 0 and state.meter_value(&"stamina") == 100, "Early release cancels lifting without cost")
	var saved_position := opening.player.global_position
	Input.action_press("interact")
	await fixture.advance(20)
	fixture.place_player(saved_position + Vector3.BACK * 6)
	await fixture.advance(3)
	check.call(chase.lift_time == 0 and bike.fallen, "Leaving reach cancels the lift")
	Input.action_release("interact")
	fixture.place_player(saved_position)
	await _face(bike.global_position + Vector3.UP * 0.8)
	state.change_meter(&"stamina", -100)
	Input.action_press("interact")
	await fixture.advance(40)
	check.call(chase.lift_time == 0 and bike.fallen, "Insufficient stamina leaves the bike recoverable")
	Input.action_release("interact")
	await fixture.advance(320)
	check.call(chase.safe_left == 0 and state.meter_value(&"stamina") >= 99.9, "Rest restores stamina and lifting attempts do not renew crash protection")
	var hp := state.meter_value(&"health")
	ghost._arm(Bhakshi.Attack.DIRECT, chase.warning_seconds)
	chase._tick_threats(1.0)
	check.call(ghost.attack == Bhakshi.Attack.DIRECT and state.meter_value(&"health") == hp,
		"After crash grace an on-foot rider receives a fresh warning before damage")
	chase._tick_threats(0.82)
	check.call(state.meter_value(&"health") == hp - 30, "Standing in the warned on-foot strike after grace takes 30 damage")
	var before := state.meter_value(&"stamina")
	var ticks := 0
	Input.action_press("interact")
	while bike.fallen and ticks < 126:
		await fixture.advance(1)
		ticks += 1
	Input.action_release("interact")
	print("B08.5 uninterrupted lift: %.2f simulated s" % (ticks / 60.0))
	check.call(ticks >= 119 and ticks <= 121 and bike_id == bike.get_instance_id()
		and is_equal_approx(state.meter_value(&"stamina"), before - 20) and not opening.interaction.has_vehicle(),
		"Two-second lift charges exactly 20 stamina and leaves the same motorcycle upright")
	await _mount()
	check.call(chase.restart_line and bike.engine_running, "Recovered motorcycle restarts on fresh F and speaks the approved line")
	print("B08.5 crash to restart including interruptions/rest: %.2f s" % ((Engine.get_physics_frames() - crash_tick) / 60.0))
	# Back away from the solid trunk to get steering clearance, then ride the bypass.
	Input.action_press("move_back")
	await fixture.advance(260)
	_release_drive()
	await fixture.advance(45)
	await _cross()
	print("B08.5 crash to CP4 including interruptions/rest: %.2f s" % ((Engine.get_physics_frames() - crash_tick) / 60.0))

func _mount() -> void:
	await _face(bike.global_position + Vector3.UP)
	_key(KEY_E)
	await fixture.advance(4)
	_key(KEY_F)
	await fixture.advance(4)

func _cross() -> void:
	Input.action_press("move_forward")
	var ticks := 0
	while not chase.complete and ticks < 1000:
		_steer_to(5.2)
		await fixture.advance(2)
		ticks += 2
	_release_drive()

func _brake_and_detour() -> void:
	var fuel := bike.fuel
	await fixture.advance(660)
	check.call(bike.engine_running and bike.fuel == fuel and chase.safe_left == 0, "Extended idling at reserve cannot exhaust fuel or retain stall immunity")
	_key(KEY_E)
	await fixture.advance(5)
	var before := opening.player.global_position
	await _face(before + Vector3.RIGHT * 10 + Vector3.UP * 1.6)
	Input.action_press("move_forward")
	await fixture.advance(18)
	Input.action_release("move_forward")
	check.call(opening.player.global_position.x > before.x + 0.7, "Dismounted W follows camera heading")
	var bike_pose := bike.global_position
	fixture.place_player(chase.road.trunk.global_position + Vector3(11, -0.44, -18))
	await fixture.advance(5)
	check.call(not chase.complete and chase.reminder_seen and bike.global_position.distance_to(bike_pose) < 0.02,
		"Walking beyond the trunk leaves CP4 inactive and the original bike available")
	fixture.place_player(bike_pose + Vector3.LEFT * 1.65 + Vector3.UP * 0.06)
	await _mount()
	await _cross()
	check.call(bike.fuel == fuel and chase.stall_seen and not chase.crashed, "Retrieved sticker-free bike passes through the physical bypass")

func _verify_cp4(after_crash: bool) -> void:
	check.call(chase.complete and jungle.checkpoint.has_checkpoint(Checkpoints.CP4) and handoffs.size() == 1,
		"Tree route saves CP4 and emits one handoff")
	if handoffs.size() != 1:
		return
	var saved := handoffs[0]
	check.call(saved.run.meters.stamina == 100 and saved.run.meters.health >= 30 and saved.run.damage_immunity_remaining == 0
		and saved.run.inventory == seam.run.inventory, "CP4 preserves items, restores stamina and grants no new immunity")
	var id := bike.get_instance_id()
	var can := jungle.canister.get_instance_id()
	state.consume_item(RunState.WATER)
	state.change_meter(&"fear", -35)
	bike.engine_running = false
	bike.refuel(1)
	chase.road.set_tree(0, 0)
	check.call(jungle.retry_jungle() and jungle.retry_jungle() and bike.get_instance_id() == id
		and can == jungle.canister.get_instance_id() and state.snapshot() == saved.run and jungle._flags == saved.flags
		and jungle.canister.capture_checkpoint() == saved.canister and bike.fuel == saved.bike.fuel
		and bike.engine_running and opening.interaction.vehicle == bike and bike.velocity == Vector3.ZERO,
		"Repeated CP4 retries restore exact meters, flags, inventory, fuel and physical identities")
	check.call(chase._capture() == saved.pursuit and chase.crashed == after_crash and chase.reserve
		and chase.road.intensity == 5 and is_equal_approx(chase.road.trunk.rotation.z, -PI * 0.5)
		and ghost.attack == Bhakshi.Attack.NONE and chase.safe_left == 0 and handoffs.size() == 1,
		"CP4 retains fallen geometry and route outcome with no pending hits, renewed grace or duplicate handoff")

func _fatal_collision() -> void:
	# Stage a low-health approach; contact and defeat run through real vehicle physics.
	await fixture.advance(185)
	bike.global_position = chase.road.to_global(Vector3(0, 0.04, -chase.origin_depth - chase.tree_distance + 23))
	state.grant_item(RunState.TAAVIZ, 1, &"fatal_probe")
	state.change_meter(&"health", 22 - state.meter_value(&"health"))
	var at_impact: Array[float] = []
	bike.obstacle_hit.connect(func(body):
		if body == chase.road.trunk:
			at_impact.append(state.quantity(RunState.TAAVIZ)))
	Input.action_press("move_forward")
	await fixture.advance(290)
	_release_drive()
	check.call(not at_impact.is_empty() and at_impact[0] == 1 and not chase.crashed and chase.phase == 0
		and not chase.reserve and bike.engine_running and state.quantity(RunState.TAAVIZ) == 0
		and escape.phase == Escape.Phase.COMPLETE, "Fatal physical collision preserves taaviz at impact and automatically restores item-free CP3")
	jungle.retry_jungle()

func _check_cp4_gates() -> void:
	var beyond := chase.tree_distance + 16
	var pose := chase.road.to_global(Vector3(5, 0.05, -chase.origin_depth - beyond))
	bike.global_position = pose
	opening.player.global_position = pose
	chase._tick_tree(beyond, 0.1)
	check.call(not chase.complete and chase.tree_state == Pursuit.TreeState.FALLING, "Crossing during the tree fall cannot save CP4")
	chase.tree_state = Pursuit.TreeState.DOWN
	bike.engine_running = false
	chase._tick_tree(beyond, 0.1)
	check.call(not chase.complete, "Mounted engine-off crossing cannot save CP4")
	bike.engine_running = true
	bike.fallen = true
	chase._tick_tree(beyond, 0.1)
	check.call(not chase.complete, "Fallen motorcycle cannot activate CP4")
	bike.fallen = false
	state.apply_damage(100)
	chase._tick_tree(beyond, 0.1)
	check.call(not chase.complete and not jungle.checkpoint.has_checkpoint(Checkpoints.CP4),
		"Defeated rider cannot save CP4 even beyond the settled tree")
	jungle.retry_jungle()

func _steering_dodge() -> void:
	# Stage only the approach. Resolve the fall, bypass and return using vehicle input.
	bike.global_position = chase.road.to_global(Vector3(0, 0.04, -chase.origin_depth - chase.tree_distance + 31))
	var hp := state.meter_value(&"health")
	Input.action_press("move_forward")
	var ticks := 0
	while chase._depth(bike) < chase.origin_depth + chase.tree_distance + 3 and ticks < 520:
		_steer_to(0 if chase.tree_state == Pursuit.TreeState.STANDING else 5.1)
		await fixture.advance(2)
		ticks += 2
	_release_drive()
	check.call(ticks < 520 and chase.tree_state == Pursuit.TreeState.DOWN and not chase.crashed
		and bike.engine_running and state.meter_value(&"health") == hp and not chase.complete,
		"Steering at the crack without braking clears the moving trunk through the right lane")
	Input.action_press("move_back")
	await fixture.advance(700)
	_release_drive()
	check.call(chase._depth(bike) < chase.origin_depth + chase.tree_distance and chase.tree_state == Pursuit.TreeState.DOWN
		and not chase.crashed and bike.fuel > 0, "Backing past the trunk keeps the tree down and the motorcycle usable")
	jungle.retry_jungle()
