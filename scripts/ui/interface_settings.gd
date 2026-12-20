extends Node

signal changed

enum Hud { CINEMATIC, ALWAYS_VISIBLE, COMPLETELY_HIDDEN }

const ForestBreath := preload("res://scripts/forest5/breath_test.gd")
const ForestRoom := preload("res://scripts/forest5/final/room.gd")
const FILE := "user://interface_settings.cfg"
const HUD_LABELS := ["Cinematic — Default", "Always visible", "Completely hidden"]
const BUSES := [&"Master", &"Music", &"Sound Effects", &"Dialogue", &"Ambient"]
const ACTIONS := {
	&"move_forward": "Walk / accelerate",
	&"move_back": "Walk back / brake",
	&"move_left": "Walk left / steer left",
	&"move_right": "Walk right / steer right",
	&"sprint": "Sprint",
	&"jump": "Jump",
	&"interact": "Interact",
	&"drop_prop": "Drop / push",
	&"bike_engine": "Motorcycle ignition",
}
const FIXED_KEYS := [KEY_ESCAPE, KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_CTRL, KEY_L, KEY_T,
	KEY_P, KEY_C, KEY_U, KEY_V, KEY_B, KEY_R, KEY_K, KEY_F3, KEY_F8]
const DEFAULTS := {
	"hud": Hud.CINEMATIC, "fps": 0, "resolution": Vector2i.ZERO, "fullscreen": false,
	"mouse": 0.0025, "distance": 0.0, "shadows": 0, "fog": true,
	"quality": 0, "vsync": true, "brightness": 100, "camera_shake": true,
	"forest_mic": false, "breath_mic": false, "mic_device": "Default", "mic_threshold": -42.,
	"subtitles": true, "subtitle_scale": 1.0, "menu_flicker": true,
}

var values := DEFAULTS.duplicate()
var bindings: Dictionary = {}
var microphone_requested := false
var _default_keys: Dictionary = {}
var _volumes: Dictionary = {}
var _window_mode: Window.Mode
var _window_size: Vector2i
var _shadow_atlas_size: int
var _default_lod: float
var _brightness: ColorRect


func _ready() -> void:
	_default_lod = get_viewport().mesh_lod_threshold
	_window_mode = get_window().mode
	_window_size = get_window().size
	_shadow_atlas_size = get_viewport().positional_shadow_atlas_size
	for action in ACTIONS:
		_default_keys[action] = InputMap.action_get_events(action)
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		_volumes[bus] = 100
	get_tree().node_added.connect(_assign_audio_bus)
	var config := ConfigFile.new()
	if config.load(FILE) != OK:
		return
	for key in DEFAULTS:
		values[key] = config.get_value("interface", key, DEFAULTS[key])
	for bus in BUSES:
		_apply_volume(bus, int(config.get_value("audio", bus, 100)))
	_load_bindings(config)
	_apply_display()
	_apply_microphone()
	_apply_shadows()
	if "--max-fps" not in OS.get_cmdline_args():
		Engine.max_fps = int(values.fps)
	if DisplayServer.get_name() != "headless":
		var args := OS.get_cmdline_args()
		if values.fullscreen and "--windowed" not in args and "-w" not in args:
			get_window().mode = Window.MODE_FULLSCREEN
		elif (values.resolution != Vector2i.ZERO and "--resolution" not in args
				and get_window().mode == Window.MODE_WINDOWED):
			get_window().size = values.resolution


func set_value(key: String, value: Variant) -> void:
	values[key] = value
	match key:
		"quality", "vsync", "brightness":
			_apply_display()
		"forest_mic", "breath_mic", "mic_device", "mic_threshold":
			_apply_microphone()
		"fps":
			Engine.max_fps = value
		"fullscreen":
			get_window().mode = Window.MODE_FULLSCREEN if value else Window.MODE_WINDOWED
			if not value and values.resolution != Vector2i.ZERO:
				get_window().size = values.resolution
		"resolution":
			if get_window().mode == Window.MODE_WINDOWED:
				get_window().size = value
		"shadows":
			_apply_shadows()
	_save()
	changed.emit()


func _apply_display() -> void:
	get_viewport().mesh_lod_threshold = [_default_lod, 3.0, 1.5, .75][int(values.quality)]
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
	if not _brightness and values.brightness == 100:
		return
	if not _brightness:
		# A single blend pass. Leave the default output and all scene lighting alone.
		var layer := CanvasLayer.new()
		layer.layer = 90
		add_child(layer)
		_brightness = ColorRect.new()
		_brightness.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_brightness)
		_brightness.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var change := (float(values.brightness) - 100.) / 100.
	_brightness.visible = not is_zero_approx(change)
	_brightness.color = Color(1,1,1,change*.32) if change > 0 else Color(0,0,0,-change)


func _apply_microphone() -> void:
	ForestBreath.use_mic = values.breath_mic
	ForestRoom.opted_in = values.forest_mic
	if ForestRoom.device != values.mic_device:
		ForestRoom.calibrated = false
	ForestRoom.device = values.mic_device
	ForestRoom.sensitivity = values.mic_threshold


func volume(bus: StringName) -> int:
	return _volumes[bus]


func set_volume(bus: StringName, percent: int) -> void:
	_apply_volume(bus, percent)
	_save()


func _apply_volume(bus: StringName, percent: int) -> void:
	percent = clampi(percent, 0, 100)
	_volumes[bus] = percent
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index, percent == 0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.0001, percent / 100.0)))


func _assign_audio_bus(node: Node) -> void:
	if not (node is AudioStreamPlayer or node is AudioStreamPlayer3D or node is AudioStreamPlayer2D):
		return
	if node.get("bus") != &"Master":
		return
	match node.name:
		&"ForestAmbience", &"EndingBirds":
			node.set("bus", &"Ambient")
		&"EndingMusic":
			node.set("bus", &"Music")
		&"SyntheticCharacterCue":
			node.set("bus", &"Dialogue")
		_:
			node.set("bus", &"Sound Effects")


func key_label(action: StringName) -> String:
	var events := InputMap.action_get_events(action)
	return events[0].as_text().trim_suffix(" (Physical)").trim_suffix(" - Physical") if not events.is_empty() else ""


func binding_error(action: StringName, code: int) -> String:
	if not _can_remap(code):
		return "That key is reserved for existing controls."
	for other in ACTIONS:
		if other == action:
			continue
		for event in InputMap.action_get_events(other):
			if event is InputEventKey and int(event.physical_keycode) == code:
				return "That key is already assigned to %s." % ACTIONS[other].to_lower()
	return ""


func _can_remap(code: int) -> bool:
	return code != 0 and code not in FIXED_KEYS and (code < KEY_0 or code > KEY_9)


func _load_bindings(config: ConfigFile) -> void:
	for action in ACTIONS:
		var code := int(config.get_value("controls", action, 0))
		if code != 0 and binding_error(action, code).is_empty():
			_apply_binding(action, code)


func bind_key(action: StringName, code: int) -> void:
	if not ACTIONS.has(action) or not binding_error(action, code).is_empty():
		return
	_apply_binding(action, code)
	_save()
	changed.emit()


func _apply_binding(action: StringName, code: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, event)
	for original: InputEventKey in _default_keys[action]:
		if original.physical_keycode != code:
			InputMap.action_add_event(action, original)
	bindings[action] = code


func _apply_shadows() -> void:
	var quality := int(values.shadows)
	get_viewport().positional_shadow_atlas_size = quality if quality > 0 else _shadow_atlas_size


func restore_defaults() -> void:
	values = DEFAULTS.duplicate()
	bindings.clear()
	microphone_requested = false
	for action in ACTIONS:
		InputMap.action_erase_events(action)
		for event in _default_keys[action]:
			InputMap.action_add_event(action, event)
	for bus in BUSES:
		_apply_volume(bus, 100)
	_apply_display()
	_apply_microphone()
	Engine.max_fps = DEFAULTS.fps
	_apply_shadows()
	get_window().mode = _window_mode
	if _window_mode == Window.MODE_WINDOWED:
		get_window().size = _window_size
	_save()
	changed.emit()


func _save() -> void:
	var config := ConfigFile.new()
	for key in values:
		config.set_value("interface", key, values[key])
	for bus in BUSES:
		config.set_value("audio", bus, _volumes[bus])
	for action in bindings:
		config.set_value("controls", action, bindings[action])
	var result := config.save(FILE)
	if result != OK:
		push_warning("Could not save interface preferences: %s" % error_string(result))
