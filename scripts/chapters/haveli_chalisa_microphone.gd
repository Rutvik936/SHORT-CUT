extends Node

const WINDOW := 0.02
const CALIBRATION := 2.0
const ATTACK := 0.12
const RELEASE := 0.30
const HYSTERESIS := 4.0
const BUS := &"HaveliMicrophoneCapture"
const PREFERENCES := "user://haveli_microphone.cfg"
const DEFAULT_SENSITIVITY := -42.0

var sensitivity := DEFAULT_SENSITIVITY
var noise_floor := -78.0
var calibrating := 0.0
var attack_time := 0.0
var release_time := 0.0
var latched := false
var audible := false
var status := "Use headphones. Stay quiet during calibration."

var _stream: AudioStreamPlayer
var _capture: AudioEffectCapture
var _buffer_gap := 0.0
var _floor_total := 0.0
var _floor_windows := 0
var _device_check := 0.0


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(PREFERENCES) == OK:
		sensitivity = clampf(float(config.get_value("microphone", "sensitivity_db", DEFAULT_SENSITIVITY)), -50.0, -26.0)


func set_sensitivity(db: float) -> void:
	sensitivity = clampf(db, -50.0, -26.0)
	var config := ConfigFile.new()
	config.set_value("microphone", "sensitivity_db", sensitivity)
	config.save(PREFERENCES)


func start() -> bool:
	if is_instance_valid(_stream):
		return true
	if DisplayServer.get_name() == "headless" or AudioServer.get_input_device_list().is_empty():
		status = "Microphone unavailable. Hold R to recite."
		return false
	var bus := AudioServer.get_bus_count()
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, BUS)
	AudioServer.set_bus_mute(bus, true)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.20
	AudioServer.add_bus_effect(bus, _capture)
	_stream = AudioStreamPlayer.new()
	_stream.bus = BUS
	_stream.stream = AudioStreamMicrophone.new()
	add_child(_stream)
	_stream.play()
	_buffer_gap = 0.0
	_device_check = 0.5
	_floor_total = 0.0
	_floor_windows = 0
	noise_floor = -78.0
	calibrating = CALIBRATION
	status = "Calibrating for 2 seconds. Stay quiet."
	return true


func stop(message := "Microphone off. Hold R to recite.") -> void:
	if is_instance_valid(_stream):
		_stream.stop()
		_stream.stream = null
		_stream.queue_free()
		_stream = null
	if _capture != null:
		_capture.clear_buffer()
		var bus := AudioServer.get_bus_index(BUS)
		if bus >= 0:
			AudioServer.remove_bus(bus)
		_capture = null
	_buffer_gap = 0.0
	calibrating = 0.0
	_reset_gate()
	status = message


func enabled() -> bool:
	return _capture != null


func update(delta: float, game_audio: bool) -> void:
	if not enabled():
		return
	_device_check -= delta
	if _device_check <= 0.0:
		_device_check = 0.5
		if AudioServer.get_input_device_list().is_empty():
			stop("Microphone disconnected. Hold R to recite.")
			return
	_buffer_gap += delta
	var frame_count := maxi(1, roundi(AudioServer.get_mix_rate() * WINDOW))
	while _capture.can_get_buffer(frame_count):
		var frames := _capture.get_buffer(frame_count)
		var power := 0.0
		for frame in frames:
			power += frame.length_squared() * 0.5
		var db := linear_to_db(maxf(0.0001, sqrt(power / frame_count)))
		_buffer_gap = 0.0
		if game_audio:
			feed_level(db, WINDOW, true)
		elif calibrating > 0.0:
			_floor_total += clampf(db, -80.0, -35.0)
			_floor_windows += 1
			calibrating = maxf(0.0, calibrating - WINDOW)
			if calibrating <= 0.00001:
				calibrating = 0.0
				noise_floor = _floor_total / _floor_windows
				status = "Listening locally. Headphones reduce game audio bleed."
		else:
			if db < noise_floor + 5.0:
				noise_floor = lerpf(noise_floor, clampf(db, -80.0, -36.0), 0.005)
			feed_level(db, WINDOW)
	if _buffer_gap >= 0.10:
		feed_level(-80.0, delta)
	if _buffer_gap >= 1.5:
		stop("No microphone data. Check Windows permission or hold R.")


## Also exercised by the synthetic fixture. Hysteresis stabilizes UI during pauses.
func feed_level(db: float, seconds: float, game_audio := false) -> void:
	if game_audio:
		_reset_gate()
		return
	var threshold := maxf(sensitivity, noise_floor + 10.0)
	if latched:
		audible = db >= threshold - HYSTERESIS
		release_time = 0.0 if audible else release_time + seconds
		if release_time + 0.000001 >= RELEASE:
			_reset_gate()
		return
	attack_time = attack_time + seconds if db >= threshold else 0.0
	if attack_time + 0.000001 >= ATTACK:
		latched = true
		audible = true


func _reset_gate() -> void:
	latched = false
	audible = false
	attack_time = 0.0
	release_time = 0.0


func _exit_tree() -> void:
	stop()
