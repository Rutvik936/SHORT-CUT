extends Node

const Haveli := preload("res://scripts/chapters/temple_haveli.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")
const Presentation := preload("res://scripts/chapters/lost_ending_presentation.gd")
const EndingUI := preload("res://scenes/ui/lost_ending_ui.tscn")
const MENU := "res://scenes/ui/main_menu.tscn"
const RETRY_IDS := [Checkpoints.CP12, Checkpoints.CP11, Checkpoints.CP10, Checkpoints.CP9]

enum Phase { IDLE, PLAYING, CARD }

@onready var haveli: Haveli = $"../TempleHaveli"

var phase := Phase.IDLE
var viewed := false
var presentation: Presentation
var layers: CanvasLayer
var _lease: Dictionary = {}
var _transitioning := false


func _ready() -> void:
	haveli.fatal_defeat.connect(_begin)
	haveli.safe.jungle.checkpoint_prepared.connect(_register)
	set_process(false)


func _register(checkpoint: Checkpoints) -> void:
	checkpoint.restoring.connect(_before_restore)


func _begin() -> void:
	if phase != Phase.IDLE:
		return
	phase = Phase.PLAYING
	_take_control()
	layers = EndingUI.instantiate()
	add_child(layers)
	presentation = Presentation.new()
	presentation.name = "LostPresentation"
	add_child(presentation)
	presentation.completed.connect(_show_card)
	presentation.begin(haveli, layers, viewed)


func _take_control() -> void:
	var safe = haveli.safe
	var hands: Node = safe.interaction
	var player: CharacterBody3D = haveli.player
	var jungle: Node = safe.jungle
	var exploration: Node = haveli.exploration
	var physics_nodes: Array[Node] = [player, hands, safe.state, safe.bike, exploration]
	var hidden: Array[CanvasItem] = [jungle.opening.objective, jungle.tapri.gameplay_hud,
		jungle.tapri.get_node("HUD/Signal")]
	var interaction_hud: CanvasLayer = hands.get_node("HUD")
	_lease = {"nodes": physics_nodes,
		"physics": physics_nodes.map(func(item): return item.is_physics_processing()),
		"hidden": hidden, "visible": hidden.map(func(item): return item.visible),
		"hud": interaction_hud, "hud_visible": interaction_hud.visible, "mouse": Input.mouse_mode,
		"player_input": player.is_processing_unhandled_input(),
		"jungle_input": jungle.is_processing_unhandled_key_input(),
		"haveli_input": exploration.is_processing_unhandled_key_input(),
		"ambience": safe.jungle.ambience.stream_paused}
	for item in physics_nodes:
		item.set_physics_process(false)
	for item in hidden:
		item.hide()
	interaction_hud.hide()
	player.velocity = Vector3.ZERO
	player.set_process_unhandled_input(false)
	jungle.set_process_unhandled_key_input(false)
	exploration.set_process_unhandled_key_input(false)
	safe.jungle.ambience.stream_paused = true
	safe.pending_lines.clear()
	safe.subtitle.clear()
	safe.interaction._pending_actions.clear()
	Input.flush_buffered_events()


func _show_card(full: bool) -> void:
	if phase != Phase.PLAYING:
		return
	phase = Phase.CARD
	if full:
		viewed = true
	_clear_presentation()
	layers.get_node("Curtain").color = Color.BLACK
	layers.get_node("Card").show()
	var retry: Button = _retry_button()
	var menu: Button = _menu_button()
	retry.pressed.connect(_retry)
	menu.pressed.connect(_request_menu)
	Input.flush_buffered_events()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_process(true)


func _process(_delta: float) -> void:
	if Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_SPACE) \
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	set_process(false)
	_set_buttons_enabled(true)


func _retry_button() -> Button:
	return layers.get_node("Card/Rows/Retry")


func _menu_button() -> Button:
	return layers.get_node("Card/Rows/MainMenu")


func _set_buttons_enabled(enabled: bool) -> void:
	for button in [_retry_button(), _menu_button()]:
		button.disabled = not enabled
		button.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	if enabled:
		_retry_button().grab_focus()


func latest_retry() -> StringName:
	var checkpoint: Checkpoints = haveli.safe.jungle.checkpoint
	if checkpoint == null:
		return &""
	for id in RETRY_IDS:
		if checkpoint.has_checkpoint(id) and (id != Checkpoints.CP12 or not checkpoint._cp12_retry_locked):
			return id
	return &""


func _retry() -> void:
	if phase != Phase.CARD or _transitioning or _retry_button().disabled:
		return
	_transitioning = true
	var id := latest_retry()
	if id == &"" or not haveli.safe.jungle.checkpoint.retry(id):
		push_error("LOST: the latest eligible Haveli checkpoint could not be restored.")
		_transitioning = false


func _before_restore(_id: StringName) -> void:
	if phase == Phase.IDLE:
		return
	_clear_presentation()
	layers.hide()
	layers.queue_free()
	layers = null
	set_process(false)
	_release_control()
	phase = Phase.IDLE
	_transitioning = false


func _release_control() -> void:
	var safe = haveli.safe
	for i in _lease.nodes.size():
		_lease.nodes[i].set_physics_process(_lease.physics[i])
	for i in _lease.hidden.size():
		_lease.hidden[i].visible = _lease.visible[i]
	_lease.hud.visible = _lease.hud_visible
	haveli.player.set_process_unhandled_input(_lease.player_input)
	safe.jungle.set_process_unhandled_key_input(_lease.jungle_input)
	haveli.exploration.set_process_unhandled_key_input(_lease.haveli_input)
	safe.jungle.ambience.stream_paused = _lease.ambience
	safe.interaction._pending_actions.clear()
	Input.mouse_mode = _lease.mouse
	Input.flush_buffered_events()
	_lease.clear()


func _request_menu() -> void:
	if phase != Phase.CARD or _transitioning or _menu_button().disabled:
		return
	_transitioning = true
	_set_buttons_enabled(false)
	_open_menu.call_deferred()


func _open_menu() -> void:
	# The old chapter stays terminal until SceneTree removes it.
	var result := get_tree().change_scene_to_file(MENU)
	if result != OK:
		push_error("LOST: loading the main menu failed (%s)." % error_string(result))
		_transitioning = false
		set_process(true)


func _clear_presentation() -> void:
	if is_instance_valid(presentation):
		presentation.stop()
		presentation.queue_free()
		presentation = null


func _exit_tree() -> void:
	if is_instance_valid(presentation):
		presentation.stop()
	_lease.clear()
