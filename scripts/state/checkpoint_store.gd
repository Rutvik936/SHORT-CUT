extends RefCounted

const RunState := preload("res://scripts/state/run_state.gd")

const CP1 := &"jungle_first_fuel_exhaustion"
const CP2 := &"jungle_before_canister_pickup"
const CP3 := &"jungle_successful_ignition"
const CP4 := &"jungle_beyond_fallen_tree"
const CP5 := &"safe_jungle_entry"
const CP6 := &"temple_approach"
const CP7 := &"haveli_arrival"
const CP8 := &"haveli_investigation_complete"
const CP9 := &"haveli_confrontation_complete"
const CP10 := &"haveli_chalisa_phase_2"
const CP11 := &"haveli_chalisa_phase_3"
const CP12 := &"haveli_final_confrontation"
const CP13 := &"perfect_permanent_defeat"
const CP14 := &"perfect_liberation_complete"
const CP15 := &"perfect_ignition_complete"
const CP16 := &"perfect_pandit_farewell"
const CP17 := &"perfect_seller_farewell"
const CP18 := &"perfect_final_ride"
const PERFECT_IDS := [CP13, CP14, CP15, CP16, CP17, CP18]
const IDS := [CP1, CP2, CP3, CP4, CP5, CP6, CP7, CP8, CP9, CP10, CP11, CP12] + PERFECT_IDS

signal restoring(id: StringName)

var _run: RunState
var _participants: Dictionary[StringName, Array] = {}
var _checkpoints: Dictionary[StringName, Dictionary] = {}
var _entry: Dictionary = {}
var _busy := false
var _cp12_retry_locked := false


func _init(run: RunState) -> void:
	_run = run
	run.run_started.connect(_clear)


func _clear() -> void:
	_checkpoints.clear()
	_entry.clear()
	_cp12_retry_locked = false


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
	if id in [CP1, CP2, CP3, CP4]:
		_run.recover_at_checkpoint()
	_checkpoints[id] = {"run": _run.snapshot(), "world": world}
	_busy = false
	return true


## Refresh CP6 at stable sanctuary boundaries without reactivating the approach.
func save_sanctuary() -> bool:
	if _busy or not has_checkpoint(CP6) or has_checkpoint(CP7) or not _callbacks_valid():
		return false
	_busy = true
	var world := _capture_world()
	_checkpoints[CP6] = {"run": _run.snapshot(), "world": world}
	_busy = false
	return true


func retry(id: StringName) -> bool:
	if id == CP12 and _cp12_retry_locked:
		return false
	var restored := _restore(_checkpoints.get(id, {}), id)
	if not restored:
		return false
	var index := PERFECT_IDS.find(id)
	for later in PERFECT_IDS.slice(index + 1):
		_checkpoints.erase(later)
	if index >= 0:
		return true
	if restored and id != CP12:
		_checkpoints.erase(CP12)
		_cp12_retry_locked = false
	if restored and id == CP5:
		_checkpoints.erase(CP6)
	if restored and id in [CP5, CP6]:
		_checkpoints.erase(CP7)
	if restored and id not in [CP8, CP9, CP10, CP11, CP12]:
		_checkpoints.erase(CP8)
	if restored and id not in [CP9, CP10, CP11, CP12]:
		_checkpoints.erase(CP9)
	if restored and id not in [CP11, CP12]:
		_checkpoints.erase(CP11)
		if id != CP10:
			_checkpoints.erase(CP10)
	return restored


func has_checkpoint(id: StringName) -> bool:
	return _checkpoints.has(id)


## Mirrors the latest-run retry policy, including the irreversible final lock.
func can_retry_latest() -> bool:
	if _busy or not _callbacks_valid():
		return false
	if _cp12_retry_locked and latest_perfect() == &"":
		return false
	return not _checkpoints.is_empty() or not _entry.is_empty()


func latest_perfect() -> StringName:
	for index in range(PERFECT_IDS.size() - 1, -1, -1):
		if has_checkpoint(PERFECT_IDS[index]):
			return PERFECT_IDS[index]
	return &""


func lock_final_retry() -> void:
	if has_checkpoint(CP12):
		_cp12_retry_locked = true


func capture_entry() -> bool:
	if _busy or not _entry.is_empty() or not _checkpoints.is_empty() or not _callbacks_valid():
		return false
	_busy = true
	_entry = {"run": _run.snapshot(), "world": _capture_world()}
	_busy = false
	return true


func retry_entry() -> bool:
	var restored := _restore(_entry, &"")
	if restored:
		_checkpoints.erase(CP12)
		_cp12_retry_locked = false
		for id in PERFECT_IDS:
			_checkpoints.erase(id)
	return restored


func _capture_world() -> Dictionary:
	var world := {}
	for participant in _participants:
		var values: Dictionary = _participants[participant][0].call()
		world[participant] = values.duplicate(true)
	return world


func _restore(saved: Dictionary, id: StringName) -> bool:
	if _busy or saved.is_empty() or not _callbacks_valid():
		return false
	_busy = true
	restoring.emit(id)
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
