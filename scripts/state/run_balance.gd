extends Resource

const ItemDefinition := preload("res://scripts/state/run_item_definition.gd")

## Each vector is (minimum, maximum, initial value).
@export var health := Vector3(0, 100, 100)
@export var fear := Vector3(0, 100, 0)
@export var stamina := Vector3(0, 100, 100)
@export var bladder := Vector3(0, 100, 0)

@export_range(0.0, 1000.0) var sprint_drain_per_second: float = 30.0
@export_range(0.0, 1000.0) var stamina_recovery_per_second: float = 20.0
@export_range(0.0, 10.0, 0.05) var stamina_recovery_delay: float = 0.5
@export_range(0.0, 100.0) var taaviz_recovery_health: float = 50.0
@export_range(0.0, 10.0, 0.05) var taaviz_immunity_seconds: float = 2.0
@export_range(0.0, 100.0) var checkpoint_health_floor: float = 30.0
@export_range(0.0, 1000.0) var water_health: float = 20.0
@export_range(0.0, 1000.0) var water_fear_reduction: float = 15.0
@export_range(0.0, 1000.0) var water_bladder: float = 25.0
@export_range(0.0, 1000.0) var vibhuti_fear_reduction: float = 25.0
@export_range(0.1, 60.0) var vibhuti_stun_seconds: float = 2.0

@export_range(1, 99) var karma_good_points: int = 1
@export_range(1, 98) var karma_abuse_penalty: int = 1
@export_range(2, 99) var karma_punch_penalty: int = 2

@export var items: Array[ItemDefinition] = [
	ItemDefinition.new(&"taaviz", "Taaviz", 2),
	ItemDefinition.new(&"water", "Water", 4),
	ItemDefinition.new(&"vibhuti", "Vibhuti", 3),
	ItemDefinition.new(&"bhagwan_sticker", "Bhagwan sticker", 1),
	ItemDefinition.new(&"lighter", "Lighter", 1),
]
