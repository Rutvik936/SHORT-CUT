extends RefCounted

const RunState := preload("res://scripts/state/run_state.gd")

const CP1 := &"jungle_first_fuel_exhaustion"
const CP2 := &"jungle_before_canister_pickup"
const CP3 := &"jungle_successful_ignition"
const CP4 := &"jungle_beyond_fallen_tree"
const IDS := [CP1, CP2, CP3, CP4]

var _run: RunState
var _participants: Dictionary[StringName, Array] = {}
var _checkpoints: Dictionary[StringName, Dictionary] = {}
var _busy := false


func _init(run: RunState) -> void:
	_run = run
	run.run_started.connect(_clear)


func _clear() -> void:
	_checkpoints.clear()


## Register paired callbacks before activation. Capture returns a dictionary of values,
## with no live nodes or resources. Restore updates the existing entity in place.
func register_participant(id: StringName, capture: Callable, restore: Callable) -> bool:
	if id == &"" or _participants.has(id) or not _checkpoints.is_empty() or _busy:
		return false
	if not capture.is_valid() or not restore.is_valid():
		return false
	_participants[id] = [capture, restore]
	return true


func activate(id: StringName) -> bool:
	if _busy or id not in IDS or _checkpoints.has(id):
		return false
	if _run.meter_value(&"health") <= _run.meter_bounds(&"health").x or not _callbacks_valid():
		return false
	_busy = true
	var world := {}
	for participant in _participants:
		var values: Dictionary = _participants[participant][0].call()
		world[participant] = values.duplicate(true)
	_run.recover_at_checkpoint()
	_checkpoints[id] = {"run": _run.snapshot(), "world": world}
	_busy = false
	return true


func retry(id: StringName) -> bool:
	if _busy or not _checkpoints.has(id) or not _callbacks_valid():
		return false
	_busy = true
	var saved := _checkpoints[id]
	_run.restore_snapshot(saved.run)
	for participant in _participants:
		_participants[participant][1].call(saved.world[participant].duplicate(true))
	_busy = false
	return true


func _callbacks_valid() -> bool:
	for pair in _participants.values():
		if not pair[0].is_valid() or not pair[1].is_valid():
			return false
	return true
