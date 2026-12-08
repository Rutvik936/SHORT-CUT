class_name DevSpectatorCamera
extends Node3D
## Developer-only free-flying spectator camera (F8 toggle). Disabled in release builds.

var active := false
var move_speed := 18.0
var _cam: Camera3D
var _prev_cam: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _hud: CanvasLayer
var _label: Label
var _player: Node
var _bike: Node


func setup(target_player: Node, target_bike: Node) -> void:
	if OS.has_feature("release") or not OS.is_debug_build():
		queue_free()
		return
	_player = target_player
	_bike = target_bike

	_cam = Camera3D.new()
	_cam.name = "DevSpectatorCam"
	_cam.far = 900.0
	_cam.fov = 72.0
	add_child(_cam)

	_hud = CanvasLayer.new()
	_hud.layer = 95
	add_child(_hud)
	_label = Label.new()
	_label.position = Vector2(18, 18)
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", Color(0.95, 0.88, 0.55))
	_hud.add_child(_label)
	_hud.hide()


func _unhandled_input(event: InputEvent) -> void:
	if OS.has_feature("release") or not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
		if key == KEY_F8:
			toggle()
			get_viewport().set_input_as_handled()
			return
	if not active:
		return
	if event is InputEventMouseMotion:
		_yaw -= event.relative.x * 0.0028
		_pitch = clampf(_pitch - event.relative.y * 0.0028, -1.5, 1.5)
		_cam.rotation = Vector3(_pitch, _yaw, 0.0)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			move_speed = clampf(move_speed * 1.25, 2.0, 140.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			move_speed = clampf(move_speed * 0.8, 2.0, 140.0)


func toggle() -> void:
	if _cam == null:
		return
	active = not active
	if active:
		_prev_cam = get_viewport().get_camera_3d()
		if _prev_cam != null:
			_cam.global_position = _prev_cam.global_position + Vector3(0.0, 2.0, 0.0)
			var euler := _prev_cam.global_rotation
			_yaw = euler.y
			_pitch = euler.x
			_cam.rotation = Vector3(_pitch, _yaw, 0.0)
		_cam.make_current()
		if _player != null:
			_player.set_physics_process(false)
		if _bike != null:
			_bike.set_physics_process(false)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_hud.show()
	else:
		if is_instance_valid(_prev_cam):
			_prev_cam.make_current()
		if _player != null:
			_player.set_physics_process(true)
		if _bike != null and _bike.mode != _bike.Mode.PARKED:
			_bike.set_physics_process(true)
		_hud.hide()


func _process(delta: float) -> void:
	if not active or _cam == null:
		return
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		dir -= _cam.global_basis.z
	if Input.is_key_pressed(KEY_S):
		dir += _cam.global_basis.z
	if Input.is_key_pressed(KEY_A):
		dir -= _cam.global_basis.x
	if Input.is_key_pressed(KEY_D):
		dir += _cam.global_basis.x
	if Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_SPACE):
		dir += Vector3.UP
	if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_CTRL):
		dir += Vector3.DOWN
	var spd := move_speed * (2.5 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	if dir.length_squared() > 0.001:
		_cam.global_position += dir.normalized() * spd * delta
	_label.text = "DEV SPECTATOR [F8 Exit]  Speed: %.0f m/s (Scroll)  Pos: (%.1f, %.1f, %.1f)" % [
		spd, _cam.global_position.x, _cam.global_position.y, _cam.global_position.z
	]
