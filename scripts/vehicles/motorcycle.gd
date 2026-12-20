extends CharacterBody3D

const RunState := preload("res://scripts/state/run_state.gd")
enum Mode { PARKED, RIDING, PUSHING }
signal obstacle_hit(body: Object)
const DIRECT_SUPERNATURAL := &"direct_supernatural"
const PULL_LINE := "Bhai, kaash gym kar liya hota... sirf membership lene se body nahi banti!"
const ENGINE_WAV := "res://assets/audio/bullet_engine_loop.wav"

@export var run_state: RunState
@export var fuel_consumption_enabled := true
@export_range(0.1, 30.0, 0.1) var max_speed := 5.0
@export_range(0.1, 30.0, 0.1) var acceleration := 4.0
@export_range(0.1, 40.0, 0.1) var brake_rate := 12.0
@export_range(0.1, 30.0, 0.1) var coast_rate := 3.0
@export_range(0.1, 5.0, 0.1) var steering_rate := 1.4
@export_range(0.1, 5.0, 0.1) var max_reverse_speed := 1.0
@export_range(0.1, 10.0, 0.1) var reverse_acceleration := 2.0
@export_range(0.0, 100.0, 0.1) var reverse_stamina_per_second := 6.0
@export_range(0.1, 5.0, 0.1) var push_speed := 1.5
@export_range(0.1, 5.0, 0.1) var pull_speed := 0.75
@export_range(0.1, 30.0, 0.1) var manual_acceleration := 8.0
@export_range(0.1, 5.0, 0.1) var push_steering_rate := 1.0
@export_range(0.0, 100.0, 0.1) var push_stamina_per_second := 12.0
@export_range(0.0, 100.0, 0.1) var pull_stamina_per_second := 15.0
@export_range(0.0, 1.0, 0.01) var low_pull_stamina_ratio := 0.20
@export var allow_pull_humor := false
@export_range(0.1, 1000.0, 0.1) var fuel_capacity := 20.0
@export_range(0.0, 1000.0, 0.1) var initial_fuel := 20.0
@export_range(0.0, 10.0, 0.01) var idle_fuel_per_second := 0.1
@export_range(0.0, 10.0, 0.01) var throttle_fuel_per_second := 0.4

@onready var ride_pose: Marker3D = $RidePose
@onready var push_pose: Marker3D = $PushPose
@onready var exits: Node3D = $Exits

var mode: Mode = Mode.PARKED
var fuel: float
var engine_running := false
var _speed := 0.0
var _operator: Node
var _blocked_exit := false
var _reverse_exhausted := false
var _manual_exhausted := false
var fallen := false
var drive_power := 1.0
var cinematic_drive := false
var cinematic_input := Vector2.ZERO # steer, throttle
var fuel_floor := 0.0
var leave_engine_idling := false
var petrol_check := false
var _engine_audio: AudioStreamPlayer


func _ready() -> void:
	fuel = clampf(initial_fuel, 0.0, fuel_capacity)
	if DisplayServer.get_name() != "headless":
		var wav := load(ENGINE_WAV) as AudioStreamWAV if ResourceLoader.exists(ENGINE_WAV) else null
		if wav == null:
			var abs_path := ProjectSettings.globalize_path(ENGINE_WAV)
			if FileAccess.file_exists(abs_path):
				wav = AudioStreamWAV.load_from_file(abs_path)
		if wav != null:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			_engine_audio = AudioStreamPlayer.new()
			_engine_audio.name = "BulletEngineAudio"
			_engine_audio.stream = wav
			_engine_audio.volume_db = -24.0
			add_child(_engine_audio)


func interaction_prompt() -> String:
	if fallen:
		return "Hold E to lift motorcycle"
	return "E  Mount   ·   G  Push" if mode == Mode.PARKED else ""


func interact(interactor: Node) -> void:
	begin_use(interactor, false)


func begin_use(interactor: Node, pushing: bool) -> bool:
	if fallen or mode != Mode.PARKED or not is_on_floor() or (pushing and (engine_running or run_state == null)):
		return false
	if not interactor.attach_vehicle(self):
		return false
	_operator = interactor
	mode = Mode.PUSHING if pushing else Mode.RIDING
	$Visuals.rotation.z = 0.0
	_sync_player()
	return true


func handle_action(action: StringName) -> void:
	if petrol_check:
		return
	if mode == Mode.RIDING:
		if action == &"bike_engine":
			$Rider.press_starter()
			engine_running = not engine_running and fuel > 0.0
		elif action == &"interact" and _speed == 0.0:
			_try_leave()
	elif mode == Mode.PUSHING and action == &"drop_prop":
		_try_leave()


func active_prompt() -> String:
	if _blocked_exit:
		return "Exit blocked · move the bike to clear space"
	if mode == Mode.PUSHING:
		return "W  Push   ·   S  Pull   ·   A/D  Steer   ·   G  Release"
	if _speed < 0.0:
		return "Release S to stop reversing"
	var exit_hint := "E  Dismount   ·   S  Reverse" if _speed == 0.0 else "S  Brake before dismounting"
	return "%s   ·   F  Engine" % exit_hint


func speed() -> float:
	return Vector2(get_real_velocity().x, get_real_velocity().z).length()


func is_stopped() -> bool:
	return is_on_floor() and is_zero_approx(_speed) and speed() < 0.05


func capture_checkpoint() -> Dictionary:
	return {"pose": global_transform, "fuel": fuel, "engine": engine_running,
		"mode": mode, "speed": _speed, "velocity": velocity,
		"fuel_consumption": fuel_consumption_enabled, "pull_humor": allow_pull_humor,
		"reverse_exhausted": _reverse_exhausted, "manual_exhausted": _manual_exhausted,
		"fallen": fallen, "visual_tilt": $Visuals.rotation.z}


func restore_checkpoint(saved: Dictionary, interactor: Node) -> void:
	global_transform = saved.pose
	reset_physics_interpolation()
	fuel = saved.fuel
	engine_running = saved.engine
	fuel_consumption_enabled = saved.fuel_consumption
	allow_pull_humor = saved.pull_humor
	_speed = saved.speed
	velocity = saved.velocity
	_reverse_exhausted = saved.reverse_exhausted
	_manual_exhausted = saved.manual_exhausted
	fallen = saved.get("fallen", false)
	$Visuals.rotation.z = saved.get("visual_tilt", -1.08 if fallen else 0.0)
	_blocked_exit = false
	_operator = null
	mode = Mode.PARKED
	if saved.mode != Mode.PARKED and interactor.attach_vehicle(self, true):
		mode = saved.mode
		_operator = interactor
		_sync_player()


func refuel(amount: float) -> void:
	if is_finite(amount) and amount > 0.0:
		fuel = minf(fuel + amount, fuel_capacity)


func drain_fuel(amount: float) -> void:
	if is_finite(amount) and amount > 0.0:
		fuel = maxf(fuel - amount, 0.0)
		if fuel == 0.0:
			engine_running = false


## Only direct supernatural interference consults this protection hook.
func blocks_interference(kind: StringName) -> bool:
	return kind == DIRECT_SUPERNATURAL and run_state != null and run_state.quantity(RunState.STICKER) > 0


func _physics_process(delta: float) -> void:
	var throttle := Input.get_action_strength("move_forward")
	var brake := Input.get_action_strength("move_back")
	var steer := Input.get_axis("move_left", "move_right")
	if cinematic_drive:
		throttle = cinematic_input.y
		brake = 0.
		steer = cinematic_input.x
	if petrol_check:
		throttle = 0.0
		brake = 0.0
		steer = 0.0
	if mode == Mode.RIDING:
		_update_riding(throttle, brake, delta)
		_steer(steer, steering_rate, delta)
	elif mode == Mode.PUSHING:
		_update_manual_motion(throttle, brake, delta)
		_steer(steer, push_steering_rate, delta)

	var reversing := mode == Mode.RIDING and _speed < 0.0
	var pulling := mode == Mode.PUSHING and _speed < 0.0
	var horizontal := -global_basis.z * _speed
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
	for index in range(get_slide_collision_count()):
		var contact := get_slide_collision(index)
		if contact.get_normal().dot(Vector3.UP) < cos(floor_max_angle):
			_speed = 0.0
			obstacle_hit.emit(contact.get_collider())

	var travel := get_position_delta()
	_update_stamina(throttle > 0.0 or brake > 0.0, reversing, pulling, travel, delta)
	_update_engine_audio(throttle)
	if mode != Mode.PARKED:
		_sync_player()


func _update_engine_audio(throttle: float) -> void:
	if _engine_audio == null:
		return
	if engine_running:
		if not _engine_audio.playing:
			_engine_audio.play()
		var ratio := clampf(absf(_speed) / maxf(0.1, max_speed), 0.0, 1.0)
		_engine_audio.pitch_scale = lerpf(0.85, 1.45, maxf(ratio, throttle * 0.45))
		_engine_audio.volume_db = lerpf(-24.0, -18.0, maxf(ratio, throttle * 0.5))
	elif _engine_audio.playing:
		_engine_audio.stop()


func _update_riding(throttle: float, brake: float, delta: float) -> void:
	if brake == 0.0:
		_reverse_exhausted = false
	if engine_running and fuel_consumption_enabled:
		var drive_throttle := throttle if brake == 0.0 and _speed >= 0.0 else 0.0
		var burn := (idle_fuel_per_second + drive_throttle * throttle_fuel_per_second) * delta
		drain_fuel(minf(burn, fuel - fuel_floor))
	if brake > 0.0 and _speed > 0.0:
		_speed = move_toward(_speed, 0.0, brake_rate * brake * delta)
	elif brake > 0.0 or _speed < 0.0:
		_update_reverse(brake, delta)
	elif engine_running and throttle > 0.0:
		_speed = move_toward(_speed, max_speed * drive_power, acceleration * drive_power * throttle * delta)
	else:
		_speed = move_toward(_speed, 0.0, coast_rate * delta)


func _update_reverse(amount: float, delta: float) -> void:
	if run_state == null:
		_speed = 0.0
		return
	var available := run_state.meter_value(&"stamina") - run_state.meter_bounds(&"stamina").x
	if available <= 0.0 or _reverse_exhausted:
		_reverse_exhausted = true
		_speed = 0.0
		return
	_speed = move_toward(_speed, -amount * max_reverse_speed, reverse_acceleration * delta)
	if reverse_stamina_per_second > 0.0:
		_speed = maxf(_speed, -max_reverse_speed * available / (reverse_stamina_per_second * delta))


func _update_manual_motion(forward: float, backward: float, delta: float) -> void:
	if forward == 0.0 and backward == 0.0:
		_manual_exhausted = false
	var available := run_state.meter_value(&"stamina") - run_state.meter_bounds(&"stamina").x
	if available <= 0.0 or _manual_exhausted:
		_manual_exhausted = forward > 0.0 or backward > 0.0
		_speed = 0.0
		return
	if forward > 0.0 and backward > 0.0:
		_speed = 0.0
		return
	var target := forward * push_speed - backward * pull_speed
	if target * _speed < 0.0:
		target = 0.0
	_speed = move_toward(_speed, target, manual_acceleration * delta)


func _update_stamina(manual_input: bool, reversing: bool, pulling: bool, travel: Vector3, delta: float) -> void:
	if run_state == null or mode == Mode.PARKED:
		return
	if mode == Mode.PUSHING:
		if absf(travel.dot(global_basis.z)) > 0.001:
			var cost := pull_stamina_per_second if pulling else push_stamina_per_second
			run_state.change_meter(&"stamina", -cost * delta)
			if pulling and allow_pull_humor:
				var bounds := run_state.meter_bounds(&"stamina")
				if run_state.meter_value(&"stamina") <= lerpf(bounds.x, bounds.y, low_pull_stamina_ratio):
					run_state.request_dialogue_once(&"motorcycle_pull_low_stamina", PULL_LINE)
		else:
			run_state.recover_stamina(delta, not manual_input)
	elif reversing and travel.dot(global_basis.z) > 0.001:
		run_state.change_meter(&"stamina", -reverse_stamina_per_second * delta)
	elif not reversing or _speed == 0.0:
		run_state.recover_stamina(delta)
	else:
		run_state.recover_stamina(delta, false)


func _steer(amount: float, rate: float, delta: float) -> void:
	if not is_zero_approx(_speed):
		rotate_y(-amount * rate * delta * signf(_speed))
		_blocked_exit = false


func _sync_player() -> void:
	var marker := push_pose if mode == Mode.PUSHING else ride_pose
	_operator.sync_vehicle_pose(marker.global_transform)
	if mode == Mode.RIDING and not petrol_check and _operator.has_method("seat_rider"):
		_operator.seat_rider()


func _try_leave() -> void:
	if _operator == null:
		mode = Mode.PARKED
		return
	for marker: Marker3D in exits.get_children():
		if _operator.try_leave_vehicle(marker.global_position):
			_speed = 0.0
			if not leave_engine_idling:
				engine_running = false
			mode = Mode.PARKED
			_operator = null
			_blocked_exit = false
			_reverse_exhausted = false
			_manual_exhausted = false
			return
	_blocked_exit = true
