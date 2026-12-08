extends Node3D
## Stage C scripted accident, 1st-person cinematic, Karma intro, and Ignore/Confront choices.

const RunState := preload("res://scripts/state/run_state.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

enum State {
	IDLE,
	CRUISING,
	TURNING_LEFT,
	IMPACT_STOP,
	DIALOGUE,
	KARMA_INTRO,
	CHOICE_WAIT,
	IGNORE_CLEAR,
	CONFRONT,
	COMPLETE,
}

signal accident_completed(branch: StringName)

const SCRAPE_WAV := "res://assets/audio/accident_scrape.wav"
const TYRE_WAV := "res://assets/audio/accident_tyre_screech.wav"
const DOOR_WAV := "res://assets/audio/accident_door.wav"
const PUNCH_WAV := "res://assets/audio/punch_hit.wav"
const MAX_PUNCHES := 3

var state := State.IDLE
var bike: Motorcycle
var player: CharacterBody3D
var run_state: RunState
var traffic: Node3D
var completed := false
var chosen_branch := &""
var punches_landed := 0

var _sedan: AnimatableBody3D
var _oncoming_car: AnimatableBody3D
var _oncoming_wheels: Array[Node3D] = []
var _junction_root: Node3D
var _shop_root: Node3D
var _front_wheels: Array[Node3D] = []
var _all_wheels: Array[Node3D] = []
var _right_ind_mat: StandardMaterial3D
var _left_ind_mat: StandardMaterial3D
var _brake_mat: StandardMaterial3D
var _window_glass: MeshInstance3D
var _door_pivot: Node3D
var _driver: Node3D
var _driver_arm_l: Node3D
var _driver_arm_r: Node3D
var _driver_legs: Array[Node3D] = []
var _sedan_speed := 1.8
var _blink_time := 0.0
var _wait_behind_time := 0.0
var _state_timer := 0.0
var _turn_progress := 0.0
var _karma_applied := false
var _punch_karma_applied := false
var _driver_returning := false
var _sedan_departing := false
var _sedan_parked_in_shop := false
var _sedan_fading := false
var _sedan_fade_alpha := 1.0

var _hud: CanvasLayer
var _karma_panel: PanelContainer
var _choice_box: HBoxContainer
var _confront_prompt: PanelContainer
var _subtitle_cb: Callable

var _scrape_sfx: AudioStreamPlayer
var _tyre_sfx: AudioStreamPlayer
var _door_sfx: AudioStreamPlayer
var _punch_sfx: AudioStreamPlayer
var _punch_arm: Node3D
var _punch_cooldown_until_usec := 0


func setup(target_bike: Motorcycle, target_player: CharacterBody3D,
		target_run_state: RunState, target_traffic: Node3D,
		subtitle_callback: Callable, auto_activate := true) -> void:
	bike = target_bike
	player = target_player
	run_state = target_run_state
	traffic = target_traffic
	_subtitle_cb = subtitle_callback
	_build_accident_environment()
	_build_faulty_sedan()
	_build_oncoming_blocker()
	_build_audio()
	_build_ui()
	if auto_activate:
		activate()


func activate() -> void:
	if completed or state != State.IDLE:
		return
	state = State.CRUISING
	if traffic != null and traffic.has_method("clear_westbound_past"):
		traffic.clear_westbound_past(-330.0)
	if _oncoming_car != null:
		_oncoming_car.show()
	_update_right_indicator()


func _load_wav(path: String) -> AudioStreamWAV:
	if ResourceLoader.exists(path):
		var res := load(path) as AudioStreamWAV
		if res != null:
			return res
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		return AudioStreamWAV.load_from_file(abs_path)
	return null


func _build_audio() -> void:
	_scrape_sfx = _sfx("AccidentScrape", SCRAPE_WAV, -3.0)
	_tyre_sfx = _sfx("AccidentTyre", TYRE_WAV, -6.0)
	_door_sfx = _sfx("AccidentDoor", DOOR_WAV, -4.0)
	_punch_sfx = _sfx("AccidentPunch", PUNCH_WAV, -3.0)


func _sfx(node_name: String, path: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.stream = _load_wav(path)
	p.volume_db = vol_db
	add_child(p)
	return p


func _physics_process(delta: float) -> void:
	_blink_time += delta
	_update_right_indicator()
	_step_oncoming_car(delta)
	if _sedan_departing:
		_step_sedan_departure(delta)

	match state:
		State.CRUISING:
			_step_cruising(delta)
		State.TURNING_LEFT:
			_step_turning_left(delta)
		State.IMPACT_STOP:
			_step_impact_stop(delta)
		State.DIALOGUE:
			_step_dialogue(delta)
		State.KARMA_INTRO:
			_step_karma_intro(delta)
		State.IGNORE_CLEAR:
			_step_ignore_clear(delta)
		State.CONFRONT:
			_step_confront(delta)


func _unhandled_input(event: InputEvent) -> void:
	if state == State.CHOICE_WAIT:
		if event is InputEventKey and event.pressed and not event.echo:
			var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
			if key == KEY_1:
				choose_option(true)
				get_viewport().set_input_as_handled()
			elif key == KEY_2:
				choose_option(false)
				get_viewport().set_input_as_handled()
	elif state == State.CONFRONT:
		var punch_pressed := false
		if event is InputEventKey and event.pressed and not event.echo:
			var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
			if key == KEY_F:
				punch_pressed = true
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			punch_pressed = true
		if punch_pressed:
			perform_punch()
			get_viewport().set_input_as_handled()


func _update_right_indicator() -> void:
	var blink_on := fmod(_blink_time, 0.5) < 0.28
	if _right_ind_mat != null:
		var right_active := (not _sedan_departing) and state in [State.CRUISING, State.TURNING_LEFT, State.IMPACT_STOP, State.DIALOGUE]
		_right_ind_mat.emission_energy_multiplier = 2.6 if (right_active and blink_on) else 0.0
	if _left_ind_mat != null:
		var left_active := _sedan_departing and not _sedan_parked_in_shop
		_left_ind_mat.emission_energy_multiplier = 2.6 if (left_active and blink_on) else 0.0


func _step_cruising(delta: float) -> void:
	if bike == null:
		return
	var pos := _sedan.position
	# Slow down naturally ahead of the right-side junction / left shop entrance while keeping ~1.55 m left clearance (z = 18.25).
	var target_spd := 1.6 if pos.x > -349.5 else 0.45
	_sedan_speed = move_toward(_sedan_speed, target_spd, 2.0 * delta)
	pos.x -= _sedan_speed * delta
	_sedan.position = pos
	_spin_wheels(_sedan_speed * delta)
	if _brake_mat != null:
		_brake_mat.emission_energy_multiplier = 1.4 if target_spd < 1.0 else 0.4

	var active_pos := bike.global_position
	if player != null and bike.mode == bike.Mode.PARKED:
		active_pos = player.global_position
	var dx := active_pos.x - pos.x
	var in_left_gap := active_pos.z >= 17.35 and dx <= 3.0 and dx >= -2.2
	if in_left_gap:
		_begin_left_turn()
	elif dx > 3.0 and dx < 18.0:
		_wait_behind_time += delta
		if _wait_behind_time >= 8.0:
			# Fallback if player refuses to overtake: sedan awkwardly cuts left toward shop entrance without forcing Bullet forward.
			_begin_left_turn()


func _begin_left_turn() -> void:
	state = State.TURNING_LEFT
	_turn_progress = 0.0
	if _tyre_sfx != null and _tyre_sfx.stream != null:
		_tyre_sfx.play()
	for fw in _front_wheels:
		fw.rotation.y = 0.48


func _step_turning_left(delta: float) -> void:
	_turn_progress += delta
	# Realistic curved forward + left steer toward the shop entrance (sedan faces -X at PI; +yaw turns toward +Z left).
	var steer_target := PI + 0.56
	_sedan.rotation.y = move_toward(_sedan.rotation.y, steer_target, 1.45 * delta)
	_sedan_speed = move_toward(_sedan_speed, 2.35, 3.0 * delta)
	var forward := _sedan.global_basis.x
	_sedan.position += forward * _sedan_speed * delta
	_spin_wheels(_sedan_speed * delta)
	if _brake_mat != null:
		_brake_mat.emission_energy_multiplier = 2.2

	if bike != null:
		bike._speed = move_toward(bike._speed, 0.0, 7.5 * delta)
		var dist := _sedan.global_position.distance_to(bike.global_position)
		if dist <= 2.25 or _turn_progress >= 0.72:
			_trigger_controlled_impact()


func _trigger_controlled_impact() -> void:
	state = State.IMPACT_STOP
	_state_timer = 0.0
	if _scrape_sfx != null and _scrape_sfx.stream != null:
		_scrape_sfx.play()
	if bike != null:
		bike._speed = clampf(bike._speed, 0.0, 3.2)
		bike.set_physics_process(false)
	if player != null:
		player.encounter_motion_locked = true
	if traffic != null and traffic.has_method("set_accident_slowdown"):
		# Pause nearby traffic vehicles gradually during accident & confrontation.
		traffic.set_accident_slowdown(true)
	# Brief 1st-person balance disturbance & camera shake.
	var lean := bike.get_node_or_null("Visuals/Lean") as Node3D if bike != null else null
	if lean != null:
		var lean_tw := create_tween()
		lean_tw.tween_property(lean, "rotation:z", -0.18, 0.10)
		lean_tw.tween_property(lean, "rotation:z", 0.04, 0.16)
		lean_tw.tween_property(lean, "rotation:z", 0.0, 0.18)
	var cam: Camera3D = player.camera if player != null else null
	if cam != null:
		var cam_tw := create_tween()
		cam_tw.tween_property(cam, "rotation:z", 0.07, 0.08)
		cam_tw.tween_property(cam, "rotation:z", -0.04, 0.12)
		cam_tw.tween_property(cam, "rotation:z", 0.0, 0.14)


func _step_impact_stop(delta: float) -> void:
	_state_timer += delta
	_sedan_speed = move_toward(_sedan_speed, 0.0, 5.5 * delta)
	_sedan.position += _sedan.global_basis.x * _sedan_speed * delta
	_spin_wheels(_sedan_speed * delta)
	if bike != null and bike._speed > 0.001:
		bike._speed = move_toward(bike._speed, 0.0, 6.2 * delta)
		var horizontal := -bike.global_basis.z * bike._speed
		bike.velocity.x = horizontal.x
		bike.velocity.z = horizontal.z
		bike.move_and_slide()
		if bike.mode != bike.Mode.PARKED:
			bike._sync_player()
	if _state_timer >= 0.65 and (bike == null or bike._speed <= 0.05):
		if bike != null:
			bike._speed = 0.0
		state = State.DIALOGUE
		_state_timer = 0.0
		# Lower driver-side window and look at Rutvik.
		if _window_glass != null:
			var win_tw := create_tween()
			win_tw.tween_property(_window_glass, "position:y", 0.72, 0.45)
		if _driver != null and bike != null:
			_driver.show()
			var look_target := Vector3(bike.global_position.x, _driver.global_position.y, bike.global_position.z)
			if _driver.global_position.distance_squared_to(look_target) > 0.01:
				_driver.look_at(look_target, Vector3.UP)
		_say("Abe! Dekh ke nahi chala sakta kya?")


func _step_dialogue(delta: float) -> void:
	var prev := _state_timer
	_state_timer += delta
	if prev < 2.3 and _state_timer >= 2.3:
		_say("Abe right ka indicator deke left le raha hai! Galti meri hai ya teri?")
	elif _state_timer >= 5.2:
		_say("")
		state = State.KARMA_INTRO
		_state_timer = 0.0
		_karma_panel.modulate.a = 0.0
		_karma_panel.show()
		var tw := create_tween()
		tw.tween_property(_karma_panel, "modulate:a", 1.0, 0.35)


func _step_karma_intro(delta: float) -> void:
	_state_timer += delta
	if _state_timer >= 2.4 and not _choice_box.visible:
		state = State.CHOICE_WAIT
		_choice_box.show()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func choose_option(ignore: bool) -> void:
	if state != State.CHOICE_WAIT:
		return
	_karma_panel.hide()
	_choice_box.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if ignore:
		chosen_branch = &"ignore"
		state = State.IGNORE_CLEAR
		_state_timer = 0.0
		if not _karma_applied and run_state != null:
			_karma_applied = true
			run_state.record_decision(RunState.Decision.GOOD)
		_say("Jaane de yaar... Maa ke paas pahuchna zyada zaroori hai.")
		if _window_glass != null:
			var win_tw := create_tween()
			win_tw.tween_property(_window_glass, "position:y", 1.02, 0.35)
	else:
		chosen_branch = &"confront"
		state = State.CONFRONT
		_state_timer = 0.0
		if not _karma_applied and run_state != null:
			_karma_applied = true
			run_state.record_decision(RunState.Decision.ABUSE)
		_say("Bahar nikal! Tujhe batata hu gadi kaise chalate hai!")
		_begin_confrontation()


func _step_ignore_clear(delta: float) -> void:
	_state_timer += delta
	if _state_timer >= 1.2 and not _sedan_departing:
		_sedan_departing = true
	if _state_timer >= 2.6:
		_say("")
		_finish_accident()


func _begin_confrontation() -> void:
	if bike != null and bike.mode != bike.Mode.PARKED and bike._operator != null:
		bike.set_physics_process(true)
		bike._try_leave()
	elif bike != null:
		bike.set_physics_process(true)
	if player != null:
		player.encounter_motion_locked = false
	if _door_sfx != null and _door_sfx.stream != null:
		_door_sfx.play()
	if _door_pivot != null:
		var door_tw := create_tween()
		door_tw.tween_property(_door_pivot, "rotation:y", -1.15, 0.40)
	if _driver != null:
		_driver.show()
		for leg in _driver_legs:
			leg.show()
		var step_tw := create_tween()
		step_tw.tween_interval(0.25)
		step_tw.tween_property(_driver, "position", Vector3(0.25, 0.0, -1.45), 0.55)
		step_tw.parallel().tween_property(_driver, "scale", Vector3.ONE, 0.45)
	_confront_prompt.show()


func _step_confront(delta: float) -> void:
	_state_timer += delta
	if _driver != null and player != null and not _driver_returning:
		var look_target := Vector3(player.global_position.x, _driver.global_position.y, player.global_position.z)
		if _driver.global_position.distance_squared_to(look_target) > 0.01:
			_driver.look_at(look_target, Vector3.UP)
	# If Rutvik remounts without punching (or after punching), end confrontation cleanly.
	if bike != null and bike.mode == bike.Mode.RIDING and _state_timer > 0.8:
		_end_confrontation()


func perform_punch() -> void:
	if state != State.CONFRONT or _driver_returning or punches_landed >= MAX_PUNCHES:
		return
	var now_usec := Time.get_ticks_usec()
	if now_usec < _punch_cooldown_until_usec:
		return
	if player != null and _driver != null and player.global_position.distance_to(_driver.global_position) > 3.2:
		_say("Thoda paas ja!")
		return
	_punch_cooldown_until_usec = now_usec + 350000
	punches_landed += 1
	if not _punch_karma_applied and run_state != null:
		_punch_karma_applied = true
		run_state.record_decision(RunState.Decision.PUNCH)
	_play_first_person_punch()
	if _punch_sfx != null and _punch_sfx.stream != null:
		_punch_sfx.play()
	if _driver != null:
		var push_dir := (_driver.global_position - player.global_position) if player != null else Vector3.BACK
		push_dir.y = 0.0
		if push_dir.length_squared() > 0.001:
			push_dir = push_dir.normalized()
		var flinch := create_tween()
		flinch.set_parallel(true)
		flinch.tween_property(_driver, "rotation:x", 0.28, 0.07)
		flinch.tween_property(_driver, "position", _driver.position + push_dir * 0.18, 0.10)
		flinch.chain().tween_property(_driver, "rotation:x", 0.0, 0.22)
		if _driver_arm_l != null and _driver_arm_r != null:
			_driver_arm_l.rotation.x = -1.25
			_driver_arm_r.rotation.x = -1.25
	if punches_landed == 1:
		_say("Arey bhai galti ho gayi, haath mat utha!")
	elif punches_landed == 2:
		_say("Bas kar yaar! Chhod de!")
	else:
		_say("Thik hai bhai, jaa raha hu!")
		_end_confrontation()


func _play_first_person_punch() -> void:
	if player == null or player.get("camera") == null:
		return
	var cam: Camera3D = player.camera
	if _punch_arm == null or not is_instance_valid(_punch_arm):
		_punch_arm = _build_first_person_arm()
		cam.add_child(_punch_arm)
	_punch_arm.show()
	_punch_arm.position = Vector3(0.28, -0.24, -0.24)
	_punch_arm.rotation = Vector3(-0.2, 0.15, 0.12)

	var arm_tw := create_tween()
	arm_tw.tween_property(_punch_arm, "position", Vector3(0.32, -0.27, -0.18), 0.045)
	arm_tw.tween_property(_punch_arm, "position", Vector3(0.06, -0.09, -0.68), 0.075).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	arm_tw.parallel().tween_property(_punch_arm, "rotation", Vector3(0.12, 0.28, -0.18), 0.075)
	arm_tw.tween_property(_punch_arm, "position", Vector3(0.26, -0.34, -0.22), 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	arm_tw.finished.connect(func() -> void:
		if is_instance_valid(_punch_arm):
			_punch_arm.hide())

	var cam_tw := create_tween()
	cam_tw.tween_property(cam, "rotation:z", -0.035, 0.06)
	cam_tw.tween_property(cam, "rotation:z", 0.0, 0.16)


func _build_first_person_arm() -> Node3D:
	var arm := Node3D.new()
	arm.name = "FirstPersonPunchArm"
	var sleeve := _mat(Color(0.15, 0.18, 0.24), 0.85)
	var skin := _mat(Color(0.56, 0.39, 0.28), 0.8)
	var cuff := _mat(Color(0.10, 0.11, 0.13), 0.6)

	# Forearm sleeve
	var forearm := _box(Vector3(0.095, 0.095, 0.36), Vector3(0.0, 0.0, 0.20), sleeve)
	arm.add_child(forearm)
	# Wrist cuff / watch band
	arm.add_child(_box(Vector3(0.09, 0.09, 0.035), Vector3(0.0, 0.0, 0.02), cuff))
	# Clenched fist (palm + curled fingers + thumb)
	arm.add_child(_box(Vector3(0.088, 0.082, 0.105), Vector3(0.0, 0.0, -0.055), skin))
	arm.add_child(_box(Vector3(0.086, 0.048, 0.045), Vector3(0.0, -0.018, -0.112), skin))
	arm.add_child(_box(Vector3(0.032, 0.036, 0.055), Vector3(-0.046, 0.012, -0.065), skin))
	return arm


func _end_confrontation() -> void:
	if _driver_returning:
		return
	_driver_returning = true
	_confront_prompt.hide()
	if _driver != null:
		var ret := create_tween()
		ret.tween_property(_driver, "position", Vector3(0.08, -0.26, -0.32), 0.55)
		ret.parallel().tween_property(_driver, "scale", Vector3(1.0, 0.78, 1.0), 0.45)
		ret.finished.connect(func() -> void:
			for leg in _driver_legs:
				leg.hide()
			if _door_pivot != null:
				var close_tw := create_tween()
				close_tw.tween_property(_door_pivot, "rotation:y", 0.0, 0.35)
			if _window_glass != null:
				var win_tw := create_tween()
				win_tw.tween_property(_window_glass, "position:y", 1.02, 0.35)
			if _door_sfx != null and _door_sfx.stream != null:
				_door_sfx.play()
			_sedan_departing = true
			_finish_accident())
	else:
		_sedan_departing = true
		_finish_accident()


func _finish_accident() -> void:
	if completed:
		return
	completed = true
	state = State.COMPLETE
	if bike != null:
		bike.set_physics_process(true)
	if player != null:
		player.encounter_motion_locked = false
	if traffic != null:
		if traffic.has_method("set_accident_slowdown"):
			traffic.set_accident_slowdown(false)
		else:
			for v in traffic.vehicles:
				v.max_speed = 1.8 if v.dir < 0.0 else 3.2
	_sedan_departing = true
	accident_completed.emit(chosen_branch)


func _step_sedan_departure(delta: float) -> void:
	if _sedan == null or not is_instance_valid(_sedan):
		_sedan_departing = false
		return
	if _sedan_fading:
		_sedan_fade_alpha = move_toward(_sedan_fade_alpha, 0.0, delta / 1.2)
		_apply_sedan_alpha(_sedan, _sedan_fade_alpha)
		if _sedan_fade_alpha <= 0.01:
			for col: CollisionShape3D in _sedan.find_children("*", "CollisionShape3D", true, false):
				col.disabled = true
			_sedan.set_physics_process(false)
			_sedan.queue_free()
			_sedan = null
			_driver = null
			_sedan_departing = false
		return
	if not _sedan_parked_in_shop:
		var entrance_target := Vector3(-352.5, 0.0, 29.0)
		var to_entrance := entrance_target - _sedan.position
		to_entrance.y = 0.0
		if _sedan.position.z >= 26.5 or to_entrance.length() <= 1.2:
			_sedan_parked_in_shop = true
			_sedan_speed = 0.0
			for fw in _front_wheels:
				fw.rotation.y = move_toward(fw.rotation.y, 0.0, 2.0 * delta)
			if _brake_mat != null:
				_brake_mat.emission_energy_multiplier = 0.4
			return
		# Steer smoothly into the left-side shop entrance with left indicator blinking.
		var desired_yaw := atan2(-to_entrance.z, to_entrance.x)
		var yaw_diff := wrapf(desired_yaw - _sedan.rotation.y, -PI, PI)
		_sedan.rotation.y += clampf(yaw_diff, -1.6 * delta, 1.6 * delta)
		for fw in _front_wheels:
			fw.rotation.y = clampf(yaw_diff * 0.7, -0.46, 0.46)
		_sedan_speed = move_toward(_sedan_speed, 2.6, 2.4 * delta)
		_sedan.position += _sedan.global_basis.x * _sedan_speed * delta
		_spin_wheels(_sedan_speed * delta)
		if _brake_mat != null:
			_brake_mat.emission_energy_multiplier = 0.35
		return

	# After travelling a reasonable distance into the left entrance, subtly fade out once not right next to Rutvik.
	var p_pos := bike.global_position if bike != null else (player.global_position if player != null else Vector3(-350.0, 0.0, 18.0))
	if p_pos.distance_to(_sedan.global_position) >= 8.5:
		_sedan_fading = true


func _apply_sedan_alpha(root_node: Node, alpha: float) -> void:
	for mesh: MeshInstance3D in root_node.find_children("*", "MeshInstance3D", true, false):
		var mat := mesh.material_override as StandardMaterial3D
		if mat == null and mesh.mesh != null and mesh.get_surface_override_material_count() > 0:
			mat = mesh.get_active_material(0) as StandardMaterial3D
		if mat == null:
			continue
		if mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
			mat = mat.duplicate() as StandardMaterial3D
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mesh.material_override = mat
		var c := mat.albedo_color
		c.a = alpha
		mat.albedo_color = c


func _say(line: String) -> void:
	if _subtitle_cb.is_valid():
		_subtitle_cb.call(line)


func _spin_wheels(dist: float) -> void:
	for w in _all_wheels:
		w.rotate_z(-dist * 2.6)


func _step_oncoming_car(delta: float) -> void:
	if _oncoming_car == null or state == State.IDLE:
		return
	var pos := _oncoming_car.position
	if pos.x >= -322.0:
		_oncoming_car.hide()
		return
	# Drive Eastbound (+X) in z = 14.35, naturally occupying the right lane beside the slowing sedan.
	var spd := 3.4 if pos.x < -335.0 else 4.8
	pos.x += spd * delta
	_oncoming_car.position = pos
	for w in _oncoming_wheels:
		w.rotate_z(-spd * delta * 2.6)


func _build_accident_environment() -> void:
	var asphalt := _mat(Color(0.14, 0.145, 0.16), 0.92)
	var concrete := _mat(Color(0.36, 0.37, 0.39), 0.90)
	var curb_mat := _mat(Color(0.45, 0.45, 0.43), 0.88)
	var dash_mat := _mat(Color(0.84, 0.78, 0.46), 0.85)
	var shop_wall := _mat(Color(0.62, 0.54, 0.42), 0.86)
	var shop_trim := _mat(Color(0.20, 0.22, 0.25), 0.82)
	var shop_glass := _emissive(Color(0.95, 0.84, 0.62), 0.85)
	var sign_glow := _emissive(Color(1.0, 0.82, 0.36), 1.4)
	var bollard_yellow := _mat(Color(0.90, 0.68, 0.14), 0.65)

	# 1. Right-side junction (-Z side at x = -359.0, branching from main road edge z = 12.5 to z = -5.5).
	_junction_root = Node3D.new()
	_junction_root.name = "RightSideJunction"
	add_child(_junction_root)
	_static_box(_junction_root, "JunctionRoad", Vector3(-359.0, -0.10, 3.5), Vector3(6.4, 0.20, 18.0), asphalt)
	_static_box(_junction_root, "JunctionCurbW", Vector3(-362.35, 0.08, 3.5), Vector3(0.30, 0.20, 18.0), curb_mat)
	_static_box(_junction_root, "JunctionCurbE", Vector3(-355.65, 0.08, 3.5), Vector3(0.30, 0.20, 18.0), curb_mat)
	for iz in range(0, 4):
		var d := _box(Vector3(0.14, 0.012, 2.0), Vector3(-359.0, 0.008, 10.5 - float(iz) * 4.2), dash_mat)
		_junction_root.add_child(d)
	# Corner directional pole on right junction edge.
	var sign_post := _box(Vector3(0.08, 2.2, 0.08), Vector3(-355.3, 1.1, 11.7), shop_trim)
	_junction_root.add_child(sign_post)
	var sign_board := _box(Vector3(0.65, 0.35, 0.06), Vector3(-355.3, 2.0, 11.7), _emissive(Color(0.24, 0.48, 0.86), 0.65))
	_junction_root.add_child(sign_board)

	# 2. Left-side commercial shop + vehicle entrance (+Z side at x = -352.5 entrance, x = -359.2 shop).
	_shop_root = Node3D.new()
	_shop_root.name = "LeftShopAndEntrance"
	add_child(_shop_root)
	_static_box(_shop_root, "ShopDriveway", Vector3(-352.5, -0.02, 22.8), Vector3(5.2, 0.16, 6.8), concrete)
	for bx in [-350.0, -355.0]:
		_static_box(_shop_root, "EntranceBollard", Vector3(bx, 0.42, 20.15), Vector3(0.18, 0.72, 0.18), bollard_yellow)
	_static_box(_shop_root, "ShopBody", Vector3(-359.2, 2.2, 23.6), Vector3(7.2, 4.4, 5.2), shop_wall)
	_shop_root.add_child(_box(Vector3(7.4, 0.28, 5.5), Vector3(-359.2, 4.45, 23.6), shop_trim))
	_shop_root.add_child(_box(Vector3(6.8, 0.16, 1.2), Vector3(-359.2, 2.85, 20.55), shop_trim))
	_shop_root.add_child(_box(Vector3(5.6, 1.65, 0.08), Vector3(-359.2, 1.45, 20.98), shop_glass))
	_shop_root.add_child(_box(Vector3(4.6, 0.68, 0.12), Vector3(-359.2, 3.45, 20.92), sign_glow))


func _build_oncoming_blocker() -> void:
	_oncoming_car = AnimatableBody3D.new()
	_oncoming_car.name = "OncomingBlockerSedan"
	_oncoming_car.sync_to_physics = false
	_oncoming_car.position = Vector3(-363.5, 0.0, 14.35)
	_oncoming_car.rotation.y = 0.0
	_oncoming_car.hide()
	add_child(_oncoming_car)

	var col := CollisionShape3D.new()
	var box_col := BoxShape3D.new()
	box_col.size = Vector3(4.0, 1.42, 1.65)
	col.shape = box_col
	col.position = Vector3(0.0, 0.71, 0.0)
	_oncoming_car.add_child(col)

	var paint := _mat(Color(0.28, 0.34, 0.44), 0.32, 0.25)
	var trim := _mat(Color(0.10, 0.11, 0.12), 0.85)
	var glass := _mat(Color(0.10, 0.14, 0.20), 0.14, 0.2)
	var head := _emissive(Color(1.0, 0.94, 0.78), 2.1)
	var tail := _emissive(Color(0.85, 0.08, 0.08), 0.8)

	_oncoming_car.add_child(_box(Vector3(3.92, 0.48, 1.60), Vector3(0.0, 0.49, 0.0), paint))
	_oncoming_car.add_child(_box(Vector3(4.02, 0.15, 1.64), Vector3(0.0, 0.28, 0.0), trim))
	_oncoming_car.add_child(_box(Vector3(1.80, 0.48, 1.38), Vector3(-0.08, 0.96, 0.0), paint))
	_oncoming_car.add_child(_box(Vector3(1.62, 0.34, 1.40), Vector3(-0.08, 0.96, 0.0), glass))
	for z_s in [-1.0, 1.0]:
		_oncoming_car.add_child(_box(Vector3(0.06, 0.14, 0.26), Vector3(1.97, 0.54, z_s * 0.54), head))
		_oncoming_car.add_child(_box(Vector3(0.06, 0.14, 0.26), Vector3(-1.97, 0.56, z_s * 0.54), tail))
		_oncoming_wheels.append(_wheel(0.29, 0.19, Vector3(1.22, 0.29, z_s * 0.75), _oncoming_car))
		_oncoming_wheels.append(_wheel(0.29, 0.19, Vector3(-1.22, 0.29, z_s * 0.75), _oncoming_car))


func _static_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	parent.add_child(body)
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	body.add_child(col)
	body.add_child(_box(size, Vector3.ZERO, mat))


func _build_faulty_sedan() -> void:
	_sedan = AnimatableBody3D.new()
	_sedan.name = "FaultySedan"
	_sedan.sync_to_physics = false
	_sedan.position = Vector3(-345.0, 0.0, 16.95)
	_sedan.rotation.y = PI
	add_child(_sedan)

	var col := CollisionShape3D.new()
	var box_col := BoxShape3D.new()
	box_col.size = Vector3(4.15, 1.44, 1.68)
	col.shape = box_col
	col.position = Vector3(0.0, 0.72, 0.0)
	_sedan.add_child(col)

	var paint := _mat(Color(0.56, 0.59, 0.64), 0.28, 0.3)
	var trim := _mat(Color(0.11, 0.12, 0.13), 0.85)
	var glass := _mat(Color(0.10, 0.14, 0.20), 0.14, 0.2)
	var head := _emissive(Color(1.0, 0.94, 0.78), 1.9)
	_brake_mat = _emissive(Color(0.88, 0.08, 0.08), 0.4)
	_right_ind_mat = _emissive(Color(1.0, 0.62, 0.05), 0.0)
	_left_ind_mat = _emissive(Color(1.0, 0.62, 0.05), 0.0)

	_sedan.add_child(_box(Vector3(4.06, 0.50, 1.64), Vector3(0.0, 0.50, 0.0), paint))
	_sedan.add_child(_box(Vector3(4.15, 0.16, 1.68), Vector3(0.0, 0.29, 0.0), trim))
	_sedan.add_child(_box(Vector3(1.85, 0.50, 1.42), Vector3(-0.08, 0.98, 0.0), paint))
	_sedan.add_child(_box(Vector3(1.66, 0.36, 1.44), Vector3(-0.08, 0.98, 0.0), glass))

	# Lowering window & opening door on Rutvik-facing side (local -Z when rotated PI -> world +Z).
	_window_glass = _box(Vector3(0.75, 0.34, 0.04), Vector3(0.20, 1.02, -0.73), glass)
	_sedan.add_child(_window_glass)

	_door_pivot = Node3D.new()
	_door_pivot.position = Vector3(0.68, 0.55, -0.82)
	_sedan.add_child(_door_pivot)
	_door_pivot.add_child(_box(Vector3(0.95, 0.52, 0.06), Vector3(-0.48, 0.0, 0.0), paint))

	# Right indicators (local +Z when rotated PI -> world -Z, center-line side!) and left indicators (local -Z -> world +Z).
	_sedan.add_child(_box(Vector3(0.08, 0.10, 0.14), Vector3(-2.05, 0.58, 0.74), _right_ind_mat))
	_sedan.add_child(_box(Vector3(0.08, 0.10, 0.14), Vector3(2.05, 0.55, 0.74), _right_ind_mat))
	_sedan.add_child(_box(Vector3(0.08, 0.10, 0.14), Vector3(-2.05, 0.58, -0.74), _left_ind_mat))
	_sedan.add_child(_box(Vector3(0.08, 0.10, 0.14), Vector3(2.05, 0.55, -0.74), _left_ind_mat))
	for z_s in [-1.0, 1.0]:
		_sedan.add_child(_box(Vector3(0.06, 0.14, 0.26), Vector3(2.04, 0.55, z_s * 0.56), head))
		_sedan.add_child(_box(Vector3(0.06, 0.14, 0.26), Vector3(-2.04, 0.58, z_s * 0.56), _brake_mat))
		var fw := _wheel(0.30, 0.20, Vector3(1.26, 0.30, z_s * 0.78), _sedan)
		_front_wheels.append(fw)
		_all_wheels.append(fw)
		_all_wheels.append(_wheel(0.30, 0.20, Vector3(-1.26, 0.30, z_s * 0.78), _sedan))

	_build_driver()


func _build_driver() -> void:
	_driver = Node3D.new()
	_driver.name = "AngryDriver"
	# Seated inside cabin behind the lowering window (head at ~1.10 m, inside 1.23 m roof).
	_driver.position = Vector3(0.08, -0.26, -0.32)
	_driver.scale = Vector3(1.0, 0.78, 1.0)
	_driver.hide()
	_sedan.add_child(_driver)
	var shirt := _mat(Color(0.22, 0.36, 0.54), 0.85)
	var skin := _mat(Color(0.56, 0.39, 0.28), 0.85)
	var pant := _mat(Color(0.14, 0.15, 0.18), 0.9)
	_driver.add_child(_box(Vector3(0.26, 0.56, 0.38), Vector3(0.0, 1.05, 0.0), shirt))
	for z_off in [-0.10, 0.10]:
		var leg := _box(Vector3(0.22, 0.68, 0.14), Vector3(0.0, 0.38, z_off), pant)
		leg.hide()
		_driver_legs.append(leg)
		_driver.add_child(leg)
	var head := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.12
	sp.height = 0.24
	head.mesh = sp
	head.material_override = skin
	head.position = Vector3(0.0, 1.48, 0.0)
	_driver.add_child(head)
	_driver_arm_l = Node3D.new()
	_driver_arm_l.position = Vector3(0.0, 1.26, -0.24)
	_driver.add_child(_driver_arm_l)
	_driver_arm_l.add_child(_box(Vector3(0.10, 0.46, 0.10), Vector3(0.0, -0.20, 0.0), shirt))
	_driver_arm_r = Node3D.new()
	_driver_arm_r.position = Vector3(0.0, 1.26, 0.24)
	_driver.add_child(_driver_arm_r)
	_driver_arm_r.add_child(_box(Vector3(0.10, 0.46, 0.10), Vector3(0.0, -0.20, 0.0), shirt))


func _build_ui() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "StageCAccidentHUD"
	_hud.layer = 32
	add_child(_hud)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(root)

	_karma_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.025, 0.035, 0.88)
	style.border_color = Color(0.85, 0.86, 0.90, 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	_karma_panel.add_theme_stylebox_override("panel", style)
	_karma_panel.set_anchors_preset(Control.PRESET_CENTER)
	_karma_panel.offset_left = -260
	_karma_panel.offset_top = -120
	_karma_panel.offset_right = 260
	_karma_panel.offset_bottom = 30
	root.add_child(_karma_panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	_karma_panel.add_child(box)
	for spec in [
		{"text": "KARMA", "size": 24, "color": Color(0.96, 0.82, 0.42)},
		{"text": "Every action has a consequence.", "size": 17, "color": Color.WHITE},
		{"text": "Your choices may influence the events that follow.", "size": 15, "color": Color(0.85, 0.88, 0.92)},
	]:
		var lbl := Label.new()
		lbl.text = spec.text
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", spec.size)
		lbl.add_theme_color_override("font_color", spec.color)
		box.add_child(lbl)
	_karma_panel.hide()

	_choice_box = HBoxContainer.new()
	_choice_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_choice_box.add_theme_constant_override("separation", 18)
	_choice_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_choice_box.offset_left = -250
	_choice_box.offset_top = -168
	_choice_box.offset_right = 250
	_choice_box.offset_bottom = -114
	root.add_child(_choice_box)
	for opt in [
		{"label": "[1] Ignore and move on", "ignore": true},
		{"label": "[2] Confront the driver", "ignore": false},
	]:
		var btn := Button.new()
		btn.text = opt.label
		btn.custom_minimum_size = Vector2(220, 48)
		btn.pressed.connect(choose_option.bind(opt.ignore))
		_choice_box.add_child(btn)
	_choice_box.hide()

	_confront_prompt = PanelContainer.new()
	_confront_prompt.add_theme_stylebox_override("panel", style)
	_confront_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_confront_prompt.offset_left = -190
	_confront_prompt.offset_top = -152
	_confront_prompt.offset_right = 190
	_confront_prompt.offset_bottom = -114
	var p_lbl := Label.new()
	p_lbl.text = "[F / Click] Punch  ·  [E] Return to Bullet"
	p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p_lbl.add_theme_font_size_override("font_size", 16)
	_confront_prompt.add_child(p_lbl)
	root.add_child(_confront_prompt)
	_confront_prompt.hide()


func _wheel(radius: float, width: float, pos: Vector3, parent: Node3D) -> Node3D:
	var tire_mat := _mat(Color(0.07, 0.07, 0.08), 0.9)
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = width
	cyl.radial_segments = 14
	var mesh := MeshInstance3D.new()
	mesh.mesh = cyl
	mesh.material_override = tire_mat
	mesh.rotation.x = PI * 0.5
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mesh)
	return pivot


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = m
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


func _mat(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
