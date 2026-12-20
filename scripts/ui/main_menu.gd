extends Control

const CHAPTER := "res://scenes/chapters/production_parking.tscn"
const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const StartupIntroduction := preload("res://scripts/ui/startup_introduction.gd")
const ParkingLoadingScreen := preload("res://scripts/ui/parking_loading_screen.gd")
const Preferences := preload("res://scripts/ui/interface_settings.gd")
const SELECTION := preload("res://assets/ui/menu/menu_selection.gdshader")

@onready var _preferences: Preferences = get_node("/root/InterfaceSettings")
@onready var _menu: Control = $Center
@onready var _buttons: VBoxContainer = $Center/Menu

var _page: Control
var _origin: Button
var _starting := false
var _hovered: Button
var _highlights: Dictionary[Button, ColorRect] = {}
var _highlight_tweens: Dictionary[Button, Tween] = {}


func _ready() -> void:
	theme = _create_theme()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	$Center/Menu/Start.pressed.connect(_start)
	$Center/Menu/Settings.pressed.connect(_show_settings)
	$Center/Menu/HowToPlay.pressed.connect(_show_controls)
	$Center/Menu/Credits.pressed.connect(_show_credits)
	$Center/Menu/Quit.pressed.connect(get_tree().quit)
	_style_main_buttons()
	$Center/Menu/Start.grab_focus()
	resized.connect(_resize_menu)
	_resize_menu()


func _resize_menu() -> void:
	var logo: TextureRect = $Center/Menu/Title
	var width := minf(size.x * 0.35, size.y * 0.64)
	logo.custom_minimum_size = Vector2(width, width * logo.texture.get_height() / logo.texture.get_width())
	_buttons.add_theme_constant_override("separation", roundi(clampf(size.y * 0.010, 3.0, 10.0)))
	$Center/Menu/Spacer.custom_minimum_size.y = clampf(size.y * 0.018, 6.0, 20.0)
	for button in _highlights:
		button.custom_minimum_size = Vector2(0, clampf(size.y * 0.060, 24.0, 54.0))
		button.add_theme_font_size_override("font_size", roundi(clampf(size.y * 0.035, 13.0, 32.0)))


func _style_main_buttons() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif"])
	var layout := StyleBoxEmpty.new()
	layout.content_margin_left = 25.0
	var finish := ShaderMaterial.new()
	finish.shader = SELECTION
	var available: Array[Button] = []
	for node in _buttons.get_children():
		var button := node as Button
		if button == null:
			continue
		button.add_theme_font_override("font", font)
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(state, layout)
		button.add_theme_color_override("font_disabled_color", Color("#7d7a70"))
		var brush := ColorRect.new()
		brush.name = "Selection"
		brush.mouse_filter = Control.MOUSE_FILTER_IGNORE
		brush.show_behind_parent = true
		brush.material = finish
		brush.modulate.a = 0.0
		button.add_child(brush)
		brush.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		brush.anchor_right = 0.83
		_highlights[button] = brush
		button.mouse_entered.connect(_hover.bind(button, true))
		button.mouse_exited.connect(_hover.bind(button, false))
		button.focus_entered.connect(_update_selection)
		button.focus_exited.connect(_update_selection, CONNECT_DEFERRED)
		if not button.disabled:
			available.append(button)
	for index in available.size():
		var button := available[index]
		var previous := button.get_path_to(available[posmod(index - 1, available.size())])
		var next := button.get_path_to(available[(index + 1) % available.size()])
		button.focus_neighbor_top = previous
		button.focus_neighbor_bottom = next
		button.focus_previous = previous
		button.focus_next = next


func _hover(button: Button, entering: bool) -> void:
	if button.disabled:
		return
	_hovered = button if entering else null
	_update_selection()


func _update_selection() -> void:
	var selected := _hovered if _hovered != null else get_viewport().gui_get_focus_owner()
	for button in _highlights:
		if _highlight_tweens.has(button):
			_highlight_tweens[button].kill()
		var transition := create_tween()
		transition.tween_property(_highlights[button], "modulate:a", 1.0 if button == selected else 0.0, 0.18)
		_highlight_tweens[button] = transition


func _unhandled_input(event: InputEvent) -> void:
	if _page != null and event.is_action_pressed("ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()


func _start() -> void:
	if _starting:
		return
	_starting = true
	_menu.process_mode = Node.PROCESS_MODE_DISABLED
	var intro := StartupIntroduction.new()
	intro.name = "StartupIntroduction"
	intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	intro.opened.connect(_menu.hide, CONNECT_ONE_SHOT)
	intro.completed.connect(_enter_office.bind(intro), CONNECT_ONE_SHOT)
	add_child(intro)


func _enter_office(intro: StartupIntroduction) -> void:
	var loader := ParkingLoadingScreen.new()
	loader.name = "ParkingLoadingScreen"
	loader.failed.connect(_loading_failed.bind(intro), CONNECT_ONE_SHOT)
	get_tree().root.add_child(loader)
	loader.begin(CHAPTER)


func _loading_failed(message: String, intro: StartupIntroduction) -> void:
	# This callback is used only if resource loading fails before changing scenes.
	if not is_instance_valid(self):
		return
	intro.queue_free()
	_starting = false
	_menu.process_mode = Node.PROCESS_MODE_INHERIT
	_menu.show()
	$Center/Menu/Start.grab_focus()
	push_error("Could not open the approved parking chapter: %s" % message)


func _show_settings() -> void:
	var page := SettingsPanel.new()
	page.back_requested.connect(_back)
	_open(page, $Center/Menu/Settings)


func _show_controls() -> void:
	var lines := PackedStringArray()
	for action in Preferences.ACTIONS:
		lines.append("%s  ·  %s" % [_preferences.key_label(action), Preferences.ACTIONS[action]])
	lines.append_array(["Mouse  ·  Look", "Left mouse  ·  Throw a carried object or punch where available",
		"Ctrl  ·  Crouch where available", "L / T  ·  Toggle or switch the handheld light in the Haveli",
		"U  ·  Drink water", "V / B  ·  Apply or throw vibhuti where available",
		"R (hold)  ·  Recite Hanuman Chalisa", "Tab  ·  Open or close inventory",
		"Esc  ·  Release the cursor or close the active interaction"])
	_show_text("How to Play", "\n".join(lines), $Center/Menu/HowToPlay)


func _show_credits() -> void:
	var ending = load("res://scripts/chapters/perfect_ending_presentation.gd")
	_show_text("Credits", ending.CREDITS, $Center/Menu/Credits)


func _show_text(title: String, body: String, origin: Button) -> void:
	var page := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		page.add_theme_constant_override("margin_" + side, 36)
	var column := VBoxContainer.new()
	page.add_child(column)
	column.add_theme_constant_override("separation", 18)
	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 37)
	column.add_child(heading)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var label := Label.new()
	label.text = body
	label.add_theme_constant_override("line_spacing", 5)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(label)
	var back := Button.new()
	back.text = "Back"
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(_back)
	column.add_child(back)
	_open(page, origin)
	back.grab_focus()


func _open(page: Control, origin: Button) -> void:
	_origin = origin
	_menu.hide()
	$Background.show()
	_page = page
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.modulate.a = 0.0
	page.create_tween().tween_property(page, "modulate:a", 1.0, 0.16)


func _back() -> void:
	if _page == null:
		return
	_page.hide()
	_page.queue_free()
	_page = null
	$Background.hide()
	_menu.show()
	_menu.modulate.a = 0.0
	_menu.create_tween().tween_property(_menu, "modulate:a", 1.0, 0.16)
	_origin.grab_focus()


func _create_theme() -> Theme:
	var result := Theme.new()
	result.default_font_size = 20
	for type in ["Label", "Button", "CheckButton", "CheckBox", "OptionButton", "PopupMenu"]:
		result.set_color("font_color", type, Color("#e4e1d8"))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0, 0, 0, 0)
		style.content_margin_left = 13
		style.content_margin_right = 13
		style.content_margin_top = 7
		style.content_margin_bottom = 7
		if state in ["hover", "pressed"]:
			style.bg_color = Color("#2c302b")
		if state == "focus":
			style.draw_center = false
			style.border_color = Color("#b54a43")
			style.border_width_left = 3
		result.set_stylebox(state, "Button", style)
	result.set_color("font_disabled_color", "Button", Color("#7f8580"))
	return result

