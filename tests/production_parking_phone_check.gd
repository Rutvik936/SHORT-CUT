extends SceneTree

const SCENE := preload("res://scenes/chapters/production_parking.tscn")
const MISSED := ["Called you","Abe gadhe !!!!","Phone utha","Mummy ki tabyat bahot kharab hogai hai"]
var passed := 0
var failed := 0
var payments := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for branch in ["answer","ignore","timeout"]:
		if branch == "timeout" and "visual" in OS.get_cmdline_user_args(): continue
		if branch != "ignore" and "callback" in OS.get_cmdline_user_args(): continue
		await _check_call(branch)
	print("PRODUCTION_PHONE: %d passed, %d failed" % [passed,failed])
	quit(0 if failed == 0 else 1)

func _capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless" or not "capture" in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://evidence/pause-and-parking")
	root.get_texture().get_image().save_png("res://evidence/pause-and-parking/"+tag+".png")

func _check_call(branch: String) -> void:
	if DisplayServer.get_name() != "headless":
		root.borderless = true
		root.unresizable = true
		root.size = Vector2i(1920,1080) if branch == "ignore" else Vector2i(1280,720)
	var scene := SCENE.instantiate()
	var count := payments
	scene.conversation_finished.connect(func(): payments += 1)
	root.add_child(scene)
	current_scene = scene
	while scene.pause_menu == null: await process_frame
	var start: int = scene._ring_at - 2000
	if branch == "answer":
		_check(scene.environment.get_node_or_null("UrbanStreet/Road/Carriageway") != null, "Connected urban road")
		_check(scene.player.global_position.distance_to(scene.bike.global_position)>3.5,"Spawn outside old trigger")
	if branch == "ignore":
		scene.player.global_position = scene.bike.global_position + Vector3(0,0,3.3)
	await create_timer(.5).timeout
	_check(scene.call_state == scene.CallState.WAITING and not scene.ring.playing,"No early call even at Bullet")
	await scene.incoming_started
	var ringing := Time.get_ticks_msec()
	_check(scene.call_state == scene.CallState.RINGING and scene.ring.playing and scene.phone.visible and not scene.incoming_card.visible,"One phone and ringtone")
	_check(abs(ringing-start-2000)<250, "Call starts after two seconds", ringing-start)
	_check(scene.departure_barrier != null and is_zero_approx(scene.departure_barrier.rotation.z) and _barrier_hit(scene),"Gate locked")
	_send_key(KEY_1)
	await scene.phone.motion.finished
	await process_frame
	_check(scene.phone.viewing and scene.speech.playing and scene.subtitle_label.text == scene.IRRITATED and not scene.choice_box.visible,"Phone ready, spoken line before choices")
	if branch == "answer": await _capture("line")
	await scene.speech.finished
	while not scene.choice_box.visible: await process_frame
	var fade := Time.get_ticks_msec()
	_send_key(KEY_2)
	_check(scene.phase_timer.is_stopped() and scene.choice_box.get_child(0).disabled and not scene.subtitle_panel.visible, "Fade blocks early input without countdown")
	while scene.call_state == scene.CallState.RINGING: await process_frame
	var ready := Time.get_ticks_msec()
	_check(scene.choice_box.modulate.a == 1 and scene.choice_timer.visible and not scene.choice_box.get_child(1).disabled and scene.ring.playing, "Both choices live together")
	_check(scene.phase_timer.wait_time == 15. and abs(ready-fade-400)<175,"Full countdown after 400 ms fade",ready-fade)
	print("TIMING ",branch," ring=",ringing-start," line+raise=",fade-ringing," fade=",ready-fade)
	if branch == "answer":
		_check(scene.choice_box.get_child(0).text=="[1] Pick Up" and scene.choice_box.get_child(1).text=="[2] Ignore","Choice labels and order")
		var original: Vector2 = scene.hud_root.size
		for res in [Vector2(1280,720),Vector2(1366,768),Vector2(1920,1080)]:
			scene.hud_root.size = res
			await process_frame
			var subtitle: Rect2 = scene.subtitle_panel.get_global_rect()
			var choice: Rect2 = scene.choice_box.get_global_rect()
			var bar: Rect2 = scene.choice_timer.get_global_rect()
			_check(abs(subtitle.end.y-(res.y-40))<1 and choice.end.y<=bar.position.y and bar.end.y<=subtitle.position.y and abs(bar.get_center().x-res.x*.5)<1,"Layout %s" % res)
		scene.hud_root.size = original
		await process_frame
		await _capture("choices")
		_send_key(KEY_1)
		await create_timer(.14).timeout
		await _capture("accept")
		_check(scene.call_state == scene.CallState.CONVERSATION and not scene.ring.playing and scene.notification_times_usec.is_empty(),"Keyboard pickup suppresses missed messages")
	else:
		if branch == "ignore":
			_send_key(KEY_2)
			await create_timer(.35).timeout
			if not "callback" in OS.get_cmdline_user_args(): await _capture("lower")
		else:
			await scene.phase_timer.timeout
			var window := Time.get_ticks_msec()-ready
			print("DECISION ms ",window)
			_check(abs(window-15000)<380,"15 second timeout",window)
		_check(scene.call_state==scene.CallState.MESSAGES and not scene.ring.playing,"Unanswered call ends ringing")
		while scene.call_state != scene.CallState.CALLBACK: await process_frame
		_check(scene.callback_prompt.visible and not scene.phone.visible and scene.message_stack.get_child_count()==4,"Callback after four messages")
		var times := []
		for i in 4:
			times.append((scene.notification_times_usec[i]-scene.message_started_usec)/1000000.)
			_check(scene.message_stack.get_child(i).get_child(0).get_child(0).text==MISSED[i] and abs(times[i]-[0.,.7,1.9,3.7][i])<.36,"Preserved message %d and time" % i)
		var callback: float = (scene.callback_enabled_at_usec-scene.message_started_usec)/1000000.
		print("MESSAGES ",times," callback=",callback)
		_check(abs(callback-5.9)<.4,"Existing callback delay")
		scene.player.global_position = scene.BARRIER_HINGE
		await process_frame
		await process_frame
		_check(scene.exit_reminder_shown and scene.subtitle_label.text=="Ek minute, pehle isko call kar leta hu.","Exit reminder")
		_send_key(KEY_P)
		await process_frame
		_check(scene.call_state==scene.CallState.CONVERSATION and not scene.callback_prompt.visible,"P starts callback")
	await scene.conversation_timer.timeout
	while not is_instance_valid(scene.call_film) or not scene.call_film.is_inside_tree(): await process_frame
	var film = scene.call_film
	var start_film := Time.get_ticks_msec()
	var at: Transform3D = scene.player.global_transform
	_check(not scene.player.is_physics_processing() and not scene.player.is_processing_unhandled_input() and not scene.player.interaction.is_physics_processing() and not scene.bike.is_physics_processing(),"Movement and interaction locked")
	_check(film.HOSPITAL.get_size()==Vector2(1920,1080) and film.PARKING.get_size()==Vector2(1920,1080),"Both native panels are 1920 by 1080")
	_send_key(KEY_P)
	_send_key(KEY_1)
	var seen := {}
	var captures := [.72,3.,18.5,22.,31.]
	var director = scene.get_node("ParkingDirector")
	var last_zoom := 1.
	var continuous := true
	var reaction_time := 0
	var frames := 0
	while is_instance_valid(film) and scene.call_state == scene.CallState.CONVERSATION:
		await process_frame
		if not is_instance_valid(film): break
		frames += 1
		if film.hospital.visible and film.frame.size.x > 0.:
			var zoom: float = film.hospital.size.x/film.frame.size.x
			continuous = continuous and zoom >= last_zoom-.0001 and zoom <= director.timing.hospital_zoom+.001
			last_zoom = zoom
		if film.caption.visible and film.line == 9:
			reaction_time = Time.get_ticks_msec()
			continuous = continuous and film.parking.modulate.a < .01 and director.strip == null
		if film.caption.visible:
			seen[film.line] = true
		if not captures.is_empty() and film.clock >= captures[0]:
			var beat = captures.pop_front()
			if beat < 1.:
				_check(film.caption.visible and film.caption.text == "Rutvik: Haan, bol.", "Opening voice and caption match")
			if DisplayServer.get_name() != "headless":
				_check(root.size == (Vector2i(1920,1080) if branch == "ignore" else Vector2i(1280,720)), "Actual output resolution")
			print("FILM ",branch," ",film.clock," ",root.size," ",film.frame.size," ",film.parking.size)
			_check(film.hospital.visible == (beat<19) and film.parking.visible == (beat>19) and scene.player.global_transform == at, "Panel and locked player at %s" % beat)
			_check(film.voice.playing and film.ambience.playing and not scene.ring.playing and not scene.speech.playing and not scene.message_window.visible, "No competing phone audio or messages")
			if branch != "timeout": await _capture("%s-%s" % [branch,beat])
	_check(continuous and absf(last_zoom-director.timing.hospital_zoom)<.002, "Hospital zoom is continuous and reaches the Inspector setting")
	_check(reaction_time > 0 and Time.get_ticks_msec()-reaction_time >= 480, "Final reaction finishes before the tutorial")
	_check(director.strip != null and director.is_physics_processing(), "One-shot director starts with restored control")
	var duration := (Time.get_ticks_msec()-start_film)/1000.
	print("CINEMATIC ",branch," elapsed=",duration," frames=",frames," fps=",frames/duration," lines=",seen.keys())
	_check(seen.size()==10 and captures.is_empty(), "All ten dialogue captions played")
	_check(scene.player.is_physics_processing() and scene.player.is_processing_unhandled_input() and scene.player.interaction.is_physics_processing() and scene.bike.is_physics_processing(),"Controls restored")
	_check(payments==count+1 and scene.incoming_label.text.contains("₹20,000 sent") and scene.incoming_card.visible,"Payment once")
	if branch=="answer":
		await create_timer(.36).timeout
		_check(director.cards.has("Move") and director.cards.Move.modulate.a >= .98, "Movement keycaps fade in")
		await _capture("payment")
	await physics_frame
	await process_frame
	_check(scene.call_state==scene.CallState.COMPLETE and not _barrier_hit(scene) and is_equal_approx(scene.departure_barrier.rotation.z,deg_to_rad(scene.BARRIER_OPEN_DEGREES)),"Gate opens on completion")
	scene.player.global_position = scene.bike.global_position
	await process_frame
	_check(not scene.ring.playing and scene.phase_timer.is_stopped(),"No proximity retrigger")
	await _destroy(scene)

func _destroy(scene: Node) -> void:
	scene.queue_free()
	await process_frame


func _barrier_hit(scene: Node) -> bool:
	var from := Vector3(0.0, 1.0, 8.8)
	var to := Vector3(0.0, 1.0, 10.5)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	var hit: Dictionary = scene.environment.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty()


func _send_key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check(result: bool, description: String, detail: Variant = null) -> void:
	if result:
		passed += 1
		print("PASS ", description)
	else:
		failed += 1
		printerr("FAIL ", description, " (", detail, ")" if detail != null else "")