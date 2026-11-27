extends RefCounted

const RunState := preload("res://scripts/state/run_state.gd")

const CP1 := &"jungle_first_fuel_exhaustion"
const CP2 := &"jungle_before_canister_pickup"
const CP3 := &"jungle_successful_ignition"
const CP4 := &"jungle_beyond_fallen_tree"
const CP5 := &"safe_jungle_entry"
const CP6 := &"temple_approach"
const IDS := [CP1, CP2, CP3, CP4, CP5, CP6]

var _run: RunState
var _participants: Dictionary[StringName, Array] = {}
var _checkpoints: Dictionary[StringName, Dictionary] = {}
var _entry: Dictionary = {}
var _busy := false


func _init(run: RunState) -> void:
	_run = run
	run.run_started.connect(_clear)


func _clear() -> void:
	_checkpoints.clear()
	_entry.clear()


## Register paired callbacks before activation. Capture returns a dictionary of values,
## with no live nodes or resources. Restore updates the existing entity in place.
func register_participant(id: StringName, capture: Callable, restore: Callable) -> bool:
	if id == &"" or _participants.has(id) or not _checkpoints.is_empty() or not _entry.is_empty() or _busy:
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
	var world := _capture_world()
	if id != CP5 and id != CP6:
		_run.recover_at_checkpoint()
	_checkpoints[id] = {"run": _run.snapshot(), "world": world}
	_busy = false
	return true


func retry(id: StringName) -> bool:
	var restored := _restore(_checkpoints.get(id, {}))
	if restored and id == CP5:
		_checkpoints.erase(CP6)
	return restored


func has_checkpoint(id: StringName) -> bool:
	return _checkpoints.has(id)


func capture_entry() -> bool:
	if _busy or not _entry.is_empty() or not _checkpoints.is_empty() or not _callbacks_valid():
		return false
	_busy = true
	_entry = {"run": _run.snapshot(), "world": _capture_world()}
	_busy = false
	return true


func retry_entry() -> bool:
	return _restore(_entry)


func _capture_world() -> Dictionary:
	var world := {}
	for participant in _participants:
		var values: Dictionary = _participants[participant][0].call()
		world[participant] = values.duplicate(true)
	return world


func _restore(saved: Dictionary) -> bool:
	if _busy or saved.is_empty() or not _callbacks_valid():
		return false
	_busy = true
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
