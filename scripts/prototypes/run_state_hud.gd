extends CanvasLayer

const RunState := preload("res://scripts/state/run_state.gd")
const NOTICE_SECONDS := 2.0
const TEST_DAMAGE := 30.0
const TEST_FEAR := 40.0

@export var run_state: RunState

@onready var meters: Label = $Panel/Meters
@onready var inventory: Label = $Panel/Inventory
@onready var notice: Label = $Panel/Notice
@onready var notice_timer: Timer = $NoticeTimer


func _ready() -> void:
	run_state.run_started.connect(_on_run_started)
	run_state.meter_changed.connect(_on_meter_changed)
	run_state.inventory_changed.connect(_on_inventory_changed)
	run_state.karma_notice.connect(_on_karma_notice)
	run_state.taaviz_triggered.connect(_show_notice.bind("Taaviz absorbed the hit"))
	run_state.stun_requested.connect(_on_stun_requested)
	notice_timer.timeout.connect(notice.set_text.bind(""))
	_on_run_started()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_1: _grant_supplies()
		KEY_2:
			run_state.apply_damage(TEST_DAMAGE)
			run_state.change_meter(&"fear", TEST_FEAR)
		KEY_3:
			var health_limits := run_state.meter_bounds(&"health")
			run_state.apply_damage(health_limits.y - health_limits.x, true)
		KEY_4: run_state.drink_water()
		KEY_5: run_state.apply_vibhuti()
		KEY_6: run_state.throw_vibhuti()
		KEY_7: run_state.record_decision(RunState.Decision.GOOD)
		KEY_8: run_state.record_decision(RunState.Decision.IGNORE)
		KEY_9: run_state.record_decision(RunState.Decision.ABUSE)
		KEY_0: run_state.record_decision(RunState.Decision.PUNCH)
		KEY_R: run_state.start_new_run()
		_: return
	get_viewport().set_input_as_handled()


func _grant_supplies() -> void:
	run_state.grant_item(RunState.TAAVIZ, 1, &"test_tapri_taaviz")
	run_state.grant_item(RunState.TAAVIZ, 1, &"test_temple_taaviz")
	run_state.grant_item(RunState.WATER, 4, &"test_water")
	run_state.grant_item(RunState.VIBHUTI, 3, &"test_vibhuti")
	run_state.grant_item(RunState.STICKER, 1, &"test_sticker")


func _on_run_started() -> void:
	notice_timer.stop()
	notice.text = ""
	_refresh_meters()
	_refresh_inventory()


func _on_meter_changed(_meter: StringName, _value: float) -> void:
	_refresh_meters()


func _on_inventory_changed(_item: StringName, _quantity: int) -> void:
	_refresh_inventory()


func _refresh_meters() -> void:
	var fields: PackedStringArray = []
	for meter in RunState.METERS:
		fields.append("%s %.0f/%.0f" % [
			String(meter).capitalize(), run_state.meter_value(meter), run_state.meter_bounds(meter).y])
	meters.text = "  |  ".join(fields)


func _refresh_inventory() -> void:
	var fields: PackedStringArray = []
	for item in run_state.item_ids():
		fields.append("%s %d" % [run_state.item_label(item), run_state.quantity(item)])
	inventory.text = "  |  ".join(fields)


func _on_karma_notice(improved: bool) -> void:
	_show_notice("Karma improved" if improved else "Karma worsened")


func _on_stun_requested(duration_seconds: float) -> void:
	_show_notice("Stun requested (%.1f s)" % duration_seconds)


func _show_notice(message: String) -> void:
	notice.text = message
	notice_timer.start(NOTICE_SECONDS)
