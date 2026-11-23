extends Resource

@export var id: StringName
@export var display_name: String
@export_range(1, 999) var capacity: int = 1


func _init(item_id: StringName = &"", label: String = "", limit: int = 1) -> void:
	id = item_id
	display_name = label
	capacity = limit
