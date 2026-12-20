class_name PauseMenu
extends CanvasLayer
## One pause owner per active production chapter. Chapters supply live objectives and restores.
const UnstuckRecoveryScript := preload("res://scripts/systems/unstuck_recovery.gd")
const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const MenuStyle := preload("res://scripts/ui/menu_style.gd")
const QUESTIONS := {
	"Restart Checkpoint": ["Restart checkpoint?", "Progress since your last checkpoint will be lost."],
	"Main Menu": ["Return to main menu?", "Your current run will end."],
	"Quit Game": ["Quit game?", "Your current run will end and the game will close."],
}

var gameplay_hud: Array = []
var _hidden_hud: Array = []
var encounter_mic: Callable
var recovery: UnstuckRecoveryScript
var can_open_cb: Callable
var checkpoint_fallback_cb: Callable
var _can_restart: Callable
var _objective: Callable
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _owns_pause := false
var _root_control := Control.new()
var _layout := Control.new()
var _panel := VBoxContainer.new()
var _objective_box := VBoxContainer.new()
var _objective_text: Label
var _settings: SettingsPanel
var _confirmation := VBoxContainer.new()
var _question: Label
var _consequence: Label
var _cancel: Button
var _confirm: Button
var _origin: Button
var _buttons: Array[Button] = []
var _checkpoint_btn: Button
var _hover: AudioStreamPlayer
var _click: AudioStreamPlayer

func setup(target_recovery: UnstuckRecoveryScript, can_open_callback := Callable(),
		checkpoint_callback := Callable(), can_restart := Callable(), objective := Callable()) -> void:
	recovery = target_recovery
	can_open_cb = can_open_callback
	checkpoint_fallback_cb = checkpoint_callback
	_can_restart = can_restart
	_objective = objective
	layer = 200
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode != KEY_ESCAPE and event.keycode != KEY_ESCAPE:
		return
	if _owns_pause:
		if _settings and not _settings._target.is_empty():
			return
		_back()
	elif not get_tree().paused and visible and get_parent().can_process() \
			and (not can_open_cb.is_valid() or bool(can_open_cb.call())):
		open_menu()
	else:
		return
	get_viewport().set_input_as_handled()

func open_menu() -> void:
	if _owns_pause or get_tree().paused or get_tree().get_first_node_in_group(&"chapter_loading"):
		return
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_owns_pause = true
	get_tree().paused = true
	_checkpoint_btn.disabled = not _restart_available()
	_checkpoint_btn.focus_mode = Control.FOCUS_NONE if _checkpoint_btn.disabled else Control.FOCUS_ALL
	var available := _buttons.filter(func(button): return not button.disabled)
	for i in available.size():
		var button: Button = available[i]
		button.focus_neighbor_top = button.get_path_to(available[i-1])
		button.focus_neighbor_bottom = button.get_path_to(available[(i+1)%available.size()])
		button.focus_previous = button.focus_neighbor_top
		button.focus_next = button.focus_neighbor_bottom
	_objective_text.text = str(_objective.call()).strip_edges() if _objective.is_valid() else ""
	_objective_box.visible = not _objective_text.text.is_empty()
	_hide_hud()
	_confirmation.hide()
	_panel.show()
	_layout.show()
	_root_control.show()
	_resize()
	_focus(_buttons[0])

func _hide_hud() -> void:
	for item in gameplay_hud:
		if is_instance_valid(item) and item.visible:
			_hidden_hud.append(item)
			item.hide()


func _restore_hud() -> void:
	for item in _hidden_hud:
		if is_instance_valid(item):
			item.show()
	_hidden_hud.clear()


func _restart_available() -> bool:
	return checkpoint_fallback_cb.is_valid() and _can_restart.is_valid() and bool(_can_restart.call())

func _focus(button: Button) -> void:
	button.grab_focus()
	_hover.stop()

func close_menu() -> void:
	if not _owns_pause:
		return
	_owns_pause = false
	_restore_hud()
	_remove_settings()
	_root_control.hide()
	get_tree().paused = false
	Input.mouse_mode = _prev_mouse_mode

func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false
		Input.mouse_mode = _prev_mouse_mode

func _back() -> void:
	if not _settings and not _confirmation.visible:
		close_menu()
		return
	_remove_settings()
	_confirmation.hide()
	_panel.show()
	_layout.show()
	_focus(_origin)

func _remove_settings() -> void:
	if _settings:
		_settings.hide()
		_settings.queue_free()
		_settings = null

func _open_settings() -> void:
	_origin = _buttons[2]
	_layout.hide()
	_settings = SettingsPanel.new()
	_settings.recovery = recovery
	if encounter_mic.is_valid():
		_settings.encounter_mic = encounter_mic.call()
	_settings.recovered.connect(close_menu)
	_settings.back_requested.connect(_back)
	_root_control.add_child(_settings)
	_settings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ask(button: Button) -> void:
	_origin = button
	_panel.hide()
	_question.text = QUESTIONS[button.text][0]
	_consequence.text = QUESTIONS[button.text][1]
	_confirm.text = button.text
	_confirmation.show()
	_focus(_cancel)

func _accept() -> void:
	match _origin.text:
		"Restart Checkpoint":
			# The restore callback owns the new HUD state.
			_restore_hud()
			if not _restart_available() or is_same(checkpoint_fallback_cb.call(), false):
				_hide_hud()
				_consequence.text = "Checkpoint unavailable. Press Esc to go back."
				_focus(_cancel)
				return
			close_menu()
		"Main Menu":
			close_menu()
			get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
		"Quit Game":
			get_tree().quit()

func _build_ui() -> void:
	_root_control.name = "PauseOverlay"
	_root_control.theme = MenuStyle.theme()
	add_child(_root_control)
	_root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hover = MenuStyle.sound(self,MenuStyle.HOVER,-21.)
	_click = MenuStyle.sound(self,MenuStyle.CLICK,-16.)
	MenuStyle.shade(_root_control)
	_root_control.add_child(_layout)
	_panel.name = "PausePanel"
	_layout.add_child(_panel)
	_panel.position = Vector2(70,99)
	_panel.size.x = 450
	_panel.add_theme_constant_override("separation",8)
	MenuStyle.logo(_panel)
	var title := MenuStyle.label(_panel,"PAUSED",62,true)
	title.custom_minimum_size.y = 88
	for caption in ["Resume Game","Restart Checkpoint","Settings","Main Menu","Quit Game"]:
		var button := MenuStyle.action(_panel,caption,60,27,_hover,_click)
		_buttons.append(button)
		if caption == "Resume Game":
			button.pressed.connect(close_menu)
		elif caption == "Settings":
			button.pressed.connect(_open_settings)
		else:
			button.pressed.connect(_ask.bind(button))
	_checkpoint_btn = _buttons[1]
	_checkpoint_btn.name = "RestoreCheckpoint"
	_layout.add_child(_objective_box)
	_objective_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_objective_box.offset_left = -496
	_objective_box.offset_right = -70
	_objective_box.offset_top = 64
	_objective_box.add_theme_constant_override("separation",7)
	var heading := MenuStyle.label(_objective_box,"CURRENT OBJECTIVE",14)
	heading.add_theme_color_override("font_color",Color("#d3cbb6"))
	_objective_text = MenuStyle.label(_objective_box,"",23,true)
	_objective_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for line in [heading,_objective_text]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_theme_color_override("font_shadow_color",Color.BLACK)
		line.add_theme_constant_override("shadow_outline_size",4)
	var back := MenuStyle.back_hint(_layout)
	back.name = "Back"
	back.focus_mode = Control.FOCUS_NONE
	back.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	back.offset_left = 64
	back.offset_top = -78
	back.pressed.connect(_back)
	_layout.add_child(_confirmation)
	_confirmation.position = Vector2(70,189)
	_confirmation.size.x = 490
	_confirmation.add_theme_constant_override("separation",10)
	MenuStyle.logo(_confirmation)
	_question = MenuStyle.label(_confirmation,"",40,true)
	_consequence = MenuStyle.label(_confirmation,"",17)
	_consequence.custom_minimum_size.y = 56
	_consequence.add_theme_color_override("font_color",MenuStyle.MUTED)
	_cancel = MenuStyle.action(_confirmation,"Cancel",58,25,_hover,_click)
	_confirm = MenuStyle.action(_confirmation,"",58,25,_hover,_click)
	_cancel.pressed.connect(_back)
	_confirm.pressed.connect(_accept)
	_confirmation.hide()
	_root_control.hide()
	_root_control.resized.connect(_resize)

func _resize() -> void:
	var viewport := _root_control.size
	if viewport.x <= 0. or viewport.y <= 0.: return
	var factor := minf(viewport.x / 1280., viewport.y / 720.)
	_layout.scale = Vector2.ONE * factor
	_layout.size = viewport / factor
	_panel.position.y = (_layout.size.y - 720.) * .5 + 99.
	_confirmation.position.y = (_layout.size.y - 720.) * .5 + 189.
