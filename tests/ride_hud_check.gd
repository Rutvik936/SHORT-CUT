extends SceneTree

const Parking := preload("res://scenes/chapters/production_parking.tscn")
var stage
var hud
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, note: String) -> void:
	print("PASS " if ok else "FAIL ",note)
	if not ok: failures += 1

func _key(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	stage.player.interaction.queue_input(event)
	await physics_frame
	await physics_frame
	await create_timer(.35).timeout

func _capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	print(tag," ",frame.get_size()," ",hud.controls)
	_check(frame.save_png("res://evidence/ride-hud/"+tag+".png")==OK,"Saved "+tag)

func _run() -> void:
	stage = Parking.instantiate()
	root.add_child(stage)
	current_scene = stage
	while stage.pause_menu == null: await process_frame
	# Start after the introduction, with the one-time lessons inactive.
	stage._ring_at = 0
	stage.call_state = stage.CallState.COMPLETE
	stage._set_departure_barrier_open(true)
	var io = stage.player.interaction
	hud = io.get_node("HUD/RideHUD")
	var settings = root.get_node("InterfaceSettings")
	var previous_mode: int = settings.values.hud
	settings.values.hud = 0
	await create_timer(.5).timeout
	_check(hud.controls.is_empty() and not hud.meter.pin_stamina,"No bike prompts away from the bike")
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await create_timer(.65).timeout
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_check(hud.meter.meters[1] < 1. and hud.meter._meter_alpha.y > .9 and hud.controls.is_empty(),"Sprinting reveals live stamina alone")
	await _capture("sprint")
	stage.player.run_state.change_meter(&"stamina",100.)
	await create_timer(2.95).timeout
	_check(hud.meter._meter_alpha.y == 0.,"Full stamina fades on foot after recovery")
	settings.values.hud = 1
	await create_timer(.45).timeout
	_check(hud.meter._meter_alpha == Vector4(0,1,0,0),"Always visible keeps stamina without a second status panel")
	settings.values.hud = 0
	stage.player.global_position = stage.bike.global_position + Vector3(1.7,.04,0)
	stage.player.rotation.y = PI/2
	io.camera.rotation.x = -.44
	await create_timer(.5).timeout
	_check(hud.controls.has("Mount") and hud.controls.has("Push bike") and io.prompt.self_modulate.a==0,"Mount and push replace the plain bike text")
	_check(hud.meter._meter_alpha.y > .95,"Full stamina visible near bike")
	await _capture("mount")
	# Exercise the fallen prompt without triggering the jungle encounter.
	stage.bike.fallen = true
	await create_timer(.15).timeout
	_check(hud.controls == ["Hold to lift bike"],"Fallen bike offers only the lift key")
	stage.bike.fallen = false
	await create_timer(.15).timeout
	await _key(&"drop_prop")
	Input.action_press("move_forward")
	await create_timer(.8).timeout
	Input.action_release("move_forward")
	_check(hud.controls.has("Pull") and hud.controls.has("Release"),"Push, pull and release")
	var state = stage.bike.run_state
	var stamina: float = state.meter_value(&"stamina")
	_check(stamina < state.meter_bounds(&"stamina").y and is_equal_approx(hud.meter.meters[1],stamina/state.meter_bounds(&"stamina").y),"Push consumes real stamina")
	await _capture("push")
	await _key(&"drop_prop")
	_check(not io.has_vehicle(),"Release bike")
	_check(hud.meter._meter_alpha.y > .9,"Recovery visible on foot")
	_check(stage.bike.begin_use(io,false),"Mount after pushing")
	await create_timer(.5).timeout
	_check(hud.controls.has("Start engine") and hud.controls.has("Dismount"),"Stopped actions")
	stage.bike._blocked_exit = true
	await create_timer(.12).timeout
	_check(hud.controls.is_empty() and io.prompt.self_modulate.a == 1. and io.prompt.text.begins_with("Exit blocked"),"Blocked exit message preserved")
	stage.bike._blocked_exit = false
	await _key(&"bike_engine")
	_check(hud.controls.has("Accelerate") and hud.controls.has("Reverse"),"Engine running")
	Input.action_press("move_forward")
	await create_timer(.45).timeout
	_check(hud.controls.has("Brake") and not hud.controls.has("Dismount") and hud._pressed.move_forward,"Brake and held key while riding")
	await _capture("ride")
	Input.action_release("move_forward")
	Input.action_press("move_back")
	for i in 120:
		if stage.bike._speed <= 0.: break
		await physics_frame
	Input.action_release("move_back")
	await create_timer(.2).timeout
	Input.action_press("move_back")
	await create_timer(.35).timeout
	_check(stage.bike._speed < 0. and hud.controls.has("Release to stop") and not hud.controls.has("Brake"),"Reverse replaces braking")
	Input.action_release("move_back")
	await create_timer(.4).timeout
	var old := InputMap.action_get_events("bike_engine")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	InputMap.action_erase_events("bike_engine")
	InputMap.action_add_event("bike_engine",key)
	settings.changed.emit()
	_check(hud._labels.bike_engine == "K","Live rebind")
	InputMap.action_erase_events("bike_engine")
	for ev in old: InputMap.action_add_event("bike_engine",ev)
	settings.changed.emit()
	settings.values.hud = 2
	await process_frame
	await process_frame
	_check(not hud.visible and hud.controls.is_empty(),"Completely hidden mode")
	settings.values.hud = 0
	stage.bike.cinematic_drive = true
	await process_frame
	await process_frame
	_check(not hud.visible,"No keycaps in cinematic drive")
	stage.bike.cinematic_drive = false
	paused = true
	await process_frame
	await process_frame
	_check(not hud.visible,"No controls under pause")
	paused = false
	await create_timer(.4).timeout
	_check(hud.visible and hud.controls.has("Dismount"),"Controls return on resume")
	state.change_meter(&"stamina",-35.)
	var setup: Callable = stage._tapri_setup(state.snapshot(),stage.bike.capture_checkpoint())
	var road: PackedScene = load(stage.TAPRI_CHAPTER)
	stage.queue_free()
	await process_frame
	stage = road.instantiate()
	root.add_child(stage)
	current_scene = stage
	setup.call(stage)
	hud = stage.player.interaction.get_node("HUD/RideHUD")
	await create_timer(.75).timeout
	_check(hud.is_visible_in_tree() and hud.controls.has("Accelerate"),"Ride HUD after production Tapri handoff")
	_check(hud.meter.pin_stamina and hud.meter._meter_alpha.y > .9,"Tapri stamina visible")
	_check(hud.meter.meters[1] < .8 and is_equal_approx(hud.meter.meters[1],stage.bike.run_state.meter_value(&"stamina")/100.),"Partial stamina survives handoff")
	await _capture("tapri")
	settings.values.hud = previous_mode
	stage.queue_free()
	await process_frame
	await process_frame
	if OS.is_debug_build(): print("Orphans after test teardown: ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	print("RIDE_HUD failures=",failures)
	quit(1 if failures else 0)
