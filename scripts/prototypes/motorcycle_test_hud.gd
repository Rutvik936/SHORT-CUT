extends CanvasLayer

const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const RunState := preload("res://scripts/state/run_state.gd")

@export var bike: Motorcycle
@export var run_state: RunState
@export_range(0.1, 1000.0, 0.1) var test_refuel_amount := 10.0
@onready var readout: Label = $Readout


func _ready() -> void:
	bike.allow_pull_humor = true
	run_state.dialogue_requested.connect($OptionalSubtitle.show_line)
	run_state.run_started.connect($OptionalSubtitle.clear)


func _process(_delta: float) -> void:
	readout.text = ("Fuel %.1f / %.1f   |   Speed %.1f m/s   |   Engine %s   |   Stamina %.0f   |   Sticker %s\n"
		+ "TEST: 1 Empty tank   ·   2 Refuel   ·   3 Grant sticker   ·   4 Deplete stamina") % [
		bike.fuel, bike.fuel_capacity, bike.speed(), "ON" if bike.engine_running else "OFF",
		run_state.meter_value(&"stamina"), "YES" if bike.blocks_interference(bike.DIRECT_SUPERNATURAL) else "NO"]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_1: bike.drain_fuel(bike.fuel)
		KEY_2: bike.refuel(test_refuel_amount)
		KEY_3: run_state.grant_item(RunState.STICKER, 1, &"motorcycle_test_sticker")
		KEY_4: run_state.change_meter(&"stamina",
			run_state.meter_bounds(&"stamina").x - run_state.meter_value(&"stamina"))
		_: return
	get_viewport().set_input_as_handled()
