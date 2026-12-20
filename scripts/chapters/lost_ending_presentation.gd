extends Node3D

signal beat_started(beat: int, at: float)
signal completed(full: bool)

const Haveli := preload("res://scripts/chapters/temple_haveli.gd")
const Audio := preload("res://scripts/chapters/haveli_audio.gd")
const Path := preload("res://scripts/chapters/haveli_throw_path.gd")
const BEATS := [0.0, 3.0, 5.0, 10.0, 12.0, 15.0, 17.0, 19.0, 20.0, 28.0]
const DURATION := 38.0
const HOLD_TIME := 0.75
const CLICK_WINDOW := 0.34
const BLACK := Color(0, 0, 0, 1)

var elapsed := 0.0
var beat := -1
var clicks := 0
var hold := 0.0
var focus_paused := false
var playing := false
var skip_available := false
var shot: Camera3D
var mother: Node3D
var bhakshi: Node3D
var entrance: Marker3D
var heartbeat: AudioStreamPlayer
var breath: AudioStreamPlayer
var voice: AudioStreamPlayer
var laugh: AudioStreamPlayer
var lamps: Array[Dictionary] = []

var _haveli: Haveli
var _ui: CanvasLayer
var _curtain: ColorRect
var _subtitle: Label
var _struggle: Label
var _skip: Label
var _prior_camera: Camera3D
var _source_actor: Node3D
var _actor_was_visible := false
var _hands: Array[Node3D] = []
var _clips: Dictionary
var _defeat_eye: Transform3D
var _low_eye: Vector3
var _eye_blocked := false
var _camera_query: PhysicsShapeQueryParameters3D
var _space: PhysicsDirectSpaceState3D
var _enter_held := false
var _enter_blocked := false
var _mouse_down := false
var _last_click := -100.0


func begin(haveli: Haveli, ui: CanvasLayer, can_skip: bool) -> void:
	_haveli = haveli
	_ui = ui
	_curtain = ui.get_node("Curtain")
	_subtitle = ui.get_node("Subtitle")
	_struggle = ui.get_node("Struggle")
	_skip = ui.get_node("Skip")
	_skip.text = "Hold Enter to skip" if can_skip else ""
	skip_available = can_skip
	_prior_camera = haveli.player.camera
	_defeat_eye = _prior_camera.global_transform
	shot = Camera3D.new()
	shot.name = "LostCamera"
	shot.fov = _prior_camera.fov
	shot.near = _prior_camera.near
	add_child(shot)
	shot.global_transform = _defeat_eye
	shot.make_current()
	_space = shot.get_world_3d().direct_space_state
	_camera_query = Path.query_for(haveli.player, Path.camera_envelope(shot))
	var feet: Vector3 = haveli.player.global_position
	var ground_query := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.16,
		feet - Vector3.UP * 3.0, _camera_query.collision_mask, _camera_query.exclude)
	var ground := _space.intersect_ray(ground_query)
	var floor_y: float = ground.get("position", feet).y
	# Contact with a prop can put the gameplay near plane inside its collision shape.
	# Keep any framing adjustment local to the defeat pose, with the body untouched.
	if not _eye_clear(_defeat_eye.origin):
		for offset in [Vector3.UP * 0.10, Vector3.UP * 0.22,
				_defeat_eye.basis.x * 0.16, -_defeat_eye.basis.x * 0.16]:
			if _eye_clear(_defeat_eye.origin + offset):
				_defeat_eye.origin += offset
				break
	_low_eye = _clear_eye(_defeat_eye.origin, Vector3(_defeat_eye.origin.x, floor_y + 0.32, _defeat_eye.origin.z))

	var exploration: Node = haveli.exploration
	var final_view: Node3D = exploration.final_confrontation.view
	var mother_source: Node3D = final_view.get_node("Mother")
	mother = mother_source.duplicate(0)
	add_child(mother)
	mother.hide()
	_source_actor = exploration.boss.actor
	_actor_was_visible = _source_actor.visible
	bhakshi = _source_actor.duplicate(0)
	add_child(bhakshi)
	bhakshi.hide()
	_source_actor.hide()
	entrance = exploration.wada.get_node("ArrivalMarkers/MainEntrance")
	_place_near_defeat(feet)
	for side in [-1.0, 1.0]:
		var hand_source: Node3D = final_view.get_node("RutvikGrip")
		var hand: Node3D = hand_source.duplicate(0)
		shot.add_child(hand)
		hand.position = Vector3(side * 0.23, -0.20, -0.48)
		hand.get_node("Forearm").transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1, 0.34)),
			Vector3(side * 0.045, -0.075, 0.11))
		hand.get_node("Palm").transform = Transform3D(Basis.IDENTITY, Vector3.ZERO)
		hand.hide()
		_hands.append(hand)

	# The B11.4 view is released before CP9. Each LOST presentation owns these clips.
	_clips = {
		"breath": Audio.cue(1.05, [0.04], 74, 3, 43),
		"mother": Audio.cue(2.7, [0.08, 1.05, 1.80], 173, 3.2, 51),
		"hall_laugh": Audio.cue(7.75, [0.07, 0.31, 0.57, 0.76, 3.92, 4.27, 4.91, 5.45, 6.1, 6.79, 7.40],
			136, 8.0, 57),
		"scream": Audio.cue(0.90, [0.015, 0.14, 0.33, 0.58], 252.0, 8.0, 65),
	}
	var pulse := Audio.cue(0.98, [0.08, 0.25], 47.0, 7.2, 65)
	heartbeat = _speaker("Heartbeat", _loop_clip(pulse), -10.0)
	breath = _speaker("Breathing", _loop_clip(_clips["breath"]), -12.0)
	voice = _speaker("SyntheticCharacterCue", null, -13.0)
	laugh = _speaker("Laughter", _clips["hall_laugh"], -9.0)
	playing = true
	_read_held_inputs()
	_set_focus_paused(DisplayServer.get_name() != "headless" and not get_window().has_focus())
	_enter_beat(0)
	_draw()


func _place_near_defeat(feet: Vector3) -> void:
	var facing := -_defeat_eye.basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var actor_feet := feet + facing * 2.0
	# Use the existing apparatus' physique and keep the proxy on the Hall floor.
	for turn in [0.0, 0.65, -0.65, 1.35, -1.35, PI]:
		var candidate := feet + facing.rotated(Vector3.UP, turn) * 1.85
		if not _haveli.exploration.boss._actor_clear(candidate):
			continue
		var view_line := PhysicsRayQueryParameters3D.create(_low_eye, candidate + Vector3.UP * 1.35,
			_camera_query.collision_mask, _camera_query.exclude)
		if _space.intersect_ray(view_line).is_empty():
			actor_feet = candidate
			break
	actor_feet.y = _haveli.exploration.wada.global_position.y
	for actor in [mother, bhakshi]:
		actor.global_position = actor_feet
		actor.look_at(Vector3(feet.x, actor_feet.y, feet.z), Vector3.UP)


func _loop_clip(source: AudioStreamWAV) -> AudioStreamWAV:
	var clip: AudioStreamWAV = source.duplicate()
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	clip.loop_end = int(round(clip.get_length() * clip.mix_rate))
	return clip


func _speaker(label: String, stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new()
	audio.name = label
	audio.stream = stream
	audio.volume_db = volume
	add_child(audio)
	return audio


func _read_held_inputs() -> void:
	_enter_held = false
	_enter_blocked = Input.is_physical_key_pressed(KEY_ENTER)
	_mouse_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _notification(what: int) -> void:
	if not playing:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_set_focus_paused(what == NOTIFICATION_APPLICATION_FOCUS_OUT)


func _set_focus_paused(paused: bool) -> void:
	focus_paused = paused
	hold = 0.0
	_read_held_inputs()
	for audio in [heartbeat, breath, voice, laugh]:
		audio.stream_paused = paused


func _input(event: InputEvent) -> void:
	if not playing:
		return
	get_viewport().set_input_as_handled()
	if focus_paused:
		return
	if event is InputEventKey and event.physical_keycode == KEY_ENTER and not event.echo:
		if not event.pressed:
			_enter_blocked = false
			_enter_held = false
			hold = 0.0
		elif skip_available and not _enter_blocked:
			_enter_held = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not _mouse_down and beat == 4:
			clicks += 1
			_last_click = elapsed
		_mouse_down = event.pressed


func _physics_process(delta: float) -> void:
	if not playing or focus_paused:
		return
	if _enter_held:
		hold += delta
		if hold + 0.000001 >= HOLD_TIME:
			completed.emit(false)
			return
	elapsed = minf(elapsed + delta, DURATION)
	while beat + 1 < BEATS.size() and elapsed + 0.000001 >= BEATS[beat + 1]:
		_enter_beat(beat + 1)
	_draw()
	if DURATION - elapsed <= 0.000001:
		elapsed = DURATION
		completed.emit(true)


func _enter_beat(index: int) -> void:
	beat = index
	_subtitle.text = ""
	_struggle.text = ""
	voice.stop()
	match beat:
		0:
			heartbeat.play()
			breath.play()
			heartbeat.stream_paused = focus_paused
			breath.stream_paused = focus_paused
		2:
			mother.show()
			_line("Rutvik beta... ghar nahi chalega? Maa tera intezaar kar rahi hai.", _clips["mother"])
		3:
			_line("Maa...", _clips["breath"])
		4:
			_struggle.text = "Click repeatedly to get up"
		5:
			_line("So ja beta...", _clips["mother"])
		6:
			mother.hide()
			bhakshi.show()
			_line("Ab kabhi nahi uthega.", _clips["scream"])
		8:
			heartbeat.stop()
			breath.stop()
			mother.hide()
			shot.far = 2.95
		9:
			_begin_city()
	beat_started.emit(beat, elapsed)


func _line(words: String, cue: AudioStream) -> void:
	_subtitle.text = words
	voice.stream = cue
	voice.play()


func _draw() -> void:
	if beat < 8:
		_draw_first_person()
	elif beat == 8:
		_draw_doorway()
	else:
		_draw_city()


func _draw_first_person() -> void:
	var rise := 0.0
	if beat == 1:
		rise = sin(PI * clampf((elapsed - 3.0) / 2.0, 0.0, 1.0))
	elif beat == 4 and elapsed - _last_click < CLICK_WINDOW:
		rise = sin(PI * clampf((elapsed - _last_click) / CLICK_WINDOW, 0.0, 1.0)) \
			* (1.0 - smoothstep(14.84, 15.0, elapsed))
	var collapse := smoothstep(0.0, 2.65, elapsed)
	var eye := _defeat_eye.origin.lerp(_low_eye, collapse)
	shot.global_position = _clear_eye(_defeat_eye.origin, eye + Vector3.UP * (rise * 0.24))
	_eye_blocked = not _eye_clear(shot.global_position)
	var down := _defeat_eye.basis.rotated(_defeat_eye.basis.x, -0.17 * collapse + rise * 0.12)
	var face := mother.global_position + Vector3.UP * 1.35
	var turn := smoothstep(10.0, 11.55, elapsed)
	shot.global_basis = down.slerp(Basis.looking_at(face - shot.global_position, Vector3.UP), turn)
	var fall := smoothstep(19.18, 19.80, elapsed)
	for i in _hands.size():
		var hand := _hands[i]
		hand.visible = beat == 1 or beat == 4 or beat == 7
		var tremble := sin(elapsed * 43.0 + i * 1.7) * 0.012
		hand.position.y = -0.24 + rise * 0.08 - fall * 0.14 + tremble
		hand.rotation.x = -0.17 + rise * 0.25 - fall * 0.37
	var shade := 0.15 * collapse + 0.08 * sin(elapsed * 3.0) * collapse
	_curtain.color = Color(0, 0, 0, lerpf(shade, 1.0, smoothstep(19.10, 20.0, elapsed)))
	if _eye_blocked:
		_curtain.color = BLACK


func _eye_clear(point: Vector3) -> bool:
	_camera_query.transform.origin = point
	_camera_query.motion = Vector3.ZERO
	return _space.intersect_shape(_camera_query, 1).is_empty()


func _clear_eye(start: Vector3, wanted: Vector3) -> Vector3:
	if not _eye_clear(start):
		return wanted if _eye_clear(wanted) else start
	_camera_query.motion = wanted - start
	if _camera_query.motion.is_zero_approx():
		return start
	var fraction := _space.cast_motion(_camera_query)[0]
	if fraction < 1.0:
		fraction = maxf(0.0, fraction - 0.003)
	return start.lerp(wanted, fraction)


func _draw_doorway() -> void:
	for hand in _hands:
		hand.hide()
	var t := elapsed - 20.0
	var interior := entrance.to_global(Vector3(-1.77, 1.40, 0.87))
	var target := entrance.to_global(Vector3(0.06, 1.23, 0.16))
	shot.global_position = interior
	shot.look_at(target, Vector3.UP)
	# End at the outer face of the doorway, before the route-dependent exterior deck.
	var walk := smoothstep(1.20, 7.44, t)
	bhakshi.global_position = entrance.to_global(Vector3(0, absf(sin(walk * TAU * 4.0)) * 0.032,
		lerpf(2.05, -0.43, walk)))
	bhakshi.look_at(bhakshi.global_position - entrance.global_basis.z, Vector3.UP)
	bhakshi.show()
	_curtain.color = Color(0, 0, 0, maxf(1.0 - smoothstep(0.0, 0.80, t), smoothstep(7.44, 8.0, t)))


func _begin_city() -> void:
	var tapri = _haveli.safe.jungle.tapri
	for i in 4:
		var lamp: OmniLight3D = tapri.get_node("Lights/Street%d" % i)
		var bulb: MeshInstance3D = lamp.get_node("Bulb")
		lamps.append({"lamp": lamp, "bulb": bulb, "visible": lamp.visible,
			"bulb_visible": bulb.visible, "energy": lamp.light_energy, "range": lamp.omni_range,
			"material": bulb.material_override})
		var profile: Vector2 = tapri._streetlight_profiles[i]
		lamp.light_energy = profile.x
		lamp.omni_range = profile.y
		var lit: StandardMaterial3D = bulb.material_override.duplicate()
		lit.emission_energy_multiplier = 2.5
		bulb.material_override = lit
	shot.far = _prior_camera.far
	shot.global_position = tapri.to_global(Vector3(2.6, 2.02, -38.55))
	shot.look_at(tapri.to_global(Vector3(-1.45, 1.16, -59.0)), Vector3.UP)
	bhakshi.global_position = tapri.to_global(Vector3(-0.45, 0.02, -54.2))
	bhakshi.look_at(Vector3(shot.global_position.x, bhakshi.global_position.y, shot.global_position.z), Vector3.UP)
	bhakshi.hide()


func _draw_city() -> void:
	var t := elapsed - 28.0
	for i in lamps.size():
		var lit := t < 2.10 + i * 1.03
		lamps[i].lamp.visible = lit
		lamps[i].bulb.visible = lit
	if t >= 5.44 and not bhakshi.visible:
		bhakshi.show()
		laugh.play()
	_curtain.color = Color(0, 0, 0, maxf(1.0 - smoothstep(0.0, 0.75, t), smoothstep(8.25, 10.0, t)))


func stop() -> void:
	playing = false
	set_process_input(false)
	set_physics_process(false)
	for audio in [heartbeat, breath, voice, laugh]:
		if is_instance_valid(audio):
			audio.stop()
	for entry in lamps:
		if is_instance_valid(entry.lamp):
			entry.lamp.visible = entry.visible
			entry.lamp.light_energy = entry.energy
			entry.lamp.omni_range = entry.range
		if is_instance_valid(entry.bulb):
			entry.bulb.visible = entry.bulb_visible
			entry.bulb.material_override = entry.material
	lamps.clear()
	if is_instance_valid(_source_actor):
		_source_actor.visible = _actor_was_visible
	if is_instance_valid(_prior_camera) and _prior_camera.is_inside_tree():
		_prior_camera.make_current()
	if is_instance_valid(_ui):
		_subtitle.text = ""
		_struggle.text = ""
		_skip.text = ""
	hide()
