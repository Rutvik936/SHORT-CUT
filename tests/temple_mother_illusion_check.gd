extends "res://tests/temple_seva_check.gd"

const Mother := preload("res://scripts/chapters/temple_mother_illusion.gd")
var mother: Mother
var store


func _run() -> void:
	fixture = Fixture.new(self, Chapter)
	fixture.setup()
	escape = fixture.room.get_node("TempleEscape")
	sanctuary = fixture.room.get_node("SacredSanctuary")
	pandit = sanctuary.pandit
	religious = fixture.room.get_node("TempleReligiousInteractions")
	seva = fixture.room.get_node("TempleSeva")
	mother = fixture.room.get_node("TempleMotherIllusion")
	safe = escape.safe
	placement = fixture.room.get_node("IntegratedTemple")
	camera = escape.player.camera
	safe.jungle._begin({"flags": {}})
	safe.active = true
	safe.jungle.stage = safe.jungle.Stage.HANDOFF
	store = safe.jungle.checkpoint
	store.activate(Escape.CP.CP5)
	escape.temple.loop.onward_seen = true
	fixture.place_player(escape.hunt._ground(Vector2(-10, -1583)) + Vector3.UP * 0.045)
	await fixture.advance(10)
	escape.hunt.set_physics_process(false)
	safe.subtitle.duration = 0.12
	await _place(Vector3(0, 0, 6))
	_check(store.has_checkpoint(Escape.CP.CP6) and not mother.triggered and not mother.figure.visible,
		"Pre-sanctuary courtyard cannot trigger the illusion")
	_enter()
	_clear_lines()
	await _place(Vector3(0, 0, 6))
	_check(not mother.available and not mother.triggered, "Sanctuary alone does not trigger the encounter")

	await _open_topics()
	await _topic(1)
	_check(mother.available and not mother.triggered and not seva.accepted, "Completed optional topic makes the no-seva route eligible")
	_clear_lines()
	safe.subtitle.show_line(Religious.TULSI_LINE)
	fixture.place_player(placement.to_global(Vector3(0, 0.02, 6)))
	await fixture.advance(2)
	_check(not mother.triggered and safe.subtitle.text == Religious.TULSI_LINE, "An active religious subtitle delays the illusion")
	for tick in 30:
		if mother.triggered:
			break
		await fixture.advance(1)
	_check(mother.triggered and mother.initial_dialogue_played and mother.illusion_active
		and safe.subtitle.text == Mother.MOTHER_LINE, "The first eligible courtyard visit plays the exact mother line")
	_check(not sanctuary.contains_point(mother.figure.global_position)
		and absf(placement.to_local(mother.figure.global_position).z - 10.75) < 0.01
		and not mother.figure.get_children().any(func(node: Node) -> bool: return node is CollisionObject3D),
		"Silhouette is outside and has no physical contact or collider")
	var sight := PhysicsRayQueryParameters3D.create(camera.global_position,
		mother.figure.global_position + Vector3.UP * 1.5, 1, [escape.player.get_rid()])
	_check(placement.get_world_3d().direct_space_state.intersect_ray(sight).is_empty(),
		"Silhouette has an unobstructed sightline through the courtyard gate")

	await _face_target("Tulsi", Vector3(5.95, 0, 5.5))
	_clear_lines()
	await _press_interact()
	_check(safe.subtitle.text == Religious.TULSI_LINE and mother.illusion_active and not mother.player_response_played,
		"Ignoring the silhouette leaves religious exploration usable")
	_clear_lines()
	await _place(Vector3(0, 0, 6.6))
	var entry_state: Dictionary = safe.state.snapshot()
	safe.subtitle.duration = 0.25
	_face_gate()
	var view_basis: Basis = escape.player.global_basis
	var camera_basis := camera.global_basis
	await _walk_to(7.34)
	_check(mother.player_response_played and mother.illusion_active and sanctuary.protects(escape.player.global_position)
		and escape.player.global_basis.is_equal_approx(view_basis) and camera.global_basis.is_equal_approx(camera_basis) \
		and not escape.player.encounter_motion_locked, "Moving inside the gate starts the response with player control intact")
	var seen: Array[String] = []
	for tick in 40:
		var line: String = safe.subtitle.text
		if line in [Mother.RUTVIK_LINE, Mother.BHAKSHI_LINE] and not seen.has(line):
			seen.append(line)
		if mother.dismissed:
			break
		await fixture.advance(1)
	_check(seen == [Mother.RUTVIK_LINE, Mother.BHAKSHI_LINE] and mother.dismissed
		and not mother.figure.visible and mother.selected_haveli_route == &"", "Staying inside plays both approved replies and dismisses the silhouette")
	_check(safe.state.snapshot() == entry_state and escape.hunt.hunt_finished and not escape.hunt.actor.visible,
		"Approach and dismissal preserve run state and leave Silent Hunt inactive")
	await _place(Vector3(0, 0, 6))
	await fixture.advance(10)
	_check(not mother.figure.visible and not safe.pending_lines.has(Mother.MOTHER_LINE),
		"A later courtyard visit cannot replay the encounter")

	_check(store.retry(Escape.CP.CP6) and not mother.triggered and not mother.available and not mother.dismissed
		and mother.selected_haveli_route == &"" and not mother.figure.visible, "CP6 Retry resets all encounter state")
	safe.subtitle.duration = 0.12
	_enter()
	await _open_topics()
	await _topic(0)
	_clear_lines()
	await _place(Vector3(0, 0, 6))
	_check(seva.accepted and not mother.triggered, "Accepting seva does not trigger the no-seva courtyard route")
	await _look_at(seva.oil, Vector3(-7.17, 0.6, -0.73))
	await _press_interact()
	await _look_at(seva.wicks, Vector3(-7.17, 0.6, -1.387))
	await _press_interact()
	await _look_at(seva.get_node("MandapEastMiddle"), Vector3(3.65, 0.6, -4.5))
	await _press_interact()
	await _place(Vector3(0, 0, 6))
	_check(seva.lit.size() == 1 and not mother.triggered, "An indoor task diya does not start the illusion")
	await _look_at(seva.get_node("TulsiDiya"), Vector3(6.06, 0, 5.5))
	_clear_lines()
	await _press_interact()
	_check(seva.lit.has(&"TulsiDiya") and mother.triggered and mother.illusion_active,
		"First courtyard task diya triggers the seva version")
	await _look_at(seva.get_node("DeepstambhMiddle4"), Vector3(-6.90, 0, 4.05))
	await _press_interact()
	_check(seva.lit.size() == 3 and mother.illusion_active, "Ignoring the illusion does not block further seva")
	_clear_lines()
	await _place(Vector3(0, 0, 6.6))
	_face_gate()
	var before_follow: Dictionary = safe.state.snapshot()
	safe.subtitle.duration = 0.60
	await _walk_to(8.2)
	_check(mother.player_response_played and mother.selected_haveli_route == Mother.MOTHER_ROUTE
		and mother.dismissed and not mother.figure.visible, "Continuing through the gate during the response selects the future route")
	_check(fixture.room.is_inside_tree() and safe.state.snapshot() == before_follow
		and not escape.player.encounter_motion_locked, "Following preserves the active chapter, controls and player state")
	await _place(Vector3(0, 0, 6))
	_check(sanctuary.protects(escape.player.global_position) and escape.hunt.hunt_finished and not escape.hunt.actor.visible,
		"Player can safely return after choosing the future route")
	_check(store.retry(Escape.CP.CP6) and mother.selected_haveli_route == &""
		and not mother.triggered and seva.lit.is_empty(), "Retry clears the route and restores the original seva state")
	if DisplayServer.get_name() != "headless":
		_check(root.size == Vector2i(1280, 720) and RenderingServer.get_current_rendering_method() == "gl_compatibility",
			"1280 × 720 Compatibility startup")
	await fixture.cleanup()
	print("B10.4: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _face_gate() -> void:
	escape.player.rotation = Vector3(0, PI, 0)
	camera.rotation = Vector3.ZERO


func _walk_to(local_z: float) -> void:
	Input.action_press("move_forward")
	for tick in 100:
		if placement.to_local(escape.player.global_position).z >= local_z:
			break
		await fixture.advance(1)
	Input.action_release("move_forward")
	await fixture.advance(1)
