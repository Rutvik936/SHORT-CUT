extends "res://tests/jungle_entry_check.gd"

const Encounter := preload("res://scripts/chapters/bhakshi_encounter.gd")

var encounter: Encounter


func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	opening = fixture.room
	jungle = opening.get_node("JungleEntry")
	encounter = opening.get_node("BhakshiEncounter")
	state = opening.run_state
	bike = opening.bike
	await _probe_independent_yaw()
	await _check_direction_matrix()
	opening.player.rotation = Vector3.ZERO
	opening.player.camera.rotation = Vector3.ZERO
	await _enter_jungle()
	opening.player.camera.rotation.y = PI * 0.5
	bike.global_position = jungle.fuel_stop.global_position + Vector3(0, 0.05, -0.25)
	bike.engine_running = true
	await fixture.advance(18)
	if not jungle.cp1_active:
		return false
	check.call(opening.interaction.vehicle == bike and not opening.player.encounter_motion_locked,
		"CP1 activation preserves riding controls and does not set a player movement lock")
	var bike_id := bike.get_instance_id()
	var can_id := jungle.canister.get_instance_id()
	var player_id := opening.player.get_instance_id()
	await _trigger_intro()
	check.call(encounter.stage == Encounter.Stage.INTRO and jungle.canister.is_carried
		and jungle.cp1_active and jungle._flags.shortcut.mirror_seen
		and bike.get_instance_id() == bike_id and opening.player.get_instance_id() == player_id
		and jungle.canister.get_instance_id() == can_id, "Continuous trail-mouth handoff preserves the run and actor identities")
	check.call(encounter.sticker_recoil and not encounter.bike_touched and bike.fuel == 0.0,
		"Sticker repels direct motorcycle contact without changing the bike")
	var ghost_pose := encounter.ghost.global_transform
	encounter._begin({})
	check.call(encounter.ghost.global_transform == ghost_pose and encounter._intro_beat == 0,
		"Repeated handoff cannot restart the active intro")
	await _check_carry_restrictions()
	await _finish_intro()
	await _check_chase_hazards()
	await _check_knockdown_and_items()
	await _check_damage_and_retry(bike_id, can_id)
	await _item_free_path(bike_id, can_id)
	return true


func _trigger_intro() -> void:
	_key(KEY_E)
	await fixture.advance(7)
	check.call(not opening.interaction.has_vehicle() and _standing_spawn_clear()
		and not opening.player.encounter_motion_locked, "CP1 dismount leaves a clear standing capsule")
	await _check_forward("Movement responds immediately after the CP1 dismount")
	fixture.place_player(jungle.to_global(Vector3(-44.9, 0.05, -378.4)))
	await fixture.advance(5)
	await _aim_and_pickup()
	fixture.place_player(jungle.to_global(Vector3(-7.3, 0.05, -406)))
	await _face(jungle.to_global(Vector3(2, 1.6, -406)))
	await fixture.advance(4)


func _check_carry_restrictions() -> void:
	state.grant_item(RunState.VIBHUTI, 3, &"fixture_vibhuti")
	state.change_meter(&"fear", 30)
	var before := state.snapshot()
	for key in [KEY_U, KEY_V, KEY_B]:
		_item_key(key)
	_primary_click()
	await fixture.advance(4)
	check.call(jungle.canister.is_carried and state.snapshot().inventory == before.inventory
		and state.meter_value(&"health") == before.meters.health and state.meter_value(&"fear") == before.meters.fear
		and encounter.water_left == 0.0 and encounter.feedback.text.contains("Drop"),
		"Carrying blocks water, both vibhuti actions and punching with feedback")
	await _check_forward("Canister restrictions do not interrupt normal movement")


func _finish_intro() -> void:
	var before := state.meter_value(&"fear")
	var camera := opening.player.camera as Camera3D
	var heading := opening.player.rotation
	var look := camera.rotation
	var start := encounter.ghost.global_position
	await fixture.advance(40)
	check.call(encounter.ghost.global_position.distance_to(start) > 2
		and encounter._intro_beat == 0 and encounter.last_cue == -1,
		"Bhakshi walks in from the road without teleporting in the first introduction beat")
	var ticks := 0
	while not encounter._contact_shown and ticks < 300:
		await fixture.advance()
		ticks += 4
	check.call(encounter._contact_shown and encounter.last_cue == Encounter.Cue.RECOIL
		and encounter.right_arm.rotation.x < 0, "The staged sticker contact moves her arm and plays the distinct recoil cue")
	ticks = 0
	while encounter._intro_beat < 3 and ticks < 600:
		await fixture.advance()
		ticks += 4
	check.call(encounter.ghost.visible and encounter._intro_beat == 3
		and encounter.last_cue == Encounter.Cue.TELEPORT
		and state.meter_value(&"fear") == minf(100, before + 15)
		and heading.is_equal_approx(opening.player.rotation) and look.is_equal_approx(camera.rotation)
		and (encounter.ghost.global_position - opening.player.global_position).dot(opening.player.global_basis.z) > 0,
		"Twig sequence teleports Bhakshi behind Rutvik without turning the player")
	await _await_chase()
	check.call(encounter.stage == Encounter.Stage.CHASE and jungle.canister.is_carried,
		"Waiting and the jumpscare still allow the chase and retain the canister")


func _await_chase() -> void:
	var ticks := 0
	while encounter.stage == Encounter.Stage.INTRO and ticks < 1200:
		await fixture.advance()
		ticks += 4


func _check_chase_hazards() -> void:
	var health := state.meter_value(&"health")
	encounter._arm(Encounter.Attack.ROCK, encounter.chase_warning)
	check.call(encounter.last_cue == Encounter.Cue.ROCK and encounter._marker.visible
		and encounter.warning.text.contains("Flying rock from") and encounter._direction_line.visible
		and encounter._warning_left == 1.25, "Rock warn-up provides the direction, marked line and separate sound cue")
	Input.action_press("move_back")
	await fixture.advance(63)
	Input.action_release("move_back")
	await fixture.advance(15)
	check.call(state.meter_value(&"health") == health and encounter.stage == Encounter.Stage.CHASE,
		"Backtracking out of the marked rock impact dodges damage and does not reset the chase")
	check.call(encounter.feedback.text.contains("Rock dodged"), "A missed rock shows dodge feedback")
	encounter._arm(Encounter.Attack.ROCK, encounter.chase_warning)
	await fixture.advance(80)
	check.call(state.meter_value(&"health") == health - 10,
		"Standing in the rock tell takes exactly 10 physical damage")
	check.call(encounter.last_cue == Encounter.Cue.IMPACT and encounter.feedback.text.contains("rock hit"),
		"A successful rock impact has separate audio and hit feedback")
	fixture.place_player(jungle.to_global(Vector3(-16, 0.05, -425)))
	encounter._arm(Encounter.Attack.BRANCH, encounter.chase_warning)
	encounter._resolve_attack()
	var obstacle := encounter._branch.global_position
	fixture.place_player(Vector3(obstacle.x, 0.31, obstacle.z))
	encounter._update_branch(0.01)
	check.call(state.meter_value(&"health") == health - 10, "A jump clears the active branch")
	fixture.place_player(Vector3(obstacle.x, 0.01, obstacle.z))
	encounter._update_branch(0.01)
	check.call(state.meter_value(&"health") == health - 25, "Grounded branch contact causes its 15 physical damage once")
	encounter._arm(Encounter.Attack.TELEPORT, encounter.chase_warning)
	encounter._resolve_attack()
	check.call(encounter.last_cue == Encounter.Cue.TELEPORT and encounter.ghost.visible
		and jungle.canister.is_carried and state.meter_value(&"health") == health - 25,
		"Off-axis chase jumpscare requests its own cue without injury or canister loss")


func _check_knockdown_and_items() -> void:
	state.change_meter(&"health", 100)
	var before := state.snapshot()
	fixture.place_player(jungle.to_global(Vector3(-64, 0.05, -456)))
	await fixture.advance(10)
	check.call(encounter._branch.visible and state.meter_value(&"health") == 100,
		"The overhead branch is visible in motion before impact damage")
	await fixture.advance(16)
	check.call(encounter.stage == Encounter.Stage.KNOCKDOWN and opening.player.encounter_motion_locked
		and state.meter_value(&"health") == 85 and state.meter_value(&"fear") == minf(100, before.meters.fear + 10),
		"Overhead branch knocks down for physical damage and fear")
	check.call(encounter.last_cue == Encounter.Cue.IMPACT and opening.player.camera.position.y < 1.55,
		"Overhead impact plays its cue and moves only camera height")
	check.call(not jungle.canister.is_carried and not jungle.canister.pickup_enabled
		and jungle.terrain.contains_ground(jungle.canister.global_position)
		and jungle.canister.global_position.distance_to(opening.player.global_position) < 3,
		"Knockdown drops the same canister on reachable ground and defers pickup")
	await fixture.advance(129)
	check.call(encounter.stage == Encounter.Stage.CONFRONTATION and not opening.player.encounter_motion_locked,
		"Control returns after the two-second knockdown")
	encounter._cooldown = 100
	await _check_forward("W works after the scripted knockdown")
	var saved_health := state.meter_value(&"health")
	encounter._arm(Encounter.Attack.DIRECT, encounter.attack_warning)
	check.call(encounter.last_cue == Encounter.Cue.STRIKE and encounter._direction_line.visible
		and encounter.warning.text.contains("Incoming strike from") and encounter._warning_left == 1.5,
		"Direct strike shows directional anticipation and a distinct 1.5-second cue")
	fixture.place_player(opening.player.global_position + Vector3.FORWARD * 2)
	encounter._resolve_attack()
	check.call(state.meter_value(&"health") == saved_health and encounter.feedback.text == "Strike dodged",
		"Leaving the marked strike avoids health damage")
	encounter._arm(Encounter.Attack.DIRECT, encounter.attack_warning)
	encounter._resolve_attack()
	check.call(state.meter_value(&"health") == saved_health - 30 and encounter.feedback.text.contains("strike hit"),
		"An unsuccessful dodge produces distinct feedback and preserves 30 damage")
	state.change_meter(&"health", 30)
	state.change_meter(&"health", -25)
	var fear := state.meter_value(&"fear")
	_item_key(KEY_U)
	_item_key(KEY_U)
	await fixture.advance(36)
	check.call(encounter.water_left > 0 and opening.player.encounter_sprint_blocked
		and state.quantity(RunState.WATER) == 1 and state.meter_value(&"health") == 60,
		"Water is timed, blocks sprint and grants no instant heal or duplicate spend")
	_place_target()
	await _face(encounter.ghost.global_position + Vector3.UP * 1.2)
	_primary_click()
	await fixture.advance(12)
	check.call(encounter.feedback.text.contains("Finish"), "Punching is blocked while drinking")
	await fixture.advance(57)
	check.call(state.meter_value(&"health") == 80 and state.quantity(RunState.WATER) == 0
		and not opening.player.encounter_sprint_blocked and state.meter_value(&"fear") == fear - 15,
		"One completed drink applies existing water effects and re-enables sprinting")
	fear = state.meter_value(&"fear")
	_item_key(KEY_V)
	await fixture.advance(3)
	check.call(state.meter_value(&"fear") == fear - 25 and state.quantity(RunState.VIBHUTI) == 2,
		"Forehead vibhuti reduces fear by 25 and spends one")
	await fixture.advance(57) # Let the vibhuti hand animation finish.
	_place_target()
	await _face(encounter.ghost.global_position + Vector3.UP * 1.2)
	_primary_click()
	await fixture.advance(38)
	check.call(encounter.stagger_left == 0 and encounter.feedback.text.contains("passes through"),
		"Punches pass harmlessly through spiritual Bhakshi")
	await _face(opening.player.global_position + Vector3.BACK * 3)
	_item_key(KEY_B)
	await fixture.advance(4)
	check.call(state.quantity(RunState.VIBHUTI) == 1 and encounter.vulnerable_left == 0,
		"A missed targeted throw consumes vibhuti and does not stun")
	await _face(encounter.ghost.global_position + Vector3.UP * 1.2)
	_item_key(KEY_B)
	await fixture.advance(3)
	check.call(state.quantity(RunState.VIBHUTI) == 0 and encounter.stun_left > 0.90
		and encounter.vulnerable_left > 3.90, "A successful aimed hit stuns for one second and opens four seconds of vulnerability")
	var saved_pose := encounter.ghost.global_transform
	var vulnerability := encounter.vulnerable_left
	encounter._vibhuti_hit()
	encounter._arm(Encounter.Attack.DIRECT, 1.5)
	check.call(encounter.vulnerable_left == vulnerability and encounter.ghost.global_transform == saved_pose,
		"Repeat vibhuti cannot extend vulnerability and a vulnerable Bhakshi cannot teleport")
	await fixture.advance(57) # Throwing vibhuti also occupies the hand.
	_primary_click()
	await fixture.advance(12)
	check.call(encounter.stagger_used and encounter.stagger_left > 1.88 and encounter.attack == Encounter.Attack.NONE,
		"The first targeted punch staggers for two seconds and interrupts the warned attack")
	var stagger := encounter.stagger_left
	_primary_click()
	await fixture.advance(4)
	check.call(encounter.stagger_left < stagger, "Repeat punches cannot extend stagger")
	await fixture.advance(250)
	check.call(encounter.stun_left == 0 and encounter.stagger_left == 0 and encounter.vulnerable_left == 0,
		"Stun, stagger and vulnerability all expire")
	encounter._vibhuti_hit()
	encounter.loose_branch.linear_velocity = Vector3.FORWARD * 5
	encounter._physical_hit(encounter.loose_branch)
	check.call(encounter.stagger_used and encounter.stagger_left == 2.0,
		"A loose physical object can stagger vulnerable Bhakshi")
	encounter._arm(Encounter.Attack.GRAB, encounter.attack_warning)
	encounter._resolve_attack()
	check.call(encounter.grab_left > 0 and encounter.warning.text.contains("Tap Space"),
		"A grab hit shows its dedicated resistance prompt")
	var health_before_grab := state.meter_value(&"health")
	await fixture.advance(58)
	check.call(encounter.grab_left == 0.0 and not opening.player.encounter_motion_locked
		and state.meter_value(&"health") == health_before_grab - 30 and encounter.feedback.text.contains("failed"),
		"Failing resistance deals the approved hit and releases movement")
	await _check_forward("W works again after a failed grab")


func _check_damage_and_retry(bike_id: int, can_id: int) -> void:
	state.grant_item(RunState.TAAVIZ, 2, &"fixture_taaviz")
	state.change_meter(&"health", 15 - state.meter_value(&"health"))
	encounter._apply_hit(Encounter.Attack.DIRECT)
	encounter._apply_hit(Encounter.Attack.GRAB)
	check.call(state.meter_value(&"health") == 50 and state.quantity(RunState.TAAVIZ) == 1,
		"A fatal supernatural hit spends one taaviz and follow-up damage is blocked")
	state.advance_damage_immunity(2.0)
	state.change_meter(&"health", -40)
	encounter._apply_hit(Encounter.Attack.OVERHEAD)
	check.call(state.meter_value(&"health") == 0 and state.quantity(RunState.TAAVIZ) == 1,
		"Fatal physical obstacle damage permits defeat without taaviz activation")
	encounter._release_rutvik()
	check.call(not jungle.checkpoint.has_checkpoint(Checkpoints.CP2), "Defeat cannot be reversed by CP2 activation")
	await fixture.advance(8)
	check.call(opening.interaction.vehicle == bike and bike.mode == Motorcycle.Mode.RIDING
		and opening.player.collision_mask == 0 and is_equal_approx(opening.player.camera.rotation.y, PI * 0.5),
		"CP1 retry during encounter restores the mounted mode and independent look",
		{"mounted": opening.interaction.has_vehicle(), "mode": bike.mode,
			"mask": opening.player.collision_mask, "view_yaw": opening.player.camera.rotation.y})
	var cp1_pose := opening.player.global_transform
	var mounted_stable := true
	for attempt in 3:
		opening.player.camera.rotation.y = -0.5
		var restored := jungle.retry_jungle()
		mounted_stable = mounted_stable and restored and opening.interaction.vehicle == bike
		mounted_stable = mounted_stable and opening.player.global_transform.is_equal_approx(cp1_pose)
		mounted_stable = mounted_stable and is_equal_approx(opening.player.camera.rotation.y, PI * 0.5)
		await fixture.advance(4)
	check.call(mounted_stable, "Repeated CP1 retries preserve attachment, saved pose and independent yaw")
	check.call(encounter.stage == Encounter.Stage.WAITING and not encounter.ghost.visible
		and jungle.stage == Jungle.Stage.EXPLORING and bike.fuel == 0 and bike.get_instance_id() == bike_id
		and jungle.canister.get_instance_id() == can_id and not jungle.canister.is_carried
		and state.quantity(RunState.TAAVIZ) == 0 and not state.snapshot().claimed_sources.has(&"fixture_taaviz"),
		"Defeat restores CP1, the original canister and bike, and clears encounter state and transient rewards")


func _item_free_path(bike_id: int, can_id: int) -> void:
	for item in state.item_ids():
		state.consume_item(item, state.quantity(item))
	state.change_meter(&"health", 100)
	await _trigger_intro()
	check.call(encounter.bike_touched and not encounter.sticker_recoil and bike.fuel == 0,
		"Without the sticker she can touch the bike without destroying it")
	await _await_chase()
	check.call(encounter._contact_shown and encounter.bike_touched and bike.fuel == 0,
		"The non-sticker contact animation can finish on the same empty bike")
	await _face(jungle.to_global(Vector3(-14, 1.6, -406)))
	_key(KEY_G)
	await fixture.advance(4)
	check.call(not jungle.canister.is_carried and encounter.stage == Encounter.Stage.CHASE,
		"Dropping the canister does not block the running sequence")
	var chase_start := Engine.get_physics_frames()
	await _walk_to(Vector3(-16, 0, -406))
	var spur_ok := await _walk_to(Vector3(-16, 0, -454.2))
	await _walk_to(Vector3(-62, 0, -454.2))
	check.call(spur_ok and encounter.stage == Encounter.Stage.KNOCKDOWN,
		"Input movement along the connected spur and turn reaches the clearing")
	var chase_seconds := float(Engine.get_physics_frames() - chase_start) / 60.0
	check.call(chase_seconds >= 20 and chase_seconds <= 30, "The authored chase path takes 20–30 seconds on foot", chase_seconds)
	await fixture.advance(135)
	var before := state.meter_value(&"health")
	check.call(not encounter.first_escape_intercepted, "Entering the clearing does not count as an escape attempt")
	fixture.place_player(jungle.to_global(Vector3(-59.2, 0.05, -459.8)))
	await fixture.advance(4)
	check.call(encounter.first_escape_intercepted and encounter.second_resistance,
		"The first escape attempt is intercepted and opens the second resistance")
	check.call(encounter.feedback.text.contains("intercepts") and encounter.last_cue == Encounter.Cue.TELEPORT
		and encounter.ghost.global_position.x > opening.player.global_position.x,
		"Off-axis crossing visibly stages the one-time teleport ahead of the exit")
	fixture.place_player(jungle.to_global(Vector3(-65, 0.05, -456)))
	encounter._arm(Encounter.Attack.GRAB, 1.5)
	encounter._resolve_attack()
	check.call(encounter.grab_left > 0 and opening.player.encounter_motion_locked,
		"Remaining in grab range starts the readable grab counter")
	Input.action_press("jump")
	await fixture.advance(2)
	Input.action_release("jump")
	check.call(encounter.grab_left == 0 and not opening.player.encounter_motion_locked
		and state.meter_value(&"health") == before, "Pressing Space breaks the grab with no damage")
	await _check_forward("W works again immediately after a successful grab escape")
	var payloads: Array[Dictionary] = []
	encounter.escape_reached.connect(func(payload): payloads.append(payload))
	var ticks := 0
	while encounter.stage == Encounter.Stage.CONFRONTATION and ticks < 45 * 60:
		if encounter.attack != Encounter.Attack.NONE:
			var destination := -69.0 if opening.player.position.x > -67 else -64.0
			await _face(jungle.to_global(Vector3(destination, 1.6, -456)))
			Input.action_press("move_forward")
			await fixture.advance(43)
			Input.action_release("move_forward")
			await fixture.advance(57)
			ticks += 100
		else:
			await fixture.advance(10)
			ticks += 10
	check.call(encounter.stage == Encounter.Stage.RELEASED and jungle.checkpoint.has_checkpoint(Checkpoints.CP2)
		and state.meter_value(&"health") == before and state.quantity(RunState.VIBHUTI) == 0,
		"Both resistance phases can be survived without consumables by dodging marked attacks")
	check.call(payloads.size() == 1 and payloads[0].run.inventory == state.snapshot().inventory
		and payloads[0].bike.fuel == 0 and payloads[0].canister.pickup_enabled
		and not payloads[0].canister.held and not jungle.canister.refuelling_enabled
		and jungle.canister.get_instance_id() == can_id and bike.get_instance_id() == bike_id,
		"CP2 and the one-shot B08.4 handoff preserve the same bike, run state and reachable ground canister")
	check.call(state.meter_value(&"stamina") == 100 and jungle.terrain.contains_ground(jungle.canister.global_position),
		"First CP2 activation refills stamina and leaves the staged canister on connected ground")
	check.call(_standing_spawn_clear() and not opening.player.encounter_motion_locked,
		"CP2 activation leaves a clear capsule and no movement lock")
	await _check_forward("W responds immediately after CP2 activation")
	jungle.retry_jungle()
	await fixture.advance(4)
	state.change_meter(&"health", -9)
	var damaged := state.meter_value(&"health")
	check.call(not jungle.checkpoint.activate(Checkpoints.CP2) and state.meter_value(&"health") == damaged,
		"Repeated CP2 activation cannot grant a second recovery")
	await fixture.advance(20)
	check.call(payloads.size() == 1 and encounter.attack == Encounter.Attack.NONE and not encounter.ghost.visible,
		"Release stops damaging attacks and does not start the countdown or repeat the handoff")
	await _aim_and_pickup()
	check.call(jungle.canister.is_carried and jungle.retry_jungle(), "The reachable canister can be collected and CP2 can retry")
	await fixture.advance(4)
	check.call(not jungle.canister.is_carried and jungle.canister.get_instance_id() == can_id
		and encounter.stage == Encounter.Stage.RELEASED and payloads.size() == 1,
		"CP2 retry restores the same ground canister without rearming attacks or duplicating the handoff")
	if payloads.size() == 1:
		await _check_repeated_cp2(payloads[0])
	await _probe_independent_yaw()


func _probe_independent_yaw() -> void:
	fixture.place_player(jungle.to_global(Vector3(-67, 0.05, -455)))
	opening.player.rotation = Vector3.ZERO
	opening.player.camera.rotation = Vector3(0.27, PI * 0.5, 0)
	await fixture.advance(8)
	var expected: Vector3 = -opening.player.camera.global_basis.z
	expected.y = 0
	var origin := opening.player.global_position
	Input.action_press("move_forward")
	await fixture.advance(10)
	Input.action_release("move_forward")
	var displacement := opening.player.global_position - origin
	check.call(displacement.normalized().dot(expected.normalized()) > 0.99,
		"On-foot forward movement follows restored camera yaw rather than only the body yaw", displacement)


func _check_direction_matrix() -> void:
	var directions := {
		&"move_forward": Vector2(0, 1), &"move_back": Vector2(0, -1),
		&"move_left": Vector2(-1, 0), &"move_right": Vector2(1, 0),
	}
	for yaw: float in [0, 90, 180, 270]:
		var valid := true
		for action: StringName in directions:
			fixture.place_player(jungle.to_global(Vector3(-67, 0.05, -455)))
			opening.player.rotation = Vector3(0, deg_to_rad(30), 0)
			opening.player.camera.rotation = Vector3(0.33, deg_to_rad(yaw - 30), 0)
			await fixture.advance(8)
			var expected: Vector3 = _view_forward() * directions[action].y + _view_forward().cross(Vector3.UP) * directions[action].x
			var travel := await _drive_foot([action], 8)
			valid = valid and travel.dot(expected) > 0.44 and absf(travel.length() - 3.5 * 8.0 / 60.0) < 0.025
		check.call(valid, "All four WASD directions follow horizontal camera yaw %d°" % yaw)


func _check_repeated_cp2(saved: Dictionary) -> void:
	var stable := true
	var samples: Array[Dictionary] = []
	for attempt in 3:
		fixture.place_player(jungle.to_global(Vector3(-70, 0.15, -460)))
		opening.player.camera.rotation.y += 1.2
		opening.player.rotation.y -= 0.8
		opening.player.velocity = Vector3(4, 1, -3)
		var restored := jungle.retry_jungle()
		var sample := {"restored": restored, "unlocked": not opening.player.encounter_motion_locked,
			"pose": opening.player.global_transform.is_equal_approx(saved.player),
			"camera": opening.player.camera.rotation.is_equal_approx(saved.camera),
			"idle": opening.player.velocity.is_zero_approx()}
		stable = stable and not sample.values().has(false)
		samples.append(sample)
		await fixture.advance(4)
	check.call(stable and _standing_spawn_clear(),
		"Repeated CP2 restores keep the pose and camera stable with no residual motion or overlap", str(samples))
	fixture.place_player(jungle.to_global(Vector3(-67, 0.05, -456)))
	await fixture.advance(8)
	var previous := _view_forward()
	opening.player.apply_mouse_look(Vector2(270, 100))
	check.call(_view_forward().dot(previous) < 0.9, "Mouse look responds after repeated CP2 restores")
	await _check_forward("Movement follows the new view after CP2 retry")
	var diagonal := await _drive_foot([&"move_forward", &"move_right"], 10)
	var sprint := await _drive_foot([&"move_forward", &"sprint"], 8)
	check.call(absf(diagonal.length() - 3.5 * 10.0 / 60.0) < 0.025 and sprint.length() > 0.75,
		"Diagonal walk stays normalized and sprint speed is preserved after retry")
	var still := opening.player.global_position
	await fixture.advance(8)
	check.call(opening.player.global_position.distance_to(still) < 0.003, "Released movement keys leave Rutvik stationary after retry")
	Input.action_press("jump")
	await fixture.advance(5)
	Input.action_release("jump")
	check.call(opening.player.global_position.y > still.y + 0.12, "Jump works after checkpoint restoration")


func _check_forward(label: String) -> void:
	var expected := _view_forward()
	var travel := await _drive_foot([&"move_forward"], 7)
	check.call(travel.dot(expected) > 0.22, label, travel)


func _drive_foot(actions: Array[StringName], ticks: int) -> Vector3:
	var origin := opening.player.global_position
	for action in actions:
		Input.action_press(action)
	await fixture.advance(ticks)
	for action in actions:
		Input.action_release(action)
	var displacement := opening.player.global_position - origin
	displacement.y = 0
	return displacement


func _view_forward() -> Vector3:
	var forward: Vector3 = -opening.player.camera.global_basis.z
	forward.y = 0
	return forward.normalized()


func _standing_spawn_clear() -> bool:
	var collider: CollisionShape3D = opening.player.get_node("Collision")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collider.shape
	query.transform = collider.global_transform.translated(Vector3.UP * 0.04)
	query.exclude = [opening.player.get_rid()]
	return opening.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _place_target() -> void:
	encounter._place_ghost(opening.player.global_position + Vector3.FORWARD * 1.15)


func _item_key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	jungle._unhandled_key_input(event)


func _primary_click() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	opening.player._handle_gameplay_input(event, true)
