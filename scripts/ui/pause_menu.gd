class_name PauseMenu
extends CanvasLayer
## Reusable SHORT CUT pause menu with Recovery (Unstuck Character / Unstuck Motorcycle).

const UnstuckRecoveryScript := preload("res://scripts/systems/unstuck_recovery.gd")

var recovery: UnstuckRecoveryScript
var can_open_cb: Callable
var checkpoint_fallback_cb: Callable

var _panel: PanelContainer
var _root_control: Control
var _status_label: Label
var _unstuck_char_btn: Button
var _unstuck_bike_btn: Button
var _checkpoint_btn: Button
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _owns_pause := false


func setup(target_recovery: UnstuckRecoveryScript, can_open_callback := Callable(),
		checkpoint_callback := Callable()) -> void:
	recovery = target_recovery
	can_open_cb = can_open_callback
	checkpoint_fallback_cb = checkpoint_callback
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if key != KEY_ESCAPE:
		return
	if _owns_pause:
		close_menu()
		get_viewport().set_input_as_handled()
	elif not get_tree().paused and (not can_open_cb.is_valid() or bool(can_open_cb.call())):
		open_menu()
		get_viewport().set_input_as_handled()


func open_menu() -> void:
	if _owns_pause:
		return
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_owns_pause = true
	get_tree().paused = true
	_refresh_buttons()
	_status_label.text = ""
	_checkpoint_btn.hide()
	_panel.show()
	_root_control.show()


func close_menu() -> void:
	if not _owns_pause:
		return
	_owns_pause = false
	_panel.hide()
	_root_control.hide()
	get_tree().paused = false
	Input.mouse_mode = _prev_mouse_mode


func _refresh_buttons() -> void:
	var allowed := recovery != null and recovery.is_recovery_allowed()
	_unstuck_char_btn.disabled = not allowed
	_unstuck_bike_btn.disabled = not allowed
	if not allowed:
		_status_label.text = "Recovery unavailable during active scene."


func _on_unstuck_character() -> void:
	if recovery == null:
		return
	var res := recovery.recover_character()
	if res.get("ok", false):
		close_menu()
	else:
		_status_label.text = str(res.get("message", "Recovery failed."))
		_checkpoint_btn.visible = bool(res.get("offer_checkpoint", false))


func _on_unstuck_motorcycle() -> void:
	if recovery == null:
		return
	var res := recovery.recover_motorcycle()
	if res.get("ok", false):
		close_menu()
	else:
		_status_label.text = str(res.get("message", "Recovery failed."))
		_checkpoint_btn.visible = bool(res.get("offer_checkpoint", false))


func _on_restore_checkpoint() -> void:
	if checkpoint_fallback_cb.is_valid():
		checkpoint_fallback_cb.call()
	close_menu()


func _on_main_menu() -> void:
	close_menu()
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func _build_ui() -> void:
	_root_control = Control.new()
	_root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_control)
	var root := _root_control

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.0, 0.0, 0.0, 0.45)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dimmer)

	_panel = PanelContainer.new()
	_panel.name = "PausePanel"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.035, 0.045, 0.94)
	style.border_color = Color(0.82, 0.84, 0.88, 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 26.0
	style.content_margin_right = 26.0
	style.content_margin_top = 22.0
	style.content_margin_bottom = 22.0
	_panel.add_theme_stylebox_override("panel", style)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -210
	_panel.offset_top = -205
	_panel.offset_right = 210
	_panel.offset_bottom = 205
	root.add_child(_panel)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	_panel.add_child(stack)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	stack.add_child(title)

	var resume_btn := Button.new()
	resume_btn.text = "Resume"
	resume_btn.custom_minimum_size.y = 40.0
	resume_btn.pressed.connect(close_menu)
	stack.add_child(resume_btn)

	stack.add_child(HSeparator.new())
	var rec_title := Label.new()
	rec_title.text = "RECOVERY"
	rec_title.add_theme_font_size_override("font_size", 13)
	rec_title.add_theme_color_override("font_color", Color(0.76, 0.80, 0.86))
	stack.add_child(rec_title)

	_unstuck_char_btn = Button.new()
	_unstuck_char_btn.name = "UnstuckCharacter"
	_unstuck_char_btn.text = "Unstuck Character"
	_unstuck_char_btn.custom_minimum_size.y = 38.0
	_unstuck_char_btn.pressed.connect(_on_unstuck_character)
	stack.add_child(_unstuck_char_btn)

	_unstuck_bike_btn = Button.new()
	_unstuck_bike_btn.name = "UnstuckMotorcycle"
	_unstuck_bike_btn.text = "Unstuck Motorcycle"
	_unstuck_bike_btn.custom_minimum_size.y = 38.0
	_unstuck_bike_btn.pressed.connect(_on_unstuck_motorcycle)
	stack.add_child(_unstuck_bike_btn)

	_checkpoint_btn = Button.new()
	_checkpoint_btn.name = "RestoreCheckpoint"
	_checkpoint_btn.text = "Restore Last Checkpoint"
	_checkpoint_btn.custom_minimum_size.y = 36.0
	_checkpoint_btn.pressed.connect(_on_restore_checkpoint)
	_checkpoint_btn.hide()
	stack.add_child(_checkpoint_btn)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.42))
	stack.add_child(_status_label)

	stack.add_child(HSeparator.new())
	var menu_btn := Button.new()
	menu_btn.text = "Main Menu"
	menu_btn.custom_minimum_size.y = 38.0
	menu_btn.pressed.connect(_on_main_menu)
	stack.add_child(menu_btn)

	_panel.hide()
	_root_control.hide()
