extends "res://tests/haveli_investigation_check.gd"

const Cinematic := Exploration.Confrontation
const Path := Cinematic.Path
const Hall := Cinematic.Hall

var sequence: Cinematic


func _run() -> void:
	if not await _setup_chapter():
		return
	if not await _reach_arrival(Sleep.HOME_ROUTE):
		_check(false, "Fixture enters the original Haveli route")
		await _finish()
		return
	await _place_wada(Vector3(6.5, 0, 0.60), 132)
	chapter = haveli.exploration
	inquiry = chapter.investigation
	sequence = chapter.confrontation
	var args := OS.get_cmdline_user_args()
	var manual := "--inspect-cinematic" in args or "--inspect-low-health" in args \
		or "--inspect-skip" in args or "--inspect-cp9" in args or "--inspect-obstruction" in args \
		or "--inspect-late-prop" in args
	await _collect_and_unlock()
	await _aim_and_use(chapter.flashlight_pickup, Vector3(10.16, 0, 17.57))
	await _light()
	await _press(KEY_T)
	safe.state.grant_item(State.TAAVIZ, 1, &"cinematic_fixture")
	safe.state.change_meter(&"bladder", 22.0)
	safe.state.record_decision(State.Decision.GOOD)
	await _read_diary()
	await _inspect(&"record", Path.LAUNCH)
	_check(not sequence.playing() and not store.has_checkpoint(Milestones.CP8),
		"The Locked Room cannot trigger confrontation before the required fourth reading")
	await _inspect(&"clue", Vector3(8.24, 3.5, 18.28))
	var elsewhere := escape.player.global_position
	await fixture.advance(260)
	var recorded: bool = store.has_checkpoint(Milestones.CP8) and not sequence.playing()
	_check(recorded and escape.player.global_position.distance_to(elsewhere) < 0.04
		and "Return to the Locked Room" in safe.jungle.opening.objective.text,
		"CP8 saves out of order at the grounded completion location, with a voluntary return objective")
	if not recorded:
		await _finish()
		return
	print("B11.4 CP8 reaction and save complete")
	if "--check-props-only" in args:
		Engine.set_meta(Cinematic.SESSION_VIEWED, true)
		await _check_cinematic_obstructions()
		await _finish()
		return
	if "--inspect-skip" in args:
		Engine.set_meta(Cinematic.SESSION_VIEWED, true)
	if "--inspect-low-health" in args:
		safe.state.change_meter(&"health", 7.0 - safe.state.meter_value(&"health"))
	if "--inspect-cp9" in args:
		Engine.time_scale = 3.0
	var startup := "--startup-check" in args
	var branch: RigidBody3D = fixture.room.get_node("BhakshiEncounter/LooseBranch")
	if "--inspect-obstruction" in args or startup:
		_place_loose_branch(Hall.LANDING)
	if manual or startup:
		await _place_wada(Path.LAUNCH, 12)
	else:
		# Full playback and later skips use an identical CP8 Retry starting state.
		store.retry(Milestones.CP8)
		await fixture.advance(12)
	if not sequence.playing() and not startup and "--inspect-obstruction" not in args:
		_check(false, "Returning to the Locked Room starts the cutscene")
		await _finish()
		return
	if manual:
		if "--inspect-cp9" in args:
			while sequence.playing():
				await fixture.advance(1)
			Engine.time_scale = 1.0
		root.window_input.connect(_inspection_key)
		print("B11.4 inspection · E pick up · G drop · F9 latest Retry · F10 CP8 · F11 CP7 · Hold Enter 0.75 s after the first full viewing")
		if "--inspect-late-prop" in args:
			await _seek(Cinematic.RETURN_AT + Hall.THROW_AT + 1.25)
			if sequence.playing():
				_place_loose_branch(Hall.LANDING)
				print("P03: Placed the loose branch at the landing after the second throw started")
		return
	if startup:
		var auto_started := await _await_playback()
		await RenderingServer.frame_post_draw
		_check(auto_started and branch.global_position.distance_to(wada.to_global(Hall.LANDING)) > 0.75
			and not sequence.obstruction_hint.is_visible_in_tree(),
			"Compatibility plays after automatic loose-branch clearance")
		if not sequence.playing():
			_check(false, "The windowed cinematic starts with the loose branch initially on CP9")
			await _finish()
			return
		await _seek(Cinematic.MEMORY_AT + 3.0)
		await RenderingServer.frame_post_draw
		var valid := root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility" \
			and is_instance_valid(sequence.view.memory) and sequence.view.memory.is_visible_in_tree() \
			and sequence.view.subtitle.is_visible_in_tree() and not sequence.view.laughter.playing \
			and not sequence.view.footsteps.playing
		_check(valid, "Compatibility at 1280 × 720 draws the childhood viewport and subtitle with Bhakshi audio stopped")
		await _seek(Cinematic.RETURN_AT + 1.0)
		await RenderingServer.frame_post_draw
		_check(sequence.view.memory == null and sequence.view.actor.is_visible_in_tree()
			and sequence.view.subtitle.is_visible_in_tree() and sequence.view.subtitle.text == Cinematic.RECOVERY_TAUNT,
			"Compatibility draws the Hall return and approved recovery taunt")
		await _seek(Cinematic.RETURN_AT + 9.55)
		await RenderingServer.frame_post_draw
		_check(is_instance_valid(sequence.view) and sequence.view.actor.is_visible_in_tree()
			and absf(escape.player.global_position.y - 13.10) < 0.01, "Compatibility draws the approved lift apex")
		await _seek(Cinematic.RETURN_AT + Hall.THROW_AT + 1.25)
		_place_loose_branch(Hall.LANDING)
		await _seek(Cinematic.RETURN_AT + Hall.PRAYER_AT + 0.15)
		await RenderingServer.frame_post_draw
		_check(is_instance_valid(sequence.view) and sequence.view.subtitle.text == Cinematic.DOHA_1
			and camera.position.y < 0.34 and not sequence.view.laughter.playing and sequence.prop_safety_holds == 0,
			"Compatibility clears the late branch and draws the first doha from floor level")
		print("B11.4 startup window=", root.size, " renderer=", RenderingServer.get_current_rendering_method())
		await _finish()
		return
	await _check_cinematic()
	await _finish()


func _finish() -> void:
	if is_instance_valid(sequence):
		sequence.cancel()
	await fixture.cleanup()
	print("B11.4: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _inspection_key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F9: safe.jungle.retry_jungle()
		KEY_F10: store.retry(Milestones.CP8)
		KEY_F11: store.retry(Milestones.CP7)


func _send_enter(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_ENTER
	event.pressed = pressed
	Input.parse_input_event(event)


func _seek(time: float) -> void:
	while sequence.playing() and sequence.elapsed < time - 0.00001:
		if sequence.prop_safety_holds > 120:
			_check(false, "P03: The authored frame could not be cleared in time")
			return
		await fixture.advance(1)


func _check_cinematic() -> void:
	var player := escape.player
	var first_tick := Engine.get_physics_frames() - roundi(sequence.elapsed * 60.0)
	var before: Dictionary = safe.state.snapshot()
	var motor: Dictionary = safe.bike.capture_checkpoint()
	var setups: Dictionary = chapter.capture_investigation()
	_check(store.has_checkpoint(Milestones.CP8) and not store.has_checkpoint(Milestones.CP9)
		and not player.is_physics_processing() and not player.is_processing_unhandled_input()
		and not safe.interaction.is_physics_processing() and not safe.state.is_physics_processing()
		and not inquiry.attacks.playing() and not chapter.events.playing(),
		"Confrontation starts only after CP8, with movement, interaction, attacks, cues and timers suspended")
	_send_enter(true)
	await fixture.advance(62)
	_send_enter(false)
	_check(sequence.playing() and not sequence.skip_allowed and sequence.view.skip_prompt.text.is_empty(),
		"The first viewing cannot be skipped")
	await _seek(2.8)
	_check(sequence.view.subtitle.text == "She's right behind me... isn't she?" and not sequence.view.actor.visible,
		"Rutvik's line appears before the actor reveal")
	await _seek(7.0)
	var reveal_target := sequence.view.actor.global_position + Vector3.UP * 1.32
	var reveal_ray := PhysicsRayQueryParameters3D.create(camera.global_position, reveal_target, 1, [player.get_rid()])
	_check(sequence.view.actor.visible and sequence.view.subtitle.text == "Mil gaya tere sawaal ka jawaab?"
		and (reveal_target - camera.global_position).normalized().dot(-camera.global_basis.z) > 0.98
		and wada.get_world_3d().direct_space_state.intersect_ray(reveal_ray).is_empty(),
		"Camera turns toward the actor behind Rutvik and displays Bhakshi's approved line")
	var throw_error := 0.0
	var throw_ticks := 0
	await _seek(Cinematic.THROW_AT + 0.01)
	while sequence.playing() and sequence.elapsed < Cinematic.IMPACT_AT:
		var expected := wada.to_global(Path.feet_at(sequence.elapsed - Cinematic.THROW_AT))
		throw_error = maxf(throw_error, expected.distance_to(player.global_position))
		throw_ticks += 1
		await fixture.advance(1)
	_check(throw_ticks >= 129 and throw_error < 0.002 and sequence.sweep.get("clear", false)
		and sequence.sweep.get("samples") == 265 and sequence.sweep.get("safe_fraction") == 1.0,
		"Actual first-person throw follows the continuously swept standing capsule and camera near plane")
	print("B11.4 sweep ", sequence.sweep, " maximum sampled position error=", throw_error)
	var after_impact: Dictionary = safe.state.snapshot()
	var wallet := sequence.view.wallet
	_check(player.global_position.distance_to(Vector3(12.25, 11.75, -1678.90)) < 0.01
		and wallet.visible and sequence.view._portrait() != null and sequence.impacts == [true, false, false]
		and is_equal_approx(after_impact.meters.health, before.meters.health - 15.0)
		and after_impact.inventory == before.inventory and after_impact.meters.fear == before.meters.fear,
		"Landing reveals the open wallet and photograph and applies 15 HP once without consuming taaviz")
	_check(sequence.view.laughter.playing and sequence.view.laughter.stream == sequence.view.clips["gallery_laugh"]
		and wada.to_local(sequence.view.actor.global_position).y > 3.43,
		"P01: Bhakshi starts laughing from the gallery as Rutvik lands")
	await _check_descent()
	await _seek(Cinematic.IMPACT_AT + 3.9)
	var actor: Node3D = sequence.view.actor
	var stair_pose := wada.to_local(actor.global_position)
	var stair_view := PhysicsRayQueryParameters3D.create(camera.global_position,
		actor.global_position + Vector3.UP * 1.13, 1, [player.get_rid()])
	_check(actor.visible and stair_pose.x >= -6.51 and stair_pose.x <= -5.49 \
		and wada.get_world_3d().direct_space_state.intersect_ray(stair_view).is_empty(),
		"Partially open eyes frame Bhakshi on the visible lower treads")
	await _seek(Cinematic.IMPACT_AT + 7.3)
	_check(wallet.visible and sequence.view.subtitle.text == "Maa..." and camera.position.y < 0.34,
		"Wallet and Rutvik's line appear during the 6–9 s floor view")
	await _check_wallet_approach()
	await _seek(Cinematic.MEMORY_AT + 2.2)
	_check(Cinematic.MEMORY_AT - Cinematic.IMPACT_AT == 12.0 and sequence.view.memory.visible
		and is_equal_approx(sequence.view.memory_camera.position.y, 1.10) and not chapter.rig.visible,
		"12-second semi-conscious sequence gives way to an isolated child-height view")
	_check(not sequence.view.actor.visible and not sequence.view.laughter.playing and not sequence.view.footsteps.playing,
		"P01: Bhakshi and both spatial cues are absent from the childhood memory")
	for cue in [[2.3, "Maa, mujhe darr lagta hai."], [5.2, "Jab bhi darr lage na, Hanuman ji ko yaad karna."],
		[10.2, "Phir darr nahi lagega?"], [13.2, "Darr toh lagega beta... lekin us darr se ladne ki himmat milegi."],
		[19.2, Cinematic.DOHA_1]]:
		await _seek(Cinematic.MEMORY_AT + cue[0])
		_check(sequence.view.subtitle.text == cue[1], "Childhood subtitle in order at %.1f s" % cue[0])
	_check(safe.state.snapshot() == after_impact and safe.bike.capture_checkpoint() == motor
		and not store.has_checkpoint(Milestones.CP9), "The memory preserves run, motorcycle and checkpoint state")
	await _seek(Cinematic.RETURN_AT + 0.57)
	_check(is_equal_approx(Cinematic.RETURN_AT - Cinematic.MEMORY_AT, 28.0) and sequence.view.memory == null
		and sequence.view.subtitle.text == Cinematic.RECOVERY_TAUNT, "28-second childhood memory returns to Bhakshi's first approved taunt")
	await _check_hall_sequence(before.meters.health, wallet)
	if not sequence.playing():
		_check(false, "The Hall sequence reaches the prayer with no runtime obstruction")
		return
	var after_final: Dictionary = safe.state.snapshot()
	var recoil := 0.0
	for cue in [[21.1, Cinematic.DOHA_1], [29.1, Cinematic.DOHA_2], [37.1, Cinematic.CHAUPAI], [41.1, "CHUPPP!"]]:
		await _seek(Cinematic.RETURN_AT + cue[0])
		_check(sequence.view.subtitle.text == cue[1], "Return subtitle in order at %.1f s" % cue[0])
		if cue[1] == Cinematic.DOHA_2:
			recoil = sequence.view.actor.rotation.x
	_check(recoil > 0.12 and sequence.view.actor.rotation.x < -0.12 and not sequence.view.laughter.playing,
		"P01: Bhakshi shows growing discomfort and anger during the prayer")
	await _seek(Cinematic.FINISH_AT)
	var has_cp9: bool = store.has_checkpoint(Milestones.CP9)
	var ticks := Engine.get_physics_frames() - first_tick
	_check(has_cp9 and sequence.boss_ready and is_equal_approx(Cinematic.FINISH_AT, 93.15) and not sequence.playing()
		and absf(ticks / 60.0 - 93.15) < 0.018
		and sequence.view == null and player.is_on_floor() and player.is_physics_processing() \
		and player.is_processing_unhandled_input() and safe.interaction.is_physics_processing() and safe.state.is_physics_processing(),
		"At 93.15 s CP9 saves after the grounded handover with controls and gameplay timers restored")
	if not has_cp9:
		return
	var cp9: Dictionary = store._checkpoints[Milestones.CP9].duplicate(true)
	print("B11.4 CP9 grounded world position=", player.global_position)
	var flags := sequence.capture()
	var post: Dictionary = cp9.world.haveli_arrival
	_check(flags == {"wallet_recovered": true, "dohas": 2, "next_chaupai": 1, "impacts": [true, true, true]}
		and cp9.run == after_final and cp9.run.meters.health == maxf(1.0, before.meters.health - 60.0)
		and cp9.run.inventory == before.inventory and cp9.run.karma == before.karma
		and cp9.run.meters.fear == before.meters.fear and post.progress == setups and cp9.world.jungle.bike == motor
		and chapter.rig.visible and not store.activate(Milestones.CP9),
		"CP9 saves prayer handover, wallet, inventory, equipment, furniture and motorcycle exactly once")
	safe.state.change_meter(&"health", -4.0)
	_check(safe.jungle.retry_jungle() and not sequence.playing() and sequence.boss_ready
		and store.has_checkpoint(Milestones.CP8) and safe.state.snapshot() == cp9.run
		and player.global_position.distance_to(Vector3(6.20, 11.75, -1682.15)) < 0.02,
		"Latest Retry restores CP9 with no replay and preserves CP8")
	_check(store.retry(Milestones.CP8) and not store.has_checkpoint(Milestones.CP9)
		and is_equal_approx(safe.state.meter_value(&"health"), before.meters.health),
		"CP8 Retry restores pre-injury health and invalidates CP9")
	await fixture.advance(12)
	_check(sequence.playing() and sequence.skip_allowed, "CP8 Retry starts a replay eligible for the session-only skip")
	_send_enter(true)
	await fixture.advance(30)
	_send_enter(false)
	await fixture.advance(8)
	_check(sequence.playing() and sequence.held_seconds == 0.0, "Releasing Enter before 0.75 s cancels the skip")
	_send_enter(true)
	await fixture.advance(53)
	_send_enter(false)
	_check(sequence.boss_ready and sequence.capture() == flags and store.has_checkpoint(Milestones.CP9)
		and store._checkpoints[Milestones.CP9].run == cp9.run and sequence.view == null,
		"Skipping before impact produces the same saved gameplay state as full playback")
	store.retry(Milestones.CP8)
	safe.state.change_meter(&"health", 7.0 - safe.state.meter_value(&"health"))
	await fixture.advance(12)
	await _seek(Cinematic.IMPACT_AT + 0.10)
	_check(is_equal_approx(safe.state.meter_value(&"health"), 1.0)
		and safe.state.quantity(State.TAAVIZ) == 1, "At 7 HP the real impact leaves exactly 1 HP and preserves taaviz")
	_send_enter(true)
	await fixture.advance(53)
	_send_enter(false)
	_check(sequence.boss_ready and is_equal_approx(safe.state.meter_value(&"health"), 1.0)
		and store._checkpoints[Milestones.CP9].run.meters.health == 1.0,
		"A skip after impact cannot apply a second injury")
	await _check_more_skips(cp9, flags)
	await _check_cinematic_obstructions()
	_check(store.retry(Milestones.CP7) and not store.has_checkpoint(Milestones.CP8)
		and not store.has_checkpoint(Milestones.CP9) and not sequence.boss_ready and not sequence.playing()
		and inquiry.read.is_empty() and player.is_physics_processing(),
		"CP7 Retry clears CP8, CP9, investigation and cinematic state")


func _check_descent() -> void:
	var player := escape.player
	var actor := sequence.view.actor
	var shape := CapsuleShape3D.new()
	shape.radius = 0.44
	shape.height = 1.80
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var space := wada.get_world_3d().direct_space_state
	var previous := actor.global_position
	var maximum_step := 0.0
	var blocked := false
	var half_landing := false
	var closure_cues := false
	var last_origin := wada.to_global(sequence._descent_at(0.0)) + Vector3.UP * 1.06
	for tick in range(721):
		var foot := sequence._descent_at(float(tick) / 60.0)
		var origin := wada.to_global(foot) + Vector3.UP * 1.06
		query.transform.origin = origin
		query.motion = Vector3.ZERO
		var overlaps := space.intersect_shape(query, 1)
		if not overlaps.is_empty():
			print("P01 path collision at ", foot, " hit=", overlaps[0].collider)
			blocked = true
			break
		if tick > 0:
			query.transform.origin = last_origin
			query.motion = origin - last_origin
			var fractions := space.cast_motion(query)
			if fractions.size() != 2 or fractions[0] < 0.999:
				print("P01 blocked sweep toward ", foot, ": ", fractions)
				blocked = true
				break
		last_origin = origin
	while sequence.playing() and sequence.elapsed < Cinematic.IMPACT_AT + 3.9 - 0.00001:
		var time := sequence.elapsed - Cinematic.IMPACT_AT
		var at := actor.global_position
		var local := wada.to_local(at)
		maximum_step = maxf(maximum_step, previous.distance_to(at))
		half_landing = half_landing or local.x < -8.8 and absf(local.z - 2.35) < 0.12 and absf(local.y - 1.75) < 0.02
		if time >= 2.82 and time < 3.0:
			closure_cues = sequence.view.laughter.playing and sequence.view.footsteps.playing
		previous = at
		await fixture.advance(1)
	_check(half_landing and maximum_step < 0.055 and not blocked,
		"P01: Actor descends continuously via the upper flight and half landing with body clearance")
	print("P01 maximum early descent distance per 60 Hz tick=", maximum_step, " m")
	_check(closure_cues and _audible(sequence.view.footsteps.stream, 2.83)
		and _audible(sequence.view.laughter.stream, 2.90),
		"P01: Footstep and laugh cues continue into the first eyelid closure")


func _check_wallet_approach() -> void:
	var view := sequence.view
	var actor := view.actor
	var initial_distance := actor.global_position.distance_to(escape.player.global_position)
	var obstructed := false
	var close_to_camera := false
	while sequence.playing() and sequence.elapsed < Cinematic.MEMORY_AT - 0.02:
		var photo := view.wallet.global_position
		var actor_center := actor.global_position + Vector3.UP
		var nearest := Geometry3D.get_closest_point_to_segment(actor_center, camera.global_position, photo)
		obstructed = obstructed or nearest.distance_to(actor_center) < 1.08
		close_to_camera = close_to_camera or actor.global_position.distance_to(escape.player.global_position) < 1.85
		await fixture.advance(1)
	_check(not obstructed and not close_to_camera and actor.visible and view.wallet.visible
		and actor.global_position.distance_to(escape.player.global_position) < initial_distance - 1.0,
		"P01: Bhakshi closes in during the photo reveal and stays clear of the wallet and camera")
	_check(_audible(view.footsteps.stream, 5.66) and _audible(view.laughter.stream, 5.77)
		and view.footsteps.playing and view.laughter.playing,
		"P01: Both spatial tracks carry cues into the second eyelid closure")


func _audible(clip: AudioStreamWAV, at: float) -> bool:
	var start := roundi((at + 0.015) * clip.mix_rate) * 2
	var data := clip.data
	for offset in range(start, start + 200, 2):
		if absi(data.decode_s16(offset)) > 350:
			return true
	return false


func _check_hall_sequence(start_health: float, wallet: Node3D) -> void:
	var view := sequence.view
	var before_slam := Cinematic.SLAM_AT - 0.04
	var before_throw_impact := Cinematic.HALL_IMPACT_AT - 0.04
	var shown: Array[String] = [view.subtitle.text]
	var previous := view.subtitle.text
	var had_wallet_before_lift := false
	var saw_laugh_after_throw := false
	var laughed_in_approach := false
	var full_lift := false
	var lift_visible := false
	var move_error := 0.0
	while sequence.playing() and sequence.elapsed < Cinematic.RETURN_AT + Hall.PRAYER_AT + 0.08:
		var relative := sequence.elapsed - Cinematic.RETURN_AT
		var line := view.subtitle.text
		if line != previous and not line.is_empty():
			shown.append(line)
		previous = line
		var sample := Hall.pose_at(relative)
		var expected := wada.to_global(Vector3(sample.x, sample.y, sample.z))
		move_error = maxf(move_error, expected.distance_to(escape.player.global_position))
		var expected_hit_count := 1
		if sequence.elapsed >= Cinematic.HALL_IMPACT_AT - 0.00001:
			expected_hit_count = 3
		elif sequence.elapsed >= Cinematic.SLAM_AT - 0.00001:
			expected_hit_count = 2
		if relative < Hall.PRAYER_AT and sequence.impacts.count(true) != expected_hit_count:
			_check(false, "Impact flags match all three scheduled markers at every Hall tick")
			return
		if sequence.elapsed >= before_slam and sequence.elapsed < Cinematic.SLAM_AT - 0.00001:
			if not is_equal_approx(safe.state.meter_value(&"health"), maxf(1.0, start_health - 15.0)):
				_check(false, "No early damage before ground slam contact")
				return
		if sequence.elapsed >= before_throw_impact and sequence.elapsed < Cinematic.HALL_IMPACT_AT - 0.00001:
			if not is_equal_approx(safe.state.meter_value(&"health"), maxf(1.0, start_health - 35.0)):
				_check(false, "No early damage before second throw contact")
				return
		if relative > 7.05 and relative < Hall.LIFT_AT:
			had_wallet_before_lift = had_wallet_before_lift or sequence.wallet_recovered and not wallet.visible
		if relative >= 9.55 and relative <= 9.85:
			full_lift = full_lift or absf(escape.player.global_position.y - 13.10) < 0.002
			var actor_target := view.actor.global_position + Vector3.UP * 1.34
			lift_visible = lift_visible or root.get_visible_rect().has_point(camera.unproject_position(actor_target))
		saw_laugh_after_throw = saw_laugh_after_throw or relative > 13.4 and relative < 14.05 \
			and view.laughter.playing and line.is_empty()
		laughed_in_approach = laughed_in_approach or relative > 18.0 and relative < 20.8 \
			and view.laughter.playing and view.actor.position.distance_to(Hall.ACTOR_STOP) < 2.0
		await fixture.advance(1)
	if not sequence.playing():
		return
	_check(had_wallet_before_lift and full_lift and lift_visible and move_error < 0.002,
		"P02: Pocketed wallet, full lift, first-person framing and continuous live Hall trajectory")
	_check(safe.state.meter_value(&"health") == maxf(1.0, start_health - 60.0) and sequence.impacts.count(true) == 3,
		"P02: All three damage amounts apply once at their approved contact markers")
	_check(shown == [Cinematic.RECOVERY_TAUNT, Cinematic.MOTHER_TAUNT, Cinematic.DOHA_1]
		and saw_laugh_after_throw and laughed_in_approach, "P02: Both taunts appear once, with laughter and gradual approach after the new impacts")
	_check(not view.laughter.playing and not view.footsteps.playing and camera.position.y < 0.34
		and view.actor.position.distance_to(Hall.ACTOR_STOP) < 0.002, "P02: At prayer onset Rutvik is on the floor and Bhakshi stops")
	await _seek(Cinematic.RETURN_AT + 24.0)
	_check(camera.position.y > 0.34 and camera.position.y < 1.6 and view.subtitle.text == Cinematic.DOHA_1,
		"P02: Rutvik stands gradually while the first doha continues")


func _check_more_skips(cp9: Dictionary, flags: Dictionary) -> void:
	var samples := [
		[100.0, Cinematic.IMPACT_AT + 0.15],
		[100.0, Cinematic.SLAM_AT + 0.15],
		[100.0, Cinematic.HALL_IMPACT_AT + 0.15],
		[80.0, 0.15],
		[60.0, Cinematic.SLAM_AT + 0.15],
		[30.0, Cinematic.HALL_IMPACT_AT + 0.15],
	]
	for sample in samples:
		store.retry(Milestones.CP8)
		safe.state.change_meter(&"health", sample[0] - safe.state.meter_value(&"health"))
		await fixture.advance(12)
		await _seek(sample[1])
		_send_enter(true)
		await fixture.advance(53)
		_send_enter(false)
		var saved: Dictionary = store._checkpoints.get(Milestones.CP9, {})
		var equal: bool = not saved.is_empty() and saved.run.meters.health == maxf(1.0, sample[0] - 60.0) \
			and sequence.capture() == flags and saved.run.inventory == cp9.run.inventory
		if sample[0] == 100.0:
			equal = equal and saved == cp9
		_check(equal, "P02: %d starting HP and skip at %.2f s yield the approved handover" % sample)


func _place_loose_branch(local: Vector3, velocity := Vector3.ZERO) -> void:
	var branch: RigidBody3D = fixture.room.get_node("BhakshiEncounter/LooseBranch")
	_place_loose_body(branch, local, velocity)


func _place_loose_body(body: RigidBody3D, local: Vector3, speed := Vector3.ZERO) -> void:
	body.freeze = true
	body.global_transform = Transform3D(Basis.IDENTITY, wada.to_global(local + Vector3.UP * 0.215))
	body.force_update_transform()
	body.freeze = false
	body.sleeping = false
	body.linear_velocity = speed
	body.angular_velocity = Vector3.ZERO


func _await_playback(ticks := 360) -> bool:
	for tick in ticks:
		if sequence.playing():
			return true
		await fixture.advance(1)
	return false


func _skip_and_wait() -> void:
	_send_enter(true)
	await fixture.advance(48)
	_send_enter(false)
	for tick in 210:
		if not sequence.playing():
			break
		await fixture.advance(1)


func _check_cinematic_obstructions() -> void:
	var branch: RigidBody3D = fixture.room.get_node("BhakshiEncounter/LooseBranch")
	var player := escape.player
	var before_exceptions := player.get_collision_exceptions()
	var upper := Path.feet_at(0.42)
	upper.y = Path.LAUNCH.y
	var scenarios := [
		["first-floor throw", upper],
		["ground slam", Path.LANDING],
		["second throw", Path.LANDING.lerp(Hall.LANDING, 0.902)],
		["CP9 stance", Hall.LANDING],
		["upper stair flight", sequence._descent_at(1.5)],
		["stair half landing", sequence._descent_at(2.25)],
		["lower stair flight", sequence._descent_at(3.9)],
	]
	for scenario in scenarios:
		store.retry(Milestones.CP8)
		_place_loose_branch(scenario[1])
		var origin := branch.global_position
		var started := await _await_playback(420)
		print("P03 preparation ", scenario[0], " start=", started, " prop=", branch.global_position,
			"v=", branch.linear_velocity, "w=", branch.angular_velocity, " waiting=", sequence.obstructed,
			" goal=", sequence.prop_clearance.props.get(branch.get_rid(), {}).get("goal"),
			" unresolved=", sequence.prop_clearance.unresolved)
		_check(started and origin.distance_to(branch.global_position) > 0.52
			and not sequence.obstructed and sequence.elapsed < 0.05
			and player.get_collision_exceptions().has(branch),
			"P03: Automatically clears a loose branch from the %s before time zero" % scenario[0])
		if not started:
			return
		await _skip_and_wait()
		_check(sequence.boss_ready and _restored_physics(branch, before_exceptions),
			"P03: The %s case saves CP9 and restores normal physics on skip" % scenario[0])
	
	await _check_displaced_checkpoint(branch, before_exceptions)
	await _check_late_prop(branch, before_exceptions, true)
	await _check_late_prop(branch, before_exceptions, false)
	await _check_pending_skip(branch, before_exceptions)
	await _check_trigger_prop(branch, before_exceptions)
	await _check_alternate_direction(branch, before_exceptions)
	await _check_fixed_blocker(branch, before_exceptions)


func _check_displaced_checkpoint(branch: RigidBody3D, before_exceptions: Array[PhysicsBody3D]) -> void:
	var original_cp8: Dictionary = store._checkpoints[Milestones.CP8].duplicate(true)
	store.retry(Milestones.CP8)
	_place_loose_branch(Hall.LANDING)
	# Save the real branch in this controlled CP8 checkpoint before preparation begins.
	store._checkpoints.erase(Milestones.CP8)
	_check(store.activate(Milestones.CP8), "P03 fixture saves the original blocked pose in CP8")
	var start := branch.global_transform
	var second := HeldProp.instantiate() as RigidBody3D
	fixture.room.add_child(second)
	_place_loose_body(second, Path.LANDING)
	var other_start := second.global_position
	var started := await _await_playback()
	_check(started and branch.global_position.distance_to(start.origin) > 0.55
		and second.global_position.distance_to(other_start) > 0.55
		and branch.collision_layer == 1 and second.collision_layer == 1
		and branch.collision_mask == 1 and second.collision_mask == 1,
		"P03: Two simultaneous loose props clear and keep each other's collision layers")
	if not started:
		second.queue_free()
		store._checkpoints[Milestones.CP8] = original_cp8
		store.retry(Milestones.CP8)
		return
	var zero := Engine.get_physics_frames() - roundi(sequence.elapsed * 60.0)
	await _seek(Cinematic.FINISH_AT)
	var ticks := Engine.get_physics_frames() - zero
	var cp9: Dictionary = store._checkpoints.get(Milestones.CP9, {}).duplicate(true)
	_check(sequence.boss_ready and absf(ticks / 60.0 - 93.15) < 0.018
		and sequence.prop_safety_holds == 0 and not cp9.is_empty() and _restored_physics(branch, before_exceptions),
		"P03: Displaced props permit the exact full duration and grounded handover")
	if cp9.is_empty():
		second.queue_free()
		store._checkpoints[Milestones.CP8] = original_cp8
		store.retry(Milestones.CP8)
		return
	var settled := branch.global_transform
	var other_settled := second.global_transform
	# This test-only second body's transform is outside the production checkpoint participants.
	store.retry(Milestones.CP8)
	_check(branch.global_transform.is_equal_approx(start) and safe.state.meter_value(&"health") == 100.0
		and _restored_physics(branch, before_exceptions),
		"P03: CP8 restores the pre-cinematic loose-branch pose and health")
	_place_loose_body(second, Path.LANDING)
	started = await _await_playback()
	if started:
		await _skip_and_wait()
	var skipped: Dictionary = store._checkpoints.get(Milestones.CP9, {})
	_check(started and not skipped.is_empty() and skipped.run == cp9.run
		and skipped.world.haveli_arrival == cp9.world.haveli_arrival
		and branch.global_position.distance_to(settled.origin) < 0.035
		and branch.global_basis.is_equal_approx(settled.basis)
		and second.global_position.distance_to(other_settled.origin) < 0.035
		and _restored_physics(branch, before_exceptions),
		"P03: Full playback and skip save equivalent gameplay and settled displaced props")
	if not skipped.is_empty():
		var saved_pose := branch.global_transform
		branch.apply_central_impulse(Vector3.RIGHT * branch.mass)
		await fixture.advance(3)
		_check(store.retry(Milestones.CP9) and sequence.boss_ready and not sequence.playing()
			and branch.global_transform.is_equal_approx(saved_pose) and _restored_physics(branch, before_exceptions),
			"P03: CP9 restores the completed displaced pose without replay")
	second.queue_free()
	store._checkpoints[Milestones.CP8] = original_cp8
	store.retry(Milestones.CP8)


func _check_late_prop(branch: RigidBody3D, before_exceptions: Array[PhysicsBody3D], direct: bool) -> void:
	store.retry(Milestones.CP8)
	if not await _await_playback():
		_check(false, "P03: Late branch fixture starts the cinematic")
		return
	var zero := Engine.get_physics_frames() - roundi(sequence.elapsed * 60.0)
	var second_start := Cinematic.RETURN_AT + Hall.THROW_AT
	await _seek(second_start + 1.25)
	if direct:
		_place_loose_branch(Hall.LANDING)
	else:
		var sideways := wada.global_basis * Vector3.LEFT
		_place_loose_branch(Hall.LANDING + Vector3.LEFT * 1.22, -sideways * 2.6)
	var baseline := branch.global_position
	var camera_clear := true
	var saw_original_failure_time := false
	var saw_exception := false
	var previous_eye := camera.global_position
	while sequence.playing():
		var time := sequence.elapsed
		await fixture.advance(1)
		if sequence.playing():
			saw_original_failure_time = saw_original_failure_time or sequence.elapsed >= 64.0667
			saw_exception = saw_exception or escape.player.get_collision_exceptions().has(branch)
			camera_clear = camera_clear and sequence.prop_clearance.camera_clear(previous_eye, camera.global_position)
			previous_eye = camera.global_position
			if sequence.elapsed == time and sequence.prop_safety_holds > 12:
				break
	var ticks := Engine.get_physics_frames() - zero
	print("P03 late ", direct, " landed=", sequence.boss_ready, " holds=", sequence.prop_safety_holds,
		" elapsed=", sequence.elapsed, " prop=", branch.global_position, " observed=", saw_original_failure_time)
	_check(sequence.boss_ready and camera_clear and saw_exception and saw_original_failure_time
		and sequence.prop_safety_holds == 0 and absf(ticks / 60.0 - 93.15) < 0.018
		and branch.global_position.distance_to(baseline) > 0.5
		and safe.state.meter_value(&"health") == 40.0 and _restored_physics(branch, before_exceptions),
		"P03: %s clears the running throw without camera clipping, interruption or extra damage"
		% ("The 64.07 s reproduction" if direct else "A moving late entrant"))
	if sequence.playing():
		store.retry(Milestones.CP8)


func _check_pending_skip(branch: RigidBody3D, before_exceptions: Array[PhysicsBody3D]) -> void:
	store.retry(Milestones.CP8)
	if not await _await_playback():
		_check(false, "P03: The pending-skip fixture starts the cinematic")
		return
	_place_loose_branch(Hall.LANDING)
	_send_enter(true)
	await fixture.advance(47)
	_send_enter(false)
	var pending: bool = sequence.playing() and sequence.skip_requested and not store.has_checkpoint(Milestones.CP9)
	for tick in 210:
		if not sequence.playing():
			break
		await fixture.advance(1)
	_check(pending and sequence.boss_ready and branch.global_position.distance_to(wada.to_global(Hall.LANDING)) > 0.75
		and _restored_physics(branch, before_exceptions), "P03: Eligible skip waits for the late prop and releases at a clear CP9")


func _check_fixed_blocker(branch: RigidBody3D, before_exceptions: Array[PhysicsBody3D]) -> void:
	store.retry(Milestones.CP8)
	var fixed := _fixture_fixed(Hall.LANDING + Vector3.UP * 0.51, Vector3(0.38, 1.0, 0.38))
	await fixture.advance(36)
	_check(sequence.obstructed and not sequence.playing() and sequence.obstruction_hint.visible
		and fixed.position.is_equal_approx(Hall.LANDING + Vector3.UP * 0.51)
		and not store.has_checkpoint(Milestones.CP9) and _restored_physics(branch, before_exceptions),
		"P03: Fixed collision still blocks unsafe entry and remains fixed")
	fixed.queue_free()
	await fixture.advance(2)
	store.retry(Milestones.CP8)
	_place_loose_branch(Hall.LANDING)
	var started := await _await_playback()
	if not started:
		_check(false, "P03: Active fixed-obstruction fixture starts after branch displacement")
		return
	await _seek(Cinematic.IMPACT_AT + 0.12)
	var had_exception := escape.player.get_collision_exceptions().has(branch)
	fixed = _fixture_fixed(Path.LANDING + Vector3.UP, Vector3(0.42, 2.0, 0.42))
	await fixture.advance(8)
	_check(had_exception and sequence.obstructed and not sequence.playing()
		and not store.has_checkpoint(Milestones.CP9) and _restored_physics(branch, before_exceptions),
		"P03: A fixed obstruction interrupts unsafe movement and clears active player exceptions")
	fixed.queue_free()
	await fixture.advance(2)


func _fixture_fixed(local: Vector3, size: Vector3) -> StaticBody3D:
	var fixed := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	fixed.add_child(collision)
	wada.add_child(fixed)
	fixed.position = local
	fixed.force_update_transform()
	return fixed


func _check_trigger_prop(branch: RigidBody3D, before_exceptions: Array[PhysicsBody3D]) -> void:
	store.retry(Milestones.CP8)
	fixture.place_player(wada.to_global(Path.LAUNCH + Vector3(0.0, 0.035, -0.83)))
	_place_loose_branch(Path.LAUNCH)
	var origin := branch.global_position
	await fixture.advance(180)
	_check(not sequence.playing() and not sequence.obstructed and origin.distance_to(branch.global_position) > 0.55,
		"P03: A prop on the entry marker clears before Rutvik has to step onto it")
	var walked := await _walk_toward(wada.to_global(Path.LAUNCH), 85, false, sequence.playing)
	var started := await _await_playback()
	_check(walked and started and sequence.elapsed < 0.15, "P03: The usual entry condition starts playback after preparation")
	store.retry(Milestones.CP8)
	_check(_restored_physics(branch, before_exceptions), "P03: CP8 Retry during an active attempt releases temporary exceptions")


func _check_alternate_direction(branch: RigidBody3D, before_exceptions: Array[PhysicsBody3D]) -> void:
	store.retry(Milestones.CP8)
	_place_loose_branch(Hall.LANDING)
	# Occupy the usual side pocket, outside Rutvik and Bhakshi's paths.
	var side := Hall.LANDING + Vector3.LEFT * 1.0 + Vector3.UP * 0.30
	var fixed := _fixture_fixed(side, Vector3(0.26, 0.60, 0.26))
	var started := await _await_playback()
	var settled := wada.to_local(branch.global_position)
	print("P03 alternate clearance ", started, " local prop=", settled)
	_check(started and absf(settled.z - Hall.LANDING.z) > 0.22
		and fixed.position.is_equal_approx(side), "P03: A blocked side pocket selects an alternative verified direction")
	fixed.queue_free()
	store.retry(Milestones.CP8)
	_check(_restored_physics(branch, before_exceptions), "P03: Alternate displacement restores normal physics on Retry")


func _restored_physics(branch: RigidBody3D, prior: Array[PhysicsBody3D]) -> bool:
	return escape.player.get_collision_exceptions() == prior and branch.collision_layer == 1 \
		and branch.collision_mask == 1 and not branch.freeze and sequence.prop_clearance.exceptions.is_empty()
