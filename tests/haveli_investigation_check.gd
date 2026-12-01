extends "res://tests/haveli_exploration_check.gd"

const Investigation := Exploration.Investigation
const Attacks := Investigation.Attacks
const Milestones := Haveli.Checkpoints

var inquiry: Investigation


func _run() -> void:
	if not await _setup_chapter():
		return
	if not await _reach_arrival(Sleep.HOME_ROUTE):
		_check(false, "Fixture reaches the original Haveli arrival")
		await _finish()
		return
	await _place_wada(Vector3(6.5, 0, 0.60), 132)
	if not store.has_checkpoint(Milestones.CP7):
		_check(false, "Real wake-up creates CP7")
		await _finish()
		return
	chapter = haveli.exploration
	inquiry = chapter.investigation
	var args := OS.get_cmdline_user_args()
	if "--startup-check" in args:
		await _inspect(&"clue", Vector3(8.24, 3.5, 18.28), false)
		var valid := _valid_panel(&"clue") and root.size == Vector2i(1280, 720) \
			and RenderingServer.get_current_rendering_method() == "gl_compatibility"
		print("B11.3 startup window=", root.size, " renderer=", RenderingServer.get_current_rendering_method(),
			" bilingual read panel=", valid)
		_check(valid, "Bilingual inspection panel renders in the 1280 × 720 Compatibility window")
		await _finish()
		return
	if "--inspect-investigation" in args or "--inspect-aggression" in args or "--inspect-cp8" in args:
		if "--inspect-aggression" in args:
			await _read_diary()
			if not inquiry.diary_read():
				_check(false, "Aggression inspection has read both Study pages")
				await _finish()
				return
			safe.state.grant_item(State.VIBHUTI, 3, &"investigation_inspection")
			await _place_wada(Vector3(0, 0, 5.5))
			var center := wada.to_global(Vector3(0, 0, 8.5))
			escape.player.look_at(Vector3(center.x, escape.player.global_position.y, center.z))
			camera.rotation = Vector3.ZERO
		elif "--inspect-cp8" in args:
			await _collect_and_unlock()
			await _read_diary()
			await _inspect(&"record", Vector3(9.70, 3.5, 9.55))
			await _inspect(&"clue", Vector3(8.24, 3.5, 18.28))
			await fixture.advance(260)
			if not store.has_checkpoint(Milestones.CP8):
				_check(false, "CP8 inspection has a saved checkpoint")
				await _finish()
				return
		root.window_input.connect(_inspection_key)
		print("B11.3 inspection · E reads and interacts · F9 Retry · F10 return to CP7")
		return
	await _check_attacks()
	await _check_protection()
	await _check_progression()
	await _check_retry_grace()
	await _finish()


func _finish() -> void:
	if is_instance_valid(inquiry) and inquiry.attacks.playing():
		inquiry.attacks.cancel()
		await fixture.advance(1)
	await fixture.cleanup()
	print("B11.3: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _inspection_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10:
		store.retry(Milestones.CP7)
	else:
		super._inspection_key(event)


func _aim_and_use(item: Investigation.Fixture, at: Vector3) -> bool:
	await _place_wada(at)
	camera.look_at(item.target_shape.global_position)
	var targeted: bool = safe.interaction._target(-1.0, true) == item
	if targeted:
		await _press_interact()
	else:
		printerr("Could not target ", item.name, " from ", at, " hit=", safe.interaction._target(-1.0, true))
	return targeted


func _inspect(id: StringName, at: Vector3, acknowledge := true) -> bool:
	if not await _aim_and_use(inquiry.notes[id], at):
		return false
	var valid := _valid_panel(id)
	if acknowledge:
		await _press(KEY_ESCAPE)
	return valid and (not acknowledge or not inquiry.is_reading())


func _valid_panel(id: StringName) -> bool:
	var expected: Array = Investigation.PAGES[id]
	if not inquiry.panel.visible or inquiry.page != id or inquiry.hindi.text != expected[1] or inquiry.english.text != expected[2]:
		return false
	if id == &"ritual":
		return not inquiry.hindi.visible
	var font := inquiry.hindi.get_theme_font("font")
	var line := TextLine.new()
	if not line.add_string(inquiry.hindi.text, font, 32, "hi"):
		return false
	for codepoint in inquiry.hindi.text.length():
		if not font.has_char(inquiry.hindi.text.unicode_at(codepoint)):
			return false
	var glyphs := TextServerManager.get_primary_interface().shaped_text_get_glyphs(line.get_rid())
	return not glyphs.is_empty() and line.get_line_width() > 0.0 and inquiry.english.get_line_count() > 0


func _read_diary() -> void:
	await _inspect(&"diary_2", Vector3(-8.99, 3.5, 18.23))
	await _inspect(&"diary_1", Vector3(-9.69, 3.5, 18.23))


func _collect_and_unlock(check_locks := false) -> void:
	var bhakshi := Vector3(6.0, 3.5, 15.78)
	var locked := Vector3(6.38, 3.5, 8.15)
	var storage := Vector3(7.64, 0, 17.87)
	if check_locks:
		var read_door := await _aim_and_use(inquiry.doors[0], bhakshi)
		_check(read_door and "Key 1 required" in inquiry.doors[0].interaction_prompt() and not inquiry.doors[0].open,
			"Bhakshi’s door identifies missing Key 1")
		var walked := await _walk_toward(wada.to_global(Vector3(6, 3.5, 17.65)), 48, false)
		_check(not walked, "The locked room opening physically stops the player")
		_check(await _aim_and_use(inquiry.doors[1], locked) and "Key 2 required" in inquiry.doors[1].interaction_prompt()
			and not inquiry.doors[1].open, "The Locked Room door identifies missing Key 2")
		_check(not inquiry.pickups[0].visible, "Key 1 stays inside the closed Storage Room cupboard")
	await _aim_and_use(inquiry.cupboard, storage)
	await fixture.advance(16)
	var key1 := await _aim_and_use(inquiry.pickups[0], Vector3(8.23, 0, 18.05))
	if check_locks:
		_check(key1 and inquiry.collected[0] and not inquiry.pickups[0].visible and not is_instance_valid(safe.interaction.carried_prop),
			"Key 1 is collected once without occupying the carrying slot")
		inquiry.pickups[0].interact(safe.interaction)
		_check(inquiry.collected == [true, false] and inquiry.pickups[0].collision_layer == 0, "Key 1 cannot be collected again")
	await _aim_and_use(inquiry.doors[0], bhakshi)
	if check_locks:
		_check(inquiry.unlocked[0] and not inquiry.doors[0].open and escape.player.is_physics_processing(),
			"Key 1 unlocks Bhakshi’s door in place")
	await _aim_and_use(inquiry.doors[0], bhakshi)
	var key2 := await _aim_and_use(inquiry.pickups[1], Vector3(9.64, 3.5, 18.23))
	if check_locks:
		_check(inquiry.doors[0].open and key2 and inquiry.collected == [true, true] and not inquiry.read.has(&"clue"),
			"Open Bhakshi’s Room normally and collect Key 2 before reading the clue")
		inquiry.pickups[1].interact(safe.interaction)
		_check(inquiry.collected == [true, true] and not inquiry.pickups[1].visible, "Key 2 cannot be collected again")
	await _aim_and_use(inquiry.doors[1], locked)
	await _aim_and_use(inquiry.doors[1], locked)
	if check_locks:
		_check(inquiry.unlocked == [true, true] and inquiry.doors[1].open, "Key 2 unlocks only the Locked Room and E opens it")
	safe.subtitle.clear()


func _check_attacks() -> void:
	var attacks := inquiry.attacks
	await _light()
	var hall := Vector3(0, 0, 8.4)
	var rear := Vector3(0, 0, 17.4)
	await _place_wada(hall)
	await fixture.advance(540)
	_check(not attacks.playing() and attacks.resolved.is_empty() and not inquiry.diary_read(), "No damaging attack starts before diary discovery")
	safe.state.grant_item(State.VIBHUTI, 3, &"investigation_vibhuti")
	await _press(KEY_V)
	_check(safe.state.quantity(State.VIBHUTI) == 3, "Vibhuti input remains inactive in the Haveli before the diary")
	_check(await _inspect(&"ritual", Vector3(-8.5, 0, 16.78)) and inquiry.read.is_empty(), "Optional ritual evidence does not count as a required reading")
	_check(await _inspect(&"diary_2", Vector3(-8.99, 3.5, 18.23)) and not inquiry.diary_read(),
		"The Study is accessible while both doors are locked and one diary page is insufficient")
	_check(await _inspect(&"diary_1", Vector3(-9.69, 3.5, 18.23)) and inquiry.diary_read(),
		"Reading both bilingual Study pages activates post-diary aggression")
	safe.state.change_meter(&"fear", 42.0)
	await _press(KEY_V)
	_check(safe.state.quantity(State.VIBHUTI) == 2 and is_equal_approx(safe.state.meter_value(&"fear"),
		42.0 - safe.state.balance.vibhuti_fear_reduction), "V consumes one charge and applies the existing fear reduction")
	await fixture.advance(20)
	await _place_wada(hall)
	_check(attacks.current == Attacks.Attack.SHADOW and attacks.warning.visible and attacks.circle.visible
		and attacks.apparition.visible and Attacks.WARNINGS[attacks.current] == 1.6, "The hall shows the fixed shadow warning")
	_check(await _inspect(&"diary_1", Vector3(-9.69, 3.5, 18.23), false)
		and not attacks.playing() and attacks.resolved.is_empty() and attacks.ready_in > 19.8,
		"Opening an inspection panel cancels a warning without consuming it")
	await fixture.advance(130)
	_check(inquiry.is_reading() and not attacks.playing(), "The open reading panel blocks new attacks")
	await _press(KEY_ESCAPE)
	await fixture.advance(18)
	await _place_wada(hall)
	await fixture.advance(900)
	_check(not attacks.playing(), "The canceled warning respects the 20-second attack cooldown")
	await fixture.advance(201)
	_check(attacks.current == Attacks.Attack.SHADOW and escape.player.is_physics_processing()
		and escape.player.is_processing_unhandled_input(), "A canceled shadow strike can retry with movement and look enabled")
	var stuns: Array[float] = []
	var record_stun := func(duration: float): stuns.append(duration)
	safe.state.stun_requested.connect(record_stun)
	await _press(KEY_B)
	_check(safe.state.quantity(State.VIBHUTI) == 1 and attacks.current == Attacks.Attack.SHADOW,
		"A missed vibhuti throw spends a charge and leaves the warning active")
	camera.look_at(attacks.apparition.global_position + Vector3.UP)
	await _press(KEY_B)
	_check(safe.state.quantity(State.VIBHUTI) == 0 and not attacks.playing() and attacks.resolved.has(Attacks.Attack.SHADOW),
		"An aimed vibhuti hit spends a charge and resolves the shadow strike")
	_check(stuns == [safe.state.balance.vibhuti_stun_seconds], "Only the hit issues the existing vibhuti stun duration")
	safe.state.stun_requested.disconnect(record_stun)
	await _place_wada(rear)
	await fixture.advance(1220)
	_check(attacks.current == Attacks.Attack.TIMBER and attacks.strip.visible and attacks.timber.visible
		and not chapter.events.playing(), "The rear passage timber begins after the attack and horror cue spacing")
	var before: Vector2 = _meters()
	await _walk_toward(wada.to_global(Vector3(1.25, 0, 17.4)), 58)
	await fixture.advance(124)
	_check(attacks.resolved.has(Attacks.Attack.TIMBER) and _meters().is_equal_approx(before),
		"Stepping out of the fixed timber mark prevents health and fear changes")
	await fixture.advance(1230)
	_check(attacks.resolved.size() == 2 and not attacks.playing(), "Resolved attacks do not repeat within the attempt")
	_check(store.retry(Milestones.CP7) and attacks.resolved.is_empty() and not inquiry.diary_read(),
		"CP7 Retry resets the diary and both attacks")
	await fixture.advance()


func _check_protection() -> void:
	await _light()
	await _read_diary()
	await _place_wada(Vector3(0, 0, 8.4))
	await fixture.advance(590)
	safe.state.change_meter(&"health", 5.0 - safe.state.meter_value(&"health"))
	safe.state.grant_item(State.TAAVIZ, 1, &"investigation_protection")
	await fixture.advance(75)
	_check(inquiry.attacks.resolved.has(Attacks.Attack.SHADOW) and safe.state.quantity(State.TAAVIZ) == 0
		and safe.state.meter_value(&"health") == safe.state.balance.taaviz_recovery_health,
		"A fatal shadow hit uses the original taaviz protection and recovery")
	await _place_wada(Vector3(0, 0, 17.4))
	await fixture.advance(1190)
	var health: float = safe.state.meter_value(&"health")
	safe.state.grant_damage_grace(4.0)
	await fixture.advance(170)
	_check(inquiry.attacks.resolved.has(Attacks.Attack.TIMBER) and safe.state.meter_value(&"health") == health,
		"Existing damage immunity blocks a timber hit’s health damage")
	store.retry(Milestones.CP7)
	await fixture.advance()


func _check_progression() -> void:
	await _light()
	await _collect_and_unlock(true)
	_check(await _inspect(&"record", Vector3(9.70, 3.5, 9.55)) and inquiry.read.has(&"record")
		and not inquiry.diary_read() and not store.has_checkpoint(Milestones.CP8), "The final record is readable before finishing the Study")
	await _read_diary()
	_check(inquiry.diary_read() and not inquiry.completing and not store.has_checkpoint(Milestones.CP8),
		"CP8 still requires the handwritten clue")
	var attacks := inquiry.attacks
	await _place_wada(Vector3(0, 0, 8.4))
	await fixture.advance(590)
	var before := _meters()
	_check(attacks.playing(), "Shadow strike is armed in the hall before the investigation completes")
	await fixture.advance(120)
	_check(attacks.resolved.has(Attacks.Attack.SHADOW) and _meters().is_equal_approx(before + Vector2(-10, 8)),
		"Remaining in the shadow strike deals exactly 10 health damage and 8 fear")
	await _place_wada(Vector3(0, 0, 17.4))
	await fixture.advance(1200)
	before = _meters()
	_check(attacks.current == Attacks.Attack.TIMBER, "The second warning uses the rear passage")
	await fixture.advance(124)
	_check(attacks.resolved.has(Attacks.Attack.TIMBER) and _meters().is_equal_approx(before + Vector2(-8, 6)),
		"Remaining in the timber mark deals exactly 8 health damage and 6 fear")

	await _aim_and_use(chapter.flashlight_pickup, Vector3(10.16, 0, 17.57))
	await _press(KEY_T)
	chapter.drawer.set_open(true)
	await fixture.advance(18)
	safe.state.change_meter(&"bladder", 24.0)
	safe.state.record_decision(State.Decision.GOOD)
	safe.state.grant_item(State.TAAVIZ, 1, &"investigation_cp8_taaviz")
	safe.bike.refuel(5.0)
	var bike: Dictionary = safe.bike.capture_checkpoint()
	_check(await _inspect(&"clue", Vector3(8.24, 3.5, 18.28)), "The approved handwritten clue and translation display exactly")
	await fixture.advance(10)
	_check(inquiry.completing and safe.subtitle.text == Investigation.REACTION and not store.has_checkpoint(Milestones.CP8)
		and not attacks.playing(), "Rutvik’s approved line plays before CP8 and attacks are canceled")
	var finished_at := escape.player.global_position
	var meters := _meters()
	await fixture.advance(250)
	if not store.has_checkpoint(Milestones.CP8):
		_check(false, "CP8 saves when the reaction ends and the player is grounded")
		return
	var saved: Dictionary = store._checkpoints[Milestones.CP8].duplicate(true)
	_check(inquiry.complete and not inquiry.read.has(&"ritual") and finished_at.distance_to(escape.player.global_position) < 0.05
		and _meters().is_equal_approx(meters), "CP8 saves once without healing, repositioning or requiring Ritual Room")
	_check(not store.activate(Milestones.CP8) and saved == store._checkpoints[Milestones.CP8], "CP8 cannot be created twice")
	_check(inquiry._safe_floor() and inquiry.retry_pose().origin.distance_to(Vector3(8.45, 15.25, -1670.30)) < 0.002,
		"CP8 Retry marker is clear, grounded and at the approved world position")
	await _press(KEY_L)
	safe.state.change_meter(&"health", -6.0)
	safe.bike.drain_fuel(2.0)
	_check(safe.jungle.retry_jungle() and escape.player.global_position.distance_to(inquiry.retry_pose().origin) < 0.002
		and escape.player.global_basis.z.is_equal_approx(inquiry.retry_pose().basis.z)
		and safe.state.snapshot() == saved.run and safe.bike.capture_checkpoint() == bike,
		"Latest Retry restores exact CP8 pose, facing, meters, inventory, karma and motorcycle")
	_check(inquiry.complete and inquiry.read.size() == 4 and inquiry.collected == [true, true] and inquiry.unlocked == [true, true]
		and inquiry.doors[0].open and inquiry.doors[1].open and inquiry.cupboard.open and chapter.drawer.open
		and chapter.flashlight_collected and chapter.flashlight_selected and chapter.switched_on and chapter.flashlight.visible
		and chapter.first_lighter_spoken and chapter.events.occurred.size() >= 2 and attacks.resolved.size() == 2
		and attacks.ready_in >= 8.0 and not attacks.playing() and haveli.route == Sleep.HOME_ROUTE,
		"CP8 Retry restores investigation, furniture, equipment, horror flags, resolved attacks and arrival route")
	_check(store.retry(Milestones.CP7) and not store.has_checkpoint(Milestones.CP8) and not inquiry.complete
		and inquiry.read.is_empty() and inquiry.collected == [false, false] and inquiry.unlocked == [false, false]
		and attacks.resolved.is_empty() and not inquiry.doors[0].open and not inquiry.doors[1].open,
		"Explicit CP7 Retry invalidates CP8 and restores the original locked investigation")


func _check_retry_grace() -> void:
	await _light()
	await _place_wada(Vector3(0, 0, 8.4))
	await fixture.advance(554)
	await _collect_and_unlock()
	await _read_diary()
	await _inspect(&"record", Vector3(9.70, 3.5, 9.55))
	await _inspect(&"clue", Vector3(8.24, 3.5, 18.28))
	await fixture.advance(260)
	var saved: bool = store.has_checkpoint(Milestones.CP8) and safe.jungle.retry_jungle()
	_check(saved and inquiry.attacks.resolved.is_empty(), "CP8 can restore with unused attacks available later")
	if not saved:
		return
	await _place_wada(Vector3(0, 0, 8.4))
	await fixture.advance(452)
	_check(not inquiry.attacks.playing() and inquiry.attacks.ready_in > 0.0, "An eligible attack waits throughout the eight-second CP8 grace")
	await fixture.advance(35)
	_check(inquiry.attacks.current == Attacks.Attack.SHADOW, "Unused aggression resumes after the grace")


func _light() -> void:
	await _press(KEY_L)
	safe.subtitle.clear()
	await fixture.advance(3)


func _meters() -> Vector2:
	return Vector2(safe.state.meter_value(&"health"), safe.state.meter_value(&"fear"))
