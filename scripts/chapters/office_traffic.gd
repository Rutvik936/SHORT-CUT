extends Node3D

const RunState := preload("res://scripts/state/run_state.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

signal shortcut_reached(payload: Dictionary)

enum Stage { OFFICE, CALL, PARKING, ROAD, RESPONSE, CHOICE, LOOP, HANDOFF }
enum Phone { NONE, FIRST, WAITING, SECOND, TEXT, ANSWERED, CALLBACK }
enum PhoneEventState { WAITING_FOR_PROXIMITY, INCOMING_CALL, IGNORED_CALL, MESSAGE_SEQUENCE, CALLBACK_AVAILABLE, CALLING_SISTER, CONVERSATION_ACTIVE, CONVERSATION_COMPLETED }

const EMERGENCY := "Rutvik’s sister says their mother is critically ill and wants to see him."
@export_range(0.05, 60.0, 0.05) var ring_duration := 30.0
@export_range(0.05, 60.0, 0.05) var decision_seconds := 15.0
@export_range(0.05, 60.0, 0.05) var retry_delay := 3.0
@export_range(0.1, 20.0, 0.1) var conversation_seconds := 4.0

@onready var run_state: RunState = $RunState
@onready var player: CharacterBody3D = $Player
@onready var bike: Motorcycle = $Motorcycle
@onready var interaction: Node = $Player/Interaction
@onready var driver: Node3D = $Driver
@onready var objective: Label = $HUD/Objective
@onready var subtitle: Label = $HUD/Subtitle
@onready var choices: Label = $HUD/Choices
@onready var karma: Label = $HUD/Karma
@onready var gate_parking: StaticBody3D = $ParkingGate
@onready var gate_traffic: StaticBody3D = $TrafficGate
@onready var gate_shortcut: StaticBody3D = $ShortcutGate
@onready var gate_loop: StaticBody3D = $LoopGate

var stage: Stage = Stage.OFFICE
var call_triggered := false
var emergency_known := false
var phone: Phone = Phone.NONE
var phone_event_state: PhoneEventState = PhoneEventState.WAITING_FOR_PROXIMITY
var calls_received := 0
var departed := false
var encounter_triggered := false
var response: int = -1
var refusals := 0
var completed_detours := 0
var shortcut_accepted := false
var _loop_leg := 0
var _phone_time := 0.0
var _message_index := 0
var _message_started_usec := 0
var _exit_reminder_shown := false
var phone_notification_history: Array[String] = []
var phone_message_times_usec: Array[int] = []
var _ring_timer: Timer
var _message_timer: Timer
var _conversation_timer: Timer
var _dialogue_timer: Timer
var _decision_timer: Timer
var _callback_timer: Timer
var _ring_player: AudioStreamPlayer
var _notification_player: AudioStreamPlayer
var _phone_stack: VBoxContainer
var _phone_prompt: Label
var _phone_status: PanelContainer
var _phone_status_label: Label
var _phone_choices: HBoxContainer
var _phone_countdown: ProgressBar
var _phone_parent: Node

const MISSED_MESSAGE_TIMES := [0.0, 5.0, 7.0, 8.0]
const MISSED_MESSAGE_TEXTS := ["Called you", "Abe gadhe !!!!", "Phone utha", "Mummy ki tabyat bahot kharab hogai hai"]
const PHONE_RING_PATH := "res://assets/audio/phone_ringtone.wav"
const PHONE_NOTICE_PATH := "res://assets/audio/phone_notification.wav"


func _ready() -> void:
	run_state.karma_notice.connect(_show_karma_notice)
	run_state.dialogue_requested.connect($HUD/OptionalSubtitle.show_line)
	run_state.run_started.connect($HUD/OptionalSubtitle.clear)
	$HUD/NoticeTimer.timeout.connect(karma.set_text.bind(""))
	_create_phone_event_ui()
	_subtitle_layout()
	_ring_timer = _make_timer("PhoneRingTimer", _on_ring_timeout)
	_message_timer = _make_timer("PhoneMessageTimer", _on_message_timer_timeout)
	_conversation_timer = _make_timer("PhoneConversationTimer", _on_conversation_timer_timeout)
	_dialogue_timer = _make_timer("PhoneDialogueTimer", _on_call_dialogue_timeout)
	_decision_timer = _make_timer("PhoneDecisionTimer", _on_decision_timeout)
	_callback_timer = _make_timer("PhoneCallbackTimer", _enable_callback)
	_ring_player = AudioStreamPlayer.new()
	_ring_player.name = "PhoneRingtone"
	_ring_player.stream = load(PHONE_RING_PATH) as AudioStream
	_ring_player.volume_db = -8.0
	_ring_player.finished.connect(_replay_ring_if_active)
	add_child(_ring_player)
	_notification_player = AudioStreamPlayer.new()
	_notification_player.name = "PhoneNotificationSound"
	_notification_player.stream = load(PHONE_NOTICE_PATH) as AudioStream
	_notification_player.volume_db = -12.0
	add_child(_notification_player)
	_set_stage(Stage.OFFICE)


func _process(_delta: float) -> void:
	if phone_event_state == PhoneEventState.INCOMING_CALL and _decision_timer.time_left > 0.0:
		_phone_countdown.value = 100.0 * _decision_timer.time_left / maxf(0.01, decision_seconds)


func _physics_process(_delta: float) -> void:
	match stage:
		Stage.OFFICE:
			if not call_triggered and player.global_position.distance_to(bike.global_position) <= 3.5:
				call_triggered = true
				_set_stage(Stage.CALL)
				_ring(Phone.FIRST)
		Stage.CALL:
			pass
		Stage.PARKING:
			if _riding():
				var at_departure := _at($Zones/Departure)
				var approaching_closed_gate := bike.global_position.z <= -8.8
				if at_departure and phone_event_state == PhoneEventState.CONVERSATION_COMPLETED:
					departed = true
					_set_stage(Stage.ROAD)
				elif (at_departure or approaching_closed_gate) and not _exit_reminder_shown:
					_exit_reminder_shown = true
					subtitle.text = "Ek minute, pehle isko call kar leta hu."
					if phone_event_state == PhoneEventState.CALLBACK_AVAILABLE:
						phone = Phone.TEXT
						choices.text = "[P] Call Sister"
						_phone_prompt.text = "[P] Call Sister"
						_phone_prompt.show()
		Stage.ROAD:
			if _riding() and _at($Zones/Traffic):
				encounter_triggered = true
				_play_bump()
				_set_stage(Stage.RESPONSE)
		Stage.CHOICE:
			if _riding() and _at($Zones/LoopEntry):
				refusals += 1
				_loop_leg = 1
				_set_stage(Stage.LOOP)
			elif _riding() and _at($Zones/Handoff):
				shortcut_accepted = true
				bike.fuel_consumption_enabled = true
				_set_stage(Stage.HANDOFF)
				shortcut_reached.emit(handoff_payload())
		Stage.LOOP:
			_advance_loop()
	bike.allow_pull_humor = (stage == Stage.CHOICE or stage == Stage.LOOP) and subtitle.text.is_empty()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if key == KEY_P and phone_event_state == PhoneEventState.CALLBACK_AVAILABLE:
		_start_callback()
		get_viewport().set_input_as_handled()
		return
	var choice: int = event.physical_keycode - KEY_1
	if choice >= 0 and choice < 4 and choose(choice):
		get_viewport().set_input_as_handled()


func choose(choice: int) -> bool:
	match stage:
		Stage.CALL:
			if phone != Phone.FIRST or phone_event_state != PhoneEventState.INCOMING_CALL:
				return false
			if choice == 0:
				_receive_emergency(Phone.ANSWERED)
				return true
			if choice == 1 or choice == 2:
				_miss_call()
				return true
		Stage.PARKING, Stage.ROAD:
			if phone_event_state == PhoneEventState.CALLBACK_AVAILABLE and choice == 0:
				_start_callback()
				return true
		Stage.RESPONSE:
			if choice < 0 or choice > 3:
				return false
			if choice == RunState.Decision.PUNCH:
				if interaction.has_vehicle() or not _at($Zones/DriverReach):
					subtitle.text = "Stop, dismount, and approach the designated driver to choose this response."
					return true
				player.camera.get_node("Hands").start(_driver_contact)
				return true
			_accept_response(choice)
			return true
	return false


func _driver_contact() -> void:
	if stage != Stage.RESPONSE or not _at($Zones/DriverReach): return
	var hit: Dictionary = interaction._trace(interaction.punch_distance)
	if hit.get("collider") != driver: return
	interaction.play_punch_contact(hit, driver)
	_accept_response(RunState.Decision.PUNCH)


func _accept_response(choice: int) -> void:
	response = choice
	_set_gate(gate_traffic, false)
	_set_stage(Stage.CHOICE)
	if choice == RunState.Decision.PUNCH:
		subtitle.text = "Temporary subtitle: Rutvik punches the driver."
	run_state.record_decision(choice as RunState.Decision)


func _ring(attempt: Phone) -> void:
	if phone_event_state == PhoneEventState.INCOMING_CALL:
		return
	phone = attempt
	calls_received += 1
	phone_event_state = PhoneEventState.INCOMING_CALL
	interaction.punch_blocked = true
	subtitle.text = ""
	choices.text = ""
	objective.hide()
	choices.hide()
	phone_notification_history.clear()
	phone_message_times_usec.clear()
	_show_phone_panel("Sister", "Incoming call")
	phone_notification_history.append("Sister — Incoming call")
	subtitle.text = "Rutvik (tired and irritated): Kitna phone karti hai yaar!"
	if is_instance_valid(_ring_player) and _ring_player.stream != null:
		_ring_player.play()
	_ring_timer.start(ring_duration)
	_dialogue_timer.start(15.0)
	_phone_choices.hide()
	_update_call_countdown()

func _replay_ring_if_active() -> void:
	if phone_event_state == PhoneEventState.INCOMING_CALL and _ring_timer.time_left > 0.0:
		_ring_player.play()


func _miss_call() -> void:
	if phone_event_state != PhoneEventState.INCOMING_CALL:
		return
	_ring_timer.stop()
	_dialogue_timer.stop()
	_decision_timer.stop()
	if is_instance_valid(_ring_player):
		_ring_player.stop()
	phone = Phone.TEXT
	phone_event_state = PhoneEventState.IGNORED_CALL
	interaction.punch_blocked = false
	_phone_choices.hide()
	choices.text = ""
	_set_stage(Stage.PARKING)
	_hide_phone_panel()
	_start_message_sequence()


func _receive_emergency(result: Phone) -> void:
	phone = result
	_ring_timer.stop()
	_dialogue_timer.stop()
	_decision_timer.stop()
	if is_instance_valid(_ring_player):
		_ring_player.stop()
	_phone_choices.hide()
	_set_stage(Stage.PARKING)
	_set_phone_gate_locked()
	_start_sister_conversation()


func _show_emergency() -> void:
	if phone_event_state == PhoneEventState.CALLBACK_AVAILABLE:
		choices.text = "[P] Call Sister"


func _make_timer(timer_name: String, timeout_callback: Callable) -> Timer:
	var timer := Timer.new()
	timer.name = timer_name
	timer.one_shot = true
	add_child(timer)
	timer.timeout.connect(timeout_callback)
	return timer


func _create_phone_event_ui() -> void:
	_phone_parent = $HUD
	_phone_stack = VBoxContainer.new()
	_phone_stack.name = "PhoneNotifications"
	_phone_stack.position = Vector2(16.0, 166.0)
	_phone_stack.custom_minimum_size = Vector2(370.0, 0.0)
	_phone_stack.add_theme_constant_override("separation", 5)
	_phone_parent.add_child(_phone_stack)
	_phone_status = PanelContainer.new()
	_phone_status.name = "PhoneStatus"
	_phone_status.custom_minimum_size = Vector2(370.0, 86.0)
	_phone_status.add_theme_stylebox_override("panel", _phone_panel_style())
	_phone_parent.add_child(_phone_status)
	_phone_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_phone_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_phone_status.position = Vector2(-32.0, 32.0)
	var status_margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		status_margin.add_theme_constant_override("margin_" + edge, 8)
	_phone_status.add_child(status_margin)
	_phone_status_label = Label.new()
	_phone_status_label.add_theme_font_size_override("font_size", 15)
	_phone_status_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	status_margin.add_child(_phone_status_label)
	_phone_choices = HBoxContainer.new()
	_phone_choices.add_theme_constant_override("separation", 12)
	_phone_parent.add_child(_phone_choices)
	_phone_choices.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_phone_choices.position = Vector2(-110.0, -116.0)
	for option in [{"text": "Pick up", "choice": 0}, {"text": "Ignore", "choice": 1}]:
		var button := Button.new()
		button.text = option.text
		button.pressed.connect(choose.bind(option.choice))
		_phone_choices.add_child(button)
	_phone_choices.hide()
	_phone_countdown = ProgressBar.new()
	_phone_countdown.show_percentage = false
	_phone_parent.add_child(_phone_countdown)
	_phone_countdown.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_phone_countdown.position = Vector2(-110.0, -92.0)
	_phone_countdown.custom_minimum_size = Vector2(220.0, 4.0)
	_phone_countdown.hide()
	_phone_status.hide()
	_phone_prompt = Label.new()
	_phone_prompt.name = "PhoneCallbackPrompt"
	_phone_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_phone_prompt.position = Vector2(-80.0, -82.0)
	_phone_prompt.add_theme_font_size_override("font_size", 17)
	_phone_prompt.add_theme_color_override("font_color", Color.WHITE)
	_phone_parent.add_child(_phone_prompt)
	_phone_prompt.hide()


func _phone_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.03, 0.038, 0.88)
	style.border_color = Color(0.65, 0.68, 0.72, 0.22)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	return style


func _subtitle_layout() -> void:
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle.position = Vector2(-360.0, -80.0)
	subtitle.size = Vector2(720.0, 40.0)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _show_phone_notification(sender: String, message: String) -> void:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(370.0, 42.0)
	card.add_theme_stylebox_override("panel", _phone_panel_style())
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 8)
	card.add_child(margin)
	var label := Label.new()
	label.text = "%s  ·  %s" % [sender, message]
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	margin.add_child(label)
	_phone_stack.add_child(card)
	card.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(card, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_SINE)
	phone_notification_history.append("%s — %s" % [sender, message])
	if is_instance_valid(_notification_player) and _notification_player.stream != null:
		_notification_player.play()


func _show_phone_panel(contact: String, status: String) -> void:
	_phone_status_label.text = "%s  ·  %s" % [contact, status]
	_phone_status.position = Vector2(-32.0, 32.0)
	_phone_status.show()
	_phone_status.position.y = 12.0
	create_tween().tween_property(_phone_status, "position:y", 32.0, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _hide_phone_panel() -> void:
	_phone_choices.hide()
	_phone_status.hide()


func _on_ring_timeout() -> void:
	if phone_event_state == PhoneEventState.INCOMING_CALL:
		_miss_call()


func _on_call_dialogue_timeout() -> void:
	if phone_event_state != PhoneEventState.INCOMING_CALL:
		return
	subtitle.text = ""
	_phone_choices.show()
	_phone_countdown.value = 100.0
	_phone_countdown.show()
	_decision_timer.start(decision_seconds)
	_update_call_countdown()


func _on_decision_timeout() -> void:
	if phone_event_state == PhoneEventState.INCOMING_CALL:
		_miss_call()


func _update_call_countdown() -> void:
	if not is_instance_valid(_phone_countdown):
		return
	_phone_countdown.value = 100.0 * _decision_timer.time_left / maxf(0.01, decision_seconds)


func _start_message_sequence() -> void:
	phone_event_state = PhoneEventState.MESSAGE_SEQUENCE
	objective.show()
	choices.show()
	_message_index = 0
	_message_started_usec = Time.get_ticks_usec()
	phone_message_times_usec.clear()
	_emit_phone_message()


func _emit_phone_message() -> void:
	if phone_event_state != PhoneEventState.MESSAGE_SEQUENCE or _message_index >= MISSED_MESSAGE_TEXTS.size():
		return
	phone_message_times_usec.append(Time.get_ticks_usec())
	_show_phone_notification("Sister", MISSED_MESSAGE_TEXTS[_message_index])
	_message_index += 1
	if _message_index >= MISSED_MESSAGE_TEXTS.size():
		_callback_timer.start(0.5)
		return
	var elapsed := float(Time.get_ticks_usec() - _message_started_usec) / 1000000.0
	var remaining: float = maxf(0.0, float(MISSED_MESSAGE_TIMES[_message_index]) - elapsed)
	_message_timer.start(remaining)


func _enable_callback() -> void:
	if phone_event_state != PhoneEventState.MESSAGE_SEQUENCE:
		return
	phone_event_state = PhoneEventState.CALLBACK_AVAILABLE
	_phone_prompt.text = "[P] Call Sister"
	_phone_prompt.show()
	choices.text = ""
	_phone_countdown.hide()


func _on_message_timer_timeout() -> void:
	_emit_phone_message()


func _start_callback() -> void:
	if phone_event_state != PhoneEventState.CALLBACK_AVAILABLE:
		return
	phone = Phone.CALLBACK
	_phone_prompt.hide()
	choices.text = ""
	_start_sister_conversation()


func _start_sister_conversation() -> void:
	phone_event_state = PhoneEventState.CALLING_SISTER
	interaction.punch_blocked = true
	_show_phone_panel("Sister", "Calling…")
	_conversation_timer.start(0.7)


func _on_conversation_timer_timeout() -> void:
	if phone_event_state == PhoneEventState.CALLING_SISTER:
		phone_event_state = PhoneEventState.CONVERSATION_ACTIVE
		_phone_choices.hide()
		_show_phone_panel("Sister", "Connected")
		subtitle.text = "Rutvik (shocked and worried): Shit! Maa ko kya hua?\n" + EMERGENCY
		_conversation_timer.start(conversation_seconds)
	elif phone_event_state == PhoneEventState.CONVERSATION_ACTIVE:
		phone_event_state = PhoneEventState.CONVERSATION_COMPLETED
		interaction.punch_blocked = false
		emergency_known = true
		_show_phone_panel("Sister", "Call ended")
		_set_phone_gate_locked()
		choices.text = ""


func _set_phone_gate_locked() -> void:
	_set_gate(gate_parking, phone_event_state != PhoneEventState.CONVERSATION_COMPLETED)


func handoff_payload() -> Dictionary:
	return {
		"run": run_state.snapshot(),
		"player_position": player.global_position,
		"bike_transform": bike.global_transform,
		"bike_fuel": bike.fuel,
		"bike_mode": bike.mode,
		"engine_running": bike.engine_running,
		"flags": {
			"call_triggered": call_triggered,
			"emergency_known": emergency_known,
			"phone_event_state": phone_event_state,
			"phone_message_index": _message_index,
			"parking_exit_reminder_shown": _exit_reminder_shown,
			"calls_received": calls_received,
			"phone": phone,
			"departed": departed,
			"encounter_triggered": encounter_triggered,
			"response": response,
			"refusals": refusals,
			"completed_detours": completed_detours,
			"shortcut_accepted": shortcut_accepted,
		},
	}


func enter_tapri_from_urban(urban_run: Dictionary, urban_bike: Dictionary,
		arrival := Vector3.INF) -> void:
	run_state.restore_snapshot(urban_run)
	call_triggered = true
	emergency_known = true
	phone_event_state = PhoneEventState.CONVERSATION_COMPLETED
	interaction.punch_blocked = false
	departed = true
	encounter_triggered = true
	shortcut_accepted = true
	var entrance: Vector3 = $Zones/Handoff.global_position
	if not arrival.is_finite():
		arrival = Vector3(entrance.x, 0.08, entrance.z - 2.3)
	var bike_state := urban_bike.duplicate()
	bike_state.pose = Transform3D(Basis.IDENTITY, arrival)
	bike_state.speed = 0.0
	bike_state.velocity = Vector3.ZERO
	bike_state.fuel_consumption = true
	bike_state.fallen = false
	bike_state.visual_tilt = 0.0
	player.global_position = arrival + Vector3.RIGHT
	player.reset_physics_interpolation()
	bike.restore_checkpoint(bike_state, interaction)
	_set_stage(Stage.HANDOFF)
	shortcut_reached.emit(handoff_payload())


func _riding() -> bool:
	return interaction.vehicle == bike and bike.mode == Motorcycle.Mode.RIDING


func _at(zone: Area3D) -> bool:
	return zone.overlaps_body(bike if interaction.vehicle == bike else player)


func _advance_loop() -> void:
	if not _riding():
		return
	if _loop_leg == 1 and _at($Zones/LoopReturn):
		_loop_leg = 2
	elif _loop_leg == 2 and _at($Zones/Junction):
		completed_detours += 1
		_set_stage(Stage.CHOICE)


func _play_bump() -> void:
	# The light bump is a staged visual cue. The existing bike physics stay in control.
	var panel: Node3D = $Driver/Mesh
	var rest := panel.position
	var approach := maxf(0.0, driver.global_position.x - bike.global_position.x - 1.2)
	var tween := create_tween()
	tween.tween_property(panel, "position", rest + Vector3.LEFT * approach, 0.2)
	tween.tween_property(panel, "position", rest, 0.3)


func _show_karma_notice(improved: bool) -> void:
	karma.text = "Karma improved" if improved else "Karma worsened"
	$HUD/NoticeTimer.start()


func _set_gate(gate: StaticBody3D, closed: bool) -> void:
	gate.get_node("Collision").set_deferred("disabled", not closed)
	gate.get_node("Mesh").visible = closed


func _set_stage(next: Stage) -> void:
	stage = next
	bike.allow_pull_humor = false
	$HUD/OptionalSubtitle.clear()
	subtitle.text = ""
	choices.text = ""
	match stage:
		Stage.OFFICE:
			objective.text = "Office  •  Follow the corridor to parking"
		Stage.CALL:
			objective.text = "Parking  •  Incoming call"
		Stage.PARKING:
			objective.text = "Parking  •  E Mount  ·  F Start  ·  W Ride to the road"
			_set_phone_gate_locked()
			_show_emergency()
		Stage.ROAD:
			objective.text = "Traffic  •  Ride toward the queue"
			_show_emergency()
		Stage.RESPONSE:
			objective.text = "Traffic  •  Brake and respond"
			subtitle.text = "Temporary subtitle: A driver bumps the bike and blames Rutvik."
			choices.text = "1  Calm  ·  2  Ignore  ·  3  Abuse  ·  4  Dismount and punch"
		Stage.CHOICE:
			objective.text = "Junction  •  Shortcut straight  ·  Main traffic road right"
			_set_gate(gate_loop, false)
			_set_gate(gate_shortcut, false)
			if completed_detours >= 2:
				subtitle.text = "Temporary subtitle: Rutvik grows frustrated. His mother is still waiting."
		Stage.LOOP:
			objective.text = "Main road detour  •  Follow the traffic lane back to the junction"
			_set_gate(gate_shortcut, true)
		Stage.HANDOFF:
			objective.text = "Shortcut entrance  •  End of the B06 prototype"
