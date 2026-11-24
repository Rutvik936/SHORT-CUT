extends Label

@export_range(0.1, 15.0, 0.1) var duration := 4.0


func _ready() -> void:
	$Timer.timeout.connect(clear)


func show_line(line: String) -> void:
	text = line
	$Timer.start(duration)


func clear() -> void:
	text = ""
	$Timer.stop()
