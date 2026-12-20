extends "res://tests/haveli_boss_check.gd"

const Final := Exploration.Final
const Target := Final.Stage
const FINAL_CHECKPOINT := Final.CP.CP12
const TICK := 1.0 / 60.0

var final_stage: Final
var cues: Array[Dictionary] = []
var victories: Array[Dictionary] = []
var victory_controls: Array[bool] = []
var inspection_obstacles: Array[StaticBody3D] = []


func _run() -> void:
	if not await _setup_boss():
		await _finish()
		return
	final_stage = chapter.final_confrontation
	final_stage.presentation_beat.connect(_capture_beat)
	final_stage.final_confrontation_complete.connect(_capture_victory)
	var args := OS.get_cmdline_user_args()
	if "--inspect-full" in args:
		_install_inspection()
		return
	await _complete_opening()
	await fixture.advance(18)
	if "--startup-check" in args:
		await _start_handoff()
		await _rendered_check()
		await _finish()
		return
	if Array(args).any(func(argument: String): return argument.begins_with("--inspect-")):
		await _manual(args)
		return
	await _cp12_and_mother()
	if store.has_checkpoint(FINAL_CHECKPOINT):
		await _prayer_and_retry()
		await _grab_and_defeat()
		await _exit_and_rewind()
		await _retry_matrix_and_clean_timing()
	await _finish()


func _capture_beat(phase_name: StringName, index: int) -> void:
	cues.append({
		"phase": phase_name, "index": index, "t": final_stage.stage_time,
		"text": safe.subtitle.text, "actor": final_stage._audio_actor.playing,
		"rutvik": final_stage._audio_player.playing,
	})


func _capture_victory(payload: Dictionary) -> void:
	victories.append(payload)
	var rutvik := final_stage.player
	victory_controls.append(not final_stage.controls_are_locked()
		and rutvik.is_physics_processing() and rutvik.is_processing_unhandled_input()
		and rutvik.camera.current and rutvik.encounter_look != final_stage._hold_look
		and final_stage.interaction.is_physics_processing() and safe.state.is_physics_processing())


func _start_handoff(jump := false, local := Vector3(-2.15, 0, 11.80)) -> void:
	_idle()
	await _place_wada(local, 8)
	_aim_mother()
	boss.prayer.restore(35)
	boss.prayer.elapsed = 6.99
	if jump:
		Input.action_press("jump")
		await fixture.advance(6)
		Input.action_release("jump")
	Input.action_press(Boss.Prayer.ACTION)
	await fixture.advance(2)
	Input.action_release(Boss.Prayer.ACTION)


func _aim_mother() -> void:
	var aim := boss.actor.global_position + Vector3.UP * 1.45
	camera.look_at(aim)


func _cp12_and_mother() -> void:
	_set_health(1.0)
	safe.state.change_meter(&"stamina", -100.0)
	# Give the inherited store a CP11 witness for the explicit rewind check.
	boss.prayer.restore(24)
	boss.phase = 2
	_check(store.activate(Milestones.CP11), "Fixture saves a real earlier CP11 for rewind")
	await _start_handoff(true)
	_check(boss.stage == Boss.Stage.HANDOFF and final_stage.stage == Target.AWAIT_SAFE_CP12
		and not escape.player.is_on_floor() and not store.has_checkpoint(FINAL_CHECKPOINT),
		"Real chaupai-36 handoff cannot save CP12 in the air")
	var chair := boss.furniture[0]
	boss._suspend(chair)
	chair.global_position += Vector3.UP * 0.16
	await fixture.advance(75)
	_check(escape.player.is_on_floor() and not store.has_checkpoint(FINAL_CHECKPOINT)
		and escape.player.is_physics_processing(), "Unsettled airborne furniture delays CP12 with controls available")
	var frame_block := _block_at(wada.to_local(camera.global_position), Vector3(0.10, 0.10, 0.10))
	escape.player.set_physics_process(false)
	await fixture.advance(2)
	_check(not final_stage._eye_route(camera.global_position, camera.global_position)
		and not store.has_checkpoint(FINAL_CHECKPOINT), "Actual camera overlap is unsafe and cannot create CP12")
	frame_block.queue_free()
	await fixture.advance(3)
	escape.player.set_physics_process(true)
	boss._queue_settle(chair)
	# Hold crouch through checkpoint creation and carry an existing branch.
	Input.action_press(escape.player.CROUCH)
	safe.interaction.pick_up(boss.branch)
	await fixture.advance(12)
	_aim_mother()
	await fixture.advance(4)
	if not store.has_checkpoint(FINAL_CHECKPOINT):
		await _until_checkpoint()
	Input.action_release(escape.player.CROUCH)
	_check(store.has_checkpoint(FINAL_CHECKPOINT), "Safe in-Hall ground creates one CP12")
	if not store.has_checkpoint(FINAL_CHECKPOINT):
		print("CP12 gates grounded=", escape.player.is_on_floor(), " stand=", final_stage._standing_here(),
			" held=", is_instance_valid(safe.interaction.carried_prop), " held-fit=", final_stage._held_fit(),
			" airborne=", boss.airborne.size(), " stage=", final_stage.stage)
		return
	var saved: Dictionary = store._checkpoints[FINAL_CHECKPOINT]
	var saved_world: Dictionary = saved.world.haveli_arrival
	_check(saved.run.meters.health == 1.0 and saved_world.crouched
		and not saved_world.held.is_empty() and saved_world.boss.completed == 36
		and saved_world.boss.handoff and saved_world.final_entry.verse_fraction == 0.0,
		"CP12 captures 1 HP, crouch, carried branch and silent chaupai-36 state without healing")
	_check(not store.activate(FINAL_CHECKPOINT), "CP12 activates exactly once")
	_set_health(29.0)
	_check(store.retry(FINAL_CHECKPOINT) and safe.state.snapshot() == saved.run
		and escape.player.crouched and safe.interaction.carried_prop == boss.branch and boss.stage == Boss.Stage.HANDOFF,
		"CP12 synchronously restores the exact run snapshot, old stance and held object with attacks stopped")
	cues.clear()
	Input.action_release(escape.player.CROUCH)
	await _prepare_mother()
	if not await _wait_stage(Target.MOTHER_ILLUSION, 180):
		_check(false, "Mother illusion finds a valid fixed-eye framing")
		return
	var feet := escape.player.global_position
	var eye_at := camera.global_position
	var yaw := escape.player.rotation.y
	var starting_fixed := final_stage.fixed_seconds
	var before := boss.prayer.completed
	# A synthetic loud mic gate must never tick a verse while dialogue owns presentation.
	boss.mic.feed_level(-16.0, 0.18)
	Input.action_press(Boss.Prayer.ACTION)
	await _step_until(Target.MOBILE_PRAYER, 660)
	Input.action_release(Boss.Prayer.ACTION)
	var mother_cues := cues.filter(func(cue): return cue.phase == &"mother")
	_check(mother_cues.map(func(cue): return cue.index) == [0, 1, 2, 3, 4]
		and _beats_match(mother_cues, Final.MOTHER_BEATS)
		and mother_cues[1].text == Final.MOTHER_LINE and mother_cues[2].text == Final.RUTVIK_LINE,
		"Mother illusion has five exact ordered beats and the two approved lines")
	_check(escape.player.global_position.distance_to(feet) <= 0.015 and camera.global_position.distance_to(eye_at) <= 0.015
		and absf(wrapf(escape.player.rotation.y - yaw, -PI, PI)) <= deg_to_rad(60.1)
		and absf(final_stage.fixed_seconds - starting_fixed - 10.80) <= 2.0 * TICK,
		"Mother uses a safe fixed camera origin and measures 10.80 seconds")
	_check(boss.prayer.completed == before and boss.prayer.elapsed <= TICK and not boss.mic.audible
		and escape.player.is_physics_processing(), "Mother audio and held R do not advance prayer during the cinematic")
	print("B11.6 CP12 meter snapshot ", saved.run.meters, " grounded=", escape.player.is_on_floor())


func _until_checkpoint() -> void:
	for _index in 175:
		if store.has_checkpoint(FINAL_CHECKPOINT):
			return
		await fixture.advance(1)


func _prepare_mother() -> void:
	if final_stage.stage == Target.AWAIT_MOTHER_FRAMING:
		if is_instance_valid(safe.interaction.carried_prop):
			safe.interaction._update_carry_pose()
			safe.interaction._release_prop(Vector3.ZERO)
		_aim_mother()


func _prayer_and_retry() -> void:
	if final_stage.stage != Target.MOBILE_PRAYER:
		return
	_check(store.retry(FINAL_CHECKPOINT), "Retry during mobile prayer restores the pre-illusion CP12")
	await _prepare_mother()
	if not await _wait_stage(Target.MOTHER_ILLUSION, 180):
		_check(false, "Restored CP12 can stage the mother illusion")
		return
	await fixture.advance(75)
	_check(final_stage.controls_are_locked() and not safe.subtitle.text.is_empty(), "Mother locks scoped controls and displays the first line")
	_check(store.retry(FINAL_CHECKPOINT) and not final_stage.controls_are_locked()
		and escape.player.is_physics_processing() and safe.subtitle.text.is_empty(), "Retry during the mother line clears its subtitle and controls")
	await _prepare_mother()
	if not await _wait_stage(Target.MOBILE_PRAYER, 850):
		_check(false, "Mobile prayer resumes after an interrupted mother illusion")
		return
	var health_before_debug: float = safe.state.meter_value(&"health")
	await _press(KEY_K)
	_check(safe.jungle.final_debug_blocked and safe.state.meter_value(&"health") == health_before_debug,
		"Existing debug K damage is blocked during mobile final prayer")
	await _place_wada(Vector3(-2.15, 0, 11.80))
	var positions := boss.furniture.map(func(body: RigidBody3D): return body.global_transform)
	var health: float = safe.state.meter_value(&"health")
	var fear: float = safe.state.meter_value(&"fear")
	final_stage._audio_actor.stop()
	final_stage._last_scream_verse = -1
	boss.mic._capture = AudioEffectCapture.new()
	final_stage._resistance_effects()
	_check(final_stage.view.get_node("FaceEffects").visible and not final_stage._audio_actor.playing,
		"Mic-enabled resistance stays visible and omits the audible scream")
	boss.mic._capture = null
	final_stage._last_scream_verse = -1
	final_stage._resistance_effects()
	_check(final_stage._audio_actor.playing, "Keyboard-only resistance plays the local scream cue")
	Input.action_press(Boss.Prayer.ACTION)
	await fixture.advance(60)
	Input.action_release(Boss.Prayer.ACTION)
	var first := boss.prayer.elapsed
	await fixture.advance(72)
	_check(absf(first - 1.0) <= TICK and is_equal_approx(first, boss.prayer.elapsed),
		"R releases immediately and preserves the fractional mobile verse")
	boss.mic.feed_level(-19.0, 0.14)
	await fixture.advance(60)
	var second := boss.prayer.elapsed
	Input.action_press(Boss.Prayer.ACTION)
	await fixture.advance(60)
	Input.action_release(Boss.Prayer.ACTION)
	boss.mic.feed_level(-80.0, 0.35)
	_check(absf(second - first - 1.0) < TICK and absf(boss.prayer.elapsed - second - 1.0) < TICK,
		"Synthetic microphone matches keyboard time and simultaneous inputs do not double progression")
	var before_retreat := boss.prayer.elapsed
	await _place_wada(Vector3(-6.55, 0, 8.15))
	Input.action_press(Boss.Prayer.ACTION)
	await fixture.advance(35)
	Input.action_release(Boss.Prayer.ACTION)
	_check(final_stage._outside and is_equal_approx(boss.prayer.elapsed, before_retreat)
		and final_stage._lamp_energy.is_empty() and final_stage._mesh_origins.is_empty(),
		"Voluntary retreat pauses prayer and clears soft lights, mesh vibration and audio")
	await _place_wada(Vector3(-2.15, 0, 11.80))
	_check(not final_stage._outside and final_stage._can_use_prayer_settings()
		and not boss.mic.enabled(), "Return resumes eligibility with microphone capture off")
	_check(safe.state.meter_value(&"health") == health and safe.state.meter_value(&"fear") == fear
		and escape.player.haveli_pull_velocity.is_zero_approx()
		and positions == boss.furniture.map(func(body: RigidBody3D): return body.global_transform),
		"Resistance effects cause no HP, fear, force or physical furniture changes")
	_check(boss.prayer.interruption == 0.0, "Final resistance never interrupts the prayer clock")
	var counts: Array[float] = []
	var previous := boss.prayer.completed
	Input.action_press(Boss.Prayer.ACTION)
	for _index in 1285:
		await fixture.advance(1)
		if boss.prayer.completed != previous:
			counts.append(final_stage.active_prayer_seconds())
			previous = boss.prayer.completed
		if final_stage.stage == Target.AWAIT_GRAB:
			break
	Input.action_release(Boss.Prayer.ACTION)
	_check(counts.size() == 3 and absf(counts[0] - 7.0) < TICK and absf(counts[1] - 14.0) < TICK
		and counts[2] == 21.0 and final_stage.stage == Target.AWAIT_GRAB,
		"Chaupais 37–39 total 21 seconds with 7 seconds at each boundary")


func _grab_and_defeat() -> void:
	if final_stage.stage != Target.AWAIT_GRAB:
		return
	await fixture.advance(20)
	var center := wada.to_global(Final.WEAK_ANCHORS[0])
	_check(final_stage.weak_anchor.is_equal_approx(center) and not final_stage.controls_are_locked(),
		"Ordinary Hall uses the checked center while awaiting an explicit E")
	await _place_wada(Vector3(-6.55, 0, 8.15))
	_check(final_stage._outside and final_stage.stage == Target.AWAIT_GRAB and boss.prayer.completed == 39,
		"Leaving before E preserves the weak-state readiness and chaupai count")
	await _place_wada(Vector3(-2.15, 0, 11.80))
	# Put the actual movable props in the two blocked preflight anchors.
	var chair_pose := boss.furniture[0].global_transform
	var bench_pose := boss.furniture[2].global_transform
	_move_test_prop(boss.furniture[0], Vector3(0, 0.55, 9.40))
	_move_test_prop(boss.furniture[2], Vector3(0.95, 0.35, 9.40))
	await fixture.advance(20)
	_check(final_stage.weak_anchor.is_finite() and not final_stage.weak_anchor.is_equal_approx(center),
		"Moved chair and bench block the center and select a reachable alternate anchor")
	boss.furniture[0].global_transform = chair_pose
	boss.furniture[2].global_transform = bench_pose
	await _block_all_approaches()
	await fixture.advance(25)
	if not await _approach():
		_check(false, "Found a clear player-controlled approach for the grab")
		return
	var approach := escape.player.global_position
	camera.rotate_y(0.8)
	_check(not final_stage.try_grab(), "Wrong aim rejects the grab before any movement")
	_aim_grab()
	Input.action_press(escape.player.CROUCH)
	await fixture.advance(2)
	_check(not final_stage.try_grab(), "Crouched player cannot initiate E grab")
	Input.action_release(escape.player.CROUCH)
	await fixture.advance(3)
	safe.interaction.pick_up(boss.branch)
	await fixture.advance(2)
	_aim_grab()
	_check(not final_stage.try_grab() and safe.interaction.carried_prop == boss.branch,
		"Held objects are preserved and reject the grab")
	safe.interaction.clear_carried_prop()
	_move_test_prop(boss.branch, Vector3(-3.7, 0.17, 7.20))
	await fixture.advance(4)
	Input.action_press("jump")
	await fixture.advance(4)
	Input.action_release("jump")
	_aim_grab()
	_check(not final_stage.try_grab(), "Airborne player cannot initiate E grab")
	await fixture.advance(75)
	if not await _approach():
		_check(false, "Fixture returns to the approved standing approach")
		return
	approach = escape.player.global_position
	var time_before := final_stage.fixed_seconds
	await _press_interact()
	_check(final_stage.stage == Target.GRIP_ALIGN, "One real E interaction starts the player-controlled grab")
	if final_stage.stage != Target.GRIP_ALIGN:
		print("E failure feet=", escape.player.global_position, " anchor=", final_stage.weak_anchor,
			" hint=", final_stage._hint, " stage=", final_stage.stage)
		return
	await fixture.advance(3)
	var alignment_block := _insert_hand_blocker()
	await fixture.advance(3)
	_check(final_stage.stage == Target.AWAIT_GRAB and not final_stage.controls_are_locked()
		and escape.player.global_position.distance_to(approach) < 0.45 and not final_stage.laughter_completed,
		"Late alignment obstruction cancels with no teleport or consumed laughter")
	alignment_block.queue_free()
	await fixture.advance(17)
	if not await _approach():
		_check(false, "Clear approach returns after removing the diagnostic obstacle")
		return
	time_before = final_stage.fixed_seconds
	approach = escape.player.global_position
	await _press_interact()
	if not await _wait_stage(Target.LAUGHTER, 33):
		_check(false, "Unobstructed E completes the swept alignment")
		return
	_check(absf(final_stage.fixed_seconds - time_before - 0.40) <= 2.0 * TICK
		and escape.player.global_position.distance_to(approach) <= 0.451
		and absf(final_stage._flat(escape.player.global_position - final_stage.weak_anchor).length() - 0.95) < 0.002
		and final_stage.view.get_node("RutvikGrip").visible
		and final_stage.view.get_node("RutvikGrip/Palm").global_position.distance_to(
			final_stage.weak_anchor + Vector3.UP * Final.THROAT) < 0.01,
		"0.40-second swept approach places Rutvik's foreground hand at Bhakshi's throat")
	var laughter_mark := cues.size()
	Input.action_press(Boss.Prayer.ACTION)
	await _step_until(Target.GRIP_PRAYER, 490)
	Input.action_release(Boss.Prayer.ACTION)
	var laughter_cues := cues.filter(func(cue): return cue.phase == &"laughter")
	_check(_beats_match(laughter_cues, Final.LAUGH_BEATS) and laughter_cues.size() == 3
		and laughter_cues[0].rutvik and not laughter_cues[0].actor
		and laughter_cues[1].rutvik and laughter_cues[1].actor
		and absf(final_stage.fixed_seconds - time_before - 8.40) < TICK * 2.0,
		"Laughter has the approved 1.65/4.85/1.50 split and correct speaker order")
	_check(cues.size() >= laughter_mark and boss.prayer.elapsed <= TICK and not final_stage._audio_actor.playing,
		"Laughter yields to manual prayer with visual-only Bhakshi laughter")
	await _hold_and_regrab()
	await _run_destruction()


func _move_test_prop(prop: RigidBody3D, local: Vector3) -> void:
	prop.global_position = wada.to_global(local)
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO
	prop.sleeping = true


func _block_all_approaches() -> void:
	# Cover all actor marks without changing the room or Rutvik's stance.
	await _place_wada(Vector3(-4.30, 0.0, 13.90))
	var before := escape.player.global_position
	var blockers := _make_anchor_blockers()
	await fixture.advance(20)
	_check(not final_stage.weak_anchor.is_finite() and final_stage.stage == Target.AWAIT_GRAB
		and not final_stage.controls_are_locked() and store.has_checkpoint(FINAL_CHECKPOINT)
		and escape.player.global_position.distance_to(before) < 0.06,
		"Fully blocked marks retain movement, contextual hint and CP12 Retry without relocation")
	for blocker in blockers:
		blocker.queue_free()
	await fixture.advance(20)
	_check(final_stage.weak_anchor.is_finite(), "Blocked approach search revalidates when clearance changes")


func _make_anchor_blockers() -> Array[StaticBody3D]:
	var points: Array = Final.WEAK_ANCHORS.duplicate()
	for meters in [2.0, 3.0]:
		for sector in 8:
			points.append(Final.WEAK_ANCHORS[0] + final_stage._bearing(sector * 2) * meters)
	var blockers: Array[StaticBody3D] = []
	for point: Vector3 in points:
		blockers.append(_block_at(point + Vector3.UP * 1.12, Vector3(0.35, 0.32, 0.35)))
	return blockers


func _approach() -> bool:
	if not final_stage.weak_anchor.is_finite():
		await fixture.advance(20)
	if not final_stage.weak_anchor.is_finite():
		return false
	var at := final_stage.weak_anchor
	for i in 16:
		var heading := wada.global_basis * final_stage._bearing(i)
		var approach := at + heading * 1.38
		var finish := at + heading * 0.95
		if final_stage._grip_clear(at, approach, finish):
			await _place_wada(wada.to_local(approach), 6)
			_aim_grab()
			return true
	return false


func _aim_grab() -> void:
	camera.look_at(final_stage.weak_anchor + Vector3.UP * Final.THROAT)


func _insert_hand_blocker() -> StaticBody3D:
	var vector := final_stage._flat(escape.player.global_position - final_stage.weak_anchor).normalized()
	var block_at := final_stage.weak_anchor + vector * 0.39 + Vector3.UP * 1.40
	return _block_at(wada.to_local(block_at), Vector3(0.16, 0.26, 0.16))


func _hold_and_regrab() -> void:
	if final_stage.stage != Target.GRIP_PRAYER:
		return
	var held_position := escape.player.global_position
	var eye_at := camera.global_position
	escape.player.apply_mouse_look(Vector2(2000, -2000))
	_check(escape.player.global_position == held_position and camera.global_position == eye_at
		and absf(final_stage._look_delta.x) <= deg_to_rad(12.01) and absf(final_stage._look_delta.y) <= deg_to_rad(8.01),
		"Held prayer limits camera look without moving camera origin or capsule")
	safe.state.change_meter(&"stamina", -100.0)
	Input.action_press(Boss.Prayer.ACTION)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await fixture.advance(88)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	Input.action_release(Boss.Prayer.ACTION)
	var elapsed := boss.prayer.elapsed
	_check(escape.player.global_position == held_position and safe.state.meter_value(&"stamina") == 0.0
		and elapsed > 1.4, "Held prayer progresses at zero stamina without movement, drain or recovery")
	var obstruction := _insert_hand_blocker()
	await fixture.advance(3)
	_check(final_stage.stage == Target.AWAIT_GRAB and not final_stage.controls_are_locked()
		and final_stage.laughter_completed and boss.prayer.completed == 39
		and is_equal_approx(boss.prayer.elapsed, elapsed) and escape.player.global_position == held_position,
		"Late grip obstruction releases safely at the same position and retains the verse fraction")
	obstruction.queue_free()
	await fixture.advance(20)
	if not await _approach():
		_check(false, "The player can approach again after grip obstruction")
		return
	var previous_cues := cues.size()
	await _press_interact()
	await _step_until(Target.GRIP_PRAYER, 32)
	_check(final_stage.stage == Target.GRIP_PRAYER and is_equal_approx(boss.prayer.elapsed, elapsed)
		and cues.size() == previous_cues, "A supported new E resumes held prayer without repeating completed laughter")


func _run_destruction() -> void:
	if final_stage.stage != Target.GRIP_PRAYER:
		return
	# The chapter disables its normal ambience in headless. Use a local loop as a silence witness.
	var ambience: AudioStreamPlayer = safe.jungle.ambience
	var loop := Final.Audio.cue(1.0, [0.0], 68.0, 4.0, 63)
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.mix_rate
	ambience.stream = loop
	ambience.play()
	_set_health(5.0)
	var offset := boss.prayer.elapsed
	_set_health(1.0)
	_check(is_equal_approx(boss.prayer.elapsed, offset), "Unexpected nonlethal HP change logs and preserves held prayer")
	Input.action_press(Boss.Prayer.ACTION)
	await _step_until(Target.CLOSING_DOHA, 423)
	Input.action_release(Boss.Prayer.ACTION)
	_check(final_stage.stage == Target.CLOSING_DOHA and final_stage.active_prayer_seconds() == 28.0
		and boss.prayer.completed == 40 and not boss.prayer.closing_doha_completed
		and "40/40 · Closing doha" in boss.hud.get_node("Prayer/Rows/Status").text,
		"40/40 follows 28 active seconds, opens the distinct closing doha and cannot destroy Bhakshi")
	await fixture.advance(12)
	_check(boss.prayer.doha_elapsed == 0.0 and final_stage.actor.visible and victories.is_empty(),
		"Paused closing doha leaves the actor alive and completion unemitted")
	boss.mic.feed_level(-17.0, 0.2)
	await fixture.advance(52)
	var doha_partial := boss.prayer.doha_elapsed
	boss.mic.feed_level(-80.0, 0.35)
	await fixture.advance(15)
	_check(doha_partial > 0.8 and is_equal_approx(boss.prayer.doha_elapsed, doha_partial),
		"Closing doha uses the same microphone pause and fractional resume")
	var held_position := escape.player.global_position
	var obstruction := _insert_hand_blocker()
	await fixture.advance(3)
	_check(final_stage.stage == Target.AWAIT_GRAB and boss.prayer.completed == 40
		and is_equal_approx(doha_partial, boss.prayer.doha_elapsed) and escape.player.global_position == held_position,
		"A blocked closing-doha grip releases without losing the doha fraction")
	obstruction.queue_free()
	await fixture.advance(20)
	if not await _approach():
		_check(false, "The clear stance is reachable for resuming the doha")
		return
	await _press_interact()
	await _step_until(Target.CLOSING_DOHA, 33)
	_check(final_stage.stage == Target.CLOSING_DOHA and is_equal_approx(doha_partial, boss.prayer.doha_elapsed),
		"Re-grab resumes the closing doha rather than replaying verse 40")
	Input.action_press(Boss.Prayer.ACTION)
	await _step_until(Target.DESTRUCTION, 555)
	Input.action_release(Boss.Prayer.ACTION)
	var fixed_before := final_stage.fixed_seconds
	await _step_until(Target.DEFEATED, 450)
	var destruction := cues.filter(func(cue): return cue.phase == &"destruction")
	_check(_beats_match(destruction, Final.DESTRUCTION_BEATS)
		and destruction.map(func(cue): return cue.index) == [0, 1, 2, 3, 4, 5, 6, 7]
		and absf(final_stage.fixed_seconds - fixed_before - 7.40) <= TICK,
		"Destruction starts only after the doha and follows all eight approved beats in 7.40 seconds")
	_check(final_stage.view.get_node("Ash").multimesh.instance_count == 32
		and final_stage.view.find_children("*", "CollisionObject3D").is_empty() and not final_stage.actor.visible,
		"Ash uses at most 32 presentation-only motes and Bhakshi remains gone")
	_check(final_stage.active_prayer_seconds() == 37.0 and safe.state.meter_value(&"health") == 1.0
		and final_stage.stage == Target.DEFEATED and victory_controls == [true] and ambience.stream_paused,
		"37 active seconds complete at 1 HP with full controls restored and scoped ambience silent")
	var result := final_stage.completion_payload
	_check(victories.size() == 1 and result.get("completed_chaupais") == 40 and result.get("completed_opening_dohas") == 2
		and result.get("closing_doha_completed") and result.get("bhakshi_permanently_defeated") and result.get("curse_broken")
		and result.get("controls_restored") and not result.get("attack_active") and not result.get("force_active")
		and not result.get("damage_pending") and not result.get("prayer_active")
		and result.get("player") is Dictionary and result.get("arena") is Dictionary and result.get("run") is Dictionary,
		"Complete B11.7 snapshot handoff emits once without live prayer or attack flags")
	var liberation = fixture.room.get_node("TemplePerfectEnding").presentation
	_check(liberation.kind == &"souls" and liberation.shot.current and not final_stage.controls_are_locked()
		and liberation.lease.get("previous_camera") == final_stage.player.camera
		and not final_stage.player.is_physics_processing() and not final_stage.interaction.is_physics_processing(),
		"Liberation takes only its own control lease after the B11.6 signal boundary")
	print("B11.6 active=", final_stage.active_prayer_seconds(), " fixed incl. forced re-alignments=", final_stage.fixed_seconds)


func _exit_and_rewind() -> void:
	if final_stage.stage == Target.DEFEATED:
		_check(not store.retry(FINAL_CHECKPOINT), "Ordinary direct CP12 Retry stays locked after victory")
		var cp := Final.CP.CP13
		var saved: Dictionary = store._checkpoints.get(cp, {})
		var perfect = fixture.room.get_node("TemplePerfectEnding")
		var restored: Array[StringName] = []
		var capture_retry := func(id: StringName): restored.append(id)
		store.restoring.connect(capture_retry)
		var retried: bool = safe.jungle.retry_jungle()
		store.restoring.disconnect(capture_retry)
		_check(retried and not saved.is_empty() and restored == [cp], "Latest Retry selects only CP13 once PERFECT has begun")
		var expected: Dictionary = saved.get("world", {}).get(&"perfect_ending", {})
		var actual: Dictionary = perfect._capture()
		_check(not expected.is_empty() and not actual.is_empty() and safe.state.snapshot() == saved.get("run", {})
			and actual.pose.is_equal_approx(expected.pose) and actual.view.is_equal_approx(expected.view)
			and actual.crouched == expected.crouched and actual.bike == expected.bike and actual.held == expected.held
			and actual.defeat == expected.defeat and actual.souls == 0 and not actual.father
			and haveli.perfect_victory and not haveli.perfect_exit_open and final_stage.stage == Target.DEFEATED
			and not final_stage.actor.visible and victories.size() == 1,
			"CP13 Retry restores the saved state and permanent defeat without re-emitting the signal")
		await fixture.advance(3)
		_check(perfect.presentation.kind == &"souls" and perfect.presentation.elapsed < 0.10
			and is_instance_valid(perfect.presentation.group) and perfect.presentation.group.instance_count == 98,
			"Latest Retry restarts unfinished liberation from the opening")
		final_stage._commit_defeat()
		await fixture.advance(8)
		_check(victories.size() == 1 and not final_stage.actor.visible and not boss.mic.enabled(),
			"Victory cannot re-emit or resurrect Bhakshi in the active timeline")
	_check(store.retry(Milestones.CP11), "Explicit older CP11 rewind remains available")
	await fixture.advance(5)
	_check(not store.has_checkpoint(FINAL_CHECKPOINT) and final_stage.stage == Target.INACTIVE
		and boss.stage != Boss.Stage.HANDOFF and not safe.jungle.final_debug_blocked
		and escape.player.is_physics_processing() and not safe.jungle.ambience.stream_paused,
		"Older rewind invalidates CP12 and clears control, ambience, mic and final-attempt ownership")


func _retry_matrix_and_clean_timing() -> void:
	await _start_handoff(true)
	_set_health(0.0)
	await fixture.advance(5)
	_check(final_stage.stage == Target.INACTIVE and not store.has_checkpoint(FINAL_CHECKPOINT)
		and safe.state.meter_value(&"health") == 1.0, "Unexpected zero HP before CP12 restores the prior valid CP11")
	await _start_handoff()
	if not await _wait_stage(Target.MOTHER_ILLUSION, 155):
		_check(false, "A new earned handoff can create CP12 after the older rewind")
		return
	_set_health(0.0)
	await fixture.advance(3)
	_check(store.has_checkpoint(FINAL_CHECKPOINT) and boss.stage == Boss.Stage.HANDOFF
		and safe.state.meter_value(&"health") == 1.0 and not boss.hud.get_node("Defeat").visible,
		"Unexpected zero HP during B11.6 restores CP12 rather than the boss defeat panel")
	for moment: Final.Stage in [Target.GRIP_ALIGN, Target.LAUGHTER, Target.GRIP_PRAYER, Target.CLOSING_DOHA, Target.DESTRUCTION]:
		if not await _seek_for_retry(moment):
			_check(false, "Targeted Retry fixture reaches phase %d" % moment)
			return
		_check(store.retry(FINAL_CHECKPOINT) and final_stage.stage == Target.AWAIT_MOTHER_FRAMING
			and not final_stage.controls_are_locked() and escape.player.is_physics_processing()
			and not final_stage.view.get_node("RutvikGrip").visible and not final_stage.view.get_node("Ash").visible
			and not final_stage._audio_actor.playing and not final_stage._audio_player.playing
			and not boss.mic.enabled() and not safe.jungle.ambience.stream_paused and boss.prayer.completed == 36,
			"CP12 Retry clears grip, effects, audio and input from phase %d" % moment)
	if not await _wait_stage(Target.MOBILE_PRAYER, 850):
		_check(false, "Clean timing round reaches mobile prayer")
		return
	Input.action_press(Boss.Prayer.ACTION)
	await _wait_stage(Target.AWAIT_GRAB, 1280)
	Input.action_release(Boss.Prayer.ACTION)
	if not await _approach():
		_check(false, "Clean timing round finds the checked E approach")
		return
	await _press_interact()
	await _wait_stage(Target.GRIP_PRAYER, 535)
	safe.state.change_meter(&"stamina", -100.0)
	Input.action_press(Boss.Prayer.ACTION)
	await _wait_stage(Target.DESTRUCTION, 980)
	Input.action_release(Boss.Prayer.ACTION)
	var final_prayer_stamina: float = safe.state.meter_value(&"stamina")
	await _wait_stage(Target.DEFEATED, 455)
	print("B11.6 uninterrupted fixture active=", final_stage.active_prayer_seconds(), " fixed=", final_stage.fixed_seconds,
		" total=", final_stage.active_prayer_seconds() + final_stage.fixed_seconds)
	_check(final_stage.stage == Target.DEFEATED and final_stage.active_prayer_seconds() == 37.0
		and absf(final_stage.fixed_seconds - 26.60) <= 0.001 and safe.state.meter_value(&"health") == 1.0
		and final_prayer_stamina == 0.0, "Uninterrupted final encounter measures 26.60 fixed plus 37.00 active seconds at 1 HP")
	_check(victories.size() == 2, "An explicit older rewind can yield a fresh one-shot victory on its new timeline")
	_check(store.retry(Milestones.CP6), "Explicit pre-Haveli Retry exits the final encounter route")
	await fixture.advance(3)
	_check(not store.has_checkpoint(FINAL_CHECKPOINT) and not escape.player.encounter_look.is_valid()
		and escape.player.is_physics_processing() and not safe.jungle.final_debug_blocked,
		"Route exit restores control ownership and clears CP12")


func _seek_for_retry(moment: Final.Stage) -> bool:
	if not await _wait_stage(Target.MOBILE_PRAYER, 850):
		return false
	boss.prayer.completed = 38
	boss.prayer.elapsed = 6.99
	Input.action_press(Boss.Prayer.ACTION)
	await _wait_stage(Target.AWAIT_GRAB, 8)
	Input.action_release(Boss.Prayer.ACTION)
	if not await _approach():
		return false
	await _press_interact()
	if moment in [Target.GRIP_ALIGN, Target.LAUGHTER, Target.GRIP_PRAYER]:
		return await _wait_stage(moment, 540)
	if not await _wait_stage(Target.GRIP_PRAYER, 540):
		return false
	boss.prayer.elapsed = 6.99
	Input.action_press(Boss.Prayer.ACTION)
	await _wait_stage(Target.CLOSING_DOHA, 8)
	Input.action_release(Boss.Prayer.ACTION)
	if moment == Target.CLOSING_DOHA:
		return final_stage.stage == moment
	boss.prayer.doha_elapsed = 8.99
	Input.action_press(Boss.Prayer.ACTION)
	await _wait_stage(Target.DESTRUCTION, 8)
	Input.action_release(Boss.Prayer.ACTION)
	await fixture.advance(414)
	return final_stage.stage == moment


func _beats_match(entries: Array, expected: Array) -> bool:
	if entries.size() != expected.size():
		return false
	for index in expected.size():
		if absf(float(entries[index].t) - float(expected[index])) > TICK + 0.00001:
			return false
	return true


func _wait_stage(wanted: Final.Stage, maximum: int) -> bool:
	for _index in maximum:
		if final_stage.stage == wanted:
			return true
		await fixture.advance(1)
	return final_stage.stage == wanted


func _step_until(wanted: Final.Stage, maximum: int) -> void:
	await _wait_stage(wanted, maximum)


func _rendered_check() -> void:
	var mother_started := await _wait_stage(Target.MOTHER_ILLUSION, 180)
	await fixture.advance(58)
	await RenderingServer.frame_post_draw
	_check(mother_started and root.size == Vector2i(1280, 720)
		and RenderingServer.get_current_rendering_method() == "gl_compatibility"
		and final_stage.view.get_node("Mother").is_visible_in_tree() and safe.subtitle.text == Final.MOTHER_LINE,
		"Rendered 1280x720 Compatibility frame shows the distinct mother placeholder and approved subtitle")
	_check(await _wait_stage(Target.MOBILE_PRAYER, 780),
		"Rendered sequence restores ordinary controls and enters mobile prayer")
	await RenderingServer.frame_post_draw
	_check(boss.hud.get_node("Prayer").is_visible_in_tree()
		and boss.hud.get_node("Prayer/Rows/Text").text == Boss.Prayer.VERSES[36]
		and not boss.mic.enabled(), "Rendered B11.6 prayer shows chaupai 37 with optional mic off")


func _manual(args: PackedStringArray) -> void:
	_install_inspection()
	if "--inspect-low-health" in args:
		_set_health(1.0)
		safe.state.change_meter(&"stamina", -100.0)
	await _start_handoff("--inspect-cp12" in args)
	if "--inspect-cp12" in args or "--inspect-mother" in args:
		return
	await _wait_stage(Target.MOBILE_PRAYER, 850)
	if "--inspect-mobile" in args or "--inspect-microphone" in args:
		return
	if "--inspect-low-health" in args:
		_set_health(1.0)
		safe.state.change_meter(&"stamina", -100.0)
		return
	boss.prayer.completed = 38
	boss.prayer.elapsed = 6.99
	Input.action_press(Boss.Prayer.ACTION)
	await _wait_stage(Target.AWAIT_GRAB, 8)
	Input.action_release(Boss.Prayer.ACTION)
	await fixture.advance(18)
	if "--inspect-obstruction" in args:
		_move_test_prop(boss.furniture[0], Vector3(0, 0.55, 9.40))
		_move_test_prop(boss.furniture[2], Vector3(0.95, 0.35, 9.40))
		return
	if "--inspect-grab" in args:
		return
	if not await _approach():
		_check(false, "Manual preset found no reachable approach")
		await _finish()
		return
	if "--inspect-laughter" in args:
		return
	await _press_interact()
	await _wait_stage(Target.GRIP_PRAYER, 530)
	if "--inspect-held" in args or "--inspect-retry" in args:
		return
	if "--inspect-destruction" in args:
		boss.prayer.elapsed = 6.99
		Input.action_press(Boss.Prayer.ACTION)
		await _wait_stage(Target.CLOSING_DOHA, 8)
		Input.action_release(Boss.Prayer.ACTION)
		boss.prayer.doha_elapsed = 8.0


func _install_inspection() -> void:
	root.window_input.connect(_final_keys)
	print("B11.6 inspection · Hold R · E grab once · Esc mic · F8 diagnostic obstruction · F9 latest Retry · F10 CP11 · F11 CP8")


func _final_keys(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F8:
			if inspection_obstacles.is_empty():
				if final_stage.stage in [Target.GRIP_ALIGN, Target.LAUGHTER, Target.GRIP_PRAYER, Target.CLOSING_DOHA]:
					inspection_obstacles.append(_insert_hand_blocker())
				elif final_stage.stage == Target.AWAIT_GRAB:
					inspection_obstacles = _make_anchor_blockers()
			else:
				for obstruction in inspection_obstacles:
					if is_instance_valid(obstruction):
						obstruction.queue_free()
				inspection_obstacles.clear()
		KEY_F9: safe.jungle.retry_jungle()
		KEY_F10: store.retry(Milestones.CP11)
		KEY_F11: store.retry(Milestones.CP8)


func _finish() -> void:
	if is_instance_valid(final_stage):
		final_stage.reset()
	if is_instance_valid(boss):
		boss.restore({})
	if is_instance_valid(sequence):
		sequence.cancel()
	await fixture.cleanup()
	print("B11.6: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)
