extends PanelContainer

const RunState := preload("res://scripts/state/run_state.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

@onready var rows: VBoxContainer = $Margin/Rows
@onready var inventory: Label = $Margin/Rows/Inventory
@onready var bike_status: Label = $Margin/Rows/Bike

var meter_labels: Dictionary[StringName, Label] = {}
var meter_bars: Dictionary[StringName, ProgressBar] = {}
var _state: RunState
var _bike: Motorcycle


func _ready() -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.21, 0.25, 0.28)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.48, 0.77, 0.72)
	for meter in RunState.METERS:
		var row := HBoxContainer.new()
		var label := Label.new()
		label.custom_minimum_size.x = 129
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(88, 12)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.show_percentage = false
		bar.add_theme_stylebox_override("background", track)
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(label)
		row.add_child(bar)
		rows.add_child(row)
		rows.move_child(row, meter_labels.size())
		meter_labels[meter] = label
		meter_bars[meter] = bar
	visible = false
	set_process(false)


func bind_state(state: RunState, bike: Motorcycle = null) -> void:
	if is_instance_valid(_state):
		_state.run_started.disconnect(_refresh)
		_state.meter_changed.disconnect(_update_meter)
		_state.inventory_changed.disconnect(_update_inventory)
	_state = state
	_bike = bike
	state.run_started.connect(_refresh)
	state.meter_changed.connect(_update_meter)
	state.inventory_changed.connect(_update_inventory)
	_refresh()
	show()
	set_process(is_instance_valid(_bike))


func _refresh() -> void:
	for meter in RunState.METERS:
		_update_meter(meter, _state.meter_value(meter))
	_update_inventory(&"", 0)
	bike_status.visible = is_instance_valid(_bike)
	if bike_status.visible:
		_update_bike()


func _update_meter(meter: StringName, value: float) -> void:
	var bounds := _state.meter_bounds(meter)
	var bar := meter_bars[meter]
	bar.set_min(bounds.x)
	bar.set_max(bounds.y)
	bar.value = value
	meter_labels[meter].text = "%s %.0f / %.0f" % [String(meter).capitalize(), value, bounds.y]


func _update_inventory(_item: StringName, _quantity: int) -> void:
	var entries: PackedStringArray = []
	for item in [RunState.WATER, RunState.TAAVIZ, RunState.VIBHUTI]:
		entries.append("%s  %d / %d" % [_state.item_label(item), _state.quantity(item), _state.item_capacity(item)])
	entries.append("Sticker  %s" % ("Fitted" if _state.quantity(RunState.STICKER) > 0 else "None"))
	inventory.text = "\n".join(entries)


func _process(_delta: float) -> void:
	if is_instance_valid(_bike):
		_update_bike()


func _update_bike() -> void:
	bike_status.text = "Fuel %.1f / %.1f\nSpeed %.1f m/s" % [_bike.fuel, _bike.fuel_capacity, _bike.speed()]
