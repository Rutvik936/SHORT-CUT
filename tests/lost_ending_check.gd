extends "res://tests/haveli_final_confrontation_check.gd"

const Lost := preload("res://scripts/chapters/temple_lost_ending.gd")
const Presenter := Lost.Presentation
const IntroductionFixture := preload("res://tests/fixtures/startup_introduction_fixture.gd")
const FOCUS_AUDIO_TOLERANCE := 0.02
const WORDS := [
	"Rutvik beta... ghar nahi chalega? Maa tera intezaar kar rahi hai.",
	"Maa...", "So ja beta...", "Ab kabhi nahi uthega.",
]
const MODES := ["--inspect-lost", "--inspect-lost-retry", "--inspect-lost-skip", "--inspect-lost-toilet"]

var lost: Lost
var group_counts: Dictionary = {}
var toilet_mode := false
var _beat_times: Array[float] = []
var _words: Array[String] = []
var _full_terminal: Dictionary = {}
var _lost_starts := 0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	toilet_mode = "--inspect-lost-toilet" in args
	if not await _prepare():
		_verify("A00", false, "The production CP9 setup must complete")
		await _finish()
		return
	if MODES.any(func(mode): return mode in args):
		if "--inspect-lost-retry" in args:
			await _save_verse(12)
		current_scene = fixture.room
		root.window_input.connect(_inspection_keys)
		_fatal()
		print("PROMPT65_INSPECT_READY · First viewing is compulsory · LMB optional at 12–15 s · Retry · F8 triggers a new fatal hit after Retry")
		return
	if "--rendered-lost" in args:
		await _rendered()
		await _finish()
		return
	await _first_viewing()
	if lost.phase != Lost.Phase.IDLE:
		await _finish()
		return
	await _checkpoint_and_skip()
	if lost.phase != Lost.Phase.IDLE:
		await _finish()
		return
	await _second_route_and_menu()
	await _finish()


func _prepare() -> bool:
	if not await _setup_boss():
		return false
	lost = fixture.room.get_node("TempleLostEnding")
	final_stage = chapter.final_confrontation
	boss.fatal_defeat.connect(_count_fatal)
	await _complete_opening()
	await _place_at_test_floor()
	return true


func _reach_arrival(selected: StringName) -> bool:
	return await super._reach_arrival(Sleep.TOILET_ROUTE if toilet_mode else selected)


func _place_wada(local: Vector3, ticks := 8) -> void:
	if toilet_mode and local.is_equal_approx(Vector3(6.5, 0, 0.60)):
		local = Vector3(10.75, 0, 8.20)
	await super._place_wada(local, ticks)


func _place_at_test_floor() -> void:
	_idle()
	await _place_wada(Vector3(-2.15, 0, 11.80))
	escape.player.look_at(wada.to_global(Vector3(-0.30, 0, 11.70)), Vector3.UP)
	camera.rotation = Vector3.ZERO


func _count_fatal() -> void:
	_lost_starts += 1


func _fatal() -> void:
	var talismans: int = safe.state.quantity(State.TAAVIZ)
	if talismans > 0:
		safe.state.consume_item(State.TAAVIZ, talismans)
	_set_health(1.0)
	# The live boss uses the actual damage path. B11.6 has no ordinary lethal move.
	if boss.stage == Boss.Stage.HANDOFF:
		safe.state.apply_damage(10.0, true)
		boss.handle_defeat()
	else:
		boss._damage(10.0)


func _verify(id: String, ok: bool, label: String) -> void:
	var group := id.left(1)
	var tally: Vector2i = group_counts.get(group, Vector2i.ZERO)
	group_counts[group] = tally + (Vector2i(1, 0) if ok else Vector2i(0, 1))
	_check(ok, id + " " + label)


func _advance_to(time: float) -> void:
	for i in 2350:
		if lost.phase != Lost.Phase.PLAYING or lost.presentation.elapsed >= time - 0.000001:
			return
		await fixture.advance(1)


func _until_card() -> bool:
	await _advance_to(Presenter.DURATION)
	await fixture.advance(3)
	return lost.phase == Lost.Phase.CARD


func _lost_key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = Vector2(640, 360)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _focus(focused: bool) -> void:
	var notification_id := NOTIFICATION_APPLICATION_FOCUS_IN if focused else NOTIFICATION_APPLICATION_FOCUS_OUT
	lost.presentation.notification(notification_id)


func _sample_d12_audio(film: Presenter) -> Dictionary:
	var players: Dictionary = {}
	var sources := {"Heartbeat": film.heartbeat, "Breathing": film.breath,
		"SyntheticCharacterCue": film.voice, "Laughter": film.laugh}
	for label in sources:
		var audio: AudioStreamPlayer = sources[label]
		var sample := {"valid": is_instance_valid(audio), "instance_id": 0, "stream_assigned": false,
			"stream_id": 0, "playing": false, "paused": false, "position": 0.0}
		if sample.valid:
			sample.merge({"name": str(audio.name), "instance_id": audio.get_instance_id(),
				"stream_assigned": audio.stream != null,
				"stream_id": audio.stream.get_instance_id() if audio.stream != null else 0,
				"stream_type": audio.stream.get_class() if audio.stream != null else "",
				"playing": audio.playing, "idle": not audio.playing,
				"paused": audio.stream_paused, "position": audio.get_playback_position()}, true)
		players[label] = sample
	return {"active_time": film.elapsed, "beat_index": film.beat,
		"focus_paused": film.focus_paused, "players": players}


func _d12_player_conditions(samples: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for label in ["Heartbeat", "Breathing", "SyntheticCharacterCue", "Laughter"]:
		var before: Dictionary = samples.before_loss.players[label]
		var paused: Dictionary = samples.after_loss.players[label]
		var end: Dictionary = samples.end_pause.players[label]
		var restored: Dictionary = samples.after_restore.players[label]
		var after_ticks: Dictionary = samples.after_restore_two_ticks.players[label]
		var expected_active: bool = label != "Laughter"
		var drift := absf(float(end.position) - float(paused.position))
		var conditions := {
			"expected_pre_focus_state": before.playing == expected_active and not before.paused,
			"valid_same_assigned_stream": [before, paused, end, restored, after_ticks].all(func(sample):
				return (sample.valid and sample.instance_id == before.instance_id and sample.stream_assigned
					and sample.stream_id == before.stream_id)),
		}
		if expected_active:
			conditions["paused_at_both_samples"] = paused.paused and end.paused
			conditions["position_stable_below_tolerance"] = drift < FOCUS_AUDIO_TOLERANCE
			conditions["restored_active_unpaused"] = restored.playing and not restored.paused \
				and after_ticks.playing and not after_ticks.paused
		else:
			conditions["remains_stopped"] = [paused, end, restored, after_ticks].all(func(sample):
				return not sample.playing)
			conditions["position_unchanged"] = [paused, end, restored, after_ticks].all(func(sample):
				return sample.position == before.position)
			conditions["original_idle_pause_state_restored"] = restored.paused == before.paused \
				and after_ticks.paused == before.paused
		result[label] = {"conditions": conditions, "pause_position": paused.position,
			"end_position": end.position, "absolute_pause_drift": drift}
	return result


func _observe_beat(_index: int, at: float) -> void:
	_beat_times.append(at)
	var words: String = lost.layers.get_node("Subtitle").text
	if not words.is_empty():
		_words.append(words)


func _first_viewing() -> void:
	var cp9: Dictionary = store._checkpoints[Milestones.CP9]
	var pre_fatal: Transform3D = escape.player.global_transform
	_set_health(80.0)
	boss._damage(5.0)
	_verify("A01", lost.phase == Lost.Phase.IDLE and safe.state.meter_value(&"health") == 75.0,
		"Nonfatal damage stays in normal combat")
	safe.state.grant_item(State.TAAVIZ, 1, &"lost_test_taaviz")
	_set_health(1.0)
	boss._damage(10.0)
	var recover: float = safe.state.meter_value(&"health")
	_verify("A02", lost.phase == Lost.Phase.IDLE and safe.state.quantity(State.TAAVIZ) == 0
		and recover == safe.state.balance.taaviz_recovery_health, "Taaviz resolves before fatal interception")
	boss._damage(100.0)
	_verify("A03", lost.phase == Lost.Phase.IDLE and safe.state.meter_value(&"health") == recover,
		"Immunity blocks a lethal follow-up")
	await fixture.advance(125)
	_fatal()
	_verify("A04", lost.phase == Lost.Phase.PLAYING and safe.state.meter_value(&"health") == 0.0,
		"Live boss damage automatically starts LOST")
	if lost.phase != Lost.Phase.PLAYING:
		return
	var film := lost.presentation
	var presenter_ref: WeakRef = weakref(film)
	_beat_times = [film.elapsed]
	film.beat_started.connect(_observe_beat)
	film.completed.connect(_observe_finish.bind(film))
	_verify("A05", not boss.hud.has_node("Defeat") and not lost.layers.get_node("Card").visible,
		"Neither pre-cinematic defeat controls nor ending actions appear")
	boss.handle_defeat()
	boss.handle_defeat()
	_verify("A06", _lost_starts == 1 and lost.presentation == film, "Duplicate callbacks retain the same presentation")
	_lost_key(KEY_ENTER, true)
	await fixture.advance(55)
	_verify("A07", lost.phase == Lost.Phase.PLAYING and safe.state.meter_value(&"health") == 0.0,
		"Generic death processing cannot Retry beneath LOST")
	_verify("D01", film.elapsed > 0.75 and lost.phase == Lost.Phase.PLAYING, "First view rejects Enter hold")
	_verify("D02", lost.layers.get_node("Skip").text.is_empty(), "First view offers no skip prompt")
	_lost_key(KEY_ENTER, false)
	await _advance_to(3.0)
	var low := film.shot.global_position
	await _advance_to(4.0)
	_verify("B03", film.beat == 1 and film.shot.global_position.y > low.y + 0.08,
		"Automatic effort raises the ground-level camera during 3–5 s")
	await _advance_to(5.0)
	var mother_label: Label = lost.layers.get_node("Subtitle")
	var exact_mother := mother_label.text == WORDS[0]
	await _advance_to(9.96)
	_verify("B04", exact_mother and mother_label.text == WORDS[0],
		"Full mother subtitle persists across the five-second window")
	await _advance_to(10.0)
	_verify("B05", mother_label.text == "Maa...", "Final Rutvik subtitle is exact")
	var d12_before := _sample_d12_audio(film)
	_focus(false)
	var paused_at := film.elapsed
	var played_at := film.heartbeat.get_playback_position()
	var d12_paused := _sample_d12_audio(film)
	await fixture.advance(15)
	_verify("D11", is_equal_approx(film.elapsed, paused_at), "Focus loss freezes the authoritative clock")
	var d12_end := _sample_d12_audio(film)
	_focus(true)
	var d12_resumed := _sample_d12_audio(film)
	await fixture.advance(2)
	_verify("D14", film.beat == 3 and film.elapsed > paused_at and not film.heartbeat.stream_paused,
		"Focus restoration resumes the same beat and audio")
	var d12_after_resume := _sample_d12_audio(film)
	var d12_samples := {"before_loss": d12_before, "after_loss": d12_paused,
		"end_pause": d12_end, "after_restore": d12_resumed, "after_restore_two_ticks": d12_after_resume}
	for sample_name in d12_samples:
		print("PROMPT65_D12_SAMPLE ", sample_name, " ", JSON.stringify(d12_samples[sample_name]))
	var d12_heartbeat_end: float = d12_end.players.Heartbeat.position
	var d12_drift := absf(d12_heartbeat_end - played_at)
	var d12_players := _d12_player_conditions(d12_samples)
	var heartbeat_stable := d12_drift < FOCUS_AUDIO_TOLERANCE
	var players_match := d12_players.values().all(func(player): return not player.conditions.values().has(false))
	var d12_pass := heartbeat_stable and players_match
	print("PROMPT65_D12_RESULT ", JSON.stringify({
		"display": DisplayServer.get_name(), "heartbeat_start": played_at,
		"heartbeat_end": d12_heartbeat_end, "heartbeat_abs_drift": d12_drift,
		"tolerance": FOCUS_AUDIO_TOLERANCE, "heartbeat_below_tolerance": heartbeat_stable,
		"players": d12_players, "combined": d12_pass,
	}))
	_verify("D12", d12_pass, "Focus pauses and restores every active stream, preserves idle playback and keeps drift below tolerance")
	await _advance_to(12.0)
	_verify("C01", lost.layers.get_node("Struggle").text == "Click repeatedly to get up",
		"Exact instruction begins at 12 s")
	var before_click := film.shot.global_position
	var previous_clicks := film.clicks
	_mouse(true)
	await fixture.advance(10)
	_verify("C03", film.clicks == previous_clicks + 1 and film.shot.global_position.y > before_click.y + 0.08,
		"Fresh click raises the camera within the local shot")
	_mouse(true)
	await fixture.advance(6)
	_verify("C04", film.clicks == previous_clicks + 1, "Held or duplicate LMB does not count again")
	_mouse(false)
	var start_feet: Transform3D = escape.player.global_transform
	var before_input: Dictionary = safe.state.snapshot()
	Input.action_press("move_forward")
	Input.action_press(Boss.Prayer.ACTION)
	_lost_key(KEY_U, true)
	_lost_key(KEY_E, true)
	var max_rise := 0.0
	for i in 140:
		if film.beat != 4:
			break
		_mouse(true)
		_mouse(false)
		await fixture.advance(1)
		max_rise = maxf(max_rise, film.shot.global_position.y - before_click.y)
	Input.action_release("move_forward")
	Input.action_release(Boss.Prayer.ACTION)
	_lost_key(KEY_U, false)
	_lost_key(KEY_E, false)
	await _advance_to(15.0)
	_verify("C02", film.beat == 5 and lost.layers.get_node("Struggle").text.is_empty(),
		"Instruction disappears at 15 s")
	_verify("C06", film.beat == 5 and absf(_beat_times[5] - 15.0) <= TICK,
		"Ordinary response does not shift the scheduled boundary")
	_verify("C07", film.clicks > 20 and absf(film.elapsed - 15.0) <= TICK,
		"Click flooding does not prolong the interaction")
	_verify("C08", max_rise <= 0.241, "Click flooding remains within the 0.24 m camera-rise envelope")
	_verify("C09", safe.state.meter_value(&"health") == 0.0, "Clicks cannot restore health")
	_verify("C11", safe.interaction._pending_actions.is_empty() and not safe.interaction.is_physics_processing(),
		"LMB never queues gameplay actions")
	_verify("C12", safe.state.snapshot() == before_input and escape.player.global_transform == start_feet
		and not escape.player.is_processing_unhandled_input() and not boss.mic.enabled(),
		"Gameplay movement, prayer, inventory and mic are suspended")
	await _advance_to(20.0)
	_verify("B08", not film.heartbeat.playing and not film.breath.playing, "Heart and breath stop at the black cut")
	_verify("B09", film.entrance == wada.get_node("ArrivalMarkers/MainEntrance"),
		"Departure uses the authored Wada main doorway")
	await _advance_to(28.0)
	var actual_z: Array[float] = []
	for entry in film.lamps:
		actual_z.append(entry.lamp.global_position.z)
	_verify("B11", actual_z == [-44.0, -51.0, -59.0, -67.0], "City shot uses the four original road lights")
	var sequence_ok := true
	for off in 4:
		await _advance_to(30.11 + off * 1.03)
		for i in 4:
			sequence_ok = sequence_ok and film.lamps[i].lamp.visible == (i > off) \
				and film.lamps[i].bulb.visible == (i > off)
	_verify("B12", sequence_ok, "Four lamps and their paired bulbs switch off in order")
	var lighting := _read_original_lighting(film)
	_lost_key(KEY_ENTER, true)
	_lost_key(KEY_SPACE, true)
	_mouse(true)
	await _until_card()
	_verify("D15", lost._retry_button().disabled and lost._menu_button().disabled
		and not lost._retry_button().has_focus(), "Held Enter, Space and LMB leave both actions disabled")
	_lost_key(KEY_ENTER, false)
	_lost_key(KEY_SPACE, false)
	_mouse(false)
	await fixture.advance(4)
	_verify("B01", _beat_times.size() == 10 and _beat_times_match(), "All ten boundaries are observed in order")
	_verify("B02", is_equal_approx(film.elapsed, 38.0) if is_instance_valid(film) else _finished_full,
		"Full active clock completed at 38 s")
	_verify("B06", _words == WORDS, "Approved subtitles play in order")
	_verify("B07", _words.size() == 4 and lost.layers.get_node("Subtitle").text.is_empty(), "No extra dialogue")
	_verify("B13", lost.phase == Lost.Phase.CARD and _lost_starts == 1 and lost.presentation == null,
		"Exactly one card, with no active presentation")
	_verify("C10", lost.phase == Lost.Phase.CARD and safe.state.meter_value(&"health") == 0.0,
		"Active clicking converges on the standard LOST ending")
	_verify("D03", lost.viewed, "Full first view records viewing history")
	_verify("E16", _lights_match(lighting), "Temporary light and bulb overrides are restored")
	_verify_card()
	_full_terminal = _terminal()
	_verify("A09", _counts_as_loss_only(), "LOST emits no victory and creates no PERFECT checkpoint")
	lost._retry_button().pressed.emit()
	_verify("E06", _matches_checkpoint(cp9), "CP9 restores exact run, pose, equipment, bike and furniture")
	_verify("E11", safe.state.snapshot() == cp9.run, "Retry grants no extras")
	_verify("E12", escape.player.is_physics_processing() and escape.player.is_processing_unhandled_input()
		and safe.interaction.is_physics_processing() and camera.current, "Retry restores normal controls and camera")
	_verify("E13", lost.phase == Lost.Phase.IDLE and boss.stage != Boss.Stage.DEFEAT,
		"Retry clears the terminal latch")
	_verify("D04", lost.viewed, "CP9 Retry preserves completed viewing history")
	await fixture.advance(3)
	_verify("E17", lost.layers == null and lost.presentation == null and presenter_ref.get_ref() == null,
		"Retry leaves no owned presentation node or cinematic input handler")
	print("PROMPT65_LOST_TIMELINE beat_times=", _beat_times, " finished=", _finished_full,
		" max_click_rise=", max_rise, " max_click_window_tick_count=", 140)


var _finished_full := false


func _observe_finish(full: bool, film: Presenter) -> void:
	_finished_full = full and is_equal_approx(film.elapsed, Presenter.DURATION)


func _beat_times_match() -> bool:
	for i in Presenter.BEATS.size():
		if absf(_beat_times[i] - Presenter.BEATS[i]) > TICK:
			return false
	return true


func _read_original_lighting(film: Presenter) -> Array[Dictionary]:
	return film.lamps.duplicate(true)


func _lights_match(entries: Array[Dictionary]) -> bool:
	return entries.size() == 4 and entries.all(func(entry):
		return entry.lamp.visible == entry.visible and entry.bulb.visible == entry.bulb_visible \
			and is_equal_approx(entry.lamp.light_energy, entry.energy) and is_equal_approx(entry.lamp.omni_range, entry.range) \
			and entry.bulb.material_override == entry.material)


func _verify_card() -> void:
	var rows := lost.layers.get_node("Card/Rows")
	_verify("E01", rows.get_node("Title").text == "LOST", "Heading text")
	_verify("E02", rows.get_node("Souls").text == "99 souls remained trapped.", "First supporting line")
	_verify("E03", rows.get_node("Sacrifice").text == "The hundredth set her free.", "Second supporting line")
	var actions := rows.get_children().filter(func(child): return child is Button)
	_verify("E04", actions.size() == 2, "Exactly two ending actions")
	_verify("E05", actions.map(func(button): return button.text) == ["Retry", "Main Menu"], "Exact action labels")


func _terminal() -> Dictionary:
	return {"health": safe.state.meter_value(&"health"), "phase": lost.phase,
		"blocked_input": not escape.player.is_processing_unhandled_input(),
		"blocked_interaction": not safe.interaction.is_physics_processing(), "loss_only": _counts_as_loss_only(),
		"no_owned_stage": lost.presentation == null, "camera_returned": camera.current,
		"actor_defeat": boss.stage == Boss.Stage.DEFEAT, "panel": lost.layers.get_node("Card").visible}


func _counts_as_loss_only() -> bool:
	return not haveli.perfect_victory and store.latest_perfect() == &"" \
		and fixture.room.get_node("TemplePerfectEnding").phase == 0 and victories.is_empty()


func _matches_checkpoint(saved: Dictionary) -> bool:
	var world: Dictionary = saved.world.jungle
	var arena: Dictionary = saved.world.haveli_arrival.boss
	return safe.state.snapshot() == saved.run and escape.player.global_transform.is_equal_approx(world.player) \
		and camera.rotation.is_equal_approx(world.camera) and safe.bike.capture_checkpoint() == world.bike \
		and safe.jungle.canister.capture_checkpoint() == world.canister \
		and boss.prayer.completed == arena.completed and boss.furniture[0].global_transform.is_equal_approx(arena.poses[0])


func _save_verse(count: int) -> void:
	_idle()
	boss.prayer.restore(count - 1)
	boss.prayer.elapsed = 6.99
	Input.action_press(Boss.Prayer.ACTION)
	await fixture.advance(2)
	Input.action_release(Boss.Prayer.ACTION)
	await fixture.advance(6)


func _fresh_skip() -> void:
	_lost_key(KEY_ENTER, true)
	await fixture.advance(49)
	_lost_key(KEY_ENTER, false)
	await fixture.advance(3)


func _checkpoint_and_skip() -> void:
	await _complete_opening()
	await _place_at_test_floor()
	await _save_verse(12)
	_lost_key(KEY_ENTER, true)
	_fatal()
	if lost.phase != Lost.Phase.PLAYING:
		_verify("E07", false, "Second loss must reach the production cinematic")
		return
	var film := lost.presentation
	_verify("D05", film.skip_available and lost.layers.get_node("Skip").text == "Hold Enter to skip",
		"Later viewing exposes the approved skip control")
	await fixture.advance(48)
	_verify("D09", lost.phase == Lost.Phase.PLAYING and film.hold == 0.0, "Preheld Enter cannot skip")
	_lost_key(KEY_ENTER, false)
	_lost_key(KEY_ENTER, true)
	await fixture.advance(40)
	_verify("D06", lost.phase == Lost.Phase.PLAYING and film.hold > 0.0 and film.hold < 0.75,
		"Under-threshold hold cannot skip")
	_lost_key(KEY_ENTER, false)
	_verify("D08", film.hold == 0.0, "Enter release resets progress")
	_lost_key(KEY_ENTER, true)
	await fixture.advance(20)
	_focus(false)
	_verify("D13", film.hold == 0.0, "Focus loss discards a partially earned skip hold")
	_focus(true)
	await fixture.advance(47)
	_verify("D09b", lost.phase == Lost.Phase.PLAYING, "Enter held during refocus remains stale")
	_lost_key(KEY_ENTER, false)
	var skipped_at := [0.0]
	film.completed.connect(func(full): skipped_at[0] = film.hold if not full else -1.0)
	await _fresh_skip()
	_verify("D07", lost.phase == Lost.Phase.CARD and absf(skipped_at[0] - 0.75) <= TICK,
		"Fresh continuous hold completes at 0.75 s")
	if lost.phase != Lost.Phase.CARD:
		return
	_verify("D10", _terminal() == _full_terminal, "Full playback and skip have equivalent terminal ownership and flags")
	var cp10: Dictionary = store._checkpoints.get(Milestones.CP10, {})
	lost._retry_button().pressed.emit()
	_verify("E07", not cp10.is_empty() and _matches_checkpoint(cp10), "Latest CP10 restores the exact saved state")
	await fixture.advance(6)
	await _save_verse(24)
	var cp11: Dictionary = store._checkpoints.get(Milestones.CP11, {})
	_fatal()
	await _fresh_skip()
	if lost.phase != Lost.Phase.CARD:
		_verify("E08", false, "CP11 loss must reach the card")
		return
	lost._retry_button().pressed.emit()
	_verify("E08", not cp11.is_empty() and _matches_checkpoint(cp11), "Latest CP11 restores the exact saved state")
	await fixture.advance(8)
	await _start_handoff(true)
	_verify("E10", not store.has_checkpoint(Milestones.CP12) and lost.latest_retry() == Milestones.CP11,
		"Pending airborne CP12 cannot displace the latest actual save")
	await _until_checkpoint()
	var cp12: Dictionary = store._checkpoints.get(Milestones.CP12, {})
	_fatal()
	_verify("E09a", not cp12.is_empty() and lost.phase == Lost.Phase.PLAYING
		and final_stage.stage == Final.Stage.LOST and not final_stage.controls_are_locked(),
		"Fatal B11.6 event releases the pre-existing presentation lease")
	await _fresh_skip()
	if lost.phase != Lost.Phase.CARD:
		_verify("E09", false, "CP12 loss must reach the card")
		return
	lost._retry_button().pressed.emit()
	_verify("E09", not cp12.is_empty() and _matches_checkpoint(cp12), "Eligible CP12 restores the actual final-entry snapshot")
	_verify("E14", lost.viewed, "Completed viewing history survives CP12 restore")
	_verify("E15", _lost_starts == 4 and lost.phase == Lost.Phase.IDLE,
		"Repeated fatal handoffs and user Retry actions complete independently")
	await fixture.advance(6)
	final_stage.stage = Final.Stage.DEFEATED
	_verify("A08", not boss.handle_defeat() and lost.phase == Lost.Phase.IDLE, "Committed Bhakshi victory is excluded")
	var terminal_state = final_stage.stage
	_set_health(0.0)
	var claimed := boss.handle_defeat()
	_set_health(25.0)
	_verify("F07", not claimed and terminal_state == final_stage.stage and _counts_as_loss_only(),
		"Correct victory-stage ownership cannot be claimed by LOST")
	store.retry(Milestones.CP7)
	await fixture.advance(5)
	var earlier: Dictionary = store._checkpoints[Milestones.CP7]
	safe.state.apply_damage(100.0)
	await fixture.advance(3)
	_verify("A10", lost.phase == Lost.Phase.IDLE and safe.state.snapshot() == earlier.run,
		"Ordinary non-boss fatal damage still restores via JungleEntry")


func _second_route_and_menu() -> void:
	await fixture.cleanup()
	toilet_mode = true
	if not await _prepare():
		_verify("B10", false, "Toilet route did not establish its production hall")
		return
	_fatal()
	if lost.phase != Lost.Phase.PLAYING:
		_verify("C05", false, "Toilet-route fatal event should start the full presentation")
		return
	var film := lost.presentation
	await _advance_to(27.65)
	_verify("B10", haveli.route == Sleep.TOILET_ROUTE and film.entrance == wada.get_node("ArrivalMarkers/MainEntrance")
		and film.entrance.to_local(film.bhakshi.global_position).z >= -0.44 and film.shot.far < 3.0,
		"Toilet route shares cropped main-doorway shot and stops at its threshold")
	await _until_card()
	_verify("C05", lost.phase == Lost.Phase.CARD and lost.viewed, "Zero clicks complete the full cinematic")
	_verify("F08", not fixture.room.get_node("TempleDawn").ending_started, "SURVIVED handoff stays inactive")
	_verify("F09", not escape.temple.loop.ending.running, "LOST IN THE LOOP stays inactive")
	if lost.phase != Lost.Phase.CARD:
		return
	var previous: WeakRef = weakref(fixture.room)
	var coordinator: WeakRef = weakref(lost)
	var finished: WeakRef = weakref(film) if is_instance_valid(film) else null
	current_scene = fixture.room
	lost._menu_button().pressed.emit()
	lost._menu_button().pressed.emit()
	await fixture.advance(6)
	_verify("F01", is_instance_valid(current_scene) and current_scene.scene_file_path == Lost.MENU,
		"Main Menu uses the existing scene")
	_verify("F02", previous.get_ref() == null, "Terminal canonical chapter is released")
	_verify("F03", finished == null or finished.get_ref() == null, "LOST-owned audio nodes are freed")
	_verify("F04", coordinator.get_ref() == null and previous.get_ref() == null,
		"Attack owner and terminal coordinator cannot resume after scene replacement")
	_verify("F10", previous.get_ref() == null and coordinator.get_ref() == null,
		"No LOST-owned nodes survive replacement")
	if is_instance_valid(current_scene) and current_scene.scene_file_path == Lost.MENU:
		var started := await IntroductionFixture.start_through_introduction(self, current_scene)
		var fresh := current_scene
		var correct_chapter := started and is_instance_valid(fresh) \
			and fresh.scene_file_path == "res://scenes/chapters/office_to_temple_escape.tscn"
		_verify("F05", correct_chapter,
			"Start Game creates a fresh canonical chapter")
		_verify("F06", correct_chapter and not fresh.get_node("TempleLostEnding").viewed,
			"Fresh chapter resets completed LOST viewing history")


func _rendered() -> void:
	current_scene = fixture.room
	_fatal()
	if lost.phase != Lost.Phase.PLAYING:
		_verify("R00", false, "Rendered fatal handoff starts the LOST presenter")
		return
	var film := lost.presentation
	var owned_camera: WeakRef = weakref(film.shot)
	var owned_audio: WeakRef = weakref(film.laugh)
	var owned_layers: WeakRef = weakref(lost.layers)
	film.beat_started.connect(_observe_beat)
	await _advance_to(2.8)
	await RenderingServer.frame_post_draw
	var floor_eye := film.shot.global_position
	var clear_floor := not film._eye_blocked and floor_eye.y < film._defeat_eye.origin.y - 0.25
	var vital_cues_started := film.heartbeat.playing and film.breath.playing
	await _advance_to(4.1)
	await RenderingServer.frame_post_draw
	_verify("R01", root.size == Vector2i(1280, 720)
		and RenderingServer.get_current_rendering_method() == "gl_compatibility", "1280x720 Compatibility")
	_verify("R02", lost.presentation.shot.current and lost.presentation._hands.all(func(hand): return hand.is_visible_in_tree()),
		"Rendered floor camera and both primitive hands are active")
	_verify("R07", clear_floor and not film._eye_blocked and film.shot.global_position.y > floor_eye.y + 0.08,
		"Ground-level collapse and automatic rise use clear sampled camera poses")
	await _advance_to(7.0)
	await RenderingServer.frame_post_draw
	_verify("R03", lost.presentation.mother.is_visible_in_tree() and lost.layers.get_node("Subtitle").text == WORDS[0],
		"Mother proxy and exact subtitle reach the rendered scene")
	await _advance_to(12.0)
	var struggle_floor := film.shot.global_position.y
	var click_count := film.clicks
	_mouse(true)
	await fixture.advance(10)
	_mouse(false)
	await RenderingServer.frame_post_draw
	var rise := film.shot.global_position.y - struggle_floor
	_verify("R08", lost.layers.get_node("Struggle").text == "Click repeatedly to get up"
		and film.clicks == click_count + 1 and rise > 0.08 and rise <= 0.241 and not film._eye_blocked,
		"Fresh LMB produces a bounded, clear rise in the rendered struggle")
	await _advance_to(17.3)
	await RenderingServer.frame_post_draw
	var subtitle: Label = lost.layers.get_node("Subtitle")
	_verify("R09", subtitle.is_visible_in_tree() and subtitle.text == WORDS[3] and _words == WORDS
		and not film.mother.is_visible_in_tree() and film.bhakshi.is_visible_in_tree(),
		"Exact approved subtitles dispatch in order and the mother proxy changes to Bhakshi")
	await _advance_to(20.1)
	_verify("R10", vital_cues_started and not film.heartbeat.playing and not film.breath.playing,
		"Heartbeat and breathing start in the opening and stop at the death boundary")
	await _advance_to(24.0)
	await RenderingServer.frame_post_draw
	_verify("R04", lost.presentation.bhakshi.is_visible_in_tree() and lost.presentation.shot.far < 3.0,
		"Existing proxy and cropped Haveli shot reach the rendered scene")
	_verify("R11", film.entrance == wada.get_node("ArrivalMarkers/MainEntrance"),
		"Rendered departure references the existing main doorway")
	await _advance_to(29.0)
	var light_order := film.lamps.size() == 4 and film.lamps.all(func(entry):
		return entry.lamp.visible and entry.bulb.visible)
	for off in 4:
		await _advance_to(30.11 + off * 1.03)
		for i in film.lamps.size():
			light_order = light_order and film.lamps[i].lamp.visible == (i > off) \
				and film.lamps[i].bulb.visible == (i > off)
	_verify("R12", light_order, "Four road lamps and bulb meshes switch off in order")
	await _advance_to(33.6)
	await RenderingServer.frame_post_draw
	_verify("R05", lost.presentation.bhakshi.is_visible_in_tree()
		and lost.presentation.lamps.all(func(entry): return not entry.lamp.visible and not entry.bulb.visible),
		"The four extinguished lamps and silhouette reach the rendered scene")
	var original_lights := _read_original_lighting(film)
	await _rendered_laughter_focus(film)
	_lost_key(KEY_ENTER, true)
	_lost_key(KEY_SPACE, true)
	_mouse(true)
	var card_ready := await _until_card()
	await RenderingServer.frame_post_draw
	_verify("R06", card_ready and lost.layers.get_node("Card").is_visible_in_tree() and lost._retry_button().is_visible_in_tree(),
		"The ending card and Retry control reach the rendered scene")
	var rows := lost.layers.get_node("Card/Rows")
	var actions := rows.get_children().filter(func(child): return child is Button)
	_verify("R13", rows.get_node("Title").text == "LOST"
		and rows.get_node("Souls").text == "99 souls remained trapped."
		and rows.get_node("Sacrifice").text == "The hundredth set her free."
		and actions.map(func(button): return button.text) == ["Retry", "Main Menu"],
		"Rendered card exposes the exact text and two actions")
	_verify("R14", card_ready and lost._retry_button().disabled and lost._menu_button().disabled
		and not escape.player.is_processing_unhandled_input(),
		"Held inputs cannot activate either ending action or gameplay")
	_lost_key(KEY_ENTER, false)
	_lost_key(KEY_SPACE, false)
	_mouse(false)
	await fixture.advance(4)
	_verify("R15", _lights_match(original_lights) and owned_camera.get_ref() == null and owned_audio.get_ref() == null,
		"Full playback restores streetlights and releases the owned camera and audio")
	if card_ready:
		lost._retry_button().pressed.emit()
		await fixture.advance(3)
	_verify("R16", lost.phase == Lost.Phase.IDLE and owned_layers.get_ref() == null and camera.current,
		"Rendered Retry clears the ending UI and restores the gameplay camera")


func _rendered_laughter_focus(film: Presenter) -> void:
	# Wait for a naturally advancing laughter stream so a restart is observable.
	for i in 45:
		if not is_instance_valid(film) or film.laugh.get_playback_position() >= 0.08:
			break
		await fixture.advance(1)
	if not is_instance_valid(film):
		_verify("L01", false, "The city cue survives to the focus probe")
		return
	var before := _sample_d12_audio(film)
	var start: Dictionary = before.players.Laughter
	var began_active: bool = before.beat_index == 9 and start.valid and start.stream_assigned \
		and start.playing and not start.paused and start.position >= 0.08
	_verify("L01", began_active, "Laughter starts and advances naturally during the city reveal")
	var pause_us := Time.get_ticks_usec()
	_focus(false)
	var pause_entry := _sample_d12_audio(film)
	await fixture.advance(15)
	var pause_end := _sample_d12_audio(film)
	var pause_seconds := float(Time.get_ticks_usec() - pause_us) / 1000000.0
	var drift := absf(float(pause_end.players.Laughter.position) - float(pause_entry.players.Laughter.position))
	var same_stream: bool = [pause_entry, pause_end].all(func(sample):
		return (sample.players.Laughter.valid and sample.players.Laughter.instance_id == start.instance_id
			and sample.players.Laughter.stream_id == start.stream_id))
	_verify("L02", same_stream and pause_entry.players.Laughter.paused and pause_end.players.Laughter.paused
		and drift < FOCUS_AUDIO_TOLERANCE, "Active laughter remains paused and below the strict 0.02 s tolerance")
	var other_cues_idle := true
	for cue in ["Heartbeat", "Breathing", "SyntheticCharacterCue"]:
		var entry: Dictionary = before.players[cue]
		var end: Dictionary = pause_end.players[cue]
		other_cues_idle = other_cues_idle and not entry.playing and not end.playing \
			and entry.stream_id == end.stream_id and entry.position == end.position
	_verify("L03", pause_entry.focus_paused and pause_end.focus_paused
		and pause_entry.active_time == before.active_time and pause_end.active_time == before.active_time
		and pause_end.beat_index == before.beat_index and other_cues_idle and lost.phase == Lost.Phase.PLAYING
		and not lost.layers.get_node("Card").visible, "Simulated focus loss holds the beat with no new cue or card")
	_focus(true)
	var resume_us := Time.get_ticks_usec()
	var resume := _sample_d12_audio(film)
	var resumed: Dictionary = resume.players.Laughter
	var paused_position: float = pause_end.players.Laughter.position
	_verify("L04", resume.beat_index == before.beat_index and resume.active_time == before.active_time
		and resumed.valid and resumed.instance_id == start.instance_id and resumed.stream_id == start.stream_id
		and resumed.playing and not resumed.paused and absf(float(resumed.position) - paused_position) < FOCUS_AUDIO_TOLERANCE,
		"Focus restore resumes the same beat and laughter stream at the paused position")
	var observed := resume
	for i in 60:
		if lost.phase != Lost.Phase.PLAYING or Time.get_ticks_usec() - resume_us >= 1000000:
			break
		await fixture.advance(1)
		if is_instance_valid(film):
			observed = _sample_d12_audio(film)
			if float(observed.players.Laughter.position) > paused_position + 0.005:
				break
	var observed_laughter: Dictionary = observed.players.Laughter
	_verify("L05", observed.active_time > resume.active_time and observed.beat_index == resume.beat_index
		and observed_laughter.playing and not observed_laughter.paused and observed_laughter.stream_id == start.stream_id
		and float(observed_laughter.position) > paused_position + 0.005,
		"Laughter playback advances within the bounded real-audio observation")
	print("PROMPT65_LOST_RENDER_AUDIO ", JSON.stringify({
		"before": before, "pause_entry": pause_entry, "pause_end": pause_end,
		"resume": resume, "observed": observed, "pause_wall_seconds": pause_seconds,
		"resume_observation_wall_seconds": float(Time.get_ticks_usec() - resume_us) / 1000000.0,
		"pause_drift": drift, "pause_tolerance": FOCUS_AUDIO_TOLERANCE,
		"resume_bound_wall_seconds": 1.0, "resume_bound_ticks": 60,
	}))


func _inspection_keys(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_F8 and event.pressed and not event.echo \
			and lost.phase == Lost.Phase.IDLE:
		_fatal()


func _finish() -> void:
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
	elif fixture != null and is_instance_valid(fixture.room):
		await fixture.cleanup()
	for group in group_counts:
		var result: Vector2i = group_counts[group]
		print("PROMPT65_LOST_GROUP ", group, " passed=", result.x, " failed=", result.y)
	print("PROMPT65_LOST_COMPLETED passed=", passes, " failed=", failures)
	quit(1 if failures else 0)
