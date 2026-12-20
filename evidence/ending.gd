extends SceneTree
var f
var failed=0
func _initialize():call_deferred("run")
func check(ok,what):
	if not ok:
		printerr("FAILED ",what)
		failed+=1
	else:print("PASS ",what)
func frames(n):
	for i in n:await physics_frame
func key(code,down=true):
	var event=InputEventKey.new()
	event.physical_keycode=code
	event.pressed=down
	root.push_input(event)
	if down:key(code,false)
func run():
	var chapter=load("res://scenes/chapters/production_tapri_road.tscn").instantiate()
	root.add_child(chapter)
	current_scene=chapter
	var w=chapter.get_node("ForestPass")
	var loop=w.loop
	var player=chapter.player
	chapter.process_mode=Node.PROCESS_MODE_DISABLED
	w.position=Vector3(0,100,0)
	w.show()
	player.global_position=w.to_global(loop.ghat.standing_position(Vector2(-9,-1576.87)))
	player.global_basis=w.global_basis
	f=load(loop.CROSSING).instantiate()
	f.get_node("Grove").build(loop.ghat)
	root.add_child(f)
	f.short_release_ending_enabled=tag!="ward-original"
	f.begin(loop)
	if tag!="trial":
		f.age=3.98
		await frames(6)
		f.age=5.99
		await frames(5)
		f.age=12.99
		await frames(4)
		f.age=6.99
		await frames(5)
		f.age=5.99
	if tag.begins_with("ward"):
		await frames(5)
		f.checkpoint=1
		f.retry_point=Vector3(-1.25,0,-94.)
		f.stone_guard=Vector3(-1.98,0,-87.)
		f._retry()
		f._start_run()
		f.pursuit.cursor=4
		f.pursuit.index=3
		f.pursuit.intro=true
		f.pursuit.transition=-5.
		f.eye.make_current()
	await exercise(f)
var out="res://evidence/ch5-run/"
var tag=OS.get_cmdline_user_args()[0]
var timing
var sound_log
var game_bus=AudioEffectCapture.new()
var recorded_at=0
var folder
var seq=0
var active_keys={}
var recorded=false
var did_finish=false
var last_stage=-1
var last_cue=-1
var begin_us=0
var tick=0
var capture=false
var bench=false
var last_us=0
var times=[]
var monitor
var viewport_rid
var period=0
var adjusted=false
var shown={}
var end_chapter
var pace=0
var challenge=""
var first_frame=0
var failures=0
var slide_stats={}
var chase_times=[]
var shadow_seen=false
var sync_error=0.
var world_delta=0.
var applied_yaw=false
var impact_tick=-1
var min_gap=100.
var slow_distance=0.
var prior_boot=0.
var conceal=0.
var low_boot=100.
var blocked=0
var previous_z=0.
func result(ok,msg):
	if not ok:
		printerr("FAIL ",msg)
		failures+=1
	else:print("PASS ",msg)
func press(code,down=true):
	var e=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=down
	root.push_input(e)
func set_move(id,do_it):
	if do_it:Input.action_press(id)
	else:Input.action_release(id)
func wall():
	return (Time.get_ticks_usec()-begin_us)*.000001
func transition(next,snapshot):
	capture=false
	did_finish=true
	end_chapter=current_scene
	print("HANDOFF ",next.keys()," health ",snapshot.meters," wall ",wall())
func status(f):
	return " %.3f game %.3f wall "%[tick/60.,wall()]+str(f.player.position)+" enemy "+str(f.watcher.at)
func _process(_delta):
	# A minimized debug window can stop drawing while physics advances.
	# Force a non-presented render only in the recording harness.
	if capture and last_us and Time.get_ticks_usec()-last_us>68000:
		RenderingServer.force_draw(false)
	return false

func draw():
	var us=Time.get_ticks_usec()
	if monitor and is_instance_valid(f) and f.stage!=f.Stage.LOAD:
		period+=1
		if period%5==0:
			monitor.store_csv_line(PackedStringArray([f.Stage.keys()[f.stage],str(tick),str(f.player.position.z),str(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),str(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),str(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),str(RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid)),str(RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid)),str(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.)]))
	if bench and last_us:
		if us-last_us>33333:print("LONG ",f.Stage.keys()[f.stage]," at ",wall()," ms ",(us-last_us)*.001)
		times.append((us-last_us)*.001)
		if f.stage==f.Stage.SPRINT:chase_times.append((us-last_us)*.001)
	last_us=us
	if not capture:return
	var available=game_bus.get_frames_available()
	if available:sound_log.store_buffer(game_bus.get_buffer(available).to_byte_array())
	if us-recorded_at>=(30700 if f.stage==f.Stage.SPRINT else 61900):
		if recorded_at:timing.store_line("duration %.6f"%((us-recorded_at)*.000001))
		timing.store_line("file '"+tag+"_frames/%05d.jpg'"%seq)
		root.get_texture().get_image().save_jpg(folder+"/%05d.jpg"%seq,.88)
		recorded_at=us
		seq+=1
		if seq%45==0:
			timing.flush()
			sound_log.flush()
func record():
	game_bus.buffer_length=1.5
	AudioServer.add_bus_effect(0,game_bus)
	sound_log=FileAccess.open(out+tag+".f32",FileAccess.WRITE)
	timing=FileAccess.open(out+tag+".ffconcat",FileAccess.WRITE)
	timing.store_line("ffconcat version 1.0")
	folder=out+tag+"_frames"
	DirAccess.make_dir_recursive_absolute(folder)
	capture=true
	print("MIX ",AudioServer.get_mix_rate())
func exercise(f):
	assert(not f.Room.opted_in)
	if tag=="tree":Input.action_press("temple_crouch")
	if tag in ["night","olive","monitored","sprint","cinema"]:
		monitor=FileAccess.open(out+tag+".csv",FileAccess.WRITE)
		viewport_rid=root.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(viewport_rid,true)
		monitor.store_line("stage,tick,z,draws,primitives,objects,cpu_ms,gpu_ms,physics_ms")
	f.chapter_prepared.connect(transition)
	var s=f.Stage
	var fast=DisplayServer.get_name()=="headless"
	var held=false
	var stone=false
	var completed=[]
	var free_time=0.
	var old_pos=Vector3.ZERO
	var low=100.
	var root_clear=0.
	var closest=100.
	var attempts=0
	var last_print=-1
	var ahead=false
	var movex=0.
	var goal
	var r=f.pursuit
	RenderingServer.frame_post_draw.connect(draw)
	for j in 12800:
		await physics_frame
		if did_finish:break
		if is_instance_valid(f) and f.ready_to_leave:
			result(f.stage==s.LOAD and f.next_assets.is_empty(),"no continuation behind card")
			result(f.dark.modulate.a==1. and f.release_card.heading.text=="SURVIVED","release ending")
			result(f.release_card.button.has_focus(),"menu focus")
			if not fast:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://evidence/prod/ending.png")
			f.release_card.button.pressed.emit()
			await frames(18)
			result(current_scene!=null and current_scene.scene_file_path=="res://scenes/ui/main_menu.tscn","menu return")
			print("ENDING failures=",failures)
			quit(failures)
			return
		if not is_instance_valid(f):break
		if not recorded and (tag.begins_with("ward") or (f.stage==s.HOLD and f.hold_id==0 and f.age>=4.)):
			recorded=true
			begin_us=Time.get_ticks_usec()
			first_frame=j
			bench=tag=="bench"
			if false:record()
		tick=j-first_frame
		var p=f.player.position
		var d=-p.z
		if f.stage!=last_stage:
			last_stage=f.stage
			print("STAGE ",s.keys()[f.stage]," progress ",f.progress," age ",f.age,status(f))
			if f.stage==s.LOAD:
				bench=false
		if f.stage==s.SPRINT and r.index==3 and r.cue_time>=1.64 and not shown.has(str(r.cursor)+"close"):
			shown[str(r.cursor)+"close"]=true
			var screen=f.shot.unproject_position(f.actor.face)/f.shot.get_viewport().get_visible_rect().size
			var gap=f.shot.global_position.distance_to(f.actor.face)
			result(f.shot.current and gap>.3 and gap<.78 and screen.distance_to(Vector2(.5,.5))<.09,"face framed "+str(screen)+" gap "+str(gap))
		if f.stage==s.FAINT and f.age>.4 and not shown.has("fire"):
			shown.fire=true
			result(f.actor.visible and r.ward.visible and r.cry!=null and r.cry.playing and f.watcher.at.z> -r.route_end,"courtyard flames and pain cry")
		if f.stage==s.FAINT and f.age>2.86 and not shown.has("warp"):
			shown.warp=true
			result(r.blink.visible and f.watcher.at.z> -r.route_end,"teleport outside")
		if f.stage==s.FAINT and f.age>4.1 and not shown.has("gone"):
			shown.gone=true
			result(not f.actor.visible and not r.ward.visible and not r.blink.visible,"Bhakshi gone, fire and teleport cleared")
		if f.stage==s.FAINT and not shown.has("restored"):
			shown.restored=true
			result(not r.in_chase and r.shadow_sources.is_empty() and is_equal_approx(f.night.ambient_light_energy,r.initial_energy),"temple lighting restored")
		if tag=="tree" and f.stage==s.FREE and f.progress==2:
			print("TREE PASS")
			quit()
			return
		if f.stage==s.LOAD and f.has_node("TempleLoading") and not shown.has("art"):
			var loader=f.get_node("TempleLoading")
			result(loader._art.is_visible_in_tree() and loader._art.texture.get_size()==Vector2(1671,941),"temple loading image")
			shown["art"]=true
		if f.stage==s.HOLD and f.hold_id==1 and f.age>=1.9 and f.age<=4.46:
			var trunk=f.cover.hide
			var axis=Geometry3D.get_closest_point_to_segment(trunk,p.slide(Vector3.UP),f.watcher.at.slide(Vector3.UP))
			conceal=maxf(conceal,axis.distance_to(trunk))
			if f.watcher.at.distance_to(trunk)<1.26:blocked+=1
		if f.stage==s.FREE and f.progress==2 and not shown.has("bark"):
			result(blocked==0 and conceal<1.24,"trunk blocks sightline "+str(conceal))
			shown["bark"]=true
		if f.stage==s.HIDE and f.reaction.key and not f.answer:
			key(KEY_C)
		if fast and f.stage==s.HIDE and f.answer and f.age>2.33:f.reaction.started-=2100000
		if f.stage==s.HOLD:
			if f.breath.prepared and not held:
				press(KEY_V)
				held=true
			if fast and f.breath.active and f.age>=f.hold_end:f.breath.started-=9000000
		if held and not f.breath.prepared:
			press(KEY_V,false)
			held=false
		if f.stage==s.FREE:
			if not f.player.encounter_motion_locked:
				f.player.rotation=Vector3.ZERO
				f.eye.rotation.x=lerpf(f.eye.rotation.x,-.65 if f.progress==3 and not f.stone_valid else -.045,.16)
			if f.progress==1:goal=Vector3(-1.83,0,-7.58)
			elif f.progress==2:
				if d<11.1:goal=Vector3(.34,0,-11.65)
				else:goal=Vector3(-.44,0,-16.)
			else:goal=Vector3(-1.28,0,-25.)
			var go=f.stone_valid and f.watcher.stone_age>2.83
			set_move("sprint",go)
			set_move("temple_crouch",not go)
			ahead=(p.z>goal.z+.1 and not (f.progress==2 and d<8.6 and p.x<.18)) or go
			movex=0. if go else goal.x-p.x
			if f.checkpoint and f._can_pick() and not stone and f.score.timer<=0. and d>24.8:
				print("PICK",status(f))
				key(KEY_E)
			if f.carried and f.reach>.99:
				free_time+=1./60.
				if free_time>.81:
					var click=InputEventMouseButton.new()
					click.button_index=MOUSE_BUTTON_LEFT
					click.pressed=true
					root.push_input(click)
					click.pressed=false
					root.push_input(click)
					stone=true
			if f.stone_valid and not shown.has("landed"):
				shown.landed=true
				print("LAND ",f.landing,status(f))
				var range_m=(p-f.landing).length()
				result(range_m>12. and range_m<15.5,"throw "+str(range_m))
		elif f.stage==s.SPRINT:
			ahead=true
			movex=0.
			if f.reaction.key and not f.answer and r.cue_time>(1.73 if r.index==3 else .33):
				if r.index==3:print("GRAB ",r.grab.hunter.get_script().resource_path," ",r.flank," progress ",r.grab.hunter.progress," ",r.grab.q_stage)
				print("CUE ",r.index," ",f.reaction.label," gap ",r.last_gap,status(f))
				key(f.reaction.key)
				completed.append(r.index)
			if r.in_chase and not shadow_seen:
				shadow_seen=true
				result(f.find_children("*","Light3D",true,false).all(func(light):return not light.shadow_enabled),"chase shadows off")
			if tag=="yaw" and r.index==4 and not applied_yaw:
				applied_yaw=true
				f.player.rotation.y=.35
			if r.index in [1,4] and r.cue_time<0. and r.falling>0. and impact_tick<0:impact_tick=tick
			if impact_tick>=0 and r.cue_time>=0.:
				var fall=(tick-impact_tick+1)/60.
				result(fall>=.3 and fall<=.5,"log impact to Ctrl "+str(r.index)+" drop "+str(fall))
				impact_tick=-1
			if r.slide>0.:
				if not slide_stats.has(r.index):slide_stats[r.index]=[tick,d,d,0,0.]
				var row=slide_stats[r.index]
				# Project the expected lateral running sway through the current yaw.
				# Compare the actual origin against that expected transform in world space.
				var expected=f.player.to_global(Vector3(f.eye.position.x,f.eye.position.y,0.))
				var offset=f.eye.global_position.distance_to(expected)
				world_delta=maxf(world_delta,absf(f.to_local(f.eye.global_position).z-p.z))
				if f.eye.get_parent()!=f.player or f.player.capsule.get_parent()!=f.player or absf(f.eye.position.z)>.0001 or absf(f.player.capsule.position.z)>.0001:sync_error+=1
				row[2]=d
				row[3]+=1
				row[4]=maxf(row[4],maxf(absf(offset),absf(f.to_local(f.player.capsule.global_position).z-p.z)))
				if not f.eye.current or p.z>=previous_z:sync_error+=1.
			previous_z=p.z
			if r.slide>.9:
				low=minf(low,f.eye.position.y)
				if absf(r.last_gap)<.15 and not shown.has(r.index):
					shown[r.index]=true
					result(f.player.capsule.shape.height<.74 and p.y<.05,"slide "+str(r.index))
			if r.index==2 and absf(r.last_gap)<.17:root_clear=maxf(root_clear,p.y)
			if r.diver:
				closest=minf(closest,f.watcher.at.z+r.route_end)
				if r.dive_at>.49 and r.dive_at<2.1 and tick%8==0:
					var boot=f.body.rig.to_global(f.body.rig.get_bone_global_pose(f.body._legs[0]+2).origin)
					var claw=f.actor.sk.to_global(f.actor._pose("hand.L").origin)
					min_gap=minf(min_gap,claw.distance_to(boot))
					if r.dive_at>=.8 and r.dive_at<=1.5:
						for foot in ["foot.L","foot.R"]:
							low_boot=minf(low_boot,f.to_local(f.actor.sk.to_global(f.actor._pose(foot).origin)).y)
						if prior_boot!=0.:slow_distance+=prior_boot-f.player.position.z
						prior_boot=f.player.position.z
					print("LEAP ",r.dive_at," gap ",claw.distance_to(boot)," z ",f.player.position.z," foe ",f.watcher.at.z)
		else:
			ahead=false
			movex=0.
		set_move("move_forward",ahead)
		set_move("move_right",movex>.045)
		set_move("move_left",movex<-.045)
		if fast and f.stage==s.LOAD:OS.delay_msec(14)
		if tick%120==0:
			print("TRACE ",s.keys()[f.stage]," ",f.progress," idx ",r.index," cue ",r.cue_time," ",f.text.text,status(f))
		if f.stage==s.RETRY or tick>8800:
			printerr("STOP ",s.keys()[f.stage]," ",f.progress,status(f))
			break
	for id in ["sprint","temple_crouch","move_forward","move_right","move_left"]:Input.action_release(id)
	if monitor:monitor.flush()
	if timing:timing.flush()
	if sound_log:sound_log.flush()
	if tag.begins_with("ward"):
		await frames(12)
		result(current_scene.has_node("SacredSanctuary") and current_scene.get_node("SacredSanctuary").active,"original sanctuary active")
		result(completed==[3,4,3,5] and did_finish,"close range through temple")
		print("RESULT failures ",failures)
		quit(failures)
		return
	result(completed==[0,3,1,2,3,4,3,5],"QTEs "+str(completed))
	result(root_clear>.68,"root clearance "+str(root_clear))
	result(closest>0. and closest<3.,"boundary "+str(closest))
	result(did_finish,"handoff")
	if did_finish:
		await frames(24)
		print("NEXT ",current_scene.name," ",end_chapter.get_node("TempleEscape").player.global_position)
		result(end_chapter.get_node("SacredSanctuary").active,"sanctuary active")
	print("SLIDES ",slide_stats," lateral projection ",world_delta," sync errors ",sync_error)
	result(low_boot>.25 and low_boot<4.,"Bhakshi airborne "+str(low_boot))
	result(min_gap>.12 and min_gap<.32 and slow_distance>.3,"moving near miss "+str(min_gap)+" progress "+str(slow_distance))
	result(slide_stats.size()==2 and sync_error==0 and slide_stats.values().all(func(row):return row[4]<.001 and row[2]-row[1]>3.4),"camera and capsule travel continuously with both slides")
	if chase_times:
		chase_times.sort()
		var tail=chase_times.slice(int(chase_times.size()*.99))
		print("CHASE ",chase_times.size()," fps ",1000.*chase_times.size()/chase_times.reduce(func(a,b):return a+b)," low ",1000.*tail.size()/tail.reduce(func(a,b):return a+b)," p95 ",chase_times[int(.95*chase_times.size())]," worst ",chase_times.back())
	if times.size()>0:
		times.sort()
		var total=times.reduce(func(a,b):return a+b)
		var tail=times.slice(int(times.size()*.99))
		print("PERF frames ",times.size()," seconds ",total*.001," average ",times.size()*1000./total," low ",1000.*tail.size()/tail.reduce(func(a,b):return a+b)," p95 ",times[int(.95*times.size())]," worst ",times.back())
	print("RESULT failures ",failures)
	quit(failures)
