extends SceneTree
## Exercise real parking inputs after the call. Voice, caption and release are covered
## separately in production_parking_phone_check.gd.
const PARKING := preload("res://scenes/chapters/production_parking.tscn")
var scene
var director
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, note: String) -> void:
	print("PASS " if ok else "FAIL ",note)
	if not ok: failures += 1

func _visible(lesson: String) -> bool:
	return director.cards.has(lesson) and director.cards[lesson].is_visible_in_tree() and director.cards[lesson].modulate.a > .01

func _key(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	scene.player.interaction.queue_input(event)
	await physics_frame
	await physics_frame

func _run() -> void:
	scene = PARKING.instantiate()
	root.add_child(scene)
	current_scene = scene
	while scene.pause_menu == null: await process_frame
	scene._ring_at = 0
	scene.call_state = scene.CallState.COMPLETE
	director = scene.get_node("ParkingDirector")
	_check(not director.is_physics_processing() and director.strip == null,"No tutorial before conversation completion")
	scene.conversation_finished.emit()
	scene.conversation_finished.emit()
	await create_timer(.4).timeout
	_check(_visible("Move") and director.cards.size()==1,"Only movement is introduced on release")
	var cap: TextureRect = director.cards.Move.get_child(0)
	_check(cap.texture != null and cap.get_child(0).text==root.get_node("InterfaceSettings").key_label("move_forward"),"Key image and current binding")
	var original := InputMap.action_get_events("move_forward")
	var replacement := InputEventKey.new()
	replacement.physical_keycode = KEY_I
	InputMap.action_erase_events("move_forward")
	InputMap.action_add_event("move_forward",replacement)
	root.get_node("InterfaceSettings").changed.emit()
	_check(cap.get_child(0).text == "I","Keycap follows a live binding change")
	InputMap.action_erase_events("move_forward")
	for event in original: InputMap.action_add_event("move_forward",event)
	root.get_node("InterfaceSettings").changed.emit()
	Input.action_press("move_forward")
	await create_timer(.17).timeout
	Input.action_release("move_forward")
	_check(_visible("Move"),"Movement reminder stays briefly")
	await create_timer(1.05).timeout
	_check(not _visible("Move"),"Movement fades")
	scene.player.global_position = scene.bike.global_position + Vector3(1.7,.04,0)
	scene.player.rotation.y = PI/2
	scene.player.interaction.camera.rotation.x = -.44
	await create_timer(.4).timeout
	_check(_visible("Mount") and not scene.player.interaction.prompt.visible,"Mount replaces the plain prompt")
	var ride = scene.player.interaction.get_node("HUD/RideHUD")
	_check(ride.meter.pin_stamina and ride.controls.is_empty(),"Stamina accompanies the first mount lesson without duplicate prompts")
	await _key(&"interact")
	_check(not _visible("Mount") and not _visible("Start engine"),"Mount clears immediately")
	await create_timer(.72).timeout
	_check(_visible("Start engine"),"Starter follows seating")
	await _key(&"bike_engine")
	_check(scene.bike.engine_running and not _visible("Accelerate"),"Engine responds before acceleration hint")
	await create_timer(.84).timeout
	_check(_visible("Accelerate"),"Acceleration follows engine")
	Input.action_press("move_forward")
	await create_timer(.42).timeout
	_check(_visible("Steer") and _visible("Brake") and not _visible("Accelerate"),"Moving introduces steering and braking")
	_check(ride.controls.has("Accelerate") and not ride.controls.has("Steer") and not ride.controls.has("Brake"),"Ride HUD leaves active controls to the tutorial")
	Input.action_press("move_right")
	await create_timer(.2).timeout
	Input.action_release("move_right")
	Input.action_release("move_forward")
	Input.action_press("move_back")
	for i in 120:
		if scene.bike._speed <= .01: break
		await physics_frame
	Input.action_release("move_back")
	await create_timer(.6).timeout
	_check(_visible("Dismount") and not _visible("Brake") and not _visible("Steer"),"Stop introduces dismount")
	_check(ride.controls.has("Steer") and ride.controls.has("Reverse") and not ride.controls.has("Dismount"),"Learned controls remain available after stopping")
	await _key(&"interact")
	await create_timer(.4).timeout
	_check(director.done.size()==7 and not director.strip.visible and not director.is_physics_processing(),"All seven lessons complete")
	scene.conversation_finished.emit()
	await physics_frame
	_check(not director.is_physics_processing(),"No replay from duplicate events")
	scene.player.global_position.x = scene.TRAFFIC_ENTRY_X - .1
	await process_frame
	await process_frame
	_check(scene._can_restore_traffic(),"Production traffic checkpoint recorded")
	scene.restore_traffic_checkpoint()
	await physics_frame
	_check(not director.strip.visible and not director.is_physics_processing(),"Checkpoint restore keeps completed tutorials closed")
	scene.queue_free()
	await process_frame
	print("PARKING_DIRECTOR failures=",failures)
	quit(1 if failures else 0)
