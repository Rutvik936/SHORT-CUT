extends "res://tests/temple_expansion_check.gd"
## Render the final handoff with -- capture, or include the mother's entire gate performance with -- gate.
var stage_time=0.
var pov=true
var peak_step=0.
var eye=null
var timing=[]

func snap(tag):
	if "capture" not in args or DisplayServer.get_name()=="headless" or shots.has(tag):return
	shots[tag]=true
	DirAccess.make_dir_recursive_absolute("res://.godot/temple-end")
	root.get_texture().get_image().save_png("res://.godot/temple-end/"+tag+".png")

func sample():
	if not is_instance_valid(d):return
	var dt=d.get_process_delta_time()
	if fast and d.cast!=-1 and d.age>=d.talking_until:d.voice.stop()
	elapsed+=dt
	if last!=d.stage:
		print("STAGE ",s.keys()[d.stage]," at ",elapsed," previous ",elapsed-stage_time)
		if last==s.ASLEEP:timing.append(elapsed-stage_time)
		if last==s.PRANAM:check(abs(elapsed-stage_time-6.)<.3,"six seconds for pranam")
		stage_time=elapsed
		last=d.stage
	if not d.finale:return
	pov=pov and d.player.camera.current and not d.player.camera.get_cull_mask_value(19)
	var t=d.age
	match d.stage:
		s.TAAVIZ:
			if t>2.:snap("talk")
			if d.pass_start>=0.:
				var p=t-d.pass_start
				if p>1.28:snap("offer")
				if p>2.:snap("take")
				if p>2.75:snap("reward")
		s.PRANAM:
			if t>3.09:snap("pranam")
			if t>4.85:snap("bow")
		s.LIE_DOWN:
			if eye!=null:peak_step=maxf(peak_step,d.player.camera.global_position.distance_to(eye))
			eye=d.player.camera.global_position
			if t>2.96:snap("sit")
			if t>4.68:snap("bed")
			if t>7.2:snap("black")
		s.TRY_SLEEP:
			if t>1.3:snap("awake"+str(d.finale.attempt))
			if d.finale.closure>.48 and d.finale.bar.visible:snap("lids")
		s.MORNING:
			if t>9.6:snap("open")
			if t>11.9:snap("morning")
			if t>15.4:snap("hold")
		s.SURVIVED:
			if t>.76:snap("survived")

func run():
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
	escape.player.velocity=Vector3.ZERO
	escape.player.reset_physics_interpolation()
	escape.player.camera.make_current()
	safe.jungle.checkpoint.activate(escape.CP.CP5)
	escape.temple.loop.onward_seen=true
	safe.jungle.checkpoint.activate(escape.CP.CP6)
	escape.started=true
	chapter.get_node("SacredSanctuary").wake_after_collapse()
	d=chapter.get_node("SacredSanctuary").director
	s=d.Stage
	process_frame.connect(sample)
	d.pose.bed(1.,2.1,1.,0.)
	d.model.rest()
	d._free()
	safe.state.grant_item(&"lighter",1,&"pandit_ji_lighter")
	for id in d.TASKS:
		d.seva.lit[id]=true
		d.props.light_wick(d.seva.flames[id],1.)
	d.seva.completed=true
	if "gate" in args:
		d._change(s.DIYAS_COMPLETED)
		await wait_stage(s.INVESTIGATE,8.)
		d.player.global_position=d.sanctuary.to_global(Vector3(.05,0.,6.76))
		d.player.rotation.y=PI
		d.player.camera.rotation=Vector3.ZERO
		await wait_stage(s.AT_GATE,18.)
		await wait_stage(s.SANCTUARY_FREE,65.)
	else:d._change(s.SANCTUARY_FREE)
	if "play" in args:
		d.player.global_position=d.sanctuary.to_global(Vector3(-.62,.62,-11.29))
		d.player.rotation.y=.932
		d.player.camera.rotation=Vector3(-.22,0.,0.)
		d.player.reset_physics_interpolation()
		return
	if "carry" in args:safe.state.grant_item(&"taaviz",1,&"tapri_taaviz")
	await frames(10)
	check(not d.locked and d.finale.mattress.collision_layer==0,"return to priest before bed")
	var a=d.sanctuary.to_global(Vector3(0.,1.,7.5))
	var hit=d.player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,a+Vector3.BACK,1,[d.player.get_rid()]))
	check(not hit.is_empty() and hit.collider.name=="ClosedForNight","unfinished exit blocked")
	await aim(d.priest,Vector3(-.62,.62,-11.29))
	await wait_stage(s.TAAVIZ,2.)
	key(KEY_E)
	await wait_stage(s.PRANAM,35.)
	check(safe.state.quantity(&"taaviz")==2 and d.locked,"two charges and no double interaction")
	await wait_stage(s.REST,15.)
	check(d.cue_log.slice(-5)==[48,49,50,51,52] and d.model.idle and not d.locked and d.talk_prompt()=="","conversation once and control restored")
	check(d.player.is_physics_processing() and d.objective.text=="Get some rest.","rest objective")
	if "retry" in args:
		check(safe.jungle.checkpoint.retry(escape.CP.CP6),"restore rest checkpoint")
		await frames(15)
		check(d.stage==s.REST and safe.state.quantity(&"taaviz")==2 and d.talk_prompt()=="","no repeated gifts after restore")
	if "review" in args:return
	await aim(d.finale.mattress,Vector3(7.02,.62,-1.54))
	await wait_stage(s.LIE_DOWN,2.)
	await wait_stage(s.TRY_SLEEP,12.)
	print("BED max camera step ",peak_step)
	check(peak_step<.28,"continuous camera to bed")
	var f=d.finale
	for n in 4:
		while not f.bar.visible and d.age<12.:await process_frame
		check(d.stage==s.TRY_SLEEP and f.attempt==n and f.bar.visible,"attempt "+str(n+1))
		if n==0:
			var e=InputEventKey.new()
			e.physical_keycode=KEY_E
			e.pressed=true
			root.push_input(e)
			root.push_input(e)
			e.echo=true
			root.push_input(e)
			check(f.progress==1,"held key and echoes ignored")
			await frames(185)
			check(f.progress==0 and f.closure<.05 and f.attempt==0,"decay reopens eyes and allows retry")
			e.echo=false
			e.pressed=false
			root.push_input(e)
		for i in f.PRESSES[n]:
			if d.stage!=s.TRY_SLEEP:break
			key(KEY_E)
			await frames(13)
		check(d.stage==(s.ASLEEP if n<3 else s.MORNING),"balanced tap count "+str(f.PRESSES[n]))
		if n<3:
			check(f.closure==1. and not f.bar.visible,"complete darkness")
			await wait_stage(s.TRY_SLEEP,7.)
	await wait_stage(s.SURVIVED,23.)
	await frames(40)
	check(timing.size()==3 and abs(timing[0]-3.)<.1 and abs(timing[1]-4.)<.1 and abs(timing[2]-5.)<.1,"dark holds 3, 4, 5 seconds")
	check(d.cue_log.slice(-5)==[53,54,55,56,57] and pov,"first person and all wake lines once")
	check(chapter.get_node("TempleHaveli").route==&"" and not chapter.get_node("TempleDawn").active and not escape.hunt.actor.visible,"no attack, daylight exit or Haveli")
	check(f.card.visible and not d.player.is_physics_processing(),"ending card")
	check(safe.state.apply_damage(1000.,true) and safe.state.quantity(&"taaviz")==1,"first fatal strike absorbed")
	await frames(140)
	check(safe.state.apply_damage(1000.,true) and safe.state.quantity(&"taaviz")==0,"second fatal strike absorbed")
	var button=f.card.find_children("*","Button",true,false)[0]
	check(button.has_focus(),"menu button focus")
	key(KEY_ENTER)
	await frames(10)
	check(current_scene!=null and current_scene.scene_file_path=="res://scenes/ui/main_menu.tscn","production menu")
	print("RESULT failures=",failed)
	quit(1 if failed else 0)
