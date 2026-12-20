extends Control

signal back_requested
signal recovered

const MenuStyle := preload("res://scripts/ui/menu_style.gd")
var recovery: Node
var encounter_mic: Control
var _hover: AudioStreamPlayer
var _click: AudioStreamPlayer

const Preferences := preload("res://scripts/ui/interface_settings.gd")
const Hud := preload("res://scripts/ui/cinematic_hud.gd")
const Microphone := preload("res://scripts/chapters/haveli_chalisa_microphone.gd")
const CATEGORIES := ["Graphics", "Audio", "Controls", "Accessibility"]

@onready var _preferences: Preferences = get_node("/root/InterfaceSettings")

var _body: ScrollContainer
var _rows: VBoxContainer
var _heading: Label
var _group := ButtonGroup.new()
var _tabs: Array[Button] = []
var _category := 0
var _target: StringName
var _key_status: Label
var _key_button: Button
var _mic: Microphone
var _mic_status: Label
var _calibrate: Button
var _preview: Hud


func _ready() -> void:
	theme = MenuStyle.theme()
	_hover = MenuStyle.sound(self,MenuStyle.HOVER,-21.)
	_click = MenuStyle.sound(self,MenuStyle.CLICK,-16.)
	var shade := MenuStyle.box(Color("050706d9"),0,0)
	var background := Panel.new()
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_theme_stylebox_override("panel",shade)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The shade fills the viewport independently of the page margins.
	var page := Control.new()
	add_child(page)
	page.add_child(background)
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation",20)
	page.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 70
	frame.offset_top = 48
	frame.offset_right = -70
	frame.offset_bottom = -35
	MenuStyle.logo(frame)
	_heading = MenuStyle.label(frame,"SETTINGS",48,true)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",55)
	frame.add_child(columns)
	var navigation := VBoxContainer.new()
	navigation.custom_minimum_size.x = 260.
	navigation.add_theme_constant_override("separation",8)
	columns.add_child(navigation)
	_body = ScrollContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.follow_focus = true
	columns.add_child(_body)
	for index in CATEGORIES.size():
		var item := MenuStyle.action(navigation,CATEGORIES[index],54,23,_hover,_click)
		item.toggle_mode = true
		item.button_group = _group
		item.pressed.connect(_select.bind(index))
		_tabs.append(item)
	var back := MenuStyle.back_hint(frame)
	back.pressed.connect(_click.play.bind(0.))
	back.pressed.connect(back_requested.emit)
	# Keep type sizes in the same reference units as the pause screen.
	var resize_page := func():
		if size.x <= 0 or size.y <= 0: return
		var factor := minf(size.x / 1280.,size.y / 720.)
		page.scale = Vector2.ONE * factor
		page.size = size / factor
	resized.connect(resize_page)
	resize_page.call()
	_select(0)
	_tabs[0].grab_focus()
	_hover.stop()
	set_process(false)


func _select(index: int) -> void:
	_stop_calibration()
	_target = &""
	_category = index
	for i in _tabs.size():
		_tabs[i].set_pressed_no_signal(i == index)
	_tabs[index].grab_focus()
	if is_instance_valid(_rows):
		_body.remove_child(_rows)
		_rows.queue_free()
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 5 if index == 0 else 9)
	_body.add_child(_rows)
	_body.scroll_vertical = 0
	match index:
		0: _graphics()
		1: _audio()
		2: _controls()
		3: _accessibility()
	for control in _rows.find_children("*","BaseButton",true,false):
		control.mouse_entered.connect(_hover.play.bind(0.))
		control.pressed.connect(_click.play.bind(0.))


func _gameplay() -> void:
	_label(_rows, "HUD mode", 25)
	var group := ButtonGroup.new()
	for id in Preferences.HUD_LABELS.size():
		var radio := CheckBox.new()
		radio.text = Preferences.HUD_LABELS[id]
		radio.button_group = group
		radio.set_pressed_no_signal(id == _preferences.values.hud)
		radio.pressed.connect(_select_hud.bind(id))
		_rows.add_child(radio)
	_preview = Hud.new()
	_preview.preview = true
	_preview.mode = _preferences.values.hud
	_preview.meters = [0.73, 1.0, 0.34, 0.62]
	_preview.quantities = Vector3i(1, 2, 1)
	_preview.custom_minimum_size = Vector2(0, 175)
	_rows.add_child(_preview)
	_label(_rows, "Hanuman Chalisa input", 25)
	_label(_rows, "Hold R to recite. The microphone is optional and starts off.", 17)
	var mic_opt_in := CheckButton.new()
	_rows.add_child(mic_opt_in)
	if encounter_mic:
		var toggle: CheckButton = encounter_mic.get_node("Enable")
		var sensitivity: HSlider = encounter_mic.get_node("Sensitivity")
		mic_opt_in.text = "Use microphone in this encounter"
		mic_opt_in.set_pressed_no_signal(toggle.button_pressed)
		mic_opt_in.toggled.connect(func(enabled: bool):
			toggle.button_pressed = enabled
			mic_opt_in.set_pressed_no_signal(toggle.button_pressed))
		_slider("Microphone sensitivity (dB)",-50.,-26.,1.,sensitivity.value,
			func(value: float): sensitivity.value = value)
		_label(_rows,encounter_mic.get_node("Status").text,16)
		return
	mic_opt_in.text = "Enable microphone for the next boss encounter"
	mic_opt_in.set_pressed_no_signal(_preferences.microphone_requested)
	mic_opt_in.toggled.connect(func(enabled: bool): _preferences.microphone_requested = enabled)
	if not is_instance_valid(_mic):
		_mic = Microphone.new()
		add_child(_mic)
		get_window().focus_exited.connect(_stop_calibration)
	_slider("Microphone sensitivity (dB)", -50.0, -26.0, 1.0, _mic.sensitivity, _mic.set_sensitivity)
	_calibrate = _button(_rows, "Calibrate microphone", _start_calibration)
	_mic_status = _label(_rows, "Calibration listens locally while this page is open. Retry uses the existing in-game microphone controls.", 17)


func _select_hud(id: int) -> void:
	_preferences.set_value("hud", id)
	_preview.mode = id
	_preview.queue_redraw()


func _graphics() -> void:
	_label(_rows, "Display", 25)
	_options("Quality", ["Game default","Low","Medium","High"], [0,1,2,3],
		int(_preferences.values.quality), "quality")
	_options("Window mode", ["Windowed", "Fullscreen"], [false, true],
		get_window().mode != Window.MODE_WINDOWED, "fullscreen")
	var resolutions: Array = [get_window().size, Vector2i(960, 540), Vector2i(1280, 720),
		Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080)]
	var choices: Array = []
	var labels: Array = []
	var desktop := DisplayServer.screen_get_size()
	for resolution: Vector2i in resolutions:
		if resolution in choices or (resolution != get_window().size and
				(resolution.x > desktop.x or resolution.y > desktop.y)):
			continue
		choices.append(resolution)
		labels.append("%d × %d" % [resolution.x, resolution.y])
	var active_resolution: Vector2i = _preferences.values.resolution
	if active_resolution == Vector2i.ZERO:
		active_resolution = get_window().size
	_options("Windowed resolution", labels, choices, active_resolution, "resolution")
	_options("VSync", ["Off","On"], [false,true], _preferences.values.vsync, "vsync")
	_slider("Brightness", 65, 135, 1, _preferences.values.brightness,
		func(value: float): _preferences.set_value("brightness", roundi(value)))
	_options("FPS limit", ["30", "60", "Unlimited"], [30, 60, 0],
		int(_preferences.values.fps), "fps")
	_options("Gameplay view distance", ["Game default", "200 m", "500 m", "1000 m", "2000 m"],
		[0.0, 200.0, 500.0, 1000.0, 2000.0], float(_preferences.values.distance), "distance")
	_options("Positional shadow quality", ["Game default", "1024 px", "2048 px", "4096 px"],
		[0, 1024, 2048, 4096], int(_preferences.values.shadows), "shadows")
	var row := _row("Forest fog in the main menu")
	var fog := CheckButton.new()
	fog.set_pressed_no_signal(_preferences.values.fog)
	fog.toggled.connect(func(enabled: bool): _preferences.set_value("fog", enabled))
	row.add_child(fog)


const ForestBreath = preload("res://scripts/forest5/breath_test.gd")

func _audio() -> void:
	_label(_rows, "Volume", 25)
	for bus in Preferences.BUSES:
		_slider(String(bus), 0.0, 100.0, 1.0, _preferences.volume(bus), _change_volume.bind(bus))

func _forest_audio() -> void:
	_label(_rows, "Optional microphone gameplay", 25)
	var option=CheckButton.new()
	option.text="First forest encounter · Use microphone instead of V"
	option.set_pressed_no_signal(ForestBreath.use_mic)
	option.toggled.connect(func(enabled: bool): _preferences.set_value("breath_mic",enabled))
	_rows.add_child(option)
	_label(_rows,"Off by default. Hold V instead. Mic listens locally during the encounter only. Use headphones.",16)

	_rows.add_child(preload("res://scripts/forest5/final/room_settings.gd").new())

func _change_volume(value: float, bus: StringName) -> void:
	_preferences.set_volume(bus, roundi(value))


func _controls() -> void:
	_label(_rows, "Mouse and keyboard", 25)
	_slider("Mouse sensitivity", 0.0001, 0.0200, 0.0001, _preferences.values.mouse, _change_mouse)
	_label(_rows, "Select an action to add a key. Original bindings stay active.", 17)
	_key_status = _label(_rows, "", 17)
	_key_status.hide()
	for action in Preferences.ACTIONS:
		var row := _row(Preferences.ACTIONS[action])
		var key_button := Button.new()
		key_button.text = _preferences.key_label(action)
		key_button.custom_minimum_size.x = 115.0
		row.add_child(key_button)
		key_button.pressed.connect(_capture_key.bind(action, key_button))
	if recovery:
		_label(_rows,"Recovery",25)
		var status := _label(_rows,"",16)
		for item in [["Unstuck Character",recovery.recover_character],["Unstuck Motorcycle",recovery.recover_motorcycle]]:
			var button := _button(_rows,item[0],_recover.bind(item[1],status))
			button.disabled = not recovery.is_recovery_allowed()


func _recover(action: Callable, status: Label) -> void:
	var result: Dictionary = action.call()
	if result.get("ok",false):
		recovered.emit()
	else:
		status.text = result.get("message","Recovery unavailable.")


func _change_mouse(value: float) -> void:
	_preferences.set_value("mouse", value)


func _capture_key(action: StringName, source: Button) -> void:
	if is_instance_valid(_key_button) and not _target.is_empty():
		_key_button.text = _preferences.key_label(_target)
	_key_button = source
	_target = action
	_key_status.show()
	_key_status.text = "Press a key. Esc cancels."
	source.text = "…"


func _input(event: InputEvent) -> void:
	if _target.is_empty() or not event is InputEventKey or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	if event.physical_keycode == KEY_ESCAPE:
		_key_status.text = ""
	else:
		var message := _preferences.binding_error(_target, event.physical_keycode)
		_key_status.text = message
		if not message.is_empty():
			return
		_preferences.bind_key(_target, event.physical_keycode)
	_key_button.text = _preferences.key_label(_target)
	_key_status.hide()
	_target = &""


func _accessibility() -> void:
	_label(_rows, "Subtitles", 25)
	var row := _row("Optional subtitles and captions")
	var captions := CheckButton.new()
	captions.set_pressed_no_signal(_preferences.values.subtitles)
	captions.toggled.connect(func(enabled: bool): _preferences.set_value("subtitles", enabled))
	row.add_child(captions)
	_options("Subtitle size", ["Game default", "Large", "Extra large"], [1.0, 1.15, 1.30],
		float(_preferences.values.subtitle_scale), "subtitle_scale")
	var flicker := CheckButton.new()
	flicker.set_pressed_no_signal(_preferences.values.menu_flicker)
	flicker.toggled.connect(func(enabled: bool): _preferences.set_value("menu_flicker", enabled))
	_row("Light flickering").add_child(flicker)
	_options("Camera shake",["Off","On"],[false,true],_preferences.values.camera_shake,"camera_shake")
	_forest_audio()
	_gameplay()
	_button(_rows, "Restore default settings", _restore)


func _restore() -> void:
	_preferences.restore_defaults()
	if not is_instance_valid(_mic):
		_mic = Microphone.new()
		add_child(_mic)
		get_window().focus_exited.connect(_stop_calibration)
	_mic.set_sensitivity(Microphone.DEFAULT_SENSITIVITY)
	_select(_category)


func _start_calibration() -> void:
	if _mic.start():
		_calibrate.disabled = true
		set_process(true)
	_mic_status.text = _mic.status


func _process(delta: float) -> void:
	_mic.update(delta, false)
	_mic_status.text = _mic.status
	if not _mic.enabled():
		_stop_calibration()
	elif _mic.calibrating <= 0.0:
		var result := "Local noise floor %.0f dB. The boss microphone panel calibrates again when enabled." % _mic.noise_floor
		_stop_calibration()
		_mic_status.text = result


func _stop_calibration() -> void:
	set_process(false)
	if is_instance_valid(_mic) and _mic.enabled():
		_mic.stop()
		if is_instance_valid(_mic_status):
			_mic_status.text = "Calibration stopped."
	if is_instance_valid(_calibrate):
		_calibrate.disabled = false


func _row(caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	_rows.add_child(row)
	row.custom_minimum_size.y = 38 if _category == 0 else 40
	row.add_theme_constant_override("separation",14)
	var label := _label(row, caption, 18)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row


func _options(caption: String, labels: Array, choices: Array, selected: Variant,
		key: String) -> void:
	var row := _row(caption)
	var options := OptionButton.new()
	options.custom_minimum_size.x = 228
	for label in labels:
		options.add_item(str(label))
	options.select(maxi(choices.find(selected), 0))
	options.item_selected.connect(func(index: int): _preferences.set_value(key, choices[index]))
	row.add_child(options)
	options.get_popup().theme = theme


func _slider(caption: String, minimum: float, maximum: float, step: float, selected: float,
		callback: Callable) -> void:
	var row := _row(caption)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = selected
	slider.custom_minimum_size.x = 130
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var formatted := func(amount: float) -> String:
		if step < 1.: return "%.4f" % amount
		return "%d%%" % roundi(amount) if minimum >= 0 else str(roundi(amount))
	var readout := _label(row, formatted.call(selected), 16)
	readout.custom_minimum_size.x = 76
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(value: float):
		readout.text = formatted.call(value)
		callback.call(value))


func _label(parent: Control, content: String, font_size: int) -> Label:
	var label := Label.new()
	if font_size >= 24:
		label.add_theme_font_override("font",MenuStyle.serif())
	elif font_size < 18:
		label.add_theme_color_override("font_color", MenuStyle.MUTED)
	label.text = content
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Control, content: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = content
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
