extends Node3D
"""Production New Game parking flow using the approved parking and urban scene."""

const TrafficControllerScript := preload("res://scripts/traffic/traffic_controller.gd")
const AccidentEventScript := preload("res://scripts/traffic/accident_event.gd")
const StageDJunctionScript := preload("res://scripts/traffic/stage_d_junction.gd")
const UnstuckRecoveryScript := preload("res://scripts/systems/unstuck_recovery.gd")
const PauseMenuScript := preload("res://scripts/ui/pause_menu.gd")
const DevSpectatorScript := preload("res://scripts/systems/dev_spectator_camera.gd")

enum CallState { WAITING, RINGING, DECISION, MISSED, MESSAGES, CALLBACK, CONVERSATION, COMPLETE }

const PHONE_RING := "res://assets/audio/phone_ringtone.wav"
const PHONE_NOTICE := "res://assets/audio/phone_notification.wav"
const INITIAL_RING_SECONDS := 4.0
const DECISION_SECONDS := 6.0
const CALLBACK_DELAY_SECONDS := 2.2
const MESSAGE_TEXT := ["Called you", "Abe gadhe !!!!", "Phone utha", "Mummy ki tabyat bahot kharab hogai hai"]
const MESSAGE_GAPS := [0.7, 1.2, 1.8]
const EMERGENCY := "Shit! Maa ko kya hua?\nMaa Jyada serious hai kya ?!!"
const EAST_TURNBACK_LINE := "Meri ma bimar hai, mai samai barbaad nahi kar sakta."
const BARRIER_HINGE := Vector3(-2.85, 1.02, 9.65)
const BARRIER_OPEN_DEGREES := 85.0
const TRAFFIC_ENTRY_X := -100.0
const STAGE_B_EXIT_X := -326.0

@onready var environment = $ApprovedParkingAndUrban
@onready var player: CharacterBody3D = $ApprovedParkingAndUrban/Player
@onready var bike: CharacterBody3D = $ApprovedParkingAndUrban/Motorcycle

var call_state := CallState.WAITING
var message_index := 0
var callback_available_at_usec := 0
var message_started_usec := 0
var notification_times_usec: Array[int] = []
var phase_timer: Timer
var message_timer: Timer
var conversation_timer: Timer
var ring: AudioStreamPlayer
var notice: AudioStreamPlayer
var departure_barrier: MeshInstance3D
var departure_attempted := false
var exit_reminder_shown := false
var east_turnback_shown_usec := -10000000
var east_turnback_clear_timer: Timer
var traffic: TrafficControllerScript
var accident: AccidentEventScript
var stage_d: StageDJunctionScript
var _traffic_checkpoint_saved := false
var _traffic_checkpoint := {}
var _stage_c_activated := false
var _accident_completed := false
var _reaction_clear_timer: Timer
var urban_fuel_locked := true
var recovery: UnstuckRecoveryScript
var pause_menu: PauseMenuScript
var callback_enabled_at_usec := 0
var hud: CanvasLayer
var hud_root: Control
var incoming_card: PanelContainer
var incoming_label: Label
var subtitle_panel: PanelContainer
var subtitle_label: Label
var choice_box: HBoxContainer
var choice_timer: ProgressBar
var callback_prompt: PanelContainer
var message_window: PanelContainer
var message_scroll: ScrollContainer
var message_stack: VBoxContainer
var incoming_tween: Tween
var message_window_tween: Tween
var message_scroll_tween: Tween


func _ready() -> void:
	set_process(true)
	set_process_unhandled_key_input(true)
	phase_timer = _timer("PhonePhaseTimer", _on_phase_timeout)
	message_timer = _timer("PhoneMessageTimer", _on_message_timer)
	conversation_timer = _timer("PhoneConversationTimer", _on_conversation_timer)
	east_turnback_clear_timer = _timer("EastTurnbackClearTimer", _on_east_turnback_timeout)
	_reaction_clear_timer = _timer("TrafficReactionClearTimer", _on_reaction_timeout)
	_build_hud()
	ring = AudioStreamPlayer.new()
	ring.name = "SisterRingtone"
	ring.stream = load(PHONE_RING) as AudioStream
	ring.finished.connect(_loop_ringtone)
	add_child(ring)
	notice = AudioStreamPlayer.new()
	notice.name = "SisterNotificationSound"
	notice.stream = load(PHONE_NOTICE) as AudioStream
	add_child(notice)
	await get_tree().process_frame
	# Keep this test-authored status readout and debug-coordinate overlay out of the release flow.
	var debug_coordinates := player.get_node_or_null("Interaction/HUD/DebugCoordinates")
	if debug_coordinates is CanvasItem:
		debug_coordinates.hide()
	while not environment.prepared:
		await get_tree().process_frame
	var status_hud: CanvasLayer = $ApprovedParkingAndUrban/StatusHUD
	status_hud.get_node("Readout").hide()
	# The approved environment's test HUD consumes 1/2 for fuel controls before this controller sees them.
	status_hud.set_process_unhandled_key_input(false)
	departure_barrier = environment.find_child("BoomBarrierArm", true, false) as MeshInstance3D
	if departure_barrier == null:
		push_error("Approved parking is missing its existing boom barrier; departure lock could not be enabled.")
	else:
		_set_departure_barrier_open(false)
	traffic = TrafficControllerScript.new()
	traffic.name = "StageBTraffic"
	add_child(traffic)
	traffic.setup(bike, bike.run_state)
	accident = AccidentEventScript.new()
	accident.name = "StageCAccident"
	add_child(accident)
	accident.setup(bike, player, bike.run_state, traffic, _set_subtitle, false)
	accident.accident_completed.connect(_on_accident_completed)
	stage_d = StageDJunctionScript.new()
	stage_d.name = "StageDJunction"
	add_child(stage_d)
	stage_d.setup(bike, player, _on_traffic_reaction)
	if bike.run_state != null and not bike.run_state.dialogue_requested.is_connected(_on_traffic_reaction):
		bike.run_state.dialogue_requested.connect(_on_traffic_reaction)
	set_story_fuel_enabled(false)
	recovery = UnstuckRecoveryScript.new()
	recovery.name = "UnstuckRecovery"
	add_child(recovery)
	recovery.setup(player, bike, self, {
		"can_recover": _can_use_recovery,
		"ensure_loaded": _ensure_world_loaded,
		"boundary_valid": _is_recovery_boundary_valid,
		"checkpoint_fallback": restore_traffic_checkpoint,
		"notify": _on_traffic_reaction,
	})
	pause_menu = PauseMenuScript.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	pause_menu.setup(recovery, func() -> bool: return true, restore_traffic_checkpoint)
	if OS.is_debug_build() and not OS.has_feature("release"):
		var spec := DevSpectatorScript.new()
		spec.name = "DevSpectatorCamera"
		add_child(spec)
		spec.setup(player, bike)


func _process(_delta: float) -> void:
	if call_state == CallState.DECISION:
		choice_timer.value = 100.0 * phase_timer.time_left / 15.0
	_check_departure_attempt()
	_check_east_turnback()
	_check_traffic_checkpoints()
	if call_state == CallState.WAITING \
			and player.global_position.distance_to(bike.global_position) <= 3.5:
		_start_incoming_call()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if call_state == CallState.DECISION:
		if key == KEY_1:
			choose_call(true)
		elif key == KEY_2:
			choose_call(false)
		else:
			return
		get_viewport().set_input_as_handled()
	elif call_state == CallState.CALLBACK and key == KEY_P:
		_start_callback()
		get_viewport().set_input_as_handled()


func choose_call(answer: bool) -> void:
	if call_state != CallState.DECISION:
		return
	if answer:
		_answer_call()
	else:
		_end_unanswered_call()


func _start_incoming_call() -> void:
	call_state = CallState.RINGING
	_show_incoming(true)
	_set_subtitle("Kitna phone karti hai yaar!")
	ring.play()
	phase_timer.start(INITIAL_RING_SECONDS)


func _on_phase_timeout() -> void:
	match call_state:
		CallState.RINGING:
			_set_subtitle("")
			call_state = CallState.DECISION
			choice_box.show()
			choice_timer.value = 100.0
			choice_timer.show()
			phase_timer.start(DECISION_SECONDS)
		CallState.DECISION:
			_end_unanswered_call()


func _answer_call() -> void:
	if call_state != CallState.DECISION:
		return
	phase_timer.stop()
	_stop_ringtone()
	call_state = CallState.CONVERSATION
	choice_box.hide()
	choice_timer.hide()
	_show_incoming(true, "Calling…")
	conversation_timer.start(0.7)


func _end_unanswered_call() -> void:
	if call_state not in [CallState.RINGING, CallState.DECISION]:
		return
	phase_timer.stop()
	_stop_ringtone()
	call_state = CallState.MISSED
	choice_box.hide()
	choice_timer.hide()
	_show_incoming(false)
	call_state = CallState.MESSAGES
	message_index = 0
	message_started_usec = Time.get_ticks_usec()
	_emit_message()


func _emit_message() -> void:
	if call_state != CallState.MESSAGES or message_index >= MESSAGE_TEXT.size():
		return
	notification_times_usec.append(Time.get_ticks_usec())
	_add_message("Sister", MESSAGE_TEXT[message_index])
	message_index += 1
	if message_index <= MESSAGE_GAPS.size():
		message_timer.start(MESSAGE_GAPS[message_index - 1])
	else:
		callback_available_at_usec = Time.get_ticks_usec() + int(CALLBACK_DELAY_SECONDS * 1000000.0)
		message_timer.start(CALLBACK_DELAY_SECONDS)


func _on_message_timer() -> void:
	if message_index < MESSAGE_TEXT.size():
		_emit_message()
	elif call_state == CallState.MESSAGES:
		call_state = CallState.CALLBACK
		callback_enabled_at_usec = Time.get_ticks_usec()
		callback_prompt.show()
		if departure_attempted:
			_show_exit_reminder()


func _start_callback() -> void:
	if call_state != CallState.CALLBACK:
		return
	call_state = CallState.CONVERSATION
	callback_prompt.hide()
	_show_incoming(true, "Calling…")
	conversation_timer.start(0.7)


func _on_conversation_timer() -> void:
	if call_state != CallState.CONVERSATION:
		return
	if incoming_label.text.ends_with("Calling…"):
		incoming_label.text = "Sister  ·  Connected"
		_set_subtitle(EMERGENCY)
		conversation_timer.start(8.0)
	else:
		call_state = CallState.COMPLETE
		_show_incoming(false)
		_hide_messages()
		_set_subtitle("")
		_set_departure_barrier_open(true)


func _check_departure_attempt() -> void:
	if call_state == CallState.COMPLETE or departure_barrier == null:
		return
	if player.global_position.distance_to(BARRIER_HINGE) > 4.5 \
			and bike.global_position.distance_to(BARRIER_HINGE) > 4.5:
		return
	departure_attempted = true
	if call_state == CallState.CALLBACK and not exit_reminder_shown:
		_show_exit_reminder()


func _show_exit_reminder() -> void:
	exit_reminder_shown = true
	_set_subtitle("Ek minute, pehle isko call kar leta hu.")
	callback_prompt.show()


func _check_east_turnback() -> void:
	if call_state in [CallState.RINGING, CallState.CONVERSATION]:
		return
	var active_pos: Vector3 = bike.global_position if player.global_position.distance_to(bike.global_position) < 1.2 else player.global_position
	if active_pos.x < 16.5 or active_pos.z < 10.0 or active_pos.z > 22.0:
		return
	var now_usec := Time.get_ticks_usec()
	if now_usec - east_turnback_shown_usec < 5000000:
		return
	east_turnback_shown_usec = now_usec
	_set_subtitle(EAST_TURNBACK_LINE)
	east_turnback_clear_timer.start(3.5)


func _on_east_turnback_timeout() -> void:
	if subtitle_label.text == EAST_TURNBACK_LINE:
		_set_subtitle("")


func _check_traffic_checkpoints() -> void:
	if bike == null:
		return
	var bx := bike.global_position.x
	if player != null and bike.mode == bike.Mode.PARKED:
		bx = player.global_position.x
	if not _traffic_checkpoint_saved and bx <= TRAFFIC_ENTRY_X:
		_traffic_checkpoint_saved = true
		_traffic_checkpoint = {
			"bike": bike.capture_checkpoint(),
			"health": bike.run_state.meter_value(&"health") if bike.run_state != null else 100.0,
		}
	if not _stage_c_activated and not _accident_completed and bx <= STAGE_B_EXIT_X:
		_stage_c_activated = true
		if accident != null:
			accident.activate()


func restore_traffic_checkpoint() -> void:
	if not _traffic_checkpoint_saved or _traffic_checkpoint.is_empty():
		return
	if player != null and player.interaction != null and player.interaction.has_vehicle():
		player.interaction.detach_for_checkpoint()
	bike.restore_checkpoint(_traffic_checkpoint.bike, player.interaction)
	if bike.run_state != null:
		var cur_hp: float = bike.run_state.meter_value(&"health")
		var target_hp: float = maxf(float(_traffic_checkpoint.health), bike.run_state.balance.checkpoint_health_floor)
		bike.run_state.change_meter(&"health", target_hp - cur_hp)
	if traffic != null:
		traffic.reset_traffic()
	if not _accident_completed:
		_stage_c_activated = false
	if urban_fuel_locked:
		set_story_fuel_enabled(false)


func set_story_fuel_enabled(enabled: bool) -> void:
	urban_fuel_locked = not enabled
	if bike == null:
		return
	bike.fuel_consumption_enabled = enabled
	if not enabled:
		bike.fuel = bike.fuel_capacity


func _can_use_recovery() -> bool:
	if call_state == CallState.CONVERSATION:
		return false
	if accident != null and accident.state in [
		AccidentEventScript.State.TURNING_LEFT,
		AccidentEventScript.State.IMPACT_STOP,
		AccidentEventScript.State.DIALOGUE,
		AccidentEventScript.State.KARMA_INTRO,
		AccidentEventScript.State.CHOICE_WAIT,
		AccidentEventScript.State.IGNORE_CLEAR,
		AccidentEventScript.State.CONFRONT,
	]:
		return false
	return true


func _ensure_world_loaded(pos: Vector3) -> bool:
	return pos.x >= -705.0 and pos.x <= 17.5 and pos.z >= -20.0 and pos.z <= 62.0


func _is_recovery_boundary_valid(pos: Vector3, _kind: StringName) -> bool:
	if call_state != CallState.COMPLETE and pos.z > 9.3:
		return false
	if not _accident_completed and pos.x < -335.0:
		return false
	return true


func _on_accident_completed(_branch: StringName) -> void:
	_accident_completed = true


func _on_traffic_reaction(line: String) -> void:
	if call_state in [CallState.RINGING, CallState.CONVERSATION]:
		return
	if accident != null and accident.state != AccidentEventScript.State.IDLE and accident.state != AccidentEventScript.State.COMPLETE:
		return
	_set_subtitle(line)
	_reaction_clear_timer.start(2.5)


func _on_reaction_timeout() -> void:
	if accident == null or accident.state in [AccidentEventScript.State.IDLE, AccidentEventScript.State.COMPLETE]:
		if subtitle_label.text != EAST_TURNBACK_LINE and subtitle_label.text != EMERGENCY:
			_set_subtitle("")


func _set_departure_barrier_open(open: bool) -> void:
	if departure_barrier == null:
		return
	var rotation := Basis(Vector3.BACK, deg_to_rad(BARRIER_OPEN_DEGREES if open else 0.0))
	departure_barrier.transform = Transform3D(rotation, BARRIER_HINGE - rotation * BARRIER_HINGE)
	for collision: CollisionShape3D in departure_barrier.find_children("*", "CollisionShape3D", true, false):
		collision.set_deferred("disabled", open)


func _show_incoming(visible: bool, status := "Incoming call") -> void:
	if is_instance_valid(incoming_tween):
		incoming_tween.kill()
	if visible:
		incoming_label.text = "Sister  ·  " + status
		if not incoming_card.visible:
			incoming_card.modulate.a = 0.0
			incoming_card.show()
		incoming_tween = create_tween()
		incoming_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		incoming_tween.tween_property(incoming_card, "modulate:a", 1.0, 0.15)
	elif incoming_card.visible:
		incoming_tween = create_tween()
		incoming_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		incoming_tween.tween_property(incoming_card, "modulate:a", 0.0, 0.3)
		incoming_tween.finished.connect(func() -> void:
			if call_state != CallState.RINGING and call_state != CallState.DECISION and call_state != CallState.CONVERSATION:
				incoming_card.hide())


func _hide_messages() -> void:
	if not message_window.visible:
		return
	if is_instance_valid(message_window_tween):
		message_window_tween.kill()
	message_window_tween = create_tween()
	message_window_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	message_window_tween.tween_property(message_window, "modulate:a", 0.0, 0.3)
	message_window_tween.finished.connect(func() -> void:
		if call_state == CallState.COMPLETE:
			message_window.hide())


func _loop_ringtone() -> void:
	if call_state in [CallState.RINGING, CallState.DECISION]:
		ring.play()


func _stop_ringtone() -> void:
	if is_instance_valid(ring):
		ring.stop()


func _set_subtitle(text: String) -> void:
	subtitle_label.text = text
	subtitle_panel.visible = not text.is_empty()


func _add_message(_sender: String, message: String) -> void:
	if not message_window.visible:
		if is_instance_valid(message_window_tween):
			message_window_tween.kill()
		message_window.show()
		message_window.modulate.a = 0.0
		message_window.offset_left = 14.0
		message_window.offset_right = 364.0
		message_window_tween = create_tween()
		message_window_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		message_window_tween.set_parallel(true)
		message_window_tween.tween_property(message_window, "modulate:a", 1.0, 0.15)
		message_window_tween.tween_property(message_window, "offset_left", 32.0, 0.18)
		message_window_tween.tween_property(message_window, "offset_right", 382.0, 0.18)
	var panel := PanelContainer.new()
	panel.name = "SisterMessage_%02d" % (message_stack.get_child_count() + 1)
	panel.custom_minimum_size = Vector2(0.0, 32.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", _message_bubble_style())
	var content := MarginContainer.new()
	content.name = "MessageContent"
	content.add_theme_constant_override("margin_left", 12)
	content.add_theme_constant_override("margin_right", 12)
	content.add_theme_constant_override("margin_top", 7)
	content.add_theme_constant_override("margin_bottom", 7)
	panel.add_child(content)
	var label := Label.new()
	label.text = message
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.11, 0.11, 0.13))
	var max_bubble_text_width := 310.0
	var font := label.get_theme_font("font")
	var line_width := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x if font != null else 0.0
	if line_width > max_bubble_text_width:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = max_bubble_text_width
	else:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	content.add_child(label)
	message_stack.add_child(panel)
	panel.pivot_offset = Vector2(12.0, 18.0)
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.96, 0.96)
	_animate_message_bubble.call_deferred(panel)
	_scroll_messages_to_latest.call_deferred()
	if notice.stream != null:
		notice.play()


func _animate_message_bubble(panel: PanelContainer) -> void:
	await get_tree().process_frame
	if not is_instance_valid(panel):
		return
	var target_x := panel.position.x
	panel.position.x = target_x - 16.0
	var bubble_tween := create_tween()
	bubble_tween.set_parallel(true)
	bubble_tween.tween_property(panel, "position:x", target_x, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	bubble_tween.tween_property(panel, "modulate:a", 1.0, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var pop_tween := create_tween()
	pop_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	pop_tween.tween_property(panel, "scale", Vector2(1.015, 1.015), 0.04)
	pop_tween.tween_property(panel, "scale", Vector2.ONE, 0.04)


func _scroll_messages_to_latest() -> void:
	await get_tree().process_frame
	if is_instance_valid(message_scroll):
		var target_scroll := int(message_scroll.get_v_scroll_bar().max_value)
		if is_instance_valid(message_scroll_tween):
			message_scroll_tween.kill()
		message_scroll_tween = create_tween()
		message_scroll_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		message_scroll_tween.tween_property(message_scroll, "scroll_vertical", target_scroll, 0.15)


func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "ProductionPhoneHUD"
	hud.layer = 30
	add_child(hud)
	hud_root = Control.new()
	hud_root.name = "FullViewport"
	hud.add_child(hud_root)
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	message_window = PanelContainer.new()
	message_window.name = "SisterMessages"
	message_window.custom_minimum_size = Vector2(350.0, 370.0)
	message_window.add_theme_stylebox_override("panel", _message_window_style())
	hud_root.add_child(message_window)
	message_window.set_anchors_preset(Control.PRESET_TOP_LEFT)
	message_window.offset_left = 32.0
	message_window.offset_top = 32.0
	message_window.offset_right = 382.0
	message_window.offset_bottom = 402.0
	var message_content := VBoxContainer.new()
	message_content.add_theme_constant_override("separation", 8)
	message_window.add_child(message_content)
	var message_header := PanelContainer.new()
	message_header.name = "ContactHeader"
	message_header.custom_minimum_size.y = 26.0
	message_header.add_theme_stylebox_override("panel", _message_header_style())
	message_content.add_child(message_header)
	var header_margin := MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", 2)
	header_margin.add_theme_constant_override("margin_right", 2)
	message_header.add_child(header_margin)
	var header_label := Label.new()
	header_label.text = "Sister"
	header_label.add_theme_font_size_override("font_size", 16)
	header_label.add_theme_color_override("font_color", Color(0.96, 0.97, 0.98))
	header_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
	header_label.add_theme_constant_override("shadow_offset_x", 0)
	header_label.add_theme_constant_override("shadow_offset_y", 1)
	header_margin.add_child(header_label)
	message_scroll = ScrollContainer.new()
	message_scroll.name = "MessageHistory"
	message_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	message_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	message_content.add_child(message_scroll)
	message_stack = VBoxContainer.new()
	message_stack.name = "Messages"
	message_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message_stack.add_theme_constant_override("separation", 8)
	message_scroll.add_child(message_stack)
	message_window.hide()

	incoming_card = PanelContainer.new()
	incoming_card.name = "IncomingCall"
	incoming_card.add_theme_stylebox_override("panel", _notification_style())
	hud_root.add_child(incoming_card)
	incoming_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	incoming_card.offset_left = -372
	incoming_card.offset_top = 32
	incoming_card.offset_right = -32
	incoming_card.offset_bottom = 92
	var incoming_content := MarginContainer.new()
	incoming_content.name = "IncomingCallContent"
	for side in ["left", "right"]:
		incoming_content.add_theme_constant_override("margin_" + side, 16)
	for side in ["top", "bottom"]:
		incoming_content.add_theme_constant_override("margin_" + side, 6)
	incoming_card.add_child(incoming_content)
	incoming_label = Label.new()
	incoming_label.name = "IncomingCallText"
	incoming_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	incoming_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	incoming_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	incoming_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	incoming_label.add_theme_font_size_override("font_size", 15)
	incoming_label.add_theme_color_override("font_color", Color(0.11, 0.11, 0.13))
	incoming_content.add_child(incoming_label)
	incoming_card.hide()

	subtitle_panel = PanelContainer.new()
	subtitle_panel.name = "Dialogue"
	subtitle_panel.add_theme_stylebox_override("panel", _subtitle_style())
	hud_root.add_child(subtitle_panel)
	subtitle_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	subtitle_panel.offset_left = 180
	subtitle_panel.offset_top = -100
	subtitle_panel.offset_right = -180
	subtitle_panel.offset_bottom = -40
	subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_label = Label.new()
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.add_theme_font_size_override("font_size", 20)
	subtitle_label.add_theme_color_override("font_color", Color.WHITE)
	subtitle_panel.add_child(subtitle_label)
	subtitle_panel.hide()

	choice_box = HBoxContainer.new()
	choice_box.name = "CallChoices"
	choice_box.alignment = BoxContainer.ALIGNMENT_CENTER
	choice_box.add_theme_constant_override("separation", 16)
	hud_root.add_child(choice_box)
	choice_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	choice_box.offset_left = -180
	choice_box.offset_top = -173
	choice_box.offset_right = 180
	choice_box.offset_bottom = -120
	for action in [{"label": "[1] Pick up", "answer": true}, {"label": "[2] Ignore", "answer": false}]:
		var button := Button.new()
		button.text = action.label
		button.custom_minimum_size = Vector2(160, 48)
		button.pressed.connect(choose_call.bind(action.answer))
		choice_box.add_child(button)
	choice_box.hide()

	choice_timer = ProgressBar.new()
	choice_timer.name = "DecisionCountdown"
	choice_timer.show_percentage = false
	hud_root.add_child(choice_timer)
	choice_timer.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	choice_timer.offset_left = -180
	choice_timer.offset_top = -116
	choice_timer.offset_right = 180
	choice_timer.offset_bottom = -110
	choice_timer.hide()

	callback_prompt = PanelContainer.new()
	callback_prompt.name = "CallbackPrompt"
	callback_prompt.add_theme_stylebox_override("panel", _prompt_backdrop_style())
	callback_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	callback_prompt.offset_left = -120
	callback_prompt.offset_top = -154
	callback_prompt.offset_right = 120
	callback_prompt.offset_bottom = -114
	hud_root.add_child(callback_prompt)
	var callback_margin := MarginContainer.new()
	callback_margin.add_theme_constant_override("margin_left", 16)
	callback_margin.add_theme_constant_override("margin_right", 16)
	callback_margin.add_theme_constant_override("margin_top", 6)
	callback_margin.add_theme_constant_override("margin_bottom", 6)
	callback_prompt.add_child(callback_margin)
	var callback_label := Label.new()
	callback_label.name = "CallbackPromptText"
	callback_label.text = "[P] Call Sister"
	callback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	callback_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	callback_label.add_theme_font_size_override("font_size", 18)
	callback_label.add_theme_color_override("font_color", Color.WHITE)
	callback_margin.add_child(callback_label)
	callback_prompt.hide()


func _notification_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.92, 0.92, 0.93, 0.94)
	style.border_color = Color(0.82, 0.83, 0.85, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	return style


func _message_window_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	return style


func _message_header_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	return style


func _message_bubble_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.92, 0.92, 0.93, 0.96)
	style.set_corner_radius_all(16)
	return style


func _subtitle_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.01, 0.015, 0.02, 0.56)
	style.set_corner_radius_all(4)
	return style


func _prompt_backdrop_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.01, 0.015, 0.02, 0.68)
	style.border_color = Color(1.0, 1.0, 1.0, 0.14)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	return style


func _timer(timer_name: String, callback: Callable) -> Timer:
	var timer := Timer.new()
	timer.name = timer_name
	timer.one_shot = true
	add_child(timer)
	timer.timeout.connect(callback)
	return timer
