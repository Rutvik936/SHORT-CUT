extends Node

const RunBalance := preload("res://scripts/state/run_balance.gd")
const ItemDefinition := preload("res://scripts/state/run_item_definition.gd")

signal run_started
signal meter_changed(meter: StringName, value: float)
signal inventory_changed(item: StringName, quantity: int)
signal item_used(item: StringName)
signal karma_notice(improved: bool)
signal taaviz_triggered
signal stun_requested(duration_seconds: float)
signal dialogue_requested(subtitle: String)

enum Decision { GOOD, IGNORE, ABUSE, PUNCH }

const METERS: Array[StringName] = [&"health", &"fear", &"stamina", &"bladder"]
const TAAVIZ := &"taaviz"
const WATER := &"water"
const VIBHUTI := &"vibhuti"
const STICKER := &"bhagwan_sticker"
const TAAVIZ_CAPACITY := 2

@export var balance: RunBalance = RunBalance.new()

var _meters: Dictionary[StringName, float] = {}
var _bounds: Dictionary[StringName, Vector2] = {}
var _items: Dictionary[StringName, ItemDefinition] = {}
var _inventory: Dictionary[StringName, int] = {}
var _claimed_sources: Dictionary[StringName, bool] = {}
var _played_dialogue: Dictionary[StringName, bool] = {}
var _karma := 0
var _damage_immunity_remaining := 0.0
var _activating_taaviz := false
var _sprint_exhausted := false
var _stamina_delay_remaining := 0.0


func _ready() -> void:
	start_new_run()


func _physics_process(delta: float) -> void:
	advance_damage_immunity(delta)


func advance_damage_immunity(delta: float) -> void:
	_damage_immunity_remaining = maxf(0.0, _damage_immunity_remaining - _positive(delta))
	if is_zero_approx(_damage_immunity_remaining):
		_damage_immunity_remaining = 0.0


func start_new_run() -> void:
	for meter in METERS:
		var settings: Vector3 = balance.get(meter)
		if not settings.is_finite():
			settings = Vector3.ZERO
		var lower := minf(settings.x, settings.y)
		var upper := maxf(settings.x, settings.y)
		_bounds[meter] = Vector2(lower, upper)
		_meters[meter] = clampf(settings.z, lower, upper)

	_items.clear()
	_inventory.clear()
	for item in balance.items:
		if item != null and item.id != &"" and item.capacity > 0 and not _items.has(item.id):
			_items[item.id] = item
			_inventory[item.id] = 0
	_claimed_sources.clear()
	_played_dialogue.clear()
	_karma = 0
	_damage_immunity_remaining = 0.0
	_activating_taaviz = false
	_sprint_exhausted = false
	_stamina_delay_remaining = 0.0
	run_started.emit()


func meter_value(meter: StringName) -> float:
	return _meters.get(meter, 0.0)


func meter_bounds(meter: StringName) -> Vector2:
	return _bounds.get(meter, Vector2.ZERO)


func change_meter(meter: StringName, amount: float) -> void:
	if not _meters.has(meter) or not is_finite(amount):
		return
	var limits := _bounds[meter]
	var value := clampf(_meters[meter] + amount, limits.x, limits.y)
	if value != _meters[meter]:
		if meter == &"stamina" and amount < 0.0:
			_stamina_delay_remaining = _positive(balance.stamina_recovery_delay)
		_meters[meter] = value
		meter_changed.emit(meter, value)


func update_sprint(requested: bool, moving: bool, delta: float, drain_override := -1.0) -> bool:
	if not is_finite(delta) or delta < 0.0:
		return false
	if not requested:
		_sprint_exhausted = false
	var minimum := meter_bounds(&"stamina").x
	var sprinting := requested and moving and not _sprint_exhausted and meter_value(&"stamina") > minimum
	if sprinting:
		var drain := drain_override if drain_override >= 0.0 else balance.sprint_drain_per_second
		change_meter(&"stamina", -_positive(drain) * delta)
		_sprint_exhausted = meter_value(&"stamina") <= minimum
	else:
		if requested and moving and meter_value(&"stamina") <= minimum:
			_sprint_exhausted = true
		recover_stamina(delta)
	return sprinting


func recover_stamina(delta: float, allow_recovery: bool = true) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var recovery_time := maxf(0.0, delta - _stamina_delay_remaining)
	_stamina_delay_remaining = maxf(0.0, _stamina_delay_remaining - delta)
	if allow_recovery and recovery_time > 0.0:
		change_meter(&"stamina", _positive(balance.stamina_recovery_per_second) * recovery_time)


func record_decision(decision: Decision) -> void:
	var change := 0
	var abuse_penalty := clampi(balance.karma_abuse_penalty, 1, 98)
	match decision:
		Decision.GOOD: change = clampi(balance.karma_good_points, 1, 99)
		Decision.ABUSE: change = -abuse_penalty
		Decision.PUNCH: change = -clampi(balance.karma_punch_penalty, abuse_penalty + 1, 99)
	if change != 0:
		_karma += change
		karma_notice.emit(change > 0)


func item_ids() -> Array[StringName]:
	return _items.keys()


func item_label(item: StringName) -> String:
	return _items[item].display_name if _items.has(item) else String(item)


func quantity(item: StringName) -> int:
	return _inventory.get(item, 0)


func item_capacity(item: StringName) -> int:
	if not _items.has(item):
		return 0
	var capacity := _items[item].capacity
	return mini(capacity, TAAVIZ_CAPACITY) if item == TAAVIZ else capacity


## A stable source ID can grant its reward once per run.
func grant_item(item: StringName, count: int, source: StringName) -> bool:
	if count <= 0 or source == &"" or _claimed_sources.has(source) or not _items.has(item):
		return false
	if count > item_capacity(item) - quantity(item):
		return false
	_claimed_sources[source] = true
	_inventory[item] += count
	inventory_changed.emit(item, _inventory[item])
	return true


func consume_item(item: StringName, count: int = 1) -> bool:
	if count <= 0 or count > quantity(item):
		return false
	_inventory[item] -= count
	inventory_changed.emit(item, _inventory[item])
	item_used.emit(item)
	return true


## Returns true when a taaviz absorbs the hit. Callers assign eligibility.
func apply_damage(amount: float, eligible_supernatural: bool = false) -> bool:
	if not is_finite(amount) or amount <= 0.0 or _activating_taaviz or _damage_immunity_remaining > 0.0:
		return false
	var health := meter_value(&"health")
	var minimum := meter_bounds(&"health").x
	if eligible_supernatural and health > minimum and amount >= health - minimum and quantity(TAAVIZ) > 0:
		_activating_taaviz = true
		_damage_immunity_remaining = _positive(balance.taaviz_immunity_seconds)
		consume_item(TAAVIZ)
		change_meter(&"health", balance.taaviz_recovery_health - health)
		taaviz_triggered.emit()
		_activating_taaviz = false
		return true
	change_meter(&"health", -amount)
	return false


func grant_damage_grace(seconds: float) -> void:
	_damage_immunity_remaining = maxf(_damage_immunity_remaining, _positive(seconds))


func drink_water() -> bool:
	if not consume_item(WATER):
		return false
	change_meter(&"health", _positive(balance.water_health))
	change_meter(&"fear", -_positive(balance.water_fear_reduction))
	change_meter(&"bladder", _positive(balance.water_bladder))
	return true


func apply_vibhuti() -> bool:
	if not consume_item(VIBHUTI):
		return false
	change_meter(&"fear", -_positive(balance.vibhuti_fear_reduction))
	return true


func throw_vibhuti() -> bool:
	var duration := _positive(balance.vibhuti_stun_seconds)
	if duration <= 0.0 or not consume_item(VIBHUTI):
		return false
	stun_requested.emit(duration)
	return true


## Callers decide when dialogue is safe. Each ID plays once per run.
func request_dialogue_once(event_id: StringName, subtitle: String) -> void:
	if _played_dialogue.has(event_id):
		return
	_played_dialogue[event_id] = true
	dialogue_requested.emit(subtitle)


## Detached, in-memory values from the current run.
func snapshot() -> Dictionary:
	return {
		"meters": _meters.duplicate(),
		"inventory": _inventory.duplicate(),
		"claimed_sources": _claimed_sources.duplicate(),
		"played_dialogue": _played_dialogue.duplicate(),
		"karma": _karma,
		"damage_immunity_remaining": _damage_immunity_remaining,
		"sprint_exhausted": _sprint_exhausted,
		"stamina_delay_remaining": _stamina_delay_remaining,
	}


## Only restore snapshots issued by this run with the same balance settings.
func restore_snapshot(saved: Dictionary) -> void:
	_meters = saved.meters.duplicate()
	_inventory = saved.inventory.duplicate()
	_claimed_sources = saved.claimed_sources.duplicate()
	_played_dialogue = saved.played_dialogue.duplicate()
	_karma = saved.karma
	_damage_immunity_remaining = saved.damage_immunity_remaining
	_sprint_exhausted = saved.sprint_exhausted
	_stamina_delay_remaining = saved.stamina_delay_remaining
	for meter in METERS:
		meter_changed.emit(meter, meter_value(meter))
	for item in item_ids():
		inventory_changed.emit(item, quantity(item))


func recover_at_checkpoint() -> void:
	change_meter(&"health", maxf(0.0, balance.checkpoint_health_floor - meter_value(&"health")))
	change_meter(&"stamina", meter_bounds(&"stamina").y - meter_value(&"stamina"))


func _positive(value: float) -> float:
	return maxf(value, 0.0) if is_finite(value) else 0.0
