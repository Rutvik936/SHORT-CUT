extends Label

@onready var player: Node3D = $"../../.."

var refresh: Timer


func _ready() -> void:
	if not OS.is_debug_build():
		set_process_unhandled_key_input(false)
		queue_free()
		return
	refresh = Timer.new()
	refresh.wait_time = 0.2
	refresh.ignore_time_scale = true
	refresh.timeout.connect(_update_coordinates)
	add_child(refresh)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.physical_keycode != KEY_F3:
		return
	visible = not visible
	if visible:
		_update_coordinates()
		refresh.start()
	else:
		refresh.stop()
	get_viewport().set_input_as_handled()


func _update_coordinates() -> void:
	var coordinates := player.global_position
	text = "X %.2f   Y %.2f   Z %.2f" % [coordinates.x, coordinates.y, coordinates.z]
