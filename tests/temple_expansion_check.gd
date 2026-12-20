extends SceneTree
var d
var s
var failed=0
var shots={}
var elapsed=0.
var last=-1
var args=OS.get_cmdline_user_args()
var fast="fast" in args
var samples={}
var previous=0
var reports=0
var ignited=0.

func _initialize():call_deferred("run")

func check(ok,message):
	print("PASS " if ok else "FAIL ",message)
	if not ok:failed+=1

func key(code):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.physical_keycode=code
		e.keycode=code
		e.pressed=down
		if code==KEY_E and not d.locked and DisplayServer.get_name()=="headless":
			d.player._handle_gameplay_input(e,true)
		else:
			root.push_input(e)

func snap(tag):
	if DisplayServer.get_name()=="headless" or shots.has(tag):return
	shots[tag]=true
	root.get_texture().get_image().save_png("res://.godot/t01/"+tag+".png")

func sample():
	if not is_instance_valid(d):return
	var t=d.age
	var k=d.stage
	var now=Time.get_ticks_usec()
	if k==s.BHAKSHI_BACKSTORY and t>65. and t<65.2 and d.cast!=2:check(false,"curse audible")
	if last!=k:
		if last==s.IGNITING:check(abs(elapsed-ignited-2.5)<.15,"2.5 second interaction "+str(elapsed-ignited))
		if k==s.IGNITING:ignited=elapsed
		print("STAGE ",s.keys()[k]," ",snappedf(elapsed,.01)," camera ",d.player.camera.global_position-d.sanctuary.global_position)
		last=k
		previous=now
		samples[k]=[0,0.]
	elif t>.1:
		samples[k][0]+=1
		samples[k][1]+=(now-previous)/1000000.
	previous=now
	elapsed+=d.get_process_delta_time()
	if fast and d.cast!=-1 and t>=d.talking_until:d.voice.stop()
	if k==s.TEMPLE_AWAKENING:
		if t>=5.:snap("opening")
		if t>=8.8:snap("lying")
		if t>=13.2:snap("sitting")
	if k==s.PRIEST_INTRODUCTION and t>2.:snap("priest")
	if k==s.BHAKSHI_BACKSTORY:
		if d.comic.panel>=0 and t>[3.,14.,25.,38.,50.,64.7,71.,85.][d.comic.panel]:snap("B0"+str(d.comic.panel+1))
		if t>=66.8:snap("silence")
	if k==s.PRESENT and t>4.:snap("return")
	if k==s.FINAL_WARNING and t>17.:snap("warning")
	if k==s.EXIT_ROOM and t>1.7:snap("walk")
	if k==s.EXIT_ROOM and t>3.3:snap("door")
	if k==s.EXIT_ROOM and t>6.6 and reports<1:
		print("EXIT STUCK ",d.priest.position," ",d.player.camera.global_transform)
		reports+=1
	if k==s.PHONE_INTERACTION:
		if t>5.:snap("dial")
		if t>10.:snap("network")
	if k==s.OFFER and d.pass_start>=0.:
		var give=t-d.pass_start
		if give>.99:snap("offer")
		if give>1.94:snap("transfer")
		if give>2.68:snap("taken")
	if k==s.IGNITING:
		if t>.75:snap("lighter_"+str(d.lamp.name))
		if t>1.56:snap("flame_"+str(d.lamp.name))
		if t>1.93:snap("lit_"+str(d.lamp.name))
	if k==s.DIYAS_COMPLETED and t>.45:snap("completed")
	if k==s.AT_GATE:
		for sec in [2.,6.,11.,15.,20.,27.,36.,45.,46.84,47.45,48.27,50.6,55.4,57.82,59.3,61.]:
			if t>=sec:snap("gate"+str(int(sec*100)))
	if k==s.PHONE_INTERACTION and t>4.29:snap("keypad")
	if elapsed>620.:
		print("TIMEOUT")
		quit(2)

func wait_stage(stage,limit=55.):
	var deadline=elapsed+limit
	while d.stage!=stage:
		await process_frame
		if elapsed>deadline:
			print("TIMEOUT waiting ",s.keys()[stage]," at ",s.keys()[d.stage]," ",d.age," ",d.cue_log)
			quit(2)
			await create_timer(10.).timeout
	await frames(4)

func frames(n):
	for i in n:await physics_frame
	await process_frame

func aim(target,at):
	var p=d.player
	p.global_position=d.sanctuary.to_global(at)
	p.velocity=Vector3.ZERO
	p.reset_physics_interpolation()
	await frames(8)
	var look=target.global_position if target!=d.priest else target.interaction_point.global_position
	var dir=p.camera.global_position.direction_to(look)
	p.rotation.y=atan2(-dir.x,-dir.z)
	p.camera.rotation=Vector3(asin(dir.y),0.,0.)
	await frames(6)
	var hit=p.interaction._target(-1.,true)
	print("AIM ",target.name," hit ",hit," prompt ",p.interaction.prompt.text," at ",p.global_position-d.sanctuary.global_position)
	check(hit==target and not p.interaction.prompt.text.is_empty(),"look prompt "+str(target.name))
	snap("target_"+str(target.name))
	key(KEY_E)
	await frames(3)

func hold_skip():
	var e=InputEventKey.new()
	e.physical_keycode=KEY_ENTER
	e.keycode=KEY_ENTER
	e.pressed=true
	Input.parse_input_event(e)
	var until=elapsed+1.25
	while elapsed<until:await process_frame
	e=e.duplicate()
	e.pressed=false
	Input.parse_input_event(e)
	await frames(4)

func run():
	var f
	if "collapse" in args:
		var chapter=load("res://scenes/chapters/production_tapri_road.tscn").instantiate()
		root.add_child(chapter)
		current_scene=chapter
		var w=chapter.get_node("ForestPass")
		var loop=w.loop
		chapter.process_mode=Node.PROCESS_MODE_DISABLED
		w.position=Vector3(0,100,0)
		w.show()
		chapter.player.global_position=w.to_global(loop.ghat.standing_position(Vector2(-9,-1576.87)))
		chapter.player.global_basis=w.global_basis
		f=load(loop.CROSSING).instantiate()
		f.get_node("Grove").build(loop.ghat)
		root.add_child(f)
		f.begin(loop)
		f.age=3.99
		await frames(6)
		f.checkpoint=1
		f.retry_point=Vector3(-1.25,0,-94.)
		f.stone_guard=Vector3(-1.98,0,-87.)
		f._retry()
		f._start_run()
		var a=f.pursuit
		a.intro=true
		a.transition=-5.
		a.dive_start=Vector3(0,0,4.-a.route_end)
		a.pursuit_from=a.dive_start+Vector3.BACK*2.
		a.shot_start=f.eye.global_transform
		f.shot.make_current()
		a.diver=true
		f.body.set_process(false)
		f.player.collision_mask=0
		while f.stage!=f.Stage.FAINT:await physics_frame
		print("COLLAPSE")
		await f.chapter_prepared
	else:
		# Focused tests enter through the same sanctuary signal, without a second forest.
		var chapter=load("res://scenes/chapters/office_to_temple_escape.tscn").instantiate()
		root.add_child(chapter)
		current_scene=chapter
		var escape=chapter.get_node("TempleEscape")
		var safe=escape.safe
		safe.jungle._begin({"flags":{}})
		safe.active=true
		safe.jungle.stage=safe.jungle.Stage.HANDOFF
		safe.bike.fuel=0.
		escape.player.global_position=chapter.get_node("IntegratedTemple").to_global(Vector3(0,.63,-1.34))
		escape.player.global_rotation=Vector3.ZERO
		escape.player.velocity=Vector3.ZERO
		escape.player.reset_physics_interpolation()
		escape.player.camera.make_current()
		safe.jungle.checkpoint.activate(escape.CP.CP5)
		escape.temple.loop.onward_seen=true
		safe.jungle.checkpoint.activate(escape.CP.CP6)
		escape.started=true
		chapter.get_node("SacredSanctuary").wake_after_collapse()
	d=current_scene.get_node("SacredSanctuary").director
	s=d.Stage
	# Manual review uses the same production entry. No test inputs, auto-quit or time scaling.
	if "review" in args:
		return
	process_frame.connect(sample)
	await wait_stage(s.TEMPLE_AWAKENING,1.)
	check(d.locked and d.priest.position==d.model.BEDSIDE,"bedside start")
	if "retry" in args:
		await hold_skip()
		check(d.stage==s.TEMPLE_AWAKENING,"first-view skip unavailable")
	await wait_stage(s.BHAKSHI_BACKSTORY,70.)
	var start=elapsed
	await wait_stage(s.PRESENT,96.)
	check(abs(elapsed-start-94.)<.35 and d.seen_panels==[0,1,2,3,4,5,6,7] and d.comic==null,"94s history and release "+str(elapsed-start))
	await wait_stage(s.PRIEST_DIALOGUE)
	snap("choices")
	key(KEY_4)
	check(d.stage==s.PRIEST_DIALOGUE,"phone question mandatory")
	for code in [KEY_2,KEY_1,KEY_3]:
		key(code)
		await wait_stage(s.ANSWER,1.)
		await wait_stage(s.PRIEST_DIALOGUE,20.)
		key(code)
		check(d.stage==s.PRIEST_DIALOGUE,"no duplicate answers")
	if "retry" in args:
		check(d.safe.jungle.retry_jungle(),"retry choices")
		await frames(6)
		check(d.stage==s.PRIEST_DIALOGUE and d.asked==[25,23,27] and d.choices.visible,"answered choices persist")
	key(KEY_4)
	await wait_stage(s.EXIT_ROOM)
	check(d.priest.position.is_equal_approx(d.model.BEDSIDE),"entire warning beside bed")
	await wait_stage(s.GET_OUT_OF_BED,9.)
	check(d.behind_wall and d.priest.transform.is_equal_approx(d.model.home) and d.model.idle,"hidden exit then original transform and idle")
	snap("seated")
	key(KEY_E)
	await wait_stage(s.FIND_PHONE,4.)
	while d.voice.playing:await process_frame
	check(d.player.is_physics_processing() and not d.locked,"free exploration")
	snap("explore")
	var start_point=d.player.global_position
	Input.action_press("move_forward")
	await frames(19)
	Input.action_release("move_forward")
	check(start_point.distance_to(d.player.global_position)>.18,"walking after standing")
	await frames(10)
	await aim(d.seva.phone,Vector3(-7.28,.62,-1.54))
	await wait_stage(s.PHONE_INTERACTION,1.)
	while d.age<11.:await process_frame
	check(d.props.contact.text=="No Network" and d.props.status.text=="Unable to connect" and d.props.tap_count==10,"phone call failed")
	await wait_stage(s.TALK_TO_PRIEST)
	while d.voice.playing:await process_frame
	check(d.props.phone.transform.is_equal_approx(d.props.table) and not d.locked,"phone returned and controls")
	await aim(d.priest,Vector3(-.62,.62,-11.29))
	await wait_stage(s.OFFER,2.)
	check(d.safe.state.quantity(&"lighter")==0,"lighter not granted early")
	await wait_stage(s.LIGHT_DIYAS)
	check(d.safe.state.quantity(&"lighter")==1 and not d.props.lighter.visible,"one lighter in inventory after handover")
	var ids=[2,3,4,1,0,5,6,7,8]
	for i in ids:
		var lamp=d.seva.get_node(NodePath(d.TASKS[i]))
		var at=lamp.position
		at.y=.62
		if i>=5:at=[Vector3(6.06,0,5.5),Vector3(-5.56,0,2.80),Vector3(-6.90,0,4.05),Vector3(-5.56,0,5.35)][i-5]
		elif i==4:at=Vector3(1.23,.61,-11.62)
		else:at.x-=signf(at.x)*.79
		await aim(lamp,at)
		await wait_stage(s.IGNITING,1.)
		var before=d.seva.lit.size()
		while d.age<.79:await process_frame
		check(d.props.tip.is_visible_in_tree() and not d.seva.flames[lamp.name].visible,"ignition before wick")
		while d.age<1.95:await process_frame
		check(not d.props.tip.visible and d.seva.flames[lamp.name].visible and d.seva.lit.size()==before,"wick burns independently")
		await wait_stage(s.DIYAS_COMPLETED if i==8 else s.LIGHT_DIYAS,4.)
		check(d.safe.state.quantity(&"lighter")==1 and lamp.collision_layer==0 and d.seva.flames[lamp.name].visible and d.seva.lit.size()==1+ids.find(i),"unique light "+str(lamp.name))
		if i==3 and "retry" in args:
			check(d.safe.jungle.checkpoint.retry(d.escape.CP.CP6),"retry two lights")
			await frames(8)
			check(d.stage==s.LIGHT_DIYAS and d.seva.lit.size()==2 and d.props.pools.size()==2,"partial lights restored")
	await wait_stage(s.INVESTIGATE,6.)
	while d.age<4.:await process_frame
	print("VOICE ",d.cue_log)
	if not "retry" in args:
		var ids_sorted=d.cue_log.duplicate()
		ids_sorted.sort()
		var expect=range(48)
		expect.erase(37)
		expect.erase(38)
		check(ids_sorted==expect,"all 46 lines once")
	check(d.stage==s.INVESTIGATE and d.player.is_physics_processing() and d.objective.text=="" and d.model.idle,"free after nine lamps")
	var v=d.visitor
	var player=d.player
	player.global_position=d.sanctuary.to_global(Vector3(.05,0.,6.76))
	player.rotation=Vector3.ZERO
	player.camera.rotation=Vector3.ZERO
	player.reset_physics_interpolation()
	await frames(110)
	check(v.next==2 and not d.locked and v.mother.visible,"voice only when looking away")
	print("GATE ",v.origin," player ",v.to_local(player.global_position))
	player.rotation.y=PI
	await wait_stage(s.AT_GATE,3.)
	check(d.locked and v.camera.current,"starts only at gate with gaze")
	var outside=true
	var contained=true
	var count=0
	var silence=false
	var vanished=false
	var close_frames=0
	var time=Time.get_ticks_usec()
	while d.stage==s.AT_GATE:
		if v.close:close_frames+=1
		if d.age>43.3 and d.age<45.95:silence=v.mother.visible and not v.witch.visible and v.speaking==-1
		if d.age>60. and d.age<62.:vanished=not v.witch.visible and not v.blink.visible and not v.mother.visible
		contained=contained and d.sanctuary.protects(player.global_position)
		outside=outside and not d.sanctuary.contains_point(v.mother.global_position)
		if v.witch.visible:outside=outside and not d.sanctuary.contains_point(v.witch.global_position) and v.face.z>v.gate
		count+=1
		await process_frame
	var rate=count*1000000./(Time.get_ticks_usec()-time)
	print("FRAMES ",count," CLOSE ",close_frames," render rate ",rate)
	check(silence and vanished and contained and outside and close_frames>0,"silent tilt, separation, close-up, disappearance")
	check(d.stage==s.SANCTUARY_FREE and not d.locked and d.visitor==null and player.camera.current and d.objective.text.is_empty(),"control returned after departure")
	await frames(45)
	var stay=current_scene
	var foot=d.player.global_position
	var yaw=d.player.rotation.y
	d.player.apply_mouse_look(Vector2(40,-22))
	Input.action_press("move_back")
	await frames(16)
	Input.action_release("move_back")
	check(d.player.global_position.distance_to(foot)>.15 and d.player.rotation.y!=yaw and d.player.interaction.is_physics_processing(),"post-objective walk, look and interaction")
	check(current_scene==stay and d.sanctuary.protects(d.player.global_position) and not stay.get_node("TempleMotherIllusion").triggered and not stay.get_node("TempleSleep").sleeping and stay.get_node("TempleHaveli").route==&"" and not d.escape.hunt.actor.visible and d.priest.transform.is_equal_approx(d.model.home),"sanctuary only, no pursuit, illusion, sleep or exit")
	check(d.safe.jungle.checkpoint.retry(d.escape.CP.CP6),"retry completion")
	await frames(9)
	check(d.stage==s.SANCTUARY_FREE and d.seva.lit.size()==9 and d.props.pools.size()==9 and not d.locked and d.safe.state.quantity(&"lighter")==1 and d.cue_log.is_empty(),"completed lights restored")
	if "retry" in args:
		check(d.safe.jungle.checkpoint.retry(d.escape.CP.CP5),"return to entry for replay")
		await frames(4)
		d.safe.jungle.checkpoint.activate(d.escape.CP.CP6)
		d.sanctuary.wake_after_collapse()
		await wait_stage(s.BHAKSHI_BACKSTORY,70.)
		await hold_skip()
		check(d.stage==s.PRIEST_DIALOGUE and d.comic==null and not root.disable_3d,"replay skip clears history and returns to choices")
		key(KEY_1)
		await wait_stage(s.PRIEST_DIALOGUE,18.)
		key(KEY_4)
		await hold_skip()
		await wait_stage(s.GET_OUT_OF_BED,9.)
		check(d.behind_wall and d.model.idle and d.priest.transform.is_equal_approx(d.model.home),"replay cannot skip priest placement")
	for k in samples:
		if not fast and DisplayServer.get_name()!="headless" and samples[k][1]>.8:print("FPS ",s.keys()[k]," ",snappedf(samples[k][0]/samples[k][1],.1))
	current_scene.queue_free()
	await frames(4)
	print("RESULT failures=",failed)
	quit(1 if failed else 0)

