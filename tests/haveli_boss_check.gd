extends "res://tests/haveli_confrontation_check.gd"

const Boss := Exploration.Boss
var boss: Boss
var final_count := 0
var lost_count := 0


func _run() -> void:
	if not await _setup_boss():
		await _finish()
		return
	var args := OS.get_cmdline_user_args()
	if "--inspect-opening" in args:
		root.window_input.connect(_boss_keys)
		print("B11.5 opening · Walk sideways to dodge the three warnings · F9 latest Retry")
		return
	if "--inspect-obstruction" in args:
		_block_at(Vector3(-3.50, 1.40, 9.40), Vector3(0.38, 2.0, 0.38))
		root.window_input.connect(_boss_keys)
		print("B11.5 opening · Test-only obstruction blocks the chair flight")
		return
	await _opening_check()
	if "--startup-check" in args:
		await RenderingServer.frame_post_draw
		var prayer_hud: Control = boss.hud.get_node("Prayer")
		_check(root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility",
			"Rendered 1280 × 720 Compatibility startup")
		_check(prayer_hud.is_visible_in_tree() and prayer_hud.get_node("Rows/Text").text == Boss.Prayer.VERSES[1],
			"Rendered frame exposes prayer text, verse and overall progress")
		_check(not boss.mic.enabled() and boss.furniture.size() == 3 and boss.bottles.size() == 2,
			"Microphone defaults off and the arena has the approved object inventory")
		await _finish()
		return
	if Array(args).any(func(arg): return arg.begins_with("--inspect-")):
		root.window_input.connect(_boss_keys)
		await _manual(args)
		return
	await _attack_checks()
	await _prayer_and_retreat()
	await _counter_checks()
	await _supplies_check()
	await _checkpoint_checks()
	await _mic_check()
	await _finish()


func _setup_boss() -> bool:
	if not await _setup_chapter() or not await _reach_arrival(Sleep.HOME_ROUTE):
		_check(false, "Boss fixture enters the playable chapter")
		return false
	await _place_wada(Vector3(6.5, 0, 0.60), 132)
	chapter = haveli.exploration
	inquiry = chapter.investigation
	sequence = chapter.confrontation
	boss = chapter.boss
	_check(boss.stage == Boss.Stage.DORMANT and is_instance_valid(boss.branch), "Boss stays dormant before CP9 and binds the existing branch")
	await _collect_and_unlock()
	await _read_diary()
	await _inspect(&"record", Path.LAUNCH)
	await _inspect(&"clue", Vector3(8.24, 3.5, 18.28))
	await fixture.advance(260)
	if not store.has_checkpoint(Milestones.CP8):
		_check(false, "Investigation saves the real CP8")
		return false
	_check(sequence._clearance(wada.to_global(Path.LAUNCH)).clear,
		"Actual arena scene shapes preserve the full accepted cinematic sweep")
	Engine.set_meta(Cinematic.SESSION_VIEWED, true)
	store.retry(Milestones.CP8)
	await fixture.advance(12)
	_send_enter(true)
	await fixture.advance(55)
	_send_enter(false)
	_check(store.has_checkpoint(Milestones.CP9) and sequence.boss_ready and boss.prayer.completed == 1,
		"Successful production CP9 handoff starts from chaupai 2")
	return store.has_checkpoint(Milestones.CP9)


func _opening_check() -> void:
	var order: Array[int] = []
	var warnings: Array[float] = []
	var flights: Array[float] = []
	var dialogue := false
	var seen_lift := false
	var rendered_cue := false
	var previous := Boss.Stage.DORMANT
	for index in 1190:
		if boss.opening_done:
			break
		if boss.stage == Boss.Stage.LIFT and boss.airborne.size() == 3:
			seen_lift = true
		if boss.stage != previous:
			if boss.stage == Boss.Stage.WARNING:
				order.append(boss.opening_index)
				warnings.append(boss.duration)
				rendered_cue = rendered_cue or (boss.marker.is_visible_in_tree()
					and boss.hud.get_node("Cue").is_visible_in_tree())
			if boss.stage == Boss.Stage.FLIGHT:
				flights.append(boss.duration)
		if boss.stage == Boss.Stage.SPEECH and safe.subtitle.text == Boss.OPENING_LINE:
			dialogue = is_equal_approx(boss.duration, 4.0)
		previous = boss.stage
		await fixture.advance(1)
	print("B11.5 opening seconds=", boss.opening_seconds, " order=", order, " warnings=", warnings, " flights=", flights)
	_check(seen_lift and order == [0, 1, 2], "Opening lifts all three simultaneously and warns in order")
	_check(warnings == [2.0, 2.5, 2.0] and flights == [0.95, 1.20, 1.05], "Opening uses exact warnings and committed flights")
	_check(dialogue and boss.opening_done and absf(boss.opening_seconds - 17.7) < 0.025, "Opening displays the approved 4 s line in the 17.7 s budget")
	_check(rendered_cue, "Floor lane geometry and attack HUD are visible during the warning")
	_check(escape.player.is_physics_processing() and not escape.player.encounter_motion_locked,
		"Opening preserves movement and camera controls")
	await fixture.advance(16)


func _attack_checks() -> void:
	var hp: float = safe.state.meter_value(&"health")
	# An obstruction inserted along the first flight after CP9 blocks that throw harmlessly.
	store.retry(Milestones.CP9)
	await fixture.advance(5)
	var block := _block_at(Vector3(-3.50, 1.40, 9.40), Vector3(0.38, 2.0, 0.38))
	await fixture.advance(115)
	_check(boss.opening_index >= 1 and is_instance_valid(boss.furniture[0])
		and safe.state.meter_value(&"health") == hp, "Obstructed opening cancels the chair and preserves it without damage")
	block.queue_free()
	await _complete_opening()
	_check(boss.opening_done and boss.airborne.is_empty() and boss.furniture.all(func(body): return body.collision_layer == 1),
		"Canceled furniture settles and restores collision while the opening continues")
	_check(boss.furniture[1].get_script() == null, "Heavy table cannot dispatch player pickup")
	boss.phase = 1
	for item in [&"taaviz", &"water", &"vibhuti"]:
		var count: int = safe.state.quantity(item)
		if count > 0:
			safe.state.consume_item(item, count)
	_set_health(1.0)
	for spec in [
		[Boss.Attack.STRIKE, Vector3(-1.0, 0, 9.4), Vector3(-1.0, 0, 11.4), 1.5],
		[Boss.Attack.SCREAM, Vector3(0, 0, 8.15), Vector3(0, 0, 5.97), 2.0],
		[Boss.Attack.PULL, Vector3(0, 0, 11.45), Vector3(0, 0, 13.4), 2.5],
	]:
		_idle()
		await _place_wada(spec[1])
		safe.state.change_meter(&"stamina", -100.0)
		var kind: Boss.Attack = spec[0]
		var plan := boss._candidate(kind)
		_check(not plan.is_empty(), "Live attack %d selects a walk-escapable warning" % kind)
		if plan.is_empty():
			continue
		boss._warn(kind, plan, spec[3])
		if kind == Boss.Attack.PULL:
			await fixture.advance(152)
		await _walk_inputs(spec[2], 117 if kind == Boss.Attack.PULL else 87)
		await fixture.advance(42)
		_check(safe.state.meter_value(&"health") == 1.0 and boss.stage != Boss.Stage.DEFEAT
			and escape.player.haveli_pull_velocity.is_zero_approx(), "1 HP walk dodges attack %d and clears player force" % kind)
	_idle()
	await _place_wada(Vector3(-3.5, 0, 9.75))
	safe.state.change_meter(&"stamina", -100.0)
	var furniture := boss._candidate(Boss.Attack.FURNITURE)
	if furniture.is_empty():
		for index in boss.furniture.size():
			var body := boss.furniture[index]
			var start := body.global_transform
			var lift := start
			lift.origin.y = wada.global_position.y + Boss.OPENING[index][0].y
			var landing := start
			landing.origin = escape.player.global_position
			landing.origin.y = wada.global_position.y + boss._half_extent(body, start.basis, Vector3.UP) + 0.025
			var info := boss._flight_info(body, lift, landing, 10.0, 1.0)
			print("Prop candidate ", body.name, " local=", wada.to_local(start.origin), " velocity=", body.linear_velocity,
				" settled=", boss._settled(body), " range=", boss._distance(start.origin, landing.origin),
				" lift=", boss._lift_path(body, start, lift), " flight=", boss._flight_clear(info), " escape=", boss._furniture_escape(info))
	_check(not furniture.is_empty(), "Furniture attack finds a settled prop, recovers it from its actual position and admits a dodge")
	if not furniture.is_empty():
		boss._suspend(furniture.body)
		boss._warn(Boss.Attack.FURNITURE, furniture, 2.0)
		var target: Transform3D = furniture.end
		var side: Vector3 = furniture.normal
		var direction: Vector3 = wada.global_basis.inverse() * side
		var from := Vector3(-3.5, 0, 9.75)
		await _walk_inputs(from + direction * (1.4 if direction.x > 0 else -1.4), 62)
		_check(boss.attack_data.get("end") == target, "Furniture retains its committed target while Rutvik dodges")
		await fixture.advance(120 - roundi(boss.duration * 60.0 - boss.left * 60.0) + 2)
		_check(boss.stage == Boss.Stage.FLIGHT, "The recurring furniture warning launches the existing prop")
		await fixture.advance(165)
		_check(safe.state.meter_value(&"health") == 1.0, "Furniture flight can be escaped with ordinary walking at 1 HP")
	_idle()
	await _place_wada(Vector3(0, 0, 11.10))
	var pull := boss._candidate(Boss.Attack.PULL)
	if not pull.is_empty():
		boss._warn(Boss.Attack.PULL, pull, 2.5)
		await fixture.advance(153)
		var outward: Vector3 = (escape.player.global_position - pull.origin).slide(Vector3.UP).normalized()
		var local := wada.to_local(escape.player.global_position + outward * 0.90)
		var stone := _block_at(Vector3(local.x, 0.70, local.z), Vector3(0.6, 1.3, 0.6))
		await fixture.advance(4)
		_check(boss.attack == Boss.Attack.NONE and escape.player.haveli_pull_velocity.is_zero_approx()
			and safe.state.meter_value(&"health") == 1.0, "An obstruction during active pull cancels force and damage")
		stone.queue_free()
		await fixture.advance(3)
	else:
		_check(false, "Pull obstruction fixture acquires a pull origin")
	_set_health(55.0)
	_idle()
	await _place_wada(Vector3(0, 0, 11.6))
	var failed_pull := boss._candidate(Boss.Attack.PULL)
	if not failed_pull.is_empty():
		boss._warn(Boss.Attack.PULL, failed_pull, 2.5)
		await fixture.advance(268)
	if safe.state.meter_value(&"health") != 45.0:
		print("Failed pull fixture health=", safe.state.meter_value(&"health"), " stage=", boss.stage,
			" final=", wada.to_local(escape.player.global_position), " candidate=", failed_pull)
	_check(not failed_pull.is_empty() and safe.state.meter_value(&"health") == 45.0
		and escape.player.haveli_pull_velocity.is_zero_approx(), "A failed pull deals exactly 10 HP once and releases movement")
	await _late_projectile_obstruction()


func _late_projectile_obstruction() -> void:
	_idle()
	await _place_wada(Vector3(-3.50, 0, 8.0))
	var body := boss.furniture[0]
	var from := body.global_transform
	var desired := Transform3D(wada.global_basis, wada.to_global(Vector3(-3.50, 1.85, 10.40)))
	if not boss._lift_path(body, from, desired):
		_check(false, "Late-flight check can prepare the existing chair")
		return
	var plan := boss._flight_info(body, desired,
		Transform3D(wada.global_basis, wada.to_global(Vector3(-3.50, 0.575, 5.65))), 10.0, 0.95)
	boss._suspend(body)
	body.global_transform = desired
	boss._warn(Boss.Attack.FURNITURE, plan, 2.0)
	var health: float = safe.state.meter_value(&"health")
	await fixture.advance(122)
	var flying := boss.stage == Boss.Stage.FLIGHT
	var obstruction := _block_at(Vector3(-3.50, 1.0, 9.15), Vector3(0.45, 1.90, 0.42))
	await fixture.advance(60)
	_check(flying and boss.stage != Boss.Stage.FLIGHT and safe.state.meter_value(&"health") == health,
		"A solid obstruction inserted after launch prevents a furniture hit behind it")
	obstruction.queue_free()
	await fixture.advance(60)


func _prayer_and_retreat() -> void:
	_idle()
	await _place_wada(Vector3(0, 0, 8.9))
	await fixture.advance(4)
	Input.action_press(Boss.Prayer.ACTION)
	await fixture.advance(40)
	Input.action_release(Boss.Prayer.ACTION)
	var offset := boss.prayer.elapsed
	await fixture.advance(12)
	_check(offset >= 0.60 and is_equal_approx(boss.prayer.elapsed, offset), "Holding R advances one clock and release pauses immediately")
	boss.mic.audible = true
	Input.action_press(Boss.Prayer.ACTION)
	await fixture.advance(30)
	Input.action_release(Boss.Prayer.ACTION)
	boss.mic.audible = false
	_check(absf(boss.prayer.elapsed - offset - 0.50) < 0.025, "R and sound share a single progression clock")
	var saved_offset := boss.prayer.elapsed
	await _place_wada(Vector3(-6.5, 0, 8.1))
	_check(boss.outside and is_equal_approx(boss.prayer.elapsed, saved_offset)
		and boss.attack == Boss.Attack.NONE and not boss.marker.visible, "Retreat preserves prayer and clears attack ownership")
	await _place_wada(Vector3(0, 0, 8.15))
	_check(not boss.outside and boss.resume_grace > 1.75 and boss.opening_done, "Return preserves opening completion and starts two seconds of grace")
	boss.resume_grace = 0.0
	boss.phase = 1
	var scream := boss._candidate(Boss.Attack.SCREAM)
	if not scream.is_empty():
		var health: float = safe.state.meter_value(&"health")
		var fear: float = safe.state.meter_value(&"fear")
		boss._warn(Boss.Attack.SCREAM, scream, 2.0)
		await fixture.advance(120)
		_check(safe.state.meter_value(&"health") == health and safe.state.meter_value(&"fear") >= minf(100.0, fear + 15.0)
			and is_equal_approx(boss.prayer.elapsed, saved_offset) and boss.prayer.interruption > 0.70,
			"Scream applies fear and pauses the current verse without HP damage or loss of its offset")
	else:
		_check(false, "Scream fixture acquires clear center ring")
	_idle()
	await _place_wada(Vector3(0, 0, 9.4))
	boss.prayer.elapsed = 3.0
	safe.state.grant_damage_grace(1.0)
	boss._damage(10.0)
	_check(is_equal_approx(boss.prayer.elapsed, 3.0), "Immunity-blocked hit preserves verse offset")
	await fixture.advance(63)
	boss._damage(10.0)
	_check(boss.prayer.elapsed == 0.0 and boss.prayer.completed == 1, "HP loss restarts only the incomplete verse")


func _counter_checks() -> void:
	_idle()
	await _place_wada(Vector3(0, 0, 10.0))
	boss._place_actor(wada.to_global(Vector3(0, 0, 11.24)))
	await fixture.advance(3)
	camera.look_at(boss.actor_target.global_position + Vector3.UP * 1.1)
	boss._set_stage(Boss.Stage.RECOVERY, 2.55)
	boss.physical_used = false
	var prayer_before := boss.prayer.elapsed
	_check(boss._aim(1.40) and boss._primary(&"punch") and boss.stagger_left == 1.0
		and not boss._physical_counter(1.0) and boss.prayer.elapsed == prayer_before,
		"Punch uses a 1.40 m LOS hit, one stagger per window and no prayer progress")
	_idle()
	var stock: int = safe.state.quantity(State.VIBHUTI)
	if stock:
		safe.state.consume_item(State.VIBHUTI, stock)
	safe.state.grant_item(State.VIBHUTI, 3, &"boss_fixture_vibhuti")
	boss.vibhuti_cooldown = 0.0
	boss.queue_item(KEY_B)
	await fixture.advance(1)
	_check(boss.vibhuti_left >= 2.98 and boss.vibhuti_cooldown >= 11.98 and safe.state.quantity(State.VIBHUTI) == 2,
		"Successful aimed boss vibhuti consumes one item and scopes the 3 s stun to this boss")
	var original := boss.vibhuti_left
	boss._physical_counter(2.0)
	boss.queue_item(KEY_B)
	await fixture.advance(2)
	_check(boss.vibhuti_left < original and safe.state.quantity(State.VIBHUTI) == 1,
		"Physical counter and extra vibhuti cannot extend the existing stun")
	boss.vibhuti_left = 0.0
	boss.stagger_left = 0.0
	boss._player_released(boss.furniture[0], Vector3.FORWARD)
	_check(boss.releases.is_empty(), "A chair released below 2 m/s receives no counter token")
	for prop in [boss.furniture[0], boss.furniture[2], boss.branch]:
		await _physical_throw(prop)
	_idle()


func _physical_throw(prop: RigidBody3D) -> void:
	await _place_wada(Vector3(0, 0, 9.3))
	var end := wada.to_global(Vector3(0, 0, 11.30))
	boss._place_actor(end)
	var start := wada.to_global(Vector3(0, 1.28, 10.1))
	var old := prop.global_transform
	prop.global_transform = Transform3D(wada.global_basis, start)
	prop.freeze = false
	prop.sleeping = false
	var direction := (end - start).slide(Vector3.UP).normalized()
	prop.linear_velocity = direction * 8.0
	boss._set_stage(Boss.Stage.RECOVERY, 2.55)
	boss.physical_used = false
	boss._player_released(prop, direction * 8.0)
	await fixture.advance(12)
	_check(boss.physical_used and boss.stagger_left > (0.75 if prop == boss.branch else 1.75)
		and not boss.releases.has(prop), "%s counter requires a release token and real swept contact" % prop.name)
	prop.global_transform = old
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO
	prop.sleeping = true
	boss.stagger_left = 0.0
	await fixture.advance(3)


func _supplies_check() -> void:
	_idle()
	var stock: int = safe.state.quantity(State.WATER)
	if stock > 0:
		safe.state.consume_item(State.WATER, stock)
	safe.state.grant_item(State.WATER, 4, &"boss_water_full_fixture")
	await _use_bottle(0)
	_check(not boss.bottle_taken[0] and boss.bottles[0].visible, "Water at capacity remains available at its original position")
	safe.state.consume_item(State.WATER, 2)
	await _use_bottle(0)
	await _use_bottle(1)
	_check(boss.bottle_taken == [true, true] and safe.state.quantity(State.WATER) == 4
		and boss.bottles.all(func(item): return not item.visible), "Both water bottles collect once through existing interaction and capacity rules")


func _use_bottle(index: int) -> void:
	_idle()
	var bottle: Area3D = boss.bottles[index]
	await _place_wada(Vector3(4.35, 0, 10.75 + 0.50 * index))
	camera.look_at(bottle.global_position)
	if safe.interaction._target(-1.0, true) == bottle:
		await _press_interact()
	else:
		print("Water ", index, " target=", safe.interaction._target(-1.0, true), " layer=", bottle.collision_layer)


func _checkpoint_checks() -> void:
	_idle()
	await _place_wada(Vector3(-1.4, 0, 9.8))
	boss.prayer.restore(11)
	boss.prayer.elapsed = 6.98
	var before: float = safe.state.meter_value(&"health")
	var furniture := boss.furniture[0]
	boss._suspend(furniture)
	Input.action_press(Boss.Prayer.ACTION)
	await fixture.advance(4)
	_check(not store.has_checkpoint(Milestones.CP10) and boss.pending_save == Milestones.CP10
		and boss.prayer.elapsed == 0.0 and not escape.player.encounter_motion_locked,
		"CP10 waits at a completed verse while furniture is unsafe without freezing controls")
	boss._queue_settle(furniture)
	await fixture.advance(12)
	Input.action_release(Boss.Prayer.ACTION)
	_check(store.has_checkpoint(Milestones.CP10) and boss.phase == 1 and boss.prayer.completed == 12
		and safe.state.meter_value(&"health") == before and boss.prayer.elapsed <= 0.20,
		"CP10 saves chaupai 12 and current health with no automatic recovery")
	_idle()
	safe.interaction.pick_up(boss.furniture[2])
	boss.prayer.restore(23)
	boss.prayer.elapsed = 6.98
	Input.action_press(Boss.Prayer.ACTION)
	await fixture.advance(12)
	Input.action_release(Boss.Prayer.ACTION)
	_check(store.has_checkpoint(Milestones.CP11) and boss.phase == 2 and boss.prayer.completed == 24,
		"CP11 saves chaupai 24 in phase three")
	var saved_run: Dictionary = store._checkpoints.get(Milestones.CP11, {}).get("run", {})
	var saved_arena := boss.capture()
	var lost = fixture.room.get_node("TempleLostEnding")
	boss.fatal_defeat.connect(func(): lost_count += 1)
	_set_health(1.0)
	boss._damage(10.0)
	await fixture.advance(3)
	_check(boss.stage == Boss.Stage.DEFEAT and lost.phase == lost.Phase.PLAYING
		and not boss.hud.has_node("Defeat")
		and escape.player.haveli_pull_velocity.is_zero_approx(), "Boss fatal defeat automatically owns the LOST cinematic")
	boss.handle_defeat()
	boss.handle_defeat()
	_check(lost_count == 1 and lost.phase == lost.Phase.PLAYING,
		"Duplicate fatal callbacks cannot reopen the cinematic or auto-Retry")
	await fixture.advance(2292)
	var retry: Button = lost.layers.get_node("Card/Rows/Retry")
	retry.pressed.emit()
	_check(not saved_run.is_empty() and safe.state.snapshot() == saved_run
		and safe.interaction.carried_prop == boss.furniture[2]
		and boss.furniture[0].global_transform.is_equal_approx(saved_arena.poses[0]),
		"Retry restores the exact saved meters, inventory, karma, immunity, held bench and settled furniture")
	await fixture.advance(5)
	_check(boss.opening_done and boss.prayer.completed == 24 and boss.phase == 2 and boss.bottle_taken == [true, true]
		and safe.state.meter_value(&"health") == before, "CP11 Retry restores the saved prayer, phase, water and health")
	store.retry(Milestones.CP10)
	await fixture.advance(4)
	_check(not store.has_checkpoint(Milestones.CP11) and boss.opening_done and boss.prayer.completed == 12 and boss.phase == 1,
		"Restoring CP10 invalidates CP11 and keeps completed opening")
	_idle()
	boss.prayer.restore(35)
	boss.prayer.elapsed = 6.98
	boss.final_confrontation_pending.connect(func(_payload): final_count += 1)
	Input.action_press(Boss.Prayer.ACTION)
	await fixture.advance(20)
	Input.action_release(Boss.Prayer.ACTION)
	_check(boss.stage == Boss.Stage.HANDOFF and final_count == 1 and boss.final_payload.completed_chaupais == 36
		and boss.final_payload.next_chaupai_index == 36 and boss.final_payload.verse_time == 0.0
		and boss.final_payload.completed_dohas == 2 and not boss.final_payload.attack_active
		and not escape.player.encounter_motion_locked, "90% handoff is one-shot and retains controls without final combat")
	store.retry(Milestones.CP9)
	await fixture.advance(8)
	_check(not boss.opening_done and boss.prayer.completed == 1 and boss.bottle_taken == [false, false]
		and not sequence.playing() and boss.stage == Boss.Stage.LIFT and not store.has_checkpoint(Milestones.CP10),
		"CP9 Retry restores the opening without replaying B11.4 and clears later snapshots")
	store.retry(Milestones.CP8)
	await fixture.advance(4)
	_check(not store.has_checkpoint(Milestones.CP9) and boss.stage == Boss.Stage.DORMANT
		and escape.player.haveli_pull_velocity.is_zero_approx() and boss.releases.is_empty() and not boss.mic.enabled(),
		"CP8 Retry ends the boss, invalidates CP9 and clears temporary effects")
	store.retry(Milestones.CP7)
	await fixture.advance(4)
	_check(not store.has_checkpoint(Milestones.CP8) and not store.has_checkpoint(Milestones.CP9),
		"CP7 Retry invalidates all later Haveli checkpoints")


func _mic_check() -> void:
	var microphone := Boss.Microphone.new()
	root.add_child(microphone)
	microphone.noise_floor = -48.0
	for index in 5:
		microphone.feed_level(-35.0, 0.02)
	_check(not microphone.latched, "Microphone requires 120 ms above the noise-adjusted threshold")
	microphone.feed_level(-35.0, 0.02)
	_check(microphone.latched and microphone.audible, "Microphone gate opens after threshold debounce")
	microphone.feed_level(-40.0, 0.02)
	_check(microphone.audible, "Microphone uses 4 dB release hysteresis")
	microphone.feed_level(-48.0, 0.28)
	_check(microphone.latched and not microphone.audible, "Below-threshold grace freezes verse samples while retaining stable UI")
	microphone.feed_level(-48.0, 0.02)
	_check(not microphone.latched and not microphone.audible, "Microphone closes after 300 ms below threshold")
	microphone.feed_level(-25.0, 0.30, true)
	_check(not microphone.latched and not microphone.start() and not microphone.enabled()
		and "Hold R" in microphone.status, "Game cue suppression works and no-device headless mode falls back to R")
	microphone.queue_free()


func _manual(args: PackedStringArray) -> void:
	_idle()
	await _place_wada(Vector3(0, 0, 9.40))
	if "--inspect-combat" in args:
		boss.phase = 1
		boss.left = 0.2
	elif "--inspect-counters" in args:
		await _place_wada(Vector3(0.0, 0, 8.15))
		boss.phase = 1
		boss.left = 1.0
		safe.state.grant_item(State.VIBHUTI, 3 - safe.state.quantity(State.VIBHUTI), &"boss_manual_counter_fixture")
	elif "--inspect-supplies" in args:
		await _place_wada(Vector3(4.35, 0, 10.75))
		camera.look_at(boss.bottles[0].global_position)
	elif "--inspect-checkpoints" in args:
		boss.prayer.restore(11)
		boss.prayer.elapsed = 5.5
	elif "--inspect-cp11" in args:
		boss.phase = 1
		boss.prayer.restore(23)
		boss.prayer.elapsed = 5.5
	elif "--inspect-defeat" in args:
		_set_health(1.0)
		boss._damage(10.0)
	elif "--inspect-handoff" in args:
		boss.prayer.restore(35)
		boss.prayer.elapsed = 5.5
	print("B11.5 inspection · R prayer · E water or settled furniture · Esc microphone · F9 latest Retry · F10 CP8 · F11 CP7")


func _boss_keys(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F9: safe.jungle.retry_jungle()
		KEY_F10: store.retry(Milestones.CP8)
		KEY_F11: store.retry(Milestones.CP7)


func _idle() -> void:
	boss._cancel_attack()
	boss._set_stage(Boss.Stage.IDLE, 200.0)
	boss.resume_grace = 0.0
	boss.outside = false


func _complete_opening() -> void:
	for index in 1150:
		if boss.opening_done and boss.airborne.is_empty():
			break
		await fixture.advance(1)


func _walk_inputs(to: Vector3, maximum: int) -> void:
	var start := escape.player.global_position
	var destination := wada.to_global(to)
	escape.player.look_at(Vector3(destination.x, start.y, destination.z))
	camera.rotation = Vector3.ZERO
	Input.action_press("move_forward")
	for index in maximum:
		if (escape.player.global_position - start).slide(Vector3.UP).length() >= (destination - start).slide(Vector3.UP).length() - 0.05:
			break
		await fixture.advance(1)
	Input.action_release("move_forward")


func _block_at(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.position = at
	body.add_child(collider)
	wada.add_child(body)
	return body


func _set_health(health: float) -> void:
	safe.state.change_meter(&"health", health - safe.state.meter_value(&"health"))


func _finish() -> void:
	if is_instance_valid(boss):
		boss.restore({})
	if is_instance_valid(sequence):
		sequence.cancel()
	await fixture.cleanup()
	print("B11.5: %d passed, %d failed" % [passes, failures])
	print("PROMPT65_BOSS_COMPLETED")
	quit(1 if failures else 0)
