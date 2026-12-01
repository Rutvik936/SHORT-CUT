extends Node3D

const Path := preload("res://scripts/chapters/haveli_throw_path.gd")
const Hall := preload("res://scripts/chapters/haveli_hall_path.gd")
const Clearance := preload("res://scripts/chapters/haveli_confrontation_clearance.gd")
const CinematicProps := preload("res://scripts/chapters/haveli_cinematic_props.gd")
const View := preload("res://scripts/chapters/haveli_confrontation_view.gd")
const Player := preload("res://scripts/player/first_person_controller.gd")
const CP := preload("res://scripts/state/checkpoint_store.gd")
const SESSION_VIEWED := &"shortcut_b114_viewed"
const STAGING := Rect2(9.32, 9.16, 0.76, 0.78)
const REVEAL := Vector3(8.44, 3.50, 10.05)
# Wada-local stair centerlines, half landing, and the entrance hall opening.
const DESCENT := [
	Vector4(-4.66, 3.50, 3.17, 0.0),
	Vector4(-5.32, 3.50, 3.17, 0.27),
	Vector4(-8.36, 1.75, 3.17, 1.55),
	Vector4(-8.90, 1.75, 3.17, 1.92),
	Vector4(-8.90, 1.75, 1.52, 2.64),
	Vector4(-8.36, 1.75, 1.52, 2.89),
	Vector4(-6.50, 0.6793, 1.52, 3.72),
	Vector4(-5.32, 0.00, 1.52, 5.25),
	Vector4(-1.42, 0.00, 1.52, 7.35),
	Vector4(-1.42, 0.00, 7.35, 10.65),
	Vector4(1.10, 0.00, 8.15, 11.80),
]
const THROW_AT := 9.0
const IMPACT_AT := THROW_AT + Path.DURATION
const MEMORY_AT := IMPACT_AT + 12.0
const RETURN_AT := MEMORY_AT + 28.0
const FINISH_AT := RETURN_AT + Hall.FINISH_AT
const SLAM_AT := RETURN_AT + Hall.SLAM_AT
const HALL_IMPACT_AT := RETURN_AT + Hall.LAND_AT
const DAMAGE := [15.0, 20.0, 25.0]
const CLEARANCE_INTERVAL := 0.25
const BLOCKED_HINT := "Something is blocking the way. Clear the obstruction."
const RECOVERY_TAUNT := "Arey... uth na! Abhi toh apna khel baaki hai!"
const MOTHER_TAUNT := "Kya hua? Maa ki yaad aa rahi hai?"
const DOHA_1 := "श्रीगुरु चरन सरोज रज निज मन मुकुर सुधारि ।\nबरनउँ रघुबर बिमल जसु जो दायकु फल चारि ॥"
const DOHA_2 := "बुद्धिहीन तनु जानिके सुमिरौं पवन-कुमार ।\nबल बुधि बिद्या देहु मोहिं हरहु कलेस बिकार ॥"
const CHAUPAI := "जय हनुमान ज्ञान गुन सागर ।\nजय कपीस तिहुँ लोक उजागर ॥"

var host
var player: Player
var camera: Camera3D
var wada: Node3D
var view: View
var elapsed := -1.0
var boss_ready := false
var wallet_recovered := false
var completed_dohas := 0
var next_chaupai_index := 0
var impacts: Array[bool] = [false, false, false]
var health_at_entry := 0.0
var sweep: Dictionary
var skip_allowed := false
var skip_pressed := false
var skip_requested := false
var held_seconds := 0.0
var obstructed := false
var clearance_left := 0.0
var obstruction_hint: Label
var entry_ready_last_tick := false
var prelude_pose: Transform3D
var prelude_feet: Vector3
var reveal_basis: Basis
var controls: Dictionary
var door_was_open := false
var door_staged := false
var carried: Node3D
var aftermath_actor: Node3D
var prop_clearance := CinematicProps.new()
var prop_safety_holds := 0


func build(exploration) -> void:
	host = exploration
	player = host.player
	camera = host.camera
	wada = host.wada
	set_process_input(false)
	var hud := CanvasLayer.new()
	hud.name = "CinematicObstructionHUD"
	hud.layer = 15
	add_child(hud)
	obstruction_hint = Label.new()
	obstruction_hint.name = "ObstructionHint"
	obstruction_hint.text = BLOCKED_HINT
	obstruction_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	obstruction_hint.add_theme_font_size_override("font_size", 22)
	obstruction_hint.add_theme_constant_override("outline_size", 6)
	hud.add_child(obstruction_hint)
	obstruction_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	obstruction_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	obstruction_hint.offset_top = 86
	obstruction_hint.hide()


func playing() -> bool:
	return elapsed >= 0.0


func tick(delta: float, local: Vector3) -> void:
	if playing():
		_advance(delta)
		return
	if boss_ready or not host.investigation.complete or not host.safe.jungle.checkpoint.has_checkpoint(CP.CP8):
		return
	var plan := Vector2(local.x, local.z)
	var elevation := absf(local.y - Path.LAUNCH.y)
	var at_entry := elevation <= 0.12 and STAGING.has_point(plan)
	if not at_entry:
		host.safe.jungle.opening.objective.text = "Haveli · Return to the Locked Room"
	# A prop on the trigger can keep Rutvik outside the smaller playback area.
	var can_prepare: bool = elevation <= 0.55 and STAGING.grow(0.75).has_point(plan) \
		and not host.investigation.is_reading() \
		and not host.events.playing() and host._subtitle_idle() and not host.first_lighter_queued \
		and not Input.is_action_pressed("interact") and not Input.is_action_pressed("drop_prop") \
		and host.safe.interaction._pending_actions.is_empty()
	var ready: bool = can_prepare and at_entry and player.is_on_floor()
	# Let a buffered door or drop action reach physics before accepting the entry.
	var ready_to_begin := ready and entry_ready_last_tick
	entry_ready_last_tick = ready
	clearance_left = maxf(0.0, clearance_left - delta)
	if not can_prepare:
		if prop_clearance.prepared:
			prop_clearance.reset()
		if obstructed and clearance_left <= 0.0:
			prop_clearance.prepare(wada, player, camera, wada.to_global(Path.LAUNCH), _descent_at)
			_set_obstruction(not _clearance(wada.to_global(Path.LAUNCH)).clear)
			prop_clearance.reset()
			clearance_left = CLEARANCE_INTERVAL
		return
	if clearance_left > 0.0:
		return
	var entry := player.global_position if ready_to_begin else wada.to_global(Path.LAUNCH)
	if not prop_clearance.prepared:
		prop_clearance.prepare(wada, player, camera, entry, _descent_at)
		if not _entry_clear(entry):
			return
	prop_clearance.set_entry(entry)
	if prop_clearance.tick(delta, false) and ready_to_begin and _entry_clear(entry):
		_begin()


func _entry_clear(entry: Vector3) -> bool:
	var result := _clearance(entry)
	_set_obstruction(not result.clear)
	if obstructed:
		prop_clearance.reset()
		clearance_left = CLEARANCE_INTERVAL
		return false
	sweep = result.first_throw
	return true


func _clearance(entry: Vector3) -> Dictionary:
	var door: StaticBody3D = host.investigation.doors[1].solid_leaf
	return Clearance.verify(wada, player, camera, entry, door.get_rid(), _descent_at, prop_clearance.loose_rids())


func _set_obstruction(value: bool) -> void:
	obstructed = value
	obstruction_hint.visible = value


func _begin() -> void:
	host.investigation.attacks.cancel()
	host.investigation.attacks.keys.clear()
	carried = host.safe.interaction.carried_prop
	controls = {
		"movement": player.is_physics_processing(), "look": player.is_processing_unhandled_input(),
		"interaction": host.safe.interaction.is_physics_processing(),
		"jungle": host.safe.jungle.is_processing_unhandled_key_input(),
		"state": host.safe.state.is_physics_processing(), "rig": host.rig.visible,
		"held_visible": not is_instance_valid(carried) or carried.visible,
		"ambience": host.safe.jungle.ambience.volume_db, "dark_time": host.dark_time,
		"interference": host.interference,
	}
	prelude_pose = camera.global_transform
	prelude_feet = player.global_position
	prop_clearance.activate()
	health_at_entry = host.safe.state.meter_value(&"health")
	player.restore_stance(false)
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	host.safe.interaction.set_physics_process(false)
	host.safe.interaction.prompt.text = ""
	host.safe.jungle.set_process_unhandled_key_input(false)
	host.safe.state.set_physics_process(false)
	host.set_process_unhandled_key_input(false)
	if is_instance_valid(carried):
		carried.hide()
	# Preserve the player's facing until the staged turn.
	camera.global_basis = prelude_pose.basis
	var reveal_direction := REVEAL - Path.LAUNCH + Vector3.DOWN * 0.28
	reveal_basis = Basis.looking_at(reveal_direction, Vector3.UP)
	view = View.new()
	view.name = "HaveliCinematic"
	add_child(view)
	view.build(host)
	skip_allowed = Engine.get_meta(SESSION_VIEWED, false)
	view.skip_prompt.text = "Hold Enter to skip" if skip_allowed else ""
	elapsed = 0.0
	set_process_input(true)
	host.safe.jungle.opening.objective.text = "Haveli"


func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		skip_pressed = skip_allowed and event.pressed
		if not skip_pressed:
			held_seconds = 0.0
	get_viewport().set_input_as_handled()


func _advance(delta: float) -> void:
	var props_settled := prop_clearance.tick(delta, true)
	if skip_pressed and skip_allowed:
		held_seconds += delta
		if held_seconds + 0.00001 >= 0.75:
			skip_requested = true
	if skip_requested and props_settled and _landing_clear():
		if _verify_active_path():
			_handover()
		return
	var previous := elapsed
	var next := minf(FINISH_AT, elapsed + delta)
	if not _guard_camera(next):
		return
	elapsed = next
	if _crossed(previous, elapsed, THROW_AT):
		sweep = Path.verify(wada, player, camera, RID(), prop_clearance.loose_rids())
		if not sweep.clear or not _verify_active_path():
			if playing():
				_wait_after_interruption()
			return
	if (_crossed(previous, elapsed, RETURN_AT + Hall.LIFT_AT)
			or _crossed(previous, elapsed, RETURN_AT + Hall.THROW_AT)) and not _verify_active_path():
		return
	if elapsed < THROW_AT:
		_prelude(elapsed, previous)
	elif elapsed < IMPACT_AT:
		view.line("")
		_throw(elapsed - THROW_AT)
	elif elapsed < MEMORY_AT:
		if previous < IMPACT_AT:
			_impact()
		if playing():
			_semiconscious(elapsed - IMPACT_AT, previous - IMPACT_AT)
	elif elapsed < RETURN_AT:
		if previous < MEMORY_AT:
			view.stop_bhakshi_audio()
			view.actor.hide()
			view.build_memory()
			view.play("bell")
			host.rig.hide()
		_memory(elapsed - MEMORY_AT, previous - MEMORY_AT)
	else:
		if previous < RETURN_AT:
			view.release_memory()
			view.actor.show()
			view.laughter.volume_db = -29.0
			view.play_laughter("recovery_laugh")
		_return_to_hall(elapsed - RETURN_AT, previous - RETURN_AT)
		if playing() and elapsed >= FINISH_AT - 0.00001:
			if _verify_active_path():
				if _landing_clear():
					_handover()
				else:
					_note_prop_safety_hold()


func _guard_camera(next: float) -> bool:
	var eye := _next_eye(next)
	var points := PackedVector3Array([camera.global_position, eye])
	var space := wada.get_world_3d().direct_space_state
	var shape := Path.camera_envelope(camera)
	if not prop_clearance.fixed_clear(shape, points):
		_wait_after_interruption()
		return false
	if not prop_clearance.camera_clear(points[0], points[1]) \
			or not Path.sweep(space, Path.query_for(player, shape), points).clear:
		_note_prop_safety_hold()
		return false
	return true


func _next_eye(next: float) -> Vector3:
	if next < THROW_AT:
		return prelude_feet.lerp(wada.to_global(Path.LAUNCH), smoothstep(0.0, 0.65, next)) + Vector3.UP * Path.EYE_HEIGHT
	if next < IMPACT_AT:
		return wada.to_global(Path.feet_at(next - THROW_AT)) + Vector3.UP * Path.EYE_HEIGHT
	if next < RETURN_AT:
		return wada.to_global(Path.LANDING) + Vector3.UP * lerpf(Path.EYE_HEIGHT, Hall.FLOOR_EYE,
			smoothstep(0.0, 0.32, next - IMPACT_AT))
	var point := Hall.pose_at(next - RETURN_AT)
	return wada.to_global(Vector3(point.x, point.y, point.z)) + Vector3.UP * point.w


func _note_prop_safety_hold() -> void:
	if prop_safety_holds == 0:
		push_warning("Haveli cinematic could not yet clear a loose prop at %.3f s. Held the safe pose." % elapsed)
	prop_safety_holds += 1


func _verify_active_path() -> bool:
	var result := _clearance(prelude_feet)
	if not result.clear:
		_wait_after_interruption()
	return result.clear


func _wait_after_interruption() -> void:
	# A prop can still roll after a clear precheck. Restore only this attempt's
	# scripted HP and leave every prop where the physics simulation put it.
	var health: float = host.safe.state.meter_value(&"health")
	host.safe.state.change_meter(&"health", health_at_entry - health)
	# Return to a clear floor pose before giving physics and movement back.
	for feet: Vector3 in [prelude_feet, wada.to_global(Path.LANDING), wada.to_global(Hall.LANDING)]:
		if _safe_standing_at(feet):
			player.global_position = feet
			player.velocity = Vector3.ZERO
			player.reset_physics_interpolation()
			break
	cancel()
	_set_obstruction(true)
	clearance_left = CLEARANCE_INTERVAL


func _safe_standing_at(feet: Vector3) -> bool:
	var space := wada.get_world_3d().direct_space_state
	var body := Path.query_for(player, player.standing_shape)
	body.transform.origin = feet + Vector3.UP * (player.standing_collision_height + 0.005)
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		feet + Vector3.UP * 0.08, feet + Vector3.DOWN * 0.12, player.collision_mask, [player.get_rid()]))
	return not floor_hit.is_empty() and absf(floor_hit.position.y - feet.y) < 0.015 \
		and floor_hit.normal.dot(Vector3.UP) > 0.99 and space.intersect_shape(body, 1).is_empty()


func _crossed(previous: float, now: float, marker: float) -> bool:
	return previous + 0.00001 < marker and now + 0.00001 >= marker


func _prelude(t: float, previous: float) -> void:
	var direction := Basis.looking_at(Vector3.RIGHT, Vector3.UP)
	var settle := smoothstep(0.0, 0.65, t)
	if not _move_player(prelude_feet.lerp(wada.to_global(Path.LAUNCH), settle), Path.EYE_HEIGHT):
		return
	var looking := (wada.global_basis.inverse() * prelude_pose.basis).slerp(direction, settle)
	camera.global_basis = wada.global_basis * looking.slerp(reveal_basis, smoothstep(5.3, 6.45, t))
	host.safe.jungle.ambience.volume_db = lerpf(controls.ambience, -45.0, smoothstep(0.0, 2.4, t))
	if previous < 1.0 and t >= 1.0:
		view.play("anklet", view.actor.global_position)
	if previous < 1.65 and t >= 1.65:
		view.play("breath", view.actor.global_position)
	if host.switched_on:
		var stutter := t >= 2.0 and t < 2.4 and int((t - 2.0) * 15.0) % 2 == 0
		if host.interference != stutter:
			host.set_interference(stutter)
	if t >= 6.45:
		view.actor.show()
		view.line("Mil gaya tere sawaal ka jawaab?")
		_stage_door()
	elif t >= 5.3:
		view.actor.show()
		view.line("")
	elif t >= 2.4:
		view.line("She's right behind me... isn't she?")


func _stage_door() -> void:
	if door_staged:
		return
	var leaf = host.investigation.doors[1]
	door_was_open = leaf.open
	if not door_was_open:
		leaf.set_open(true)
	door_staged = true


func _throw(t: float) -> void:
	if _move_player(wada.to_global(Path.feet_at(t)), Path.EYE_HEIGHT):
		camera.global_basis = wada.global_basis * Path.camera_basis_at(t, reveal_basis)


func _move_player(feet: Vector3, eye_height: float) -> bool:
	var origin := player.global_position
	var old_eye := camera.global_position
	var new_eye := feet + Vector3.UP * eye_height
	if origin != feet or old_eye != new_eye:
		var offset := Vector3.UP * (player.standing_collision_height + 0.005)
		if not prop_clearance.fixed_clear(player.standing_shape, PackedVector3Array([origin + offset, feet + offset])) \
				or not prop_clearance.fixed_clear(Path.camera_envelope(camera), PackedVector3Array([old_eye, new_eye])):
			_wait_after_interruption()
			return false
	player.global_position = feet
	camera.position.y = eye_height
	return true


func _injure(index: int) -> void:
	if not impacts[index]:
		impacts[index] = true
		var health: float = host.safe.state.meter_value(&"health")
		host.safe.state.change_meter(&"health", -minf(DAMAGE[index], maxf(0.0, health - 1.0)))


func _move_actor(feet: Vector3, target: Vector3) -> bool:
	var from := view.actor.global_position
	var to := wada.to_global(feet)
	if from != to:
		var offset := Vector3.UP * 1.06
		if not prop_clearance.fixed_clear(Clearance.actor_query(player).shape,
				PackedVector3Array([from + offset, to + offset])):
			_wait_after_interruption()
			return false
	view.stage_actor(feet, target)
	return true


func _impact() -> void:
	_throw(Path.DURATION)
	if not playing():
		return
	view.play("impact", player.global_position)
	view.play("ring")
	view.wallet.show()
	var stairhead := _descent_at(0.0)
	view.stage_actor(stairhead, Path.LANDING)
	view.actor.show()
	view.play_laughter("gallery_laugh")
	view.play_footsteps()
	_injure(0)


func _descent_at(t: float) -> Vector3:
	for i in range(1, DESCENT.size()):
		var from: Vector4 = DESCENT[i - 1]
		var to: Vector4 = DESCENT[i]
		if t <= to.w:
			return Vector3(from.x, from.y, from.z).lerp(Vector3(to.x, to.y, to.z), inverse_lerp(from.w, to.w, t))
	var end: Vector4 = DESCENT[-1]
	return Vector3(end.x, end.y, end.z)


func _semiconscious(t: float, previous: float) -> void:
	if not _move_player(wada.to_global(Path.LANDING), lerpf(Path.EYE_HEIGHT, Hall.FLOOR_EYE, smoothstep(0.0, 0.32, t))):
		return
	var foot := _descent_at(t)
	var ahead := _descent_at(minf(t + 0.12, 11.80))
	var stride := ahead - foot
	var direction := stride.normalized().lerp((Path.LANDING - foot).normalized(), smoothstep(10.6, 11.7, t))
	if not _move_actor(foot, foot + direction):
		return
	if t < 3.0:
		var ceiling := Basis.looking_at(Vector3(-0.15, 1.0, 0.36), Vector3.UP)
		camera.global_basis = wada.global_basis * Path.camera_basis_at(Path.DURATION, reveal_basis).slerp(
			ceiling, smoothstep(0.0, 0.45, t))
		_darken(lerpf(0.20, 1.0, smoothstep(2.0, 3.0, t)))
	elif t < 6.0:
		var stair_x := lerpf(-6.50, -5.50, smoothstep(3.0, 5.0, t))
		var lower_treads := Vector3(stair_x, (-stair_x - 5.32) * 1.75 / 3.04 + 1.13, 1.52)
		camera.look_at(wada.to_global(lower_treads), Vector3.UP)
		var lid := 1.0 - (smoothstep(3.0, 3.36, t) - smoothstep(5.0, 6.0, t)) * 0.80
		_darken(lid)
	else:
		camera.look_at(view.wallet.global_position, Vector3.UP)
		var lid := 1.0 - smoothstep(6.0, 6.55, t) + smoothstep(9.0, 12.0, t)
		_darken(lid)
		view.line("Maa..." if t >= 6.8 and t < 9.0 else "")
		if previous < 9.0 and t >= 9.0:
			view.play("mother")
			view.near_sound.volume_db = -28.0
		if t >= 9.0:
			view.near_sound.volume_db = lerpf(-28.0, -14.0, smoothstep(9.0, 11.0, t))


func _memory(t: float, previous: float) -> void:
	_darken(1.0 - smoothstep(0.0, 1.2, t) + smoothstep(27.0, 28.0, t))
	if previous < 26.5 and t >= 26.5:
		view.play("mother")
	if t < 2.0 or t >= 27.0:
		view.line("")
	elif t < 5.0:
		view.line("Maa, mujhe darr lagta hai.")
	elif t < 10.0:
		view.line("Jab bhi darr lage na, Hanuman ji ko yaad karna.")
	elif t < 13.0:
		view.line("Phir darr nahi lagega?")
	elif t < 19.0:
		view.line("Darr toh lagega beta... lekin us darr se ladne ki himmat milegi.")
	else:
		view.line(DOHA_1, true)
		var shrine := Basis.looking_at(Vector3(-1.66, -0.20, -4.6), Vector3.UP)
		var beside_mother := Basis.looking_at(Vector3(-1.12, -0.08, -1.11), Vector3.UP)
		view.memory_camera.basis = beside_mother.slerp(shrine, smoothstep(19.0, 22.0, t))


func _return_to_hall(t: float, previous: float) -> void:
	_darken(1.0 - smoothstep(0.0, 1.7, t))
	if t < 2.0:
		var blend := smoothstep(0.0, 1.5, t)
		view.near_sound.volume_db = lerpf(-14.0, -45.0, blend)
		view.laughter.volume_db = lerpf(-29.0, -8.0, blend)
	var pose := Hall.pose_at(t)
	var feet := Vector3(pose.x, pose.y, pose.z)
	if not _move_player(wada.to_global(feet), pose.w):
		return
	var eye := feet + Vector3.UP * pose.w
	var wallet_position := Vector3(1.67, 0.045, 6.15)
	var actor := Hall.actor_at(t, _descent_at(12.0))
	camera.global_basis = wada.global_basis * Hall.facing(eye, t, actor, wallet_position)
	if t >= 4.3 and t < 7.0:
		view.wallet.position = wallet_position.lerp(eye + Vector3(0.17, -0.12, 0.24), smoothstep(4.3, 6.8, t))
	elif t >= 7.0:
		view.wallet.hide()
		wallet_recovered = true
	if _crossed(previous, t, Hall.SLAM_AT):
		view.play("impact", wada.to_global(Path.LANDING))
		_injure(1)
	if _crossed(previous, t, Hall.LAND_AT):
		view.play("impact", wada.to_global(Hall.LANDING))
		view.play_laughter("hall_laugh")
		_injure(2)
	if not _move_actor(actor, Vector3(feet.x, 0.0, feet.z)):
		return
	if t < Hall.PRAYER_AT:
		var early_laugh := smoothstep(3.85, 4.05, t) - smoothstep(4.42, 4.65, t)
		var hall_laugh := smoothstep(13.2, 13.5, t) - smoothstep(13.85, 14.05, t)
		var approach_laugh := smoothstep(16.95, 17.3, t) - smoothstep(20.60, Hall.PRAYER_AT, t)
		var laugh := early_laugh + hall_laugh + approach_laugh
		view.actor.rotation.x = -0.10 * laugh
		view.actor.rotation.z = 0.05 * sin(t * 2.2)
	else:
		if previous < Hall.PRAYER_AT:
			view.stop_bhakshi_audio()
		var prayer := t - Hall.PRAYER_AT
		var recoil := smoothstep(0.0, 4.5, prayer)
		view.actor.rotation.x = 0.15 * recoil - 0.28 * smoothstep(12.5, 20.0, prayer)
		view.actor.rotation.z = 0.05 * sin(Hall.PRAYER_AT * 2.2) * (1.0 - recoil) \
			- 0.12 * recoil + 0.25 * smoothstep(10.5, 20.0, prayer)
	if t < 0.55:
		view.line("")
	elif t < 3.85:
		view.line(RECOVERY_TAUNT)
	elif t < 14.05:
		view.line("")
	elif t < Hall.APPROACH_AT:
		view.line(MOTHER_TAUNT)
	elif t < Hall.PRAYER_AT:
		view.line("")
	elif t < Hall.PRAYER_AT + 8.0:
		view.line(DOHA_1, true)
	elif t < Hall.PRAYER_AT + 16.0:
		view.line(DOHA_2, true)
	elif t < Hall.PRAYER_AT + 20.0:
		view.line(CHAUPAI, true)
	else:
		view.line("CHUPPP!")


func _darken(amount: float) -> void:
	view.shade.color = Color(0.026, 0.019, 0.014, clampf(amount, 0.0, 1.0))


func _handover() -> void:
	prop_clearance.release_exceptions()
	if not _landing_clear():
		return
	var facing := Basis.looking_at(Hall.ACTOR_STOP - Hall.LANDING, Vector3.UP)
	player.global_transform = Transform3D(wada.global_basis * facing,
		wada.to_global(Hall.LANDING) + Vector3.UP * 0.003)
	camera.position.y = Path.EYE_HEIGHT
	camera.rotation = Vector3.ZERO
	player.force_update_transform()
	player.velocity = Vector3.DOWN
	player.move_and_slide()
	player.velocity = Vector3.ZERO
	if not player.is_on_floor():
		_wait_after_interruption()
		return
	player.reset_physics_interpolation()
	# The skip uses the same handover and consumes only impacts still pending.
	for index in DAMAGE.size():
		_injure(index)
	wallet_recovered = true
	completed_dohas = 2
	next_chaupai_index = 1
	_release()
	_set_boss_ready()
	var store: CP = host.safe.jungle.checkpoint
	if store.activate(CP.CP9):
		Engine.set_meta(SESSION_VIEWED, true)
	else:
		push_error("Haveli checkpoint CP9 could not be saved.")


func _landing_clear() -> bool:
	var feet := wada.to_global(Hall.LANDING)
	var camera_pose := feet + Vector3.UP * Path.EYE_HEIGHT
	var query := Path.query_for(player, Path.camera_envelope(camera))
	query.transform.origin = camera_pose
	return _safe_standing_at(feet) and prop_clearance.camera_clear(camera_pose, camera_pose) \
		and wada.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _set_boss_ready() -> void:
	boss_ready = true
	aftermath_actor = host.events.silhouette.duplicate(0)
	aftermath_actor.name = "BhakshiConfrontationAftermath"
	add_child(aftermath_actor)
	aftermath_actor.position = Hall.ACTOR_STOP
	aftermath_actor.look_at(wada.to_global(Hall.LANDING), Vector3.UP)
	aftermath_actor.show()
	host.safe.jungle.opening.objective.text = "Haveli · Confrontation"


func capture() -> Dictionary:
	return {"wallet_recovered": wallet_recovered, "dohas": completed_dohas,
		"next_chaupai": next_chaupai_index, "impacts": impacts.duplicate()} if boss_ready else {}


func restore(saved: Dictionary) -> void:
	cancel()
	if not saved.is_empty():
		wallet_recovered = saved.wallet_recovered
		completed_dohas = saved.dohas
		next_chaupai_index = saved.next_chaupai
		impacts.assign(saved.impacts)
		_set_boss_ready()


func cancel() -> void:
	prop_clearance.reset()
	if playing():
		camera.position.y = Path.EYE_HEIGHT
		camera.rotation = Vector3.ZERO
		_release()
	if is_instance_valid(aftermath_actor):
		aftermath_actor.hide()
		aftermath_actor.queue_free()
		aftermath_actor = null
	boss_ready = false
	wallet_recovered = false
	completed_dohas = 0
	next_chaupai_index = 0
	impacts.fill(false)
	prop_safety_holds = 0
	clearance_left = 0.0
	entry_ready_last_tick = false
	_set_obstruction(false)
	sweep.clear()


func _release() -> void:
	prop_clearance.reset()
	elapsed = -1.0
	set_process_input(false)
	skip_pressed = false
	skip_requested = false
	held_seconds = 0.0
	if door_staged:
		host.investigation.doors[1].restore_open(door_was_open)
		door_staged = false
	view.stop()
	view.queue_free()
	view = null
	host.rig.visible = controls.rig
	host.set_interference(controls.interference)
	host.dark_time = controls.dark_time
	if is_instance_valid(carried):
		carried.visible = controls.held_visible
		if host.safe.interaction.carried_prop == carried:
			host.safe.interaction._update_carry_pose()
			carried.reset_physics_interpolation()
	carried = null
	player.set_physics_process(controls.movement)
	player.set_process_unhandled_input(controls.look)
	host.safe.interaction.set_physics_process(controls.interaction)
	host.safe.jungle.set_process_unhandled_key_input(controls.jungle)
	host.safe.state.set_physics_process(controls.state)
	host.safe.jungle.ambience.volume_db = controls.ambience
	host.set_process_unhandled_key_input(true)


func _exit_tree() -> void:
	prop_clearance.reset()
