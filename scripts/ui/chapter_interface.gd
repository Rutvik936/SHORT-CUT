extends CanvasLayer

const Hud := preload("res://scripts/ui/cinematic_hud.gd")
const Inventory := preload("res://scripts/ui/inventory_overlay.gd")
const Settings := preload("res://scripts/ui/interface_settings.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const Player := preload("res://scripts/player/first_person_controller.gd")
const State := preload("res://scripts/state/run_state.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")
const Bhakshi := preload("res://scripts/chapters/bhakshi_encounter.gd")
const Escape := preload("res://scripts/chapters/jungle_escape.gd")
const FinalPursuit := preload("res://scripts/chapters/jungle_final_pursuit.gd")
const Hunt := preload("res://scripts/chapters/silent_hunt.gd")
const Boss := preload("res://scripts/chapters/haveli_boss.gd")
const Final := preload("res://scripts/chapters/haveli_final_confrontation.gd")

@onready var _settings: Settings = get_node("/root/InterfaceSettings")
@onready var _player: Player = $"../Player"
@onready var _bike: Motorcycle = $"../Motorcycle"
@onready var _state: State = $"../RunState"
@onready var _reticle: ColorRect = $"../Player/Interaction/HUD/Crosshair"
@onready var _haveli: Node = $"../TempleHaveli"
@onready var _confrontation: Bhakshi = $"../BhakshiEncounter"
@onready var _escape: Escape = $"../JungleEscape"
@onready var _pursuit = $"../JunglePursuit"
@onready var _final_pursuit: FinalPursuit = $"../JungleFinalPursuit"
@onready var _hunt: Hunt = $"../SilentHunt"
@onready var _choices: Label = $"../HUD/Choices"
@onready var _temple_choices: Control = $"../SacredSanctuary/ConversationHUD/Choices"

var _hud: Hud
var _inventory: Inventory
var _original_far: float
var _prayer: Control
var _refresh_after_retry := false
var _owns_pause := false
var _encounters := 0


func _ready() -> void:
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	_hud = Hud.new()
	_hud.name = "CinematicHUD"
	_player.interaction.get_node("HUD/RideHUD").use_chapter_meter(_hud)
	add_child(_hud)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var inventory_canvas := CanvasLayer.new()
	inventory_canvas.layer = 40
	add_child(inventory_canvas)
	_inventory = Inventory.new()
	_inventory.name = "Inventory"
	inventory_canvas.add_child(_inventory)
	_inventory.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_inventory.hide()
	_original_far = _player.camera.far
	$"../ShortcutTapri/HUD/Gameplay".modulate.a = 0.0
	$"../HUD/Karma".hide()
	_state.meter_changed.connect(_meter_changed)
	_state.inventory_changed.connect(_inventory_changed)
	_state.run_started.connect(_refresh)
	$"../JungleEntry".checkpoint_prepared.connect(_watch_checkpoint)
	var pause := preload("res://scripts/ui/pause_menu.gd").new()
	pause.name = "PauseMenu"
	add_child(pause)
	pause.gameplay_hud = [$"../HUD", _hud, _reticle]
	pause.encounter_mic = _encounter_microphone
	var jungle := $"../JungleEntry"
	pause.setup(null, _can_pause, jungle.retry_jungle,
		func() -> bool: return jungle.checkpoint != null and jungle.checkpoint.can_retry_latest(),
		_pause_objective)
	_settings.changed.connect(_apply_settings)
	_apply_settings()
	_refresh()


func _encounter_microphone() -> Control:
	var exploration: Node = _haveli.exploration
	if is_instance_valid(exploration) and is_instance_valid(exploration.boss):
		var boss: Boss = exploration.boss
		if boss.stage not in [Boss.Stage.DORMANT, Boss.Stage.DEFEAT] and (
				boss.stage != Boss.Stage.HANDOFF or boss.final_mic_settings):
			return boss.hud.get_node("Microphone/Rows")
	return null


func _can_pause() -> bool:
	var director = $"../SacredSanctuary".director
	return not _microphone_panel_open() and director.stage != director.Stage.SURVIVED


func _pause_objective() -> String:
	var sanctuary := $"../SacredSanctuary"
	if sanctuary.active:
		var director = sanctuary.director
		if director.stage in [director.Stage.INVESTIGATE, director.Stage.AT_GATE]:
			return "Investigate the voice at the gate."
		return director.objective.text
	var text: String = $"../HUD/Objective".text
	return text if not "prototype" in text else ""


func _apply_settings() -> void:
	_hud.mode = int(_settings.values.hud)
	_player.mouse_sensitivity = float(_settings.values.mouse)
	var far_override := float(_settings.values.distance)
	_player.camera.far = far_override if far_override > 0.0 else _original_far
	_style_prayer_visibility()
	_hud.queue_redraw()


func _style_prayer_visibility() -> void:
	if is_instance_valid(_prayer):
		for part in ["Symbol", "Verse", "Overall"]:
			_prayer.get_node("Rows/" + part).visible = _hud.mode != Settings.Hud.COMPLETELY_HIDDEN


func _refresh() -> void:
	var values: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var quantities := Vector3i.ZERO
	for index in Hud.METERS.size():
		values[index] = _meter_fraction(Hud.METERS[index], _state.meter_value(Hud.METERS[index]))
	for index in Hud.ITEMS.size():
		quantities[index] = _state.quantity(Hud.ITEMS[index])
	_hud.sync_state(values, quantities)


func _watch_checkpoint(store: Checkpoints) -> void:
	store.restoring.connect(_on_restore)


func _on_restore(_id: StringName) -> void:
	_refresh_after_retry = true
	_encounters = 0


func _meter_fraction(meter: StringName, value: float) -> float:
	var bounds := _state.meter_bounds(meter)
	return clampf(inverse_lerp(bounds.x, bounds.y, value), 0.0, 1.0) if bounds.x < bounds.y else 0.0


func _meter_changed(meter: StringName, value: float) -> void:
	var index := Hud.METERS.find(meter)
	if index >= 0 and not _refresh_after_retry:
		_hud.update_meter(index, _meter_fraction(meter, value))


func _inventory_changed(item: StringName, count: int) -> void:
	var index := Hud.ITEMS.find(item)
	if index >= 0 and not _refresh_after_retry:
		_hud.update_item(index, count)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _refresh_after_retry:
		_refresh()
		_refresh_after_retry = false
	var exploration: Node = _haveli.exploration
	if not is_instance_valid(_prayer) and is_instance_valid(exploration) and is_instance_valid(exploration.boss):
		_prayer = exploration.boss.hud.get_node("Prayer")
		_style_prayer_visibility()
	_update_encounters(exploration)
	var in_play := _gameplay_visible()
	if _hud.visible != in_play:
		_hud.visible = in_play
	if _reticle.visible != in_play:
		_reticle.visible = in_play
	if not in_play:
		return
	_hud.advance(delta)
	if _hud.mode == Settings.Hud.COMPLETELY_HIDDEN:
		return
	var on_bike: bool = _player.interaction.vehicle == _bike and _bike.mode == Motorcycle.Mode.RIDING
	var fraction := clampf(_bike.fuel / _bike.fuel_capacity, 0.0, 1.0) if on_bike else -1.0
	if not is_equal_approx(fraction, _hud.petrol):
		_hud.petrol = fraction
		_hud.queue_redraw()


func _update_encounters(exploration: Node) -> void:
	var active := 0
	if _confrontation.stage in [Bhakshi.Stage.INTRO, Bhakshi.Stage.CHASE, Bhakshi.Stage.KNOCKDOWN,
			Bhakshi.Stage.CONFRONTATION]:
		active |= 1
	if _escape.phase == Escape.Phase.COUNTING:
		active |= 2
	if _pursuit.active and not _pursuit.complete:
		active |= 4
	if _final_pursuit.phase > FinalPursuit.Phase.WAITING and _final_pursuit.phase < FinalPursuit.Phase.COMPLETE:
		active |= 8
	if _hunt.reveal == Hunt.Reveal.HUNT and not _hunt.hunt_finished:
		active |= 16
	if _hunt.final_pursuit:
		active |= 32
	if is_instance_valid(exploration):
		if exploration.investigation.attacks.playing():
			active |= 64
		var boss: Boss = exploration.boss
		var final: Final = exploration.final_confrontation
		var boss_in_play := (boss.stage not in [Boss.Stage.DORMANT, Boss.Stage.DEFEAT, Boss.Stage.HANDOFF]
			and not boss.outside)
		if boss_in_play and boss.opening_done and _settings.microphone_requested and _gameplay_visible():
			_settings.microphone_requested = false
			boss.hud.get_node("Microphone/Rows/Enable").button_pressed = true
		if (boss_in_play
				or final.stage in [Final.Stage.MOBILE_PRAYER, Final.Stage.AWAIT_GRAB,
					Final.Stage.GRIP_PRAYER, Final.Stage.CLOSING_DOHA]):
			active |= 128
	var entered := active & ~_encounters
	if entered != 0:
		_hud.reveal_item(0)
	if entered & 128:
		_hud.reveal_item(1)
	_encounters = active


func _gameplay_visible() -> bool:
	return _player.camera.current and _player.is_physics_processing()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.physical_keycode != KEY_TAB:
		return
	if _owns_pause:
		_close_inventory()
	elif (not get_tree().paused and _gameplay_visible() and _player.is_processing_unhandled_input()
			and _choices.text.is_empty() and not _temple_choices.visible
			and not _microphone_panel_open()):
		_inventory.show_inventory(_state)
		_hud.hide()
		_reticle.hide()
		_owns_pause = true
		get_tree().paused = true
	else:
		return
	get_viewport().set_input_as_handled()


func _microphone_panel_open() -> bool:
	return is_instance_valid(_prayer) and _prayer.get_node("../Microphone").visible


func _close_inventory() -> void:
	if _owns_pause:
		_owns_pause = false
		if is_instance_valid(_inventory):
			_inventory.hide()
		get_tree().paused = false


func _exit_tree() -> void:
	_close_inventory()
