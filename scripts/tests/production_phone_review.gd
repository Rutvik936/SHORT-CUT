extends Node3D
## Development-only reproduction entry; never referenced by project.godot or the release menu.

const CAPTURE_DIRECTORY := "res://evidence/pause-and-parking"

@onready var production: Node3D = $ProductionParking
var capture_started_usec := 0


func _ready() -> void:
	while not production.environment.prepared:
		await get_tree().process_frame
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if "--capture-phone-review" in OS.get_cmdline_user_args():
		_capture_phone_review()


func _capture_phone_review() -> void:
	capture_started_usec = Time.get_ticks_usec()
	while production.call_state != production.CallState.RINGING:
		await get_tree().process_frame
	await production.phone.motion.finished
	await get_tree().create_timer(.28).timeout
	var notification_only := "--capture-notification-only" in OS.get_cmdline_user_args()
	await _capture("notification-alignment.png" if notification_only else "01-incoming-and-dialogue.png")
	if notification_only:
		print("PHONE_NOTIFICATION_CAPTURE_COMPLETE")
		get_tree().quit()
		return
	while production.call_state != production.CallState.DECISION:
		await get_tree().process_frame
	await _capture("02-pick-up-ignore-choices.png")
	await production.phase_timer.timeout
	await _capture("03-first-missed-call-notice.png")
	for _next_message in 3:
		await production.message_timer.timeout
	await _capture("04-missed-messages.png")
	await production.message_timer.timeout
	await _capture("05-callback-prompt.png")
	var callback_key := InputEventKey.new()
	callback_key.keycode = KEY_P
	callback_key.physical_keycode = KEY_P
	callback_key.pressed = true
	Input.parse_input_event(callback_key)
	Input.flush_buffered_events()
	var callback_release := callback_key.duplicate() as InputEventKey
	callback_release.pressed = false
	Input.parse_input_event(callback_release)
	Input.flush_buffered_events()
	await production.phone.motion.finished
	await _capture("06-callback-calling.png")
	await production.conversation_timer.timeout
	await get_tree().create_timer(4.).timeout
	await _capture("07-hospital.png")
	await get_tree().create_timer(20.).timeout
	await _capture("07-parking.png")
	await production.conversation_finished
	await get_tree().create_timer(.35).timeout
	await _capture("08-conversation-complete-exit-open.png")
	print("PHONE_REVIEW_CAPTURE_COMPLETE")
	get_tree().quit()


func _capture(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var folder := ProjectSettings.globalize_path(CAPTURE_DIRECTORY)
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(file_name)
	var result := image.save_png(path)
	if result == OK:
		var elapsed := float(Time.get_ticks_usec() - capture_started_usec) / 1000000.0
		print("PHONE_REVIEW_CAPTURE %.3fs %s %dx%d" %
			[elapsed, path, image.get_width(), image.get_height()])
	else:
		push_error("Could not save production phone review frame: %s" % path)