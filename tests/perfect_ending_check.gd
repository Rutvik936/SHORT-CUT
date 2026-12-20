extends "res://tests/haveli_final_confrontation_check.gd"

const Perfect := preload("res://scripts/chapters/temple_perfect_ending.gd")
const ReturnRoute := Perfect.Route
const Sequence := Perfect.Presentation
const Marker := Perfect.Geometry
const Checkpoint := Perfect.Checkpoints
const IntroductionFixture := preload("res://tests/fixtures/startup_introduction_fixture.gd")
var ending: Perfect
var arrival_override := &""
var phase_c_completed := false
var phase_c2_mode := ""
const C2_MODES := ["--c2-progression", "--c2-rewind", "--c2-rendered"]
# The exterior line-of-sight stance from the Phase A seller probe.
const PUNCH_STANCE := Vector3(3.65, 0, -81.25)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for mode: String in C2_MODES:
		if mode in args:
			phase_c2_mode = mode
	if "--inspect-toilet-perfect" in args:
		arrival_override = Sleep.TOILET_ROUTE
	if not await _setup_boss():
		await _perfect_finish()
		return
	ending = fixture.room.get_node("TemplePerfectEnding")
	if not phase_c2_mode.is_empty():
		await _run_c2()
		return
	if not await _play_final_confrontation():
		_check(false, "Real B11.6 defeat reached the PERFECT controller")
		await _perfect_finish()
		return
	var progression := "--progression" in args
	var matrix := "--checkpoint-matrix" in args
	var rendered := "--rendered-ending-check" in args
	var presenter := ending.presentation
	var liberation_ready: bool = store.has_checkpoint(Checkpoint.CP13) and presenter.kind == &"souls"
	_check(liberation_ready, "Real defeat saves CP13 before presentation")
	_check(store._participants.keys().back() == &"perfect_ending" and not store.retry(Checkpoint.CP12),
		"PERFECT restores last and keeps CP12 Retry locked")
	_check(presenter.duration == 33.40 and is_instance_valid(presenter.group) and presenter.group.instance_count == 98
		and is_instance_valid(presenter.father) and presenter.shot.current,
		"Liberation owns the live camera and contains 98 plus the father")
	if not liberation_ready:
		await _perfect_finish()
		return
	if progression or matrix:
		_check_liberation_setup()
	if "--inspect-liberation" in args:
		current_scene = fixture.room
		return
	if "--startup-check" in args:
		await fixture.advance(40)
		_check(root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility",
			"Rendered 1280 × 720 Compatibility startup")
		_check(presenter.layers.visible and presenter.shot.current, "Rendered liberation presentation is active")
		await _perfect_finish()
		return
	var bike: Perfect.Bike = safe.bike
	var parked := bike.global_transform
	var id := bike.get_instance_id()
	if matrix:
		await _retry_liberation()
	if progression:
		await _watch_liberation()
	else:
		await fixture.advance(2010)
	_check(ending.souls_freed == 99 and ending.father_message and store.has_checkpoint(Checkpoint.CP14)
		and camera.current and escape.player.is_physics_processing(), "Liberation completes once and returns player controls")
	var can := ending.route.canister
	if not is_instance_valid(can):
		_check(false, "CP14 creates the final canister")
		await _perfect_finish()
		return
	var can_id := can.get_instance_id()
	_check(bike.global_transform.is_equal_approx(parked) and can.remaining_fuel == 20.0
		and haveli.arrival_gate.collision_layer == 0 and not safe.jungle.daylight_active
		and not fixture.room.get_node("TempleDawn").active, "Victory opens the exit without moving the Bullet or activating SURVIVED")
	_check(store.retry(Checkpoint.CP14) and ending.route.canister.get_instance_id() == can_id
		and ending.souls_freed == 99 and final_stage.stage == Target.DEFEATED, "CP14 Retry preserves the canister and permanent defeat")
	if matrix:
		await _check_liberation_skip()
	if "--inspect-perfect" in args or "--inspect-toilet-perfect" in args:
		current_scene = fixture.room
		return
	if progression:
		await _check_production_exit()
		await _check_canister_recovery()
		_check(store.retry(Checkpoint.CP14), "Restore the genuine CP14 before the fuel matrix")
		await fixture.advance(8)
		await _check_bullet_recovery()
		_check(store.retry(Checkpoint.CP14), "Restore the unmodified CP14 bike and canister after recovery probes")
		await fixture.advance(8)
	await _fuel_and_temple(progression or "--inspect-ending" in args)
	if "--smoke" in args or progression or matrix or rendered or "--inspect-ending" in args:
		await _advance_farewells("--inspect-ending" in args or rendered, progression)
		if "--inspect-ending" in args and ending.presentation.kind == &"ending":
			current_scene = fixture.room
			return
		_check(ending.phase == Perfect.Phase.ENDING and store.has_checkpoint(Checkpoint.CP18),
			"Fixture reached the ending presentation")
		print("PHASE_B2_CHECKPOINTS ", JSON.stringify({
			"saved": store._checkpoints.keys(), "cp18": store.has_checkpoint(Checkpoint.CP18),
			"final_gate_accepted": ending.final_gate_accepted, "presentation": ending.presentation.kind,
		}))
	if rendered:
		if ending.phase == Perfect.Phase.ENDING:
			await _watch_rendered_ending()
		else:
			await _perfect_finish()
		return
	if matrix and ending.phase == Perfect.Phase.ENDING:
		await _check_checkpoint_matrix()
		_check(store.retry(Checkpoint.CP8) and ending.phase == Perfect.Phase.IDLE
			and Checkpoint.PERFECT_IDS.all(func(cp): return not store.has_checkpoint(cp))
			and not safe.jungle.perfect_peace and not is_instance_valid(ending.route.geometry)
			and haveli.arrival_gate.collision_layer == 1 and bike.fuel_consumption_enabled,
			"Explicit CP8 rewind removes PERFECT state")
		phase_c_completed = true
	_check(bike.get_instance_id() == id, "The original Bullet is the only motorcycle used")
	if progression:
		phase_c_completed = store.has_checkpoint(Checkpoint.CP18)
		await _check_seller_presentations()
		for route_name: StringName in [Haveli.Mother.MOTHER_ROUTE, Sleep.TOILET_ROUTE]:
			await _restart_for_exit(route_name)
	if progression or matrix:
		_check(phase_c_completed, "Phase C fixture reached the explicit mode completion boundary")
	await _perfect_finish()


func _reach_arrival(selected: StringName) -> bool:
	var route_name := selected if arrival_override.is_empty() else arrival_override
	if not await super._reach_arrival(route_name):
		return false
	if route_name == Sleep.TOILET_ROUTE:
		# The inherited boss setup otherwise stages the main doorway to trigger wake-up.
		var entered := await _walk_to_blackout()
		await fixture.advance(132)
		var ready: bool = entered and haveli.completed and store.has_checkpoint(Checkpoint.CP7)
		_check(ready, "Toilet arrival walks the actual side approach and wakes at CP7")
		return ready
	return true


func _run_c2() -> void:
	if phase_c2_mode != "--c2-rendered":
		_check_pre_victory()
	if not await _play_final_confrontation():
		_check(false, "Phase C.2 prerequisite reaches real B11.6 defeat")
		await _perfect_finish()
		return
	if phase_c2_mode != "--c2-rendered":
		_check_liberation_setup()
	await fixture.advance(2020)
	var available: bool = store.has_checkpoint(Checkpoint.CP14) and is_instance_valid(ending.route.canister)
	_check(available, "Phase C.2 reaches real victory and the final canister at CP14")
	if not available:
		await _perfect_finish()
		return
	match phase_c2_mode:
		"--c2-progression":
			var retry_for_nearest: bool = store.retry(Checkpoint.CP14)
			_check(retry_for_nearest, "CP14 restores the initial state for the nearest-candidate probe")
			if retry_for_nearest:
				await fixture.advance(8)
				await _check_live_recovery(false)
			var retry_for_fallback: bool = store.retry(Checkpoint.CP14)
			_check(retry_for_fallback, "CP14 restores the initial state for the no-candidate probe")
			if retry_for_fallback:
				await fixture.advance(8)
				await _check_live_recovery(true)
			if not store.retry(Checkpoint.CP14):
				_check(false, "CP14 prerequisite restores an empty-handed refuelling setup")
				await _perfect_finish()
				return
			await fixture.advance(8)
			await _fuel_and_temple(false)
			# Seed only earlier seller history. The farewell and checkpoint still require E and normal playback.
			ending.tapri_flags = {"punch_recorded": true, "shop_closed": true}
			await _advance_farewells(true, true)
			_check(store.has_checkpoint(Checkpoint.CP18) and ending.phase == Perfect.Phase.ENDING,
				"Continuous return reaches CP18 and enters the ending presentation")
			await _restart_for_exit(Sleep.TOILET_ROUTE)
		"--c2-rewind":
			await _check_cp8_rewind()
		"--c2-rendered":
			await _fuel_and_temple(false)
			await _advance_farewells(true)
			if ending.phase == Perfect.Phase.ENDING and store.has_checkpoint(Checkpoint.CP18):
				await _check_ending_focus_and_skip()
			else:
				_check(false, "Rendered focus and skip fixture reaches CP18")
	print("PHASE_C2_COMPLETED ", phase_c2_mode)
	await _perfect_finish()


func _play_final_confrontation() -> bool:
	final_stage = chapter.final_confrontation
	if "--progression" in OS.get_cmdline_user_args():
		ending._accept_defeat({})
		_check(ending.phase == Perfect.Phase.IDLE and not store.has_checkpoint(Checkpoint.CP13),
			"Malformed victory signal cannot start the PERFECT route")
	await _complete_opening()
	await fixture.advance(18)
	await _start_handoff()
	if not await _wait_stage(Target.MOBILE_PRAYER, 900):
		return false
	Input.action_press(Boss.Prayer.ACTION)
	var weak := await _wait_stage(Target.AWAIT_GRAB, 1400)
	Input.action_release(Boss.Prayer.ACTION)
	if not weak or not await _approach():
		return false
	await _press_interact()
	if not await _wait_stage(Target.GRIP_PRAYER, 550):
		return false
	Input.action_press(Boss.Prayer.ACTION)
	var defeated := await _wait_stage(Target.DEFEATED, 1500)
	Input.action_release(Boss.Prayer.ACTION)
	await fixture.advance(8)
	return defeated


func _check_liberation_setup() -> void:
	var presenter := ending.presentation
	if not is_instance_valid(presenter.stage_set):
		_check(false, "Liberation has live camera and father stage data")
		return
	var before := presenter.stage_set
	ending._accept_defeat(final_stage.completion_payload)
	_check(presenter.stage_set == before and ending.souls_freed == 0 and not ending._queued,
		"Duplicate victory signal preserves the active liberation")
	var aim: Node3D = before.get_node("WideAim")
	var origin: Node3D = before.get_node("WideOrigin")
	var father_mark: Node3D = before.get_node("FatherFeet")
	var world_scale := maxf(1.0, wada.global_position.abs().length())
	var ulp := pow(2.0, floorf(log(world_scale) / log(2.0)) - 23.0)
	# Two world-coordinate ULPs cover the float32 transform and inverse through the rotated Wada.
	var tolerance := 2.0 * ulp
	_check(before.get_parent() == wada, "Liberation markers belong to the active Wada")
	_check(_measure_soul_mark("camera origin", Vector3(0, 5.75, 4.95), origin, tolerance)
		and presenter.shot.global_position.distance_to(origin.global_position) <= tolerance, "Live wide camera uses the approved origin")
	var direction := (aim.global_position - origin.global_position).normalized()
	_check(_measure_soul_mark("Aim B", Vector3(0, 1.75, 8.40), aim, tolerance)
		and (-presenter.shot.global_basis.z).distance_to(direction) <= tolerance / origin.global_position.distance_to(aim.global_position),
		"Live camera points at the approved Aim B")
	_check(_measure_soul_mark("father feet", Vector3(-4.30, 0, 10.70), father_mark, tolerance)
		and presenter.father.global_position.distance_to(father_mark.global_position + Vector3.UP * 0.75) <= tolerance,
		"Father uses the approved wide-scene placement")
	print("PHASE_C2_FOV ", JSON.stringify({"expected": 60.0, "actual": presenter.shot.fov,
		"difference": presenter.shot.fov - 60.0, "world_float32_ulp_m": ulp}, "", true, true))
	_check(presenter.shot.fov == 60.0, "Live wide camera uses 60-degree FOV")
	_check(Perfect.PEACE_SYSTEMS.all(func(system): return not fixture.room.get_node(system).is_physics_processing())
		and safe.jungle.perfect_peace and not boss.mic.enabled(), "Victory suspends nighttime schedulers and prayer capture")


func _measure_soul_mark(label: String, expected: Vector3, marker: Node3D, tolerance: float) -> bool:
	var actual := wada.to_local(marker.global_position)
	var delta := actual - expected
	print("PHASE_C2_MARK ", JSON.stringify({"mark": label, "expected": [expected.x, expected.y, expected.z],
		"actual": [actual.x, actual.y, actual.z], "delta": [delta.x, delta.y, delta.z],
		"authored_delta_m": marker.position.distance_to(expected), "tolerance_m": tolerance}, "", true, true))
	return marker.position == expected and maxf(absf(delta.x), maxf(absf(delta.y), absf(delta.z))) <= tolerance


func _check_pre_victory() -> void:
	var bike: Perfect.Bike = safe.bike
	var baseline: Dictionary = store._checkpoints[Checkpoint.CP8].world.jungle.bike
	_check(ending.phase == Perfect.Phase.IDLE and not safe.jungle.perfect_peace and not haveli.perfect_victory
		and not haveli.perfect_exit_open and ending.souls_freed == 0, "Pre-victory PERFECT flags and exit are inactive")
	_check(not is_instance_valid(ending.route.geometry) and not is_instance_valid(ending.route.canister)
		and not ending.route.refuel_complete and bike.fuel_consumption_enabled == baseline.fuel_consumption,
		"Pre-victory world has no PERFECT geometry, canister or fuel override")
	_check(not ending.pandit_farewell and not ending.seller_farewell and not ending.final_gate_accepted
		and store.latest_perfect().is_empty(), "Pre-victory farewells, final gate and PERFECT checkpoints are inactive")
	print("PHASE_C2_PRE_VICTORY ", JSON.stringify({"ordinary_consumption": bike.fuel_consumption_enabled,
		"saved_consumption": baseline.fuel_consumption, "refuel_complete": ending.route.refuel_complete}))


func _watch_liberation() -> void:
	var presenter := ending.presentation
	var spoken: Array[String] = []
	var starts: Array[float] = []
	var previous := ""
	for i in 2050:
		if presenter.kind != &"souls":
			break
		var line: String = safe.subtitle.text
		if not line.is_empty() and line != previous:
			spoken.append(line)
			starts.append(presenter.elapsed)
		previous = line
		await fixture.advance(1)
	_check(spoken == Sequence.FATHER_LINES and _on_timeline(starts, [11.20, 14.80, 16.70, 22.90, 27.90]),
		"Father's five approved lines play in order at their configured beats")
	print("PHASE_C_FATHER ", JSON.stringify({"starts": starts, "lines": spoken.size()}))


func _on_timeline(observed: Array[float], expected: Array) -> bool:
	if observed.size() != expected.size():
		return false
	for i in observed.size():
		if absf(observed[i] - float(expected[i])) > 2.0 * TICK:
			return false
	return true


func _retry_liberation() -> void:
	await fixture.advance(60)
	var saved: Dictionary = store._checkpoints[Checkpoint.CP13]
	_check(store.retry(Checkpoint.CP13), "CP13 Retry accepted during unfinished liberation")
	_check(safe.state.snapshot() == saved.run and ending.souls_freed == 0 and not ending.father_message
		and final_stage.stage == Target.DEFEATED and not is_instance_valid(ending.route.canister),
		"CP13 restores meters and inventory without reviving Bhakshi or creating the canister")
	await fixture.advance(3)
	_check(ending.presentation.kind == &"souls" and ending.presentation.elapsed < 0.08
		and ending.presentation.group.instance_count == 98, "CP13 restarts the full liberation from its opening")


func _check_liberation_skip() -> void:
	var can_id := ending.route.canister.get_instance_id()
	var playback_state: Dictionary = safe.state.snapshot()
	var presenter := ending.presentation
	if not store.retry(Checkpoint.CP13):
		_check(false, "Retry permits a subsequent viewing of liberation")
		return
	await fixture.advance(5)
	_send_enter(true)
	await fixture.advance(38)
	_check(presenter.kind == &"souls" and presenter.hold < 0.75, "Less than 0.75 s of Enter cannot skip a subsequent viewing")
	await fixture.advance(12)
	_send_enter(false)
	var key_skipped: bool = presenter.kind == &"" and store.has_checkpoint(Checkpoint.CP14)
	_check(key_skipped, "Holding Enter completes the subsequent liberation after its 0.75 s threshold")
	if not key_skipped:
		await fixture.advance(2020)
	_check(ending.souls_freed == 99 and ending.father_message and camera.current
		and ending.route.canister.get_instance_id() == can_id and ending.route.canister.remaining_fuel == 20.0
		and safe.state.snapshot() == playback_state and not is_instance_valid(safe.interaction.carried_prop)
		and safe.interaction._pending_actions.is_empty(), "Liberation's two completion paths restore the same gameplay state")


func _check_checkpoint_matrix() -> void:
	var before_id := ending.route.canister.get_instance_id()
	var bike_id: int = safe.bike.get_instance_id()
	for cp in [Checkpoint.CP18, Checkpoint.CP17, Checkpoint.CP16, Checkpoint.CP15, Checkpoint.CP14]:
		if not store.has_checkpoint(cp):
			_check(false, "Missing real checkpoint: " + cp)
			continue
		var saved: Dictionary = store._checkpoints[cp]
		var expected: Dictionary = saved.world[&"perfect_ending"]
		if not store.retry(cp):
			_check(false, "Retry accepted for " + cp)
			continue
		var actual := ending._capture()
		_check(safe.state.snapshot() == saved.run and actual.pose.is_equal_approx(expected.pose)
			and actual.view.is_equal_approx(expected.view) and actual.crouched == expected.crouched,
			"Retry restores saved vitals, inventory, karma and stance at " + cp)
		_check(actual.bike.pose.is_equal_approx(expected.bike.pose) and actual.bike.mode == expected.bike.mode
			and actual.bike.fuel == expected.bike.fuel and actual.bike.engine == expected.bike.engine
			and actual.bike.fallen == expected.bike.fallen and safe.bike.get_instance_id() == bike_id,
			"Retry restores saved Bullet pose, ignition, fuel and fallen state at " + cp)
		_check(actual.route.canister == expected.route.canister and ending.route.canister.get_instance_id() == before_id
			and actual.route.refuel_complete == expected.route.refuel_complete and actual.held == expected.held
			and actual.souls == expected.souls and actual.father == expected.father and actual.start == expected.start
			and actual.pandit == expected.pandit and actual.seller == expected.seller and actual.gate == expected.gate
			and final_stage.stage == Target.DEFEATED and is_instance_valid(ending.route.geometry),
			"Retry preserves canister identity and value, victory geometry and progression at " + cp)
		await fixture.advance(4)
		if cp == Checkpoint.CP15:
			_check(ending.presentation.kind == &"temple_travel", "CP15 Retry resumes temple travel after ignition")
		elif cp == Checkpoint.CP18:
			_check(ending.presentation.kind == &"ending" and ending.presentation.elapsed < 0.10,
				"CP18 Retry restarts ending presentation")


func _check_cp8_rewind() -> void:
	var saved: Dictionary = store._checkpoints.get(Checkpoint.CP8, {})
	var original_bike: Perfect.Bike = safe.bike
	var lost_canister_id := ending.route.canister.get_instance_id()
	var before_checkpoints: Array = store._checkpoints.keys()
	var restored: bool = not saved.is_empty() and store.retry(Checkpoint.CP8)
	_check(restored, "Explicit rewind accepts the original CP8 snapshot")
	if not restored:
		return
	# Run-state and authored pose are sampled synchronously, before normal meter updates.
	var actual_run: Dictionary = safe.state.snapshot()
	var captured_player: Transform3D = saved.world.jungle.player
	var expected_pose: Transform3D = inquiry.retry_pose()
	var actual_pose: Transform3D = escape.player.global_transform
	var expected_haveli: Dictionary = saved.world.haveli_arrival
	var expected_inquiry: Dictionary = expected_haveli.progress.investigation
	var actual_inquiry: Dictionary = inquiry.capture()
	var actual_bike: Dictionary = original_bike.capture_checkpoint()
	var expected_bike: Dictionary = saved.world.jungle.bike
	var actual_meters: Dictionary = actual_run.meters
	var expected_meters: Dictionary = saved.run.meters
	_check(actual_pose.is_equal_approx(expected_pose), "CP8 places Rutvik at the approved investigation Retry marker")
	_check(camera.rotation.is_zero_approx() and escape.player.crouched == expected_haveli.crouched,
		"CP8 restores the expected camera view and saved stance")
	for meter: StringName in [&"health", &"fear", &"stamina", &"bladder"]:
		_check(is_equal_approx(float(actual_meters[meter]), float(expected_meters[meter])), "CP8 restores saved " + String(meter))
	_check(actual_run.inventory == saved.run.inventory and actual_run.claimed_sources == saved.run.claimed_sources,
		"CP8 restores inventory and reward claims")
	_check(actual_run.karma == saved.run.karma, "CP8 restores karma")
	_check(inquiry.complete and actual_inquiry.collected == expected_inquiry.collected
		and actual_inquiry.unlocked == expected_inquiry.unlocked and actual_inquiry.read == expected_inquiry.read,
		"CP8 restores investigation completion, keys and readings")
	_check(final_stage.stage != Target.DEFEATED and not haveli.exploration.peaceful and boss.stage == Boss.Stage.DORMANT,
		"CP8 restores the pre-victory Bhakshi and Haveli state")
	_check(safe.bike == original_bike and actual_bike.pose.is_equal_approx(expected_bike.pose)
		and actual_bike.mode == expected_bike.mode and actual_bike.engine == expected_bike.engine
		and actual_bike.fallen == expected_bike.fallen and actual_bike.fuel == expected_bike.fuel,
		"CP8 restores the same Bullet with its saved pose and operating state")
	_check(actual_bike.fuel_consumption == expected_bike.fuel_consumption, "CP8 restores the snapshot's ordinary fuel-consumption setting")
	_check(ending.phase == Perfect.Phase.IDLE and not ending.route.refuel_complete and ending.souls_freed == 0
		and not ending.pandit_farewell and not ending.seller_farewell and not ending.final_gate_accepted
		and not safe.jungle.perfect_peace and not haveli.perfect_victory, "CP8 clears PERFECT and farewell flags")
	_check(not is_instance_valid(ending.route.geometry) and not haveli.perfect_exit_open
		and haveli.arrival_gate.collision_layer == 1, "CP8 removes victory geometry and closes the arrival seal")
	_check(not is_instance_valid(ending.route.canister), "CP8 clears the final canister reference")
	_check(ending.presentation.lease.is_empty() and ending.presentation.kind.is_empty() and camera.current
		and escape.player.is_physics_processing() and safe.interaction.is_physics_processing(), "CP8 releases the cinematic lease")
	_check(store.has_checkpoint(Checkpoint.CP8) and store.latest_perfect().is_empty()
		and not store.has_checkpoint(Checkpoint.CP9) and not store.has_checkpoint(Checkpoint.CP12),
		"CP8 retains investigation and clears later checkpoint availability")
	await fixture.advance(3)
	_check(not is_instance_id_valid(lost_canister_id), "The old final canister is freed after CP8")
	print("PHASE_C2_CP8 ", JSON.stringify({"snapshot_pose": str(captured_player), "retry_marker": str(expected_pose),
		"actual_pose": str(actual_pose), "snapshot_view": str(saved.world.jungle.camera), "actual_view": str(camera.rotation),
		"stance_saved": expected_haveli.crouched, "stance_actual": escape.player.crouched,
		"meters_saved": expected_meters, "meters_actual": actual_meters, "inventory_saved": saved.run.inventory,
		"inventory_actual": actual_run.inventory, "karma_saved": saved.run.karma, "karma_actual": actual_run.karma,
		"investigation_saved": str(expected_inquiry), "investigation_actual": str(actual_inquiry),
		"bhakshi_stage": final_stage.stage, "boss_stage": boss.stage, "bike_id": original_bike.get_instance_id(),
		"bike_saved": str(expected_bike), "bike_actual": str(actual_bike), "perfect_phase": ending.phase,
		"victory_geometry": is_instance_valid(ending.route.geometry), "final_canister": is_instance_valid(ending.route.canister),
		"cinematic_lease_empty": ending.presentation.lease.is_empty(), "checkpoints_before": before_checkpoints,
		"checkpoints_after": store._checkpoints.keys()}))


func _restart_for_exit(selected: StringName) -> void:
	ending._new_run()
	final_stage.reset()
	boss.restore({})
	sequence.cancel()
	await fixture.cleanup()
	arrival_override = selected
	if not await _setup_boss():
		_check(false, "Could not enter the actual Wada route for " + selected)
		return
	ending = fixture.room.get_node("TemplePerfectEnding")
	if selected == Sleep.TOILET_ROUTE:
		_check(haveli.route == selected and store.has_checkpoint(Checkpoint.CP8),
			"Toilet investigation earns CP8 through production readings and keys")
	_check(ending.phase == Perfect.Phase.IDLE and Checkpoint.PERFECT_IDS.all(func(cp): return not store.has_checkpoint(cp)),
		"Fresh run starts with no prior PERFECT state for " + selected)
	if not await _play_final_confrontation():
		_check(false, "Production defeat handoff for " + selected)
		return
	await fixture.advance(2020)
	_check(haveli.route == selected and store.has_checkpoint(Checkpoint.CP14), "Real victory opens exit for " + selected)
	if store.has_checkpoint(Checkpoint.CP14):
		await _check_production_exit()


func _check_production_exit() -> void:
	var route := ending.route
	var can := route.canister
	var geometry := route.geometry
	var label := String(haveli.route)
	var toilet := haveli.route == Sleep.TOILET_ROUTE
	_check(haveli.perfect_exit_open and haveli.arrival_gate.collision_layer == 0
		and geometry.get_node("StaticJeepBed") is StaticBody3D
		and not geometry.get_node("StaticJeepBed").has_method("begin_use"), label + " opens the victory seal beside a non-drivable Jeep")
	if toilet:
		var west: StaticBody3D = geometry.get_node("ToiletRockyLowerWest")
		var east: StaticBody3D = geometry.get_node("ToiletRockyLowerEast")
		var west_size: Vector3 = west.get_child(1).shape.size
		var east_size: Vector3 = east.get_child(1).shape.size
		_check(absf(east_size.z - west_size.z - 0.25) < 0.001
			and west_size.is_equal_approx(Vector3(0.09, 1.22, 6.711072)), "Production toilet west guard has the 0.25 m setback")
	var socket := can.get_instance_id()
	# A controlled interior start isolates the production exit from the pre-victory approach.
	await _probe_pose(wada.to_global(Vector3(6.5, 0, 1.55)), wada.to_global(Vector3(6.5, 1.6, 0)))
	var entry: Array[Vector3] = [wada.to_global(Vector3(6.5, 0, 0.35)), Vector3(18.18, 11.75, -1673.50),
		Vector3(20.45, 11.75, -1673.50), Vector3(22.70, 11.75, -1672.46),
		Vector3(22.62, 11.75, -1670.95), Vector3(22.90, 11.75, -1669.10)]
	var walked := await _walk_sample(label + "/Jeep", entry)
	_check(walked.reached and walked.eye_hits == 0 and walked.supported == walked.ticks,
		label + " reaches the Jeep on supported walkable geometry")
	camera.look_at(can.global_position)
	var hit: bool = safe.interaction._target(-1.0, true) == can
	await _press_interact()
	var picked: bool = hit and safe.interaction.carried_prop == can and can.get_instance_id() == socket
	_check(picked, label + " collects the original final canister using E")
	if not picked:
		return
	var departure: Array[Vector3] = []
	if toilet:
		departure.assign([Vector3(22.60, 11.75, -1667.64), Vector3(23.57, 11.75, -1667.05),
			Vector3(23.70, 11.75, -1666.56), Vector3(23.30, 9.90, -1660.82),
			Vector3(21.70, 7.593554, -1654.45), Vector3(20.65, 7.548862, -1654.10)])
	else:
		departure.assign([Vector3(22.96, 11.75, -1671.42), Vector3(21.85, 11.75, -1672.93),
			Vector3(20.75, 11.76, -1673.23), Vector3(20.46, 11.79, -1672.45), Vector3(20.34, 11.90, -1668.80)])
		var deck := haveli.wada_approach
		for i in range(deck.course.size() - 3, -1, -1):
			departure.append(deck.to_global(deck.course[i]))
		departure.append_array([Vector3(20.30, 7.7, -1647), Vector3(17.60, 7.7, -1647), Vector3(17.15, 7.7, -1644),
			Vector3(18.35, 7.882823, -1644), Vector3(19.05, 8.10, -1644), Vector3(20.65, 8.10, -1644),
			Vector3(21.55, 7.550001, -1644), Vector3(24.20, 7.55, -1644.32)])
	var released: Array[bool] = []
	var record_release := func(_prop, _release_velocity: Vector3): released.append(true)
	safe.interaction.prop_released.connect(record_release)
	var carried := await _walk_sample(label + "/Rocky Passage", departure, can)
	safe.interaction.prop_released.disconnect(record_release)
	print("PHASE_C2_CARRY ", JSON.stringify({"route": label, "forced_drops": released.size(),
		"same_canister": is_instance_valid(can) and can.get_instance_id() == socket, "remaining": can.remaining_fuel}))
	_check(carried.reached and carried.eye_hits == 0 and carried.supported == carried.ticks
		and (not toilet or carried.grounded == carried.ticks)
		and carried.hidden == 0 and carried.not_held == 0 and released.is_empty()
		and safe.interaction.carried_prop == can and can.get_instance_id() == socket and can.remaining_fuel == 20.0,
		label + " reaches Rocky Passage with the same visible 20-unit canister and no forced drop")


func _walk_sample(label: String, points: Array[Vector3], held: RigidBody3D = null) -> Dictionary:
	var player: CharacterBody3D = escape.player
	var space := player.get_world_3d().direct_space_state
	var excluded: Array[RID] = [player.get_rid()]
	if is_instance_valid(held):
		excluded.append(held.get_rid())
	var eye := SphereShape3D.new()
	eye.radius = 0.09
	var stats := {"label": label, "reached": true, "ticks": 0, "grounded": 0, "supported": 0,
		"eye_hits": 0, "hidden": 0, "not_held": 0, "metres": 0.0, "missed": ""}
	var previous := player.global_position
	Input.action_press(&"move_forward")
	for point in points:
		var reached := false
		for tick in 460:
			var offset := Vector2(point.x - player.global_position.x, point.z - player.global_position.z)
			if offset.length() < 0.19:
				reached = true
				break
			player.rotation.y = atan2(-offset.x, -offset.y)
			camera.rotation = Vector3.ZERO
			await fixture.advance(1)
			var feet := player.global_position
			stats.ticks += 1
			stats.metres += feet.distance_to(previous)
			previous = feet
			stats.grounded += int(player.is_on_floor())
			var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.12, feet - Vector3.UP * 0.22, 1, excluded)
			stats.supported += int(not space.intersect_ray(ray).is_empty())
			var eye_query := safe.interaction._shape_query(eye, Transform3D(Basis.IDENTITY, camera.global_position), 1, excluded) as PhysicsShapeQueryParameters3D
			stats.eye_hits += int(not space.intersect_shape(eye_query, 1).is_empty())
			if is_instance_valid(held):
				stats.hidden += int(not held.visible)
				stats.not_held += int(safe.interaction.carried_prop != held)
			if feet.y < point.y - 2.4:
				break
		if not reached:
			stats.reached = false
			stats.missed = str(point)
			break
	Input.action_release(&"move_forward")
	stats.end = str(player.global_position)
	print("PHASE_C_WALK ", JSON.stringify(stats))
	return stats


func _check_canister_recovery() -> void:
	if not store.retry(Checkpoint.CP14):
		_check(false, "CP14 available for isolated canister recovery")
		return
	await fixture.advance(8)
	var route := ending.route
	var can := route.canister
	var can_id := can.get_instance_id()
	# Fixtures place a lost canister below the world. Production samples and recovers it.
	can.remaining_fuel = 11.5
	can.freeze = false
	can.relocate(Transform3D(Basis.IDENTITY, Vector3(24, -3.0, -1669.0)))
	await fixture.advance(32)
	_check(can.global_position.is_equal_approx(Marker.CANISTER_SOCKET) and can.freeze
		and can.get_instance_id() == can_id and can.remaining_fuel == 11.5,
		"Canister loss without a sampled pose restores the same 11.5 units to the Jeep socket")
	can.relocate(Transform3D(Basis.IDENTITY, Vector3(23.3, 11.82, -1669.0)))
	can.freeze = false
	await fixture.advance(95)
	var sampled := route.last_canister_pose
	var have_sample := route.has_recovery_pose
	can.relocate(Transform3D(Basis.IDENTITY, Vector3(24, -3.0, -1669.0)))
	await fixture.advance(18)
	_check(have_sample and can.global_position.distance_to(sampled.origin) < 0.14
		and can.get_instance_id() == can_id and can.remaining_fuel == 11.5,
		"Canister recovery uses its sampled safe pose and keeps the same 11.5 units")


func _check_bullet_recovery() -> void:
	var bike: Perfect.Bike = safe.bike
	var route := ending.route
	var near := Vector3(-2.0938, 1.4655, -1566.147)
	bike.global_transform = Transform3D(Basis.IDENTITY, Vector3(-3.5938, 1.4699, -1566.147))
	bike.velocity = Vector3.ZERO
	await _probe_pose(near, bike.global_position + Vector3.UP * 0.92)
	await fixture.advance(18)
	var parked := bike.global_position
	_check(not route.can_offer_recovery(), "A normally accessible Bullet does not offer recovery")
	_send_action(&"drop_prop")
	await fixture.advance(5)
	Input.action_press(&"move_forward")
	await fixture.advance(27)
	Input.action_release(&"move_forward")
	var pushed := bike.global_position
	Input.action_press(&"move_back")
	await fixture.advance(65)
	Input.action_release(&"move_back")
	await fixture.advance(24)
	_check(bike.mode == Perfect.Bike.Mode.PUSHING and pushed.z < parked.z - 0.1 and bike.global_position.z > pushed.z + 0.1,
		"Normal G, W and S push and pull the Bullet")
	_send_action(&"drop_prop")
	await fixture.advance(8)
	var lift_pose := bike.global_position
	await _probe_pose(lift_pose + Vector3.RIGHT * 1.5, lift_pose + Vector3.UP * 0.92)
	bike.fallen = true
	var aimed: bool = safe.interaction._target() == bike
	var before: float = safe.state.meter_value(&"stamina")
	Input.action_press(&"interact")
	var ticks := 0
	var charged := 0.0
	while bike.fallen and ticks < 125:
		var prior: float = safe.state.meter_value(&"stamina")
		await fixture.advance(1)
		charged = maxf(charged, prior - float(safe.state.meter_value(&"stamina")))
		ticks += 1
	Input.action_release(&"interact")
	_check(aimed and not bike.fallen and absi(ticks - 120) <= 1 and absf(charged - 20.0) < 0.01
		and bike.global_position.distance_to(lift_pose) < 0.10,
		"Holding E lifts the original Bullet in two seconds for 20 stamina without relocation")
	print("PHASE_C_LIFT ", JSON.stringify({"aimed": aimed, "ticks": ticks, "before_stamina": before,
		"single_tick_stamina_cost": charged, "position": str(bike.global_position)}))
	# Controlled stuck-evidence input keeps this probe independent of road obstacles and player skill.
	route.stuck_push = true
	var old := bike.global_position
	var id := bike.get_instance_id()
	var eligible := route.can_offer_recovery()
	await _press_interact()
	var distance := old.distance_to(bike.global_position)
	_check(eligible and distance > 0.1 and distance <= 8.03 and bike.get_instance_id() == id
		and not route.recovery_failed and not route.stuck_push,
		"Explicit E recovers the same Bullet within the 8 m search from controlled stuck evidence")
	print("PHASE_C_RECOVERY ", JSON.stringify({"eligible": eligible, "distance": distance, "from": str(old),
		"to": str(bike.global_position), "rejected": route.recovery_failed}))
	_check(route._nearest_first(Vector2i(-1, 0), Vector2i(1, 0))
		and route._nearest_first(Vector2i(0, -1), Vector2i(0, 1))
		and route._nearest_first(Vector2i(0, 1), Vector2i(1, 1)),
		"Recovery comparator orders equal-distance candidates deterministically")


func _fixture_solid(parent: Node3D, label: String, position: Vector3, bounds: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = label
	var box := BoxShape3D.new()
	box.size = bounds
	var collision := CollisionShape3D.new()
	collision.shape = box
	body.add_child(collision)
	parent.add_child(body)
	body.global_position = position


func _check_live_recovery(no_candidate: bool) -> void:
	var bike: Perfect.Bike = safe.bike
	var route := ending.route
	var pad := Node3D.new()
	pad.name = "RecoveryFixtureOnly"
	fixture.room.add_child(pad)
	var origin := Vector3(50, 35, -1500)
	var label := "No-candidate pad" if no_candidate else "Clear recovery pad"
	_fixture_solid(pad, "TestSupport", origin - Vector3.UP * 0.20,
		Vector3(7, 0.40, 1.60) if no_candidate else Vector3(24, 0.40, 24))
	bike.global_transform = Transform3D(Basis.IDENTITY, origin + Vector3.UP * 0.035)
	bike.velocity = Vector3.ZERO
	bike._speed = 0.0
	var stance := origin + Vector3.RIGHT * 1.60
	await _probe_pose(stance, bike.global_position + Vector3.UP * 0.92)
	await fixture.advance(18)
	if not no_candidate:
		var parked := bike.global_position
		var normal_target := route.static_motorcycle_target()
		await fixture.advance(60)
		_check(normal_target and not route.can_offer_recovery() and bike.global_position.distance_to(parked) < 0.01,
			"An accessible Bullet offers no recovery and stays parked")
	_fixture_solid(pad, "TestPushBlocker", origin + Vector3(0, 0.72, -1.13), Vector3(3.3, 1.44, 0.20))
	await fixture.advance(4)
	_send_action(&"drop_prop")
	await fixture.advance(6)
	var pushing: bool = bike.mode == Perfect.Bike.Mode.PUSHING and safe.interaction.vehicle == bike
	_check(pushing, label + " enters real G push mode")
	var prior_time := 0.0
	var ticks := 0
	if pushing:
		Input.action_press(&"move_forward")
		while ticks < 310 and not route.stuck_push:
			prior_time = route._manual_time
			await fixture.advance(1)
			ticks += 1
		Input.action_release(&"move_forward")
	var detected := route.stuck_push and prior_time < 3.0 and route._manual_time >= 3.0 and route._manual_distance < 0.15
	print("PHASE_C2_STUCK ", JSON.stringify({"pad": label, "input_ticks": ticks, "prior_seconds": prior_time,
		"detected_seconds": route._manual_time, "window_distance": route._manual_distance, "detected": detected}))
	_check(detected, label + " detects stuck only after three seconds and less than 0.15 m of movement")
	_send_action(&"drop_prop")
	await fixture.advance(6)
	if not safe.interaction.has_vehicle():
		camera.look_at(bike.global_position + Vector3.UP * 0.92)
	var prior := bike.global_position
	var candidate := _expected_recovery(route, bike)
	var eligible := route.can_offer_recovery()
	_check(detected and eligible and not safe.interaction.has_vehicle(), label + " offers explicit E after the attempted push")
	await _press_interact()
	var moved := prior.distance_to(bike.global_position)
	print("PHASE_C2_RECOVERY ", JSON.stringify({"pad": label, "prior": str(prior), "after": str(bike.global_position),
		"candidate": str(candidate), "moved": moved, "eligible": eligible, "retry_offered": route.recovery_failed,
		"objective": safe.jungle.opening.objective.text}))
	if no_candidate:
		_check(not candidate.is_finite() and eligible and route.recovery_failed and moved < 0.01
			and safe.jungle.opening.objective.text.contains("Retry") and safe.bike == bike,
			"No valid candidate leaves the same Bullet in place and offers Retry")
	else:
		_check(candidate.is_finite() and eligible and not route.recovery_failed and not route.stuck_push
			and moved > 0.1 and moved <= 8.04 and bike.global_position.distance_to(candidate) < 0.08 and safe.bike == bike,
			"Explicit E chooses the deterministic nearest valid recovery candidate for the same Bullet")
	pad.queue_free()


func _expected_recovery(route: ReturnRoute, bike: Perfect.Bike) -> Vector3:
	var best := Vector3.INF
	var nearest := 257
	# Scan Z then X for the authored tie-break. Reuse only the production physics predicates.
	for z in range(-16, 17):
		for x in range(-16, 17):
			var radius_squared := x * x + z * z
			if radius_squared == 0 or radius_squared > 256 or radius_squared >= nearest:
				continue
			var point := bike.global_position + Vector3(float(x) * 0.5, 0, float(z) * 0.5)
			var floor_hit := route._floor(point, 0.61, 0.61)
			if floor_hit.is_empty() or absf(float(floor_hit.position.y) - bike.global_position.y) > 0.55:
				continue
			var pose := Transform3D(bike.global_basis, floor_hit.position + Vector3.UP * 0.06)
			if route._valid_departure(pose) and route._dismount_clear(pose):
				best = pose.origin
				nearest = radius_squared
	return best


func _probe_pose(point: Vector3, target: Vector3) -> void:
	fixture.place_player(point + Vector3.UP * 0.035)
	await fixture.advance(8)
	camera.look_at(target)


func _fuel_and_temple(matrix: bool) -> void:
	var bike: Perfect.Bike = safe.bike
	var hands = safe.interaction
	var initial_id := ending.route.canister.get_instance_id()
	bike.global_transform = Transform3D(Basis.IDENTITY, Vector3(-3.5938, 1.4699, -1566.147))
	bike.velocity = Vector3.ZERO
	bike._speed = 0.0
	await fixture.advance(17)
	var near := Vector3(-2.0938, 1.4655, -1566.147)
	if phase_c2_mode == "--c2-progression":
		await _check_fuel_rejections(bike, near)
	if matrix:
		await _probe_pose(near, near + Vector3.RIGHT * 3.0)
		await _press_interact()
		_check(not ending.route.refuel_complete and bike.fuel_consumption_enabled,
			"E without the final canister cannot enable unlimited fuel")
	var fuel_levels: Array[float] = [0.0]
	if matrix:
		fuel_levels.assign([20.0, 17.0, 0.0])
	for initial in fuel_levels:
		bike.fuel = initial
		hands.pick_up(ending.route.canister)
		if matrix:
			await _probe_pose(near, near + Vector3.RIGHT * 3.0)
			await _press_interact()
			_check(not ending.route.refuel_complete and bike.fuel == initial and bike.fuel_consumption_enabled,
				"E while looking away rejects refuelling at %.0f units" % initial)
		await _probe_pose(near, bike.global_position + Vector3.UP * 0.92)
		await _press_interact()
		_check(ending.route.refuel_complete and bike.fuel == 20.0 and not bike.fuel_consumption_enabled
			and ending.route.canister.remaining_fuel == initial
			and ending.route.canister.get_instance_id() == initial_id, "Manual E refuel at %.0f units" % initial)
		if matrix:
			print("PHASE_C_FUEL_CASE ", JSON.stringify({"before": initial, "after": bike.fuel,
				"canister": ending.route.canister.remaining_fuel, "unlimited": ending.route.refuel_complete,
				"same_canister": ending.route.canister.get_instance_id() == initial_id}))
		await _drop_final_canister(bike, initial_id, initial)
		if initial != 0:
			store.retry(Checkpoint.CP14)
			bike.global_position = Vector3(-3.5938, 1.4699, -1566.147)
			await fixture.advance(17)
	await _probe_pose(near, bike.global_position + Vector3.UP * 0.92)
	var mount := _mount_probe(bike)
	_check(mount.eligible, "The stationary, grounded, upright Bullet is the clear E mount target")
	await _press_interact()
	print("PHASE_B2_MOUNT_RESULT ", JSON.stringify({
		"mounted_original": hands.vehicle == bike, "mode": bike.mode,
		"held_prop": _node_path(hands.carried_prop), "ray_after_e": _node_path(hands._target(-1.0, true)),
		"recovery_failed": ending.route.recovery_failed,
	}))
	_check(hands.vehicle == bike, "E mounts the original Bullet after setting down the canister")
	var before_sunrise := bike.fuel
	_send_action(&"bike_engine")
	await fixture.advance(4)
	_check(ending.presentation.kind == &"sunrise" and bike.engine_running, "F starts the stationary Bullet and the 6.80 s sunrise")
	await fixture.advance(1145)
	_log_fuel("sunrise_and_temple_handover", bike, before_sunrise)
	_check(store.has_checkpoint(Checkpoint.CP15) and ending.phase == Perfect.Phase.TEMPLE
		and bike.global_position.distance_to(Marker.TEMPLE_ARRIVAL) < 0.10
		and camera.current and hands.vehicle == bike, "CP15 and the 12 s temple handover preserve the original mount")


func _check_fuel_rejections(bike: Perfect.Bike, near: Vector3) -> void:
	var route := ending.route
	var original := route.canister
	var hands = safe.interaction
	for sample in range(4):
		var level: float = [0.0, 20.0, 17.0, 0.0][sample]
		var label := "aimed at Bullet without canister" if sample == 0 else "looking away at %.0f units" % level
		bike.fuel = level
		if sample == 1:
			hands.pick_up(original)
		await _probe_pose(near, bike.global_position + Vector3.UP * 0.92 if sample == 0 else near + Vector3.RIGHT * 3.0)
		var target: Object = hands._target(ReturnRoute.REACH)
		var had_canister: bool = hands.carried_prop == original
		var fuel_before := bike.fuel
		var remainder := original.remaining_fuel
		var initial_drain := bike.fuel_consumption_enabled
		var refuel_before := route.refuel_complete
		await _press_interact()
		print("PHASE_C2_FUEL_REJECTION ", JSON.stringify({"case": label, "target": _node_path(target),
			"held": had_canister, "flag_before": refuel_before, "flag_after": route.refuel_complete,
			"drain_before": initial_drain, "drain_after": bike.fuel_consumption_enabled,
			"fuel_before": fuel_before, "fuel_after": bike.fuel, "can_before": remainder, "can_after": original.remaining_fuel,
			"same_canister": route.canister == original}))
		_check((target == bike and not had_canister if sample == 0 else target != bike and had_canister)
			and not refuel_before and not route.refuel_complete and initial_drain == bike.fuel_consumption_enabled
			and bike.fuel == fuel_before and original.remaining_fuel == remainder and route.canister == original,
			"Invalid E preserves the canister, petrol and dedicated refuel flag: " + label)
		if sample == 0 and hands.has_vehicle():
			await _press_interact()


func _drop_final_canister(bike: Perfect.Bike, expected_id: int, expected_fuel: float) -> void:
	var hands = safe.interaction
	var can := ending.route.canister
	var player: CharacterBody3D = escape.player
	camera.look_at(player.global_position + Vector3(2.0, 0.30, 0.0))
	var clear := false
	if hands.carried_prop == can and hands._update_carry_pose():
		var drop := can.global_position
		var from_bike := Vector2(drop.x - bike.global_position.x, drop.z - bike.global_position.z)
		var excluded: Array[RID] = [player.get_rid(), can.get_rid()]
		var support := player.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(drop + Vector3.UP * 0.1, drop - Vector3.UP * 2.5, 1, excluded))
		clear = (from_bike.length() > 1.75 and not support.is_empty() and support.collider != bike
			and drop.distance_to(camera.to_global(hands.carry_offset)) < 0.05)
	_check(clear, "Canister drop pose clears the Bullet and has ground support")
	if clear:
		_send_action(&"drop_prop")
	var settled_ticks := 0
	for tick in range(240):
		await fixture.advance(1)
		if (not is_instance_valid(hands.carried_prop) and can.linear_velocity.length_squared() < 0.0025
				and can.angular_velocity.length_squared() < 0.0025):
			settled_ticks += 1
			if settled_ticks >= 8:
				break
		else:
			settled_ticks = 0
	_check(not is_instance_valid(hands.carried_prop) and not can.is_carried and settled_ticks >= 8,
		"Normal G drop leaves the player empty-handed and the canister settled")
	_check(can.get_instance_id() == expected_id and can.remaining_fuel == expected_fuel,
		"G drop preserves the original canister and its remaining fuel")
	print("PHASE_B2_DROP ", JSON.stringify({
		"clear_pose": clear, "position": str(can.global_position), "settled_ticks": settled_ticks,
		"empty_handed": not is_instance_valid(hands.carried_prop), "same_instance": can.get_instance_id() == expected_id,
		"remaining_fuel": can.remaining_fuel,
	}))


func _mount_probe(bike: Perfect.Bike) -> Dictionary:
	var hands = safe.interaction
	var player: CharacterBody3D = escape.player
	var target: Object = hands._target(-1.0, true)
	var origin := camera.global_position
	var ray := PhysicsRayQueryParameters3D.create(origin,
		origin - camera.global_basis.z * float(hands.interaction_distance), player.collision_mask, [player.get_rid()])
	var space := player.get_world_3d().direct_space_state
	var hit := space.intersect_ray(ray)
	if target is Area3D:
		ray.to = hit.get("position", ray.to)
		ray.collision_mask = hands.interaction_area_mask
		ray.collide_with_bodies = false
		ray.collide_with_areas = true
		hit = space.intersect_ray(ray)
	var hit_distance := origin.distance_to(hit.position) if not hit.is_empty() else -1.0
	var reasons := PackedStringArray()
	if target != bike:
		reasons.append("E ray did not hit the Bullet")
	if not player.is_on_floor() or (player.crouched and not player._standing_clear()):
		reasons.append("player has no valid standing mount stance")
	if not bike.is_on_floor() or not bike.is_stopped() or bike.fallen or bike.mode != Perfect.Bike.Mode.PARKED:
		reasons.append("Bullet is not grounded, stationary, upright and parked")
	if hands.has_vehicle() or hands.is_hiding() or is_instance_valid(hands.carried_prop) or hands.encounter_vehicle_blocked:
		reasons.append("interaction state blocks mounting")
	if ending.route.can_offer_recovery() or ending._queued or ending.presentation.kind != &"":
		reasons.append("PERFECT interaction intercepts E")
	var result := {
		"eligible": reasons.is_empty(), "reasons": reasons, "ray_target": _node_path(target),
		"collider": _node_path(hit.get("collider")), "hit_distance_m": hit_distance,
		"bike_distance_m": player.global_position.distance_to(bike.global_position),
		"bike_grounded": bike.is_on_floor(), "bike_stopped": bike.is_stopped(), "bike_upright": not bike.fallen,
		"bike_mode": bike.mode, "player_grounded": player.is_on_floor(),
	}
	print("PHASE_B2_MOUNT_RAY ", JSON.stringify(result))
	return result


func _node_path(node: Object) -> String:
	return str(node.get_path()) if is_instance_valid(node) and node is Node else ""


func _log_fuel(leg: String, bike: Perfect.Bike, before: float) -> void:
	print("PHASE_B2_FUEL ", JSON.stringify({
		"leg": leg, "before": before, "after": bike.fuel,
		"consumption_enabled": bike.fuel_consumption_enabled, "mounted": safe.interaction.vehicle == bike,
	}))


func _send_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	safe.interaction.queue_input(event)


func _advance_farewells(inspect: bool, continuous := false) -> void:
	if ending.phase != Perfect.Phase.TEMPLE:
		return
	var bike: Perfect.Bike = safe.bike
	var c2 := phase_c2_mode == "--c2-progression"
	if continuous:
		_check(not ending._final_crossing(Vector3(0, 0, -49), Vector3(0, 0, -47)),
			"Final gate rejects the original rider before both farewells")
		var rolled := await _ride_to_park(Vector3(-18.85, 15.721, -1687.320), true)
		_check(rolled, "Ride and stop from the production temple arrival")
		if not rolled:
			return
	else:
		# Controlled component starts leave continuous navigation for progression mode.
		bike.global_position = Vector3(-19.841, 15.721, -1687.320)
	await fixture.advance(6)
	await _press_interact()
	_check(not safe.interaction.has_vehicle(), "Verified temple parking permits E dismount")
	if safe.interaction.has_vehicle():
		return
	var temple_exit: Vector3 = escape.player.global_position
	var priest: Node3D = fixture.room.get_node("SacredSanctuary/PanditJi")
	var priest_path: Array[Vector3] = [Vector3(-17.72, 15.72, temple_exit.z), Vector3(-17.72, 15.72, -1688.43),
		Vector3(-18.35, 15.72, -1688.89), Vector3(-18.35, 16, -1692.36), Vector3(-19, 16, -1693.50),
		Vector3(-19, 16, -1696.00), Vector3(-19, 16, -1698.84), Vector3(-19, 16.60, -1700.76),
		Vector3(-19, 16.60, -1707.80), Vector3(-19, 16.60, -1710.09), Vector3(-20.55, 16.60, -1710.75)]
	if continuous:
		var walked := await _walk_sample("Temple park to Pandit ji", priest_path)
		_check(walked.reached and walked.eye_hits == 0, "Walk from the parked Bullet to Pandit ji")
		if not walked.reached:
			return
		camera.look_at(priest.global_position + Vector3.UP * 0.95)
	else:
		await _probe_pose(priest_path.back(), priest.global_position + Vector3.UP * 0.95)
	await _press_interact()
	_check(ending.presentation.kind == &"pandit" and ending.presentation.duration == 13.30, "Manual Pandit ji farewell")
	await fixture.advance(815)
	_check(store.has_checkpoint(Checkpoint.CP16) and ending.pandit_farewell, "CP16 commits the mandatory priest farewell")
	if continuous:
		priest_path.reverse()
		priest_path.append(temple_exit)
		var walked := await _walk_sample("Pandit ji to temple park", priest_path)
		_check(walked.reached and walked.eye_hits == 0, "Walk back to the same parked Bullet")
		if not walked.reached:
			return
		camera.look_at(bike.global_position + Vector3.UP * 0.92)
	else:
		await _probe_pose(Vector3(-19.841, 15.721, -1685.84), bike.global_position + Vector3.UP * 0.92)
	await _press_interact()
	if continuous:
		_check(safe.interaction.vehicle == bike, "Normal E remount from the temple walk")
	_send_action(&"bike_engine")
	await fixture.advance(4)
	var before_temple_departure := bike.fuel
	Input.action_press(&"move_forward")
	for tick in range(145):
		if ending.phase == Perfect.Phase.TO_TAPRI:
			break
		await fixture.advance(1)
	Input.action_release(&"move_forward")
	_log_fuel("temple_departure", bike, before_temple_departure)
	_check(ending.phase == Perfect.Phase.TO_TAPRI, "Original Bullet triggers the temple outbound crossing")
	await fixture.advance(1110)
	_log_fuel("tapri_handover", bike, before_temple_departure)
	_check(ending.phase == Perfect.Phase.TAPRI and bike.global_position.distance_to(Marker.TAPRI_ARRIVAL) < 0.12,
		"18 s cut arrives on the same mounted Bullet at the original tapri")
	if ending.phase != Perfect.Phase.TAPRI:
		return
	if continuous:
		var rolled := await _ride_to_park(Vector3(0, 0.001, -87.60), false)
		_check(rolled, "Ride and stop from the production tapri arrival")
		if not rolled:
			return
	else:
		bike.global_position = Vector3(0, 0.001, -86.60)
	await fixture.advance(6)
	await _press_interact()
	if continuous:
		_check(not safe.interaction.has_vehicle(), "Normal E dismount at the tapri")
		if safe.interaction.has_vehicle():
			return
	var tapri_exit: Vector3 = escape.player.global_position
	var seller := ending.route.seller_target()
	var tapri_path: Array[Vector3] = [Vector3(2.15, 0, tapri_exit.z), Vector3(2.35, 0, -83.10),
		PUNCH_STANCE if c2 else Vector3(3.55, 0, -82.93)]
	if continuous:
		var walked := await _walk_sample("Tapri park to seller", tapri_path)
		_check(walked.reached and walked.eye_hits == 0, "Walk from the tapri parking spot to the seller")
		if not walked.reached:
			return
		camera.look_at(seller.global_position + Vector3.UP * 0.25)
	else:
		await _probe_pose(tapri_path.back(), seller.global_position + Vector3.UP * 0.25)
	if c2:
		_check_punch_target(seller)
	var before_seller: Dictionary = safe.state.snapshot()
	await _press_interact()
	_check(ending.presentation.kind == &"seller", "Manual E starts the seller farewell after Pandit ji")
	if c2:
		await _observe_punch_farewell(before_seller)
	else:
		await fixture.advance(1127)
	_check(store.has_checkpoint(Checkpoint.CP17) and ending.seller_farewell, "CP17 commits the seller farewell")
	if "--progression" in OS.get_cmdline_user_args():
		for flag: String in ["punch_recorded", "abuse_recorded", "seller_hugged", "seller_conversation", "seller_interacted", ""]:
			var flags := {} if flag.is_empty() else {flag: true}
			_check(int(ending.route.seller_history(flags)) == ["punch_recorded","abuse_recorded",
				"seller_hugged","seller_conversation","seller_interacted",""].find(flag), "Seller history variant " + flag)
	if continuous:
		_check(not ending._final_crossing(Vector3(0, 0, -49), Vector3(0, 0, -47)), "Final gate rejects an on-foot crossing with both farewells")
		tapri_path.reverse()
		tapri_path.append(tapri_exit)
		var walked := await _walk_sample("Seller to tapri park", tapri_path)
		_check(walked.reached and walked.eye_hits == 0, "Walk back to the original Bullet at the tapri")
		if not walked.reached:
			return
		camera.look_at(bike.global_position + Vector3.UP * 0.92)
	else:
		await _probe_pose(Vector3(1.48, 0, -86.6), bike.global_position + Vector3.UP * 0.92)
	await _press_interact()
	_send_action(&"bike_engine")
	await fixture.advance(4)
	if c2:
		_check(safe.interaction.vehicle == bike and bike.engine_running and bike.is_on_floor(), "Normal E remounts the same Bullet at the tapri")
		var gate := _gate_sample()
		_check(gate.ready and bike.speed() <= 0.30 and not ending._final_crossing(gate.previous, gate.current),
			"Final gate rejects insufficient speed with both farewells and a mounted rider")
	var before_final_ride := bike.fuel
	Input.action_press(&"move_forward")
	var sampled_gate := false
	for tick in range(450):
		if ending.phase == Perfect.Phase.ENDING:
			break
		await fixture.advance(1)
		if c2 and not sampled_gate and ending._moving_bullet() and bike.velocity.z > 0.30:
			sampled_gate = true
			_check_moving_gate_rejections(bike)
	Input.action_release(&"move_forward")
	if c2:
		_check(sampled_gate, "Gate rejection probes sampled genuine forward riding before the final crossing")
	_log_fuel("final_mounted_ride", bike, before_final_ride)
	_check(store.has_checkpoint(Checkpoint.CP18) and ending.final_gate_accepted, "Mounted original Bullet accepts the one-shot final gate")
	if ending.phase != Perfect.Phase.ENDING:
		return
	if not inspect:
		await fixture.advance(155)
		_check(ending.presentation.card.text == "PERFECT ENDING\n\n99 souls freed. The curse is broken.", "The PERFECT card is visible after the fade")
		_check(store.retry(Checkpoint.CP18), "CP18 Retry restores the ending boundary")
		await fixture.advance(3)
		_check(ending.presentation.kind == &"ending" and ending.presentation.elapsed < 0.1
			and ending.pandit_farewell and ending.seller_farewell, "CP18 rewinds presentation, retaining both farewells")


func _ride_to_park(target: Vector3, west: bool) -> bool:
	var bike: Perfect.Bike = safe.bike
	var start := bike.global_position
	var before := bike.fuel
	var grounded := 0
	var ticks := 0
	var brake_ticks := 0
	Input.action_press(&"move_forward", 0.55)
	while ticks < 300:
		var remaining := bike.global_position.x - target.x if west else target.z - bike.global_position.z
		var speed := maxf(0.0, bike._speed)
		# The Bullet applies brake_rate each physics step before moving. A one-tick lead covers scheduling.
		var stopping_distance := speed * speed / (2.0 * bike.brake_rate) + speed * TICK
		if remaining <= stopping_distance:
			break
		await fixture.advance(1)
		ticks += 1
		grounded += int(bike.is_on_floor())
	Input.action_release(&"move_forward")
	var brake_start := bike.global_position
	var brake_speed := bike._speed
	Input.action_press(&"move_back")
	for _i in 90:
		if bike._speed <= 0.0:
			break
		await fixture.advance(1)
		brake_ticks += 1
		grounded += int(bike.is_on_floor())
	Input.action_release(&"move_back")
	await fixture.advance(7)
	print("PHASE_C_RIDE ", JSON.stringify({"start": str(start), "stop": str(bike.global_position),
		"grounded": grounded, "ticks": ticks + brake_ticks, "forward_ticks": ticks, "brake_ticks": brake_ticks,
		"brake_start": str(brake_start), "brake_speed": brake_speed, "brake_rate": bike.brake_rate,
		"target_error_m": bike.global_position.distance_to(target), "fuel_before": before, "fuel_after": bike.fuel,
		"stopped": bike.is_stopped()}))
	return (safe.interaction.vehicle == bike and bike.is_stopped() and grounded == ticks + brake_ticks and ticks < 300
		and bike.global_position.distance_to(target) < 2.2 and before == 20.0 and bike.fuel == 20.0)


func _check_punch_target(seller: StaticBody3D) -> void:
	var rutvik: CharacterBody3D = escape.player
	var excluded: Array[RID] = [rutvik.get_rid()]
	var hull: CollisionShape3D = rutvik.get_node("Collision")
	var space := rutvik.get_world_3d().direct_space_state
	var contact: PhysicsShapeQueryParameters3D = safe.interaction._shape_query(hull.shape, hull.global_transform, 1, excluded)
	var overlaps := space.intersect_shape(contact, 16)
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position,
		camera.global_position - camera.global_basis.z * ReturnRoute.REACH, rutvik.collision_mask, excluded)
	var hit := space.intersect_ray(ray)
	var target: Object = safe.interaction._target(ReturnRoute.REACH, true)
	var outside := not overlaps.any(func(entry): return entry.collider == seller)
	var distance := camera.global_position.distance_to(hit.position) if not hit.is_empty() else -1.0
	var tapri = safe.jungle.tapri
	print("PHASE_C2_PUNCH_TARGET ", JSON.stringify({"player": str(rutvik.global_position), "seller": str(seller.global_position),
		"target": _node_path(target), "ray": _node_path(hit.get("collider")), "distance_m": distance,
		"capsule_outside": outside, "grounded": rutvik.is_on_floor(), "shutter_visible": tapri.shutter.visible,
		"shutter_collision_enabled": not tapri.shutter_collision.disabled}))
	_check(tapri.shutter.visible and not tapri.shutter_collision.disabled, "Punch keeps the original shutter visibly and physically closed")
	_check(outside and rutvik.is_on_floor() and target == seller and seller == ending.route.seller_exterior
		and hit.get("collider") == seller and distance > 0.0 and distance <= ReturnRoute.REACH,
		"Punch uses an outside, supported stance with clear E line of sight to the exterior seller")


func _observe_punch_farewell(saved: Dictionary) -> void:
	var presenter := ending.presentation
	var spoken: Array[String] = []
	var previous := ""
	var hugged := false
	for tick in 1127:
		if presenter.kind != &"seller":
			break
		var line: String = safe.subtitle.text
		if not line.is_empty() and line != previous:
			spoken.append(line)
		previous = line
		hugged = hugged or presenter.gesture.visible
		await fixture.advance(1)
	var after: Dictionary = safe.state.snapshot()
	_check(spoken == [Sequence.APOLOGY] + Sequence.SELLER_LINES and not hugged,
		"Normal E Punch farewell delivers the approved apology and father's message without a hug")
	await _press_interact()
	var repeated: Dictionary = safe.state.snapshot()
	_check(presenter.kind.is_empty() and ending.phase == Perfect.Phase.HOMEWARD and after.inventory == saved.inventory
		and repeated.inventory == saved.inventory and after.claimed_sources == saved.claimed_sources
		and repeated.claimed_sources == saved.claimed_sources and after.karma == saved.karma and repeated.karma == saved.karma,
		"Punch farewell and a second E leave rewards and karma unchanged")


func _gate_sample() -> Dictionary:
	var bike: Perfect.Bike = safe.bike
	return {"ready": ending.pandit_farewell and ending.seller_farewell and safe.interaction.vehicle == bike
		and bike.is_on_floor() and bike.engine_running and bike.mode == Perfect.Bike.Mode.RIDING and -bike.global_basis.z.z > 0.5,
		"previous": Vector3(0, 0, Marker.FINAL_EXIT_Z - 0.10), "current": Vector3(0, 0, Marker.FINAL_EXIT_Z + 0.10)}


func _check_moving_gate_rejections(bike: Perfect.Bike) -> void:
	var gate := _gate_sample()
	var previous: Vector3 = gate.previous
	var current: Vector3 = gate.current
	# Synthetic positions isolate each predicate while the real Bullet is riding before the gate.
	var valid := ending._final_crossing(previous, current)
	_check(gate.ready and valid, "Production final gate accepts a valid crossing sample while the Bullet is moving")
	var seller_flag := ending.seller_farewell
	ending.seller_farewell = false
	var rejects_farewell := not ending._final_crossing(previous, current)
	ending.seller_farewell = seller_flag
	var velocity := bike.velocity
	bike.velocity.z = -absf(velocity.z)
	var rejects_direction := not ending._final_crossing(previous, current)
	bike.velocity = velocity
	var hands = safe.interaction
	hands.vehicle = null
	var rejects_unmounted := not ending._final_crossing(previous, current)
	hands.vehicle = bike
	_check(valid and rejects_farewell, "Final gate rejects a missing required farewell independently")
	_check(valid and rejects_direction and not ending._final_crossing(current, previous), "Final gate rejects wrong motion and reverse crossing direction")
	_check(valid and not ending._final_crossing(previous, current + Vector3.RIGHT * 3.21), "Final gate rejects the outside-corridor edge")
	_check(valid and rejects_unmounted, "Final gate rejects the same crossing with no mounted player")


func _check_seller_presentations() -> void:
	# History is seeded for the component matrix. The live route proves the normal E interaction separately.
	var route := ending.route
	var presenter := ending.presentation
	presenter.cancel()
	ending.set_physics_process(false)
	# Component playback must not deliver synthetic seller completions to the live checkpoint handler.
	presenter.completed.disconnect(ending._cinematic_complete)
	var world_before: Dictionary = safe.state.snapshot()
	var flags: Array[Dictionary] = [{}, {"seller_interacted": true}, {"seller_conversation": true},
		{"seller_hugged": true}, {"abuse_recorded": true}, {"punch_recorded": true}]
	var names := ["Skip", "Leave", "Talk", "Comfort/Hug", "Abuse", "Punch"]
	for index in flags.size():
		var mixed := {}
		for i in range(index + 1):
			mixed.merge(flags[i])
		_check(route.seller_history(mixed) == 5 - index, "Mixed-history precedence selects " + names[index])
		var branch := route.seller_history(flags[index])
		var hug := branch != ReturnRoute.Seller.PUNCH
		var apology := branch in [ReturnRoute.Seller.ABUSE, ReturnRoute.Seller.PUNCH]
		var skip := branch == ReturnRoute.Seller.SKIP
		route.show_seller(flags[index])
		var actor := route.seller_target()
		await _probe_pose(Vector3(3.55, 0, -82.93), actor.global_position + Vector3.UP * 0.25)
		if not hug:
			_check(is_instance_valid(route.seller_exterior) and actor == route.seller_exterior
				and safe.jungle.tapri.shutter.visible and not safe.jungle.tapri.shutter_collision.disabled
				and safe.interaction._target(ReturnRoute.REACH, true) == actor,
				"Punch keeps the closed shutter and provides an exterior seller interaction target")
		presenter.begin(&"seller", {"actor": actor, "hug": hug, "apology": apology, "skip": skip, "frightened": not hug})
		var expected_duration := (14.45 if hug else 13.55) + (4.30 if apology else 0.0)
		var expected: Array = []
		if apology:
			expected.append(Sequence.APOLOGY)
		expected.append(Sequence.SKIP_LINE if skip else Sequence.SELLER_LINES[0])
		expected.append_array(Sequence.SELLER_LINES.slice(1))
		var spoken: Array[String] = []
		var last := ""
		var hug_seen := false
		var early_hug := false
		var opening_ticks := 0
		var duration := presenter.duration
		for tick in 1200:
			if presenter.kind != &"seller":
				break
			var line: String = safe.subtitle.text
			if not line.is_empty() and last != line:
				spoken.append(line)
			last = line
			opening_ticks += int(line == Sequence.SKIP_LINE)
			hug_seen = hug_seen or presenter.gesture.visible
			early_hug = early_hug or (presenter.gesture.visible and spoken.size() < expected.size())
			await fixture.advance(1)
		_check(spoken == expected and hug_seen == hug and not early_hug
			and is_equal_approx(duration, expected_duration) and presenter.kind == &"",
			names[index] + " delivers the father's message with the approved apology, hug and timing")
		if skip:
			print("PHASE_C_SKIP_SUBTITLE ", JSON.stringify({"seconds": opening_ticks * TICK,
				"characters": Sequence.SKIP_LINE.length(), "words_including_speaker": Sequence.SKIP_LINE.split(" ", false).size()}))
		route.clear_seller()
		await fixture.advance(2)
	_check(safe.state.snapshot().inventory == world_before.inventory and safe.state.snapshot().karma == world_before.karma,
		"Seller presentation variants leave rewards and karma unchanged")
	presenter.completed.connect(ending._cinematic_complete)
	ending.set_physics_process(true)


func _watch_rendered_ending() -> void:
	current_scene = fixture.room
	var presenter := ending.presentation
	_check(root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility",
		"Rendered ending at 1280 × 720 Compatibility")
	_check(is_equal_approx(presenter.duration, 52.0), "Ending schedules 2.40 s fade, 6 s card, 14 s credits, 17.60 s hospital and 12 s shrine")
	_send_enter(true)
	await fixture.advance(55)
	_send_enter(false)
	_check(presenter.kind == &"ending" and presenter.elapsed < 1.15 and presenter.hold == 0.0,
		"Holding Enter cannot skip the first ending presentation")
	var stages: Dictionary = {}
	var frames: Dictionary = {}
	var ui_ok := true
	var hospital_lines: Array[String] = []
	var hospital_last := ""
	var shrine_silent := true
	var restarted := false
	var focus_checked := false
	for _tick in 4300:
		if not is_instance_valid(presenter) or presenter.kind != &"ending":
			break
		var label := String(presenter.region)
		if presenter.card.text.begins_with("PERFECT ENDING"):
			label = "card"
			ui_ok = ui_ok and presenter.card.text == "PERFECT ENDING\n\n99 souls freed. The curse is broken."
		elif presenter.card.text == Sequence.CREDITS:
			label = "credits"
		if not label.is_empty() and not stages.has(label):
			stages[label] = presenter.elapsed
			frames[label] = {"camera": presenter.shot.current, "ui": presenter.layers.visible,
				"card_visible": presenter.card.is_visible_in_tree(), "text": presenter.card.text,
				"scene": presenter.stage_set.scene_file_path if is_instance_valid(presenter.stage_set) else ""}
			ui_ok = ui_ok and presenter.shot.current and presenter.layers.visible and presenter.card.is_visible_in_tree()
			if label == "hospital":
				ui_ok = ui_ok and presenter.card.text == "TWO DAYS LATER" and frames[label].scene == Sequence.Hospital.resource_path
			elif label == "shrine":
				ui_ok = ui_ok and presenter.card.text == "A FEW WEEKS LATER" and frames[label].scene == Sequence.Shrine.resource_path
		if label == "hospital":
			var line: String = safe.subtitle.text
			if not line.is_empty() and line != hospital_last:
				hospital_lines.append(line)
			hospital_last = line
		if label == "shrine":
			shrine_silent = shrine_silent and safe.subtitle.text.is_empty()
		if label == "credits" and not focus_checked:
			focus_checked = true
			var at := presenter.elapsed
			presenter.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			await fixture.advance(12)
			_check(presenter.elapsed == at and presenter.music.stream_paused and presenter.birds.stream_paused
				and presenter.motor.stream_paused and presenter.bell.stream_paused, "Simulated focus loss pauses the current beat and all owned audio")
			presenter.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
			await fixture.advance(3)
			_check(presenter.elapsed > at and presenter.elapsed < at + 0.1 and not presenter.music.stream_paused,
				"Simulated focus regain resumes the same beat")
		await fixture.advance(1)
	print("PHASE_C_RENDERED ", JSON.stringify({"starts": stages, "states": frames, "hospital_lines": hospital_lines,
		"shrine_silent": shrine_silent}))
	_check(stages.keys() == ["card", "credits", "hospital", "shrine"]
		and absf(stages.get("card", -1.0) - 2.40) < 0.035 and absf(stages.get("credits", -1.0) - 8.40) < 0.035
		and absf(stages.get("hospital", -1.0) - 22.40) < 0.035 and absf(stages.get("shrine", -1.0) - 40.0) < 0.035
		and ui_ok and hospital_lines == Sequence.HOSPITAL_LINES and shrine_silent,
		"Rendered card, credits, hospital and silent shrine appear in the approved sequence")
	for _i in 12:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == Perfect.MENU:
			break
		await process_frame
	var menu := current_scene
	var menu_ok := is_instance_valid(menu) and menu.scene_file_path == Perfect.MENU
	_check(menu_ok and not is_instance_valid(presenter), "Ending reaches the real menu and releases the ending scene")
	if menu_ok:
		var start: Button = menu.get_node("Center/Menu/Start")
		var quit_button: Button = menu.get_node("Center/Menu/Quit")
		_check(start.has_focus() and start.is_visible_in_tree() and quit_button.is_visible_in_tree()
			and quit_button.pressed.is_connected(quit), "Visible main menu focuses Start Game and wires Quit")
		var started := await IntroductionFixture.start_through_introduction(self, menu)
		var fresh := current_scene
		if started and is_instance_valid(fresh):
			var fresh_ending := fresh.get_node_or_null("TemplePerfectEnding") as Perfect
			restarted = fresh.scene_file_path == "res://scenes/chapters/office_to_temple_escape.tscn" \
				and is_instance_valid(fresh_ending) and fresh_ending.phase == Perfect.Phase.IDLE \
				and not is_instance_valid(fresh_ending.route.canister) and not fresh_ending.jungle.perfect_peace
		_check(restarted, "Start Game opens a fresh canonical run without PERFECT state")
	phase_c_completed = menu_ok and restarted and stages.size() == 4
	_check(phase_c_completed, "Rendered Phase C fixture reached its explicit menu and fresh-run completion boundary")
	await _perfect_finish()


func _check_ending_focus_and_skip() -> void:
	current_scene = fixture.room
	await fixture.advance(2)
	var presenter := ending.presentation
	_check(root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility",
		"Phase C.2 presentation runs at 1280 by 720 in Compatibility")
	var started := presenter.kind == &"ending" and presenter.shot.current and not Sequence.seen.has(&"ending")
	_check(started, "CP18 starts a genuine first viewing with the cinematic camera")
	if not started:
		return
	var completions: Array[Dictionary] = []
	var capture_completion := func(kind: StringName):
		if kind == &"ending":
			completions.append(_ending_completion_state())
	# Observe full completion without leaving CP18. The skip then uses the real menu handoff.
	presenter.completed.disconnect(ending._cinematic_complete)
	presenter.completed.connect(capture_completion)
	_send_enter(true)
	await fixture.advance(53)
	_send_enter(false)
	_check(presenter.kind == &"ending" and presenter.hold == 0.0 and completions.is_empty(),
		"First ending viewing ignores Enter beyond the skip threshold")
	for tick in 620:
		if presenter.card.text == Sequence.CREDITS or presenter.kind.is_empty():
			break
		await fixture.advance(1)
	var credits := presenter.kind == &"ending" and presenter.card.text == Sequence.CREDITS
	_check(credits, "Full playback reaches the credits for the focus probe")
	if credits:
		await _check_focus_at_credits(presenter)
	for tick in 3400:
		if not completions.is_empty():
			break
		await fixture.advance(1)
	var full := completions.size() == 1 and presenter.kind.is_empty() and Sequence.seen.has(&"ending")
	_check(full, "Full ending emits one completion and establishes later skip eligibility")
	if not full or not store.retry(Checkpoint.CP18):
		_check(false, "CP18 restores a real later viewing for ending skip")
		return
	await fixture.advance(4)
	_check(presenter.kind == &"ending" and presenter.elapsed < 0.12 and Sequence.seen.has(&"ending"),
		"CP18 restores a real later viewing for ending skip")
	presenter.completed.connect(ending._cinematic_complete)
	_send_enter(true)
	await fixture.advance(40)
	_check(completions.size() == 1 and presenter.kind == &"ending" and presenter.hold < Sequence.SKIP_HOLD,
		"A later ending hold below 0.75 seconds cannot skip")
	var hold_before := presenter.hold
	var held_ticks := 40
	while completions.size() < 2 and held_ticks < 58:
		await fixture.advance(1)
		held_ticks += 1
	_send_enter(false)
	_check(completions.size() == 2 and held_ticks >= 45 and held_ticks <= 47,
		"Holding Enter at the approved 0.75-second threshold emits one skip completion")
	if completions.size() == 2:
		print("PHASE_C2_END_EQUIVALENCE ", JSON.stringify({"full": completions[0], "skip": completions[1],
			"hold_at_40_ticks": hold_before, "completion_ticks": held_ticks}))
		_check(completions[0] == completions[1] and completions[1].controls_restored and completions[1].pending_actions == 0
			and completions[1].farewells == [true, true] and completions[1].final_gate,
			"Full and skipped ending preserve earned farewells, inventory, reward claims, bike and input ownership")
	else:
		_check(false, "Full and skipped ending both produce a comparable completion state")
	for tick in 30:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == Perfect.MENU:
			break
		await process_frame
	_check(is_instance_valid(current_scene) and current_scene.scene_file_path == Perfect.MENU
		and not is_instance_valid(presenter) and completions.size() == 2,
		"Eligible skip hands off to the real menu once and releases the old cinematic")


func _ending_completion_state() -> Dictionary:
	var run: Dictionary = safe.state.snapshot()
	var bike: Perfect.Bike = safe.bike
	var presenter := ending.presentation
	return {"farewells": [ending.pandit_farewell, ending.seller_farewell], "final_gate": ending.final_gate_accepted,
		"souls": ending.souls_freed, "father_message": ending.father_message, "refuel": ending.route.refuel_complete,
		"inventory": run.inventory, "reward_claims": run.claimed_sources, "karma": run.karma,
		"bike_id": bike.get_instance_id(), "fuel": bike.fuel, "ordinary_drain": bike.fuel_consumption_enabled,
		"mounted": safe.interaction.vehicle == bike, "cp18": store.has_checkpoint(Checkpoint.CP18),
		"canister_id": ending.route.canister.get_instance_id(), "canister_fuel": ending.route.canister.remaining_fuel,
		"controls_restored": presenter.lease.is_empty() and presenter.kind.is_empty() and camera.current
			and escape.player.is_physics_processing() and escape.player.is_processing_unhandled_input()
			and safe.interaction.is_physics_processing(), "pending_actions": safe.interaction._pending_actions.size()}


func _focus_sample(presenter: Sequence) -> Dictionary:
	var owned := {"music": presenter.music, "birds": presenter.birds, "motor": presenter.motor, "bell": presenter.bell}
	var snapshot := {}
	for label in owned:
		var audio: AudioStreamPlayer = owned[label]
		snapshot[label] = {"assigned": is_instance_valid(audio.stream),
			"stream": audio.stream.get_class() if is_instance_valid(audio.stream) else "",
			"playing": audio.playing, "paused": audio.stream_paused, "has_playback": audio.has_stream_playback(),
			"position": audio.get_playback_position() if audio.has_stream_playback() else null}
	return {"elapsed": presenter.elapsed, "kind": presenter.kind, "beat": "credits" if presenter.card.text == Sequence.CREDITS else "other",
		"flag": presenter.focus_paused, "audio": snapshot}


func _check_focus_at_credits(presenter: Sequence) -> void:
	var before := _focus_sample(presenter)
	presenter.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await fixture.advance(4)
	var during := _focus_sample(presenter)
	await fixture.advance(12)
	var still := _focus_sample(presenter)
	presenter.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await fixture.advance(4)
	var resumed := _focus_sample(presenter)
	print("PHASE_C2_FOCUS ", JSON.stringify({"before": before, "during": during, "still": still, "resumed": resumed}, "", true, true))
	_check(during.flag and still.flag and during.elapsed == before.elapsed and still.elapsed == before.elapsed
		and during.beat == before.beat and still.beat == before.beat, "Focus loss holds the credits beat and exact cinematic clock")
	_check(not resumed.flag and resumed.beat == before.beat and resumed.elapsed > before.elapsed
		and resumed.elapsed <= before.elapsed + 5 * TICK, "Focus regain resumes the same credits beat")
	var active := 0
	for label in before.audio:
		var old: Dictionary = before.audio[label]
		var paused: Dictionary = during.audio[label]
		var held: Dictionary = still.audio[label]
		var after: Dictionary = resumed.audio[label]
		_check(old.assigned == paused.assigned and old.assigned == after.assigned and old.stream == after.stream,
			"Focus notifications preserve the assigned stream for " + label)
		if old.playing and old.has_playback:
			active += 1
			_check(paused.paused and held.paused and held.position != null and paused.position != null
				and absf(float(held.position) - float(paused.position)) <= 0.005,
				"Focus loss pauses active playback for " + label)
			_check(after.playing and after.has_playback and not after.paused, "Focus regain resumes active playback for " + label)
		else:
			_check(not paused.playing and not held.playing and not after.playing,
				"Inactive audio stays idle across focus notifications for " + label)
	_check(active > 0, "Focus probe included applicable active owned audio")


func _perfect_finish() -> void:
	if is_instance_valid(ending):
		ending._new_run()
	if is_instance_valid(final_stage):
		final_stage.reset()
	if is_instance_valid(boss):
		boss.restore({})
	if is_instance_valid(sequence):
		sequence.cancel()
	if fixture != null and is_instance_valid(fixture.room):
		await fixture.cleanup()
	print("B11.7 focused: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)

