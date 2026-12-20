extends Control

const State := preload("res://scripts/state/run_state.gd")
const Hud := preload("res://scripts/ui/cinematic_hud.gd")
const STAT_LABELS := ["Health", "Stamina", "Fear", "Bladder pressure"]

var _stats: Array[Label] = []
var _items: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim := ColorRect.new()
	dim.color = Color(0.025, 0.03, 0.025, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 24)
	center.add_child(frame)
	var title := _label(frame, "INVENTORY", 36)
	title.add_theme_color_override("font_color", Color("#e5e3db"))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	frame.add_child(columns)
	var status := VBoxContainer.new()
	status.custom_minimum_size.x = 205
	status.add_theme_constant_override("separation", 10)
	columns.add_child(status)
	_label(status, "PLAYER STATUS", 20)
	for index in STAT_LABELS.size():
		var label := _label(status, "", 18)
		label.add_theme_color_override("font_color", Hud.METER_COLORS[index])
		_stats.append(label)
	columns.add_child(VSeparator.new())
	var items := VBoxContainer.new()
	items.custom_minimum_size.x = 151
	items.add_theme_constant_override("separation", 10)
	columns.add_child(items)
	_label(items, "ITEMS", 20)
	_items = _label(items, "", 18)
	_items.add_theme_constant_override("line_spacing", 9)
	_label(frame, "Tab  ·  Close", 16)


func show_inventory(state: State) -> void:
	for index in STAT_LABELS.size():
		var meter: StringName = Hud.METERS[index]
		_stats[index].text = "%s  %.0f / %.0f" % [STAT_LABELS[index],
			state.meter_value(meter), state.meter_bounds(meter).y]
	var lines := PackedStringArray()
	for item in state.item_ids():
		var count := state.quantity(item)
		if count > 0:
			lines.append("%s  ×%d" % [state.item_label(item), count])
	_items.text = "\n".join(lines) if not lines.is_empty() else "No items"
	show()


func _label(parent: Control, words: String, size_px: int) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", size_px)
	parent.add_child(label)
	return label
