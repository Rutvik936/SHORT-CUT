extends "res://tests/temple_sanctuary_check.gd"

const State := preload("res://scripts/state/run_state.gd")
const Religious := preload("res://scripts/chapters/temple_religious_interactions.gd")
var religious: Religious


func _run() -> void:
	fixture = Fixture.new(self, Chapter)
	fixture.setup()
	escape = fixture.room.get_node("TempleEscape")
	sanctuary = fixture.room.get_node("SacredSanctuary")
	pandit = sanctuary.pandit
	religious = fixture.room.get_node("TempleReligiousInteractions")
	safe = escape.safe
	placement = fixture.room.get_node("IntegratedTemple")
	camera = escape.player.camera
	safe.jungle._begin({"flags": {}})
	safe.active = true
	safe.jungle.stage = safe.jungle.Stage.HANDOFF
	var store = safe.jungle.checkpoint
	store.activate(Escape.CP.CP5)
	escape.temple.loop.onward_seen = true
	fixture.place_player(escape.hunt._ground(Vector2(-10, -1583)) + Vector3.UP * 0.045)
	await fixture.advance(10)
	escape.hunt.set_physics_process(false)
	_check(store.has_checkpoint(Escape.CP.CP6) and religious.vibhuti.collision_layer == 0,
		"Religious targets begin inactive before the doorway")
	_enter()
	_check(sanctuary.protects(placement.to_global(Vector3(0, 0, 4))), "Courtyard retains post-entry sanctuary protection")

	var positions := {
		"HanumanPrayer": Vector3(0, 0.6, -10.65),
		"MainBell": Vector3(0, 0.6, -1),
		"WestBell": Vector3(-1.18, 0.6, -1),
		"EastBell": Vector3(1.18, 0.6, -1),
		"Tulsi": Vector3(5.95, 0, 5.5),
		"DonationBox": Vector3(3.65, 0.6, -0.75),
		"PoojaThali": Vector3(0.82, 0.6, -11.4),
		"BrassLota": Vector3(1.2, 0.6, -11.1),
		"IncenseHolder": Vector3(-0.67, 0.6, -11.45),
		"PoojaVibhuti": Vector3(-7.15, 0.6, -1.43),
	}
	for name in positions:
		await _face_target(name, positions[name])
		var target := religious.get_node(name) as Area3D
		_check(_target() == target and safe.interaction._current_prompt(false) == target.interaction_prompt(),
			name + " is reachable by the normal E ray and shows its prompt")
		await _check_obstruction(target)
		_check(_target(0.1) != target, name + " cannot be reached beyond the ray distance")

	var before_prayer: float = safe.state.meter_value(&"fear")
	safe.state.change_meter(&"fear", 50.0 - before_prayer)
	await _face_target("HanumanPrayer", positions.HanumanPrayer)
	_clear_lines()
	await _press_interact()
	_check(safe.subtitle.text == Religious.PRAYER_LINE and safe.state.meter_value(&"fear") == 35.0,
		"First prayer displays approved line and reduces fear by exactly 15")
	_clear_lines()
	await _press_interact()
	_check(safe.subtitle.text == Religious.PRAYER_LINE and safe.state.meter_value(&"fear") == 35.0,
		"Repeated prayer remains available with no further fear reduction")

	await _face_target("MainBell", positions.MainBell)
	var bell_stream: AudioStream = escape.temple.bell.stream
	var navigation_timeout: float = escape.temple.bell_in
	await _press_interact()
	var first_ring_position := religious.bell.global_position
	_check(religious.bell.playing and religious.bell.stream == bell_stream
		and escape.temple.bell_in <= navigation_timeout, "Local ring reuses the bell sample without resetting navigation timing")
	await _face_target("EastBell", positions.EastBell)
	await _press_interact()
	_check(religious.bell.playing and religious.bell.global_position == first_ring_position,
		"A second bell press cannot overlap or relocate the current ring")

	await _face_target("Tulsi", positions.Tulsi)
	_clear_lines()
	safe.state.grant_item(State.WATER, 1, &"test_water")
	var before_tulsi: Dictionary = safe.state.snapshot()
	await _press_interact()
	_check(safe.subtitle.text == Religious.TULSI_LINE and safe.state.snapshot() == before_tulsi,
		"Tulsi displays the approved line and preserves water, bladder and other state")

	for name in ["DonationBox", "PoojaThali", "BrassLota", "IncenseHolder"]:
		await _face_target(name, positions[name])
		_clear_lines()
		await _press_interact()
		var target = religious.get_node(name)
		_check(safe.subtitle.text == target.identification and safe.interaction.carried_prop == null
			and safe.interaction._target() != target, name + " identifies only and stays outside the combat ray")

	await _face_target("PoojaVibhuti", positions.PoojaVibhuti)
	safe.state.grant_item(State.VIBHUTI, 3, &"test_full")
	_clear_lines()
	await _press_interact()
	_check(safe.subtitle.text == "Vibhuti inventory full" and safe.state.quantity(State.VIBHUTI) == 3
		and religious.vibhuti.visible and _target() == religious.vibhuti,
		"Full inventory leaves the original vibhuti pickup available")
	safe.state.consume_item(State.VIBHUTI)
	await _press_interact()
	_check(safe.state.quantity(State.VIBHUTI) == 3 and not religious.vibhuti.visible
		and _target() != religious.vibhuti, "Making space grants exactly one vibhuti and removes the pickup")
	safe.state.consume_item(State.VIBHUTI)
	await _press_interact()
	_check(safe.state.quantity(State.VIBHUTI) == 2, "Vibhuti cannot be collected repeatedly")

	await _place(Vector3(-1.55, 0.6, -10.5))
	_aim()
	await _press_interact()
	_check(pandit.main_started, "Pandit ji remains reachable through the existing E interaction")

	_check(store.retry(Escape.CP.CP6) and not religious.prayed and religious.vibhuti.visible
		and religious.vibhuti.collision_layer == 0 and not religious.bell.playing and not sanctuary.active,
		"CP6 Retry restores prayer, bell, collectible and sanctuary state")
	_enter()
	await _face_target("HanumanPrayer", positions.HanumanPrayer)
	safe.state.change_meter(&"fear", 7.0 - safe.state.meter_value(&"fear"))
	await _press_interact()
	_check(safe.state.meter_value(&"fear") == 0.0, "Prayer after Retry clamps fear to zero")
	await _face_target("PoojaVibhuti", positions.PoojaVibhuti)
	await _press_interact()
	_check(safe.state.quantity(State.VIBHUTI) == 1 and not religious.vibhuti.visible,
		"Retry restores the once-per-run claim to its checkpoint value")
	if DisplayServer.get_name() != "headless":
		_check(root.size == Vector2i(1280, 720)
			and RenderingServer.get_current_rendering_method() == "gl_compatibility",
			"1280 × 720 Compatibility startup")
	await fixture.cleanup()
	print("B10.2: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _enter() -> void:
	fixture.place_player(placement.to_global(Vector3(0, 0.61, -0.025)))
	escape._advance()


func _face_target(name: String, from: Vector3) -> void:
	await _place(from)
	var target := religious.get_node(name) as Node3D
	camera.look_at(target.global_position)


func _target(distance := -1.0) -> Object:
	return safe.interaction._target(distance, true)


func _check_obstruction(target: Node3D) -> void:
	var obstacle := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.10
	shape.shape = sphere
	obstacle.add_child(shape)
	fixture.room.add_child(obstacle)
	obstacle.global_position = camera.global_position.lerp(target.global_position, 0.5)
	await fixture.advance(2)
	_check(_target() == obstacle, String(target.name) + " is blocked by a nearer solid body")
	obstacle.queue_free()
	await fixture.advance(2)


func _clear_lines() -> void:
	safe.subtitle.clear()
	safe.pending_lines.clear()
