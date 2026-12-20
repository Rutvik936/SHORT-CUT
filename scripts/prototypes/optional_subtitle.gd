extends Label

const Preferences := preload("res://scripts/ui/interface_settings.gd")

@export_range(0.1, 15.0, 0.1) var duration := 4.0

var _settings: Preferences
var _base_font_size: int


func _ready() -> void:
	$Timer.timeout.connect(clear)
	_settings = get_node_or_null("/root/InterfaceSettings") as Preferences
	_base_font_size = get_theme_font_size("font_size")
	if _settings != null:
		_settings.changed.connect(_apply_preferences)
		_apply_preferences()


func _apply_preferences() -> void:
	self_modulate.a = 1.0 if _settings.values.subtitles else 0.0
	add_theme_font_size_override("font_size", roundi(_base_font_size * float(_settings.values.subtitle_scale)))


func show_line(line: String) -> void:
	text = line
	$Timer.start(duration)


func clear() -> void:
	text = ""
	$Timer.stop()
