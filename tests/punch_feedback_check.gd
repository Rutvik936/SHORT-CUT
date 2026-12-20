extends SceneTree
## Isolated, repeatable input checks in the production scene and shared chapter fixtures.
var level
var player
var hands
var fx
var failed := 0
var rendered := false

func _initialize() -> void:
	rendered = DisplayServer.get_name() != "headless"
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok: failed += 1

func frames(n: int) -> void:
	for i in n: await physics_frame

func capture(tag: String) -> void:
	if not rendered: return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	print("SHOT ",tag," ",frame.get_size()," impact_age=",hands._hit_age)
	frame.save_png("res://evidence/combat/"+tag+".png")

func enter(path: String) -> void:
	level = load(path).instantiate()
	root.add_child(level)
	current_scene = level
	if "pause_menu" in level:
		while not level.pause_menu: await process_frame
		level._ring_at = 0
		level.call_state = level.CallState.COMPLETE
	player = level.player
	hands = player.camera.get_node("Hands")
	fx = player.interaction.get_node("PunchFeedback")
	await frames(6)

func face(at: Vector3, target: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	var d := at.direction_to(Vector3(target.x,at.y,target.z))
	player.rotation.y = atan2(-d.x,-d.z)
	player.camera.rotation = Vector3.ZERO
	await frames(5)
	player.camera.rotation.x = asin(player.camera.global_position.direction_to(target).y)
	await frames(2)

func swing() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	player._handle_gameplay_input(click,true)

func _run() -> void:
	# Capture the contact frame deterministically, even during first shader compilation.
	var original_steps := Engine.max_physics_steps_per_frame
	if rendered: Engine.max_physics_steps_per_frame = 1
	await enter("res://scenes/chapters/production_parking.tscn")
	var a = level.accident
	a.started = true
	a._sedan.global_position = Vector3(-345.,0.,16.95)
	a._sedan.rotation.y = PI
	a.state = a.State.CHOICE_WAIT
	a.choose_option(false)
	await frames(65)
	var target: Vector3 = a._driver.global_position
	var chest := target + Vector3.UP * 1.16
	await face(target + Vector3.BACK * 2.25,chest)
	a.perform_punch()
	await frames(23)
	check(a.punches_landed==0 and hands._hit_age < 0.,"Out-of-range swing has no impact")
	await face(target+Vector3.BACK*1.16,chest)
	await frames(7)
	a.perform_punch()
	await frames(5)
	player.rotation.y += 1.6
	await frames(20)
	check(a.punches_landed==0,"Turning away before contact misses")
	await face(target+Vector3.BACK*1.16,chest)
	player.interaction.punch_blocked = true
	a.perform_punch()
	check(not hands.visible, "Protected state prevents swing")
	player.interaction.punch_blocked = false
	var pose: Transform3D = player.camera.transform
	var karma: int = a.run_state._karma
	await create_timer(.8).timeout
	if rendered: await RenderingServer.frame_post_draw
	a.perform_punch()
	a.perform_punch()
	await frames(5)
	check(a.punches_landed==0,"Repeated input has no windup damage")
	await frames(5)
	check(a.punches_landed==1 and a.run_state._karma == karma-2,"One driver contact and one penalty")
	check(fx._parts.size()>0 and fx._spray.color.r>.2,"Blood and outline attached to driver")
	check(fx._spray.global_position.distance_to(chest) < .26 and fx._spray.direction.dot(Vector3.BACK) > .5, "Spray leaves the driver contact toward the player")
	var first: Vector3 = hands.get_node("Right").position
	await frames(1)
	check(hands.get_node("Right").position.is_equal_approx(first),"Contact pose held locally")
	check(player.camera.position.z > pose.origin.z,"Physical backward camera recoil")
	await capture("driver")
	await frames(6)
	await capture("spray")
	await frames(7)
	check(is_zero_approx(player.camera.h_offset) and is_zero_approx(player.camera.v_offset) and player.camera.position.is_equal_approx(pose.origin), "Shake and recoil clear by 0.20 seconds")
	check(not fx._parts.is_empty() and fx._parts[0].part.material_overlay == fx._parts[0].prior, "Outline restored during stagger")
	await frames(33)
	check(fx._parts.is_empty() and player.camera.transform.is_equal_approx(pose) and is_zero_approx(player.camera.h_offset) and is_zero_approx(player.camera.v_offset),"Camera and overlays recover")
	await capture("recovered")
	if rendered: await RenderingServer.frame_post_draw
	var pitch: float = hands.get_node("Thump").pitch_scale
	hands.camera_motion = 0.
	a.perform_punch()
	await frames(10)
	await capture("driver-left")
	check(a.punches_landed==2 and hands.get_node("Thump").pitch_scale!=pitch,"Consecutive hit uses different sound")
	check(player.camera.transform.is_equal_approx(pose),"Camera motion preference honored")
	hands.camera_motion = 1.
	await frames(16)
	Engine.max_physics_steps_per_frame = original_steps
	if rendered:
		await measure_driver(false)
		await measure_driver(true)
	else:
		swing()
		await frames(25)
	if rendered: Engine.max_physics_steps_per_frame = 1
	a.perform_punch()
	check(a.punches_landed==3 and a.run_state._karma==karma-2,"Driver stops at three hits and charges karma once")
	level.queue_free()
	await process_frame
	await enter("res://scenes/chapters/office_to_confrontation.tscn")
	var tapri = level.get_node("ShortcutTapri")
	tapri._begin(level.handoff_payload())
	await face(Vector3(3.65,.05,-83.5),tapri.seller.global_position+Vector3.UP*.45)
	tapri.use_station(0,player.interaction)
	swing()
	await frames(10)
	check(not hands.visible and not tapri.punch_recorded,"Conversation protected")
	tapri._close_seller()
	swing()
	await frames(10)
	check(tapri.punch_recorded and tapri.seller.visible and fx._parts.size()>0,"Visible seller recoil before closure")
	await capture("seller")
	await frames(45)
	check(not tapri.seller.visible and tapri.shop_closed,"Seller withdrawal completes")
	var ghost = level.get_node("BhakshiEncounter")
	ghost.silent_hunt_active = true
	player.interaction.encounter_primary = ghost._primary
	var base := Vector3(.0,0.,-80.)
	ghost._place_ghost(base)
	await face(base+Vector3.BACK*1.3,base+Vector3.UP*1.25)
	swing()
	await frames(40)
	check(not ghost.stagger_used and hands._hit_age<0.,"Invulnerable spirit has no impact")
	ghost._vibhuti_hit()
	swing()
	await frames(11)
	check(ghost.stagger_used and ghost.stagger_left>0. and fx._spray.color.r<.15,"Vulnerable Bhakshi staggers with dark particles")
	await capture("bhakshi")
	await frames(6)
	await capture("spirit")
	await frames(30)
	swing()
	await frames(13)
	check(ghost.ghost.visible and ghost.stagger_left<1.6 and hands._hit_age<0.,"Repeated swing cannot defeat or extend stagger")
	await frames(130)
	check(fx._parts.is_empty() and ghost.stagger_left==0.,"Temporary stagger ends")
	# The older traffic response also has a separate, keyboard-selected driver.
	player.interaction.encounter_primary = Callable()
	level._set_stage(level.Stage.RESPONSE)
	await face(Vector3(1.2,.05,-20.25),level.driver.global_position)
	level.choose(3)
	await frames(14)
	check(level.response==3 and hands._hit_age>=0.,"Legacy dismounted driver confirms contact")
	await frames(38)
	player.interaction.encounter_primary = ghost._primary
	await face(base+Vector3.BACK*1.3,base+Vector3.UP*1.25)
	Engine.max_physics_steps_per_frame = original_steps
	if rendered: await benchmark(ghost)
	await frames(40)
	level._start_sister_conversation()
	swing()
	await frames(4)
	check(not hands.visible and player.interaction.punch_blocked, "Legacy Sister conversation also protects input")
	level._on_conversation_timer_timeout()
	level._on_conversation_timer_timeout()
	check(not player.interaction.punch_blocked, "Legacy call completion releases the hands")
	level.queue_free()
	await process_frame
	print("PUNCH failures=",failed)
	quit(1 if failed else 0)

func measure_driver(punch: bool) -> void:
	await RenderingServer.frame_post_draw
	var samples: Array[float] = []
	var start := Time.get_ticks_usec()
	var last := start
	if punch: swing()
	var duration_us := 600000 if punch else 2000000
	while last - start < duration_us:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		samples.append((now-last)*.001)
		last = now
	samples.sort()
	print("FPS parking ", "strike" if punch else "idle", " frames=",samples.size()," mean=",samples.size()*1000000./(last-start),
		" p95_ms=",samples[int(samples.size()*.95)]," max_ms=",samples.back())


func benchmark(ghost) -> void:
	# Repeat independent vulnerable windows for a steady rendering sample.
	for mode in ["idle","punch"]:
		var samples: Array[float] = []
		var start := Time.get_ticks_usec()
		var last := start
		var swings := 0
		var contacts := 0
		var previous_frame: int = fx._impact_frame
		while last-start < 6000000:
			if mode == "punch" and not hands.is_physics_processing():
				ghost.vulnerable_left = 0.
				ghost._vibhuti_hit()
				swing()
				swings += 1
			await RenderingServer.frame_post_draw
			if fx._impact_frame != previous_frame:
				contacts += 1
				previous_frame = fx._impact_frame
			var now := Time.get_ticks_usec()
			samples.append((now-last)*.001)
			last = now
		samples.sort()
		print("FPS ",mode," frames=",samples.size()," mean=",samples.size()*1000000./(last-start),
			" p95_ms=",samples[int(samples.size()*.95)]," max_ms=",samples.back()," swings=",swings," confirmed=",contacts)
		if mode == "punch":
			check(contacts > 1 and contacts <= swings, "Benchmark registers repeated physical contacts")
