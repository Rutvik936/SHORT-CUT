extends SceneTree
var menu
var scene
var fails=0
var settings

func _initialize():
	call_deferred("run")

func frames(n=3):
	for i in n: await process_frame

func check(ok,desc):
	print("PASS " if ok else "FAIL ",desc)
	if not ok:fails+=1

func key(code):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.pressed=down
		e.keycode=code
		e.physical_keycode=code
		Input.parse_input_event(e)
		await frames(2)

func snap(tag):
	if DisplayServer.get_name()=="headless" or not "capture" in OS.get_cmdline_user_args():return
	DirAccess.make_dir_recursive_absolute("res://.godot/pause-verify")
	await create_timer(.27,true,false,true).timeout
	await RenderingServer.frame_post_draw
	print("SNAP ",tag," ",root.get_visible_rect().size)
	root.get_texture().get_image().save_png("res://.godot/pause-verify/"+tag+".png")

func click(button):
	var at=button.get_global_rect().get_center()
	var motion=InputEventMouseMotion.new()
	motion.position=at
	motion.relative=Vector2(3,3)
	root.push_input(motion,true)
	await frames(2)
	for down in [true,false]:
		var e=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=down
		e.position=at
		root.push_input(e,true)
		await frames(2)

func run():
	settings=root.get_node("InterfaceSettings")
	change_scene_to_file("res://scenes/chapters/production_parking.tscn")
	await scene_changed
	scene=current_scene
	while scene.pause_menu==null:await process_frame
	menu=scene.pause_menu
	await frames(9)
	var mouse=Input.mouse_mode
	await key(KEY_ESCAPE)
	check(paused and menu._owns_pause and (DisplayServer.get_name()=="headless" or Input.mouse_mode==Input.MOUSE_MODE_VISIBLE),"ESC pauses parking and releases cursor")
	check(menu._checkpoint_btn.disabled,"no traffic checkpoint")
	check(menu._buttons.map(func(b):return b.text)==["Resume Game","Restart Checkpoint","Settings","Main Menu","Quit Game"],"five actions in order")
	await snap("parking")
	if "quit" in OS.get_cmdline_user_args():
		await key(KEY_UP)
		await key(KEY_ENTER)
		check(menu._cancel.has_focus() and menu._confirm.text=="Quit Game","quit selection")
		await key(KEY_DOWN)
		check(menu._confirm.has_focus(),"quit explicitly focused")
		print("QUIT accepted")
		await key(KEY_ENTER)
		check(false,"quit must exit")
		quit(1)
		return
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(is_instance_valid(menu._settings),"keyboard skips disabled restart and opens settings")
	await snap("graphics")
	for n in [1,2,3]:
		await click(menu._settings._tabs[n])
		check(menu._settings._category==n and menu._settings._tabs.filter(func(b):return b.button_pressed).size()==1,"one selected category "+str(n))
		await frames()
		await snap("category"+str(n))
	await key(KEY_ESCAPE)
	check(paused and menu._settings==null,"ESC backs out of settings")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(menu._confirmation.visible and menu._cancel.has_focus(),"main menu defaults to cancel")
	await snap("confirm")
	await key(KEY_ENTER)
	check(paused and not menu._confirmation.visible,"cancel stays paused")
	await key(KEY_ESCAPE)
	check(not paused and Input.mouse_mode==mouse,"ESC restores cursor and resumes")
	while scene.call_state != scene.CallState.DECISION: await process_frame
	await frames(2)
	var qte=preload("res://scripts/chase/reaction.gd").new()
	scene.add_child(qte)
	qte.slow_motion=false
	qte.begin(KEY_C,scene.player.camera,scene.player.global_position,1.)
	await key(KEY_ESCAPE)
	var ticks=qte.elapsed()
	var seconds=scene.phase_timer.time_left
	var bladder=scene.bike.run_state.meter_value(&"bladder")
	var pos=scene.player.global_transform
	await create_timer(.26,true,false,true).timeout
	check(qte.elapsed()==ticks and seconds==scene.phase_timer.time_left and pos==scene.player.global_transform and not scene.player.can_process() and not scene.bike.can_process(),"frozen QTE, call timer, physics and player")
	check(scene.bike.run_state.meter_value(&"bladder")==bladder and not scene.bike.run_state.can_process(),"bladder simulation suspended")
	check(menu._objective_text.text.contains("sister"),"objective follows call")
	await click(menu._buttons[0])
	check(not paused and scene.phase_timer.time_left<seconds and qte.elapsed()>ticks,"mouse resumes frozen timers")
	qte.cancel()
	var bike=scene.bike
	scene._traffic_checkpoint_saved=true
	scene._traffic_checkpoint={"bike":bike.capture_checkpoint(),"health":100.0}
	var saved=bike.global_position
	bike.global_position+=Vector3(1.,0,0)
	await key(KEY_ESCAPE)
	check(not menu._checkpoint_btn.disabled,"traffic checkpoint available")
	await click(menu._buttons[1])
	check(menu._cancel.has_focus(),"restart defaults to cancel")
	await key(KEY_ESCAPE)
	check(paused and not menu._confirmation.visible and bike.global_position.distance_to(saved)>.5,"ESC cancels restart")
	await click(menu._buttons[1])
	await click(menu._confirm)
	check(not paused and bike.global_position.distance_to(saved)<.2,"traffic checkpoint restored")
	await key(KEY_ESCAPE)
	await click(menu._buttons[4])
	check(menu._cancel.has_focus() and menu._confirm.text=="Quit Game","quit defaults to cancel")
	await click(menu._cancel)
	check(paused and not menu._confirmation.visible,"cancel quit")
	await click(menu._buttons[3])
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	await frames(5)
	check(not paused and current_scene and current_scene.scene_file_path=="res://scenes/ui/main_menu.tscn","return to main menu")
	if current_scene and current_scene.has_node("Center/Menu/Settings"):
		current_scene.get_node("Center/Menu/Settings").pressed.emit()
		await frames()
		check(current_scene._page.get_script()==preload("res://scripts/ui/settings_panel.gd"),"main menu uses shared settings")
		await key(KEY_ESCAPE)
		check(not current_scene._page,"settings back to main")
	print("RESULT failures=",fails)
	current_scene.queue_free()
	await frames(4)
	quit(1 if fails else 0)