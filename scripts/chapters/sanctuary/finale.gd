extends Node
## The sanctuary director owns the clock, voice queue, interaction locks and checkpoints.
const PRESSES = [10,20,30,45]
const LOSS = [.55,1.2,2.1,3.2]
const DARK = [3.,4.,5.]
const MENU = "res://scenes/ui/main_menu.tscn"
var d
var s
var pose
var mattress
var pair
var eyes
var bar
var card
var start_player
var idol
var attempt=0
var progress=0.
var closure=0.
var last_press=0.
var down=false
var next_breath=0.
var final_closure=0.
var granted=false
var normal_db
var night_view
var morning
var sunlight
var hud_shown=false
var menu_requested=false

func setup(director):
	d=director
	s=d.Stage
	pose=d.pose
	name="TempleFinale"
	mattress=d.sanctuary.get_node("../TempleSleep/Mattress")
	idol=d.sanctuary.get_node("../TempleReligiousInteractions/HanumanPrayer")
	normal_db=d.safe.jungle.ambience.volume_db
	# Block only the unfinished exit. No input or geometry changes in older routes.
	var barrier=StaticBody3D.new()
	barrier.name="ClosedForNight"
	var block=CollisionShape3D.new()
	block.shape=BoxShape3D.new()
	block.shape.size=Vector3(18.,4.,.14)
	barrier.add_child(block)
	add_child(barrier)
	barrier.global_position=d.sanctuary.to_global(Vector3(0,1.5,8.08))
	eyes=ColorRect.new()
	d.canvas.add_child(eyes)
	d.canvas.move_child(eyes,d.black.get_index()+1)
	eyes.mouse_filter=Control.MOUSE_FILTER_IGNORE
	eyes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	eyes.material=ShaderMaterial.new()
	eyes.material.shader=preload("res://scripts/chapters/sanctuary/sleep_lids.gdshader")
	eyes.hide()
	bar=ProgressBar.new()
	d.canvas.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_left=-118
	bar.offset_right=118
	bar.offset_top=-86
	bar.offset_bottom=-82
	bar.show_percentage=false
	bar.max_value=1.
	bar.step=.001
	for key in ["background","fill"]:
		var style=StyleBoxFlat.new()
		style.bg_color=Color(.12,.105,.08,.9) if key=="background" else Color("#f1d8ae")
		bar.add_theme_stylebox_override(key,style)
	bar.hide()

func reset():
	mattress.collision_layer=0
	if pair:pair.hide()
	if morning:pose.cam.environment=night_view
	if card:
		card.queue_free()
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	if hud_shown:d.hud.show()
	eyes.queue_free()
	bar.queue_free()
	d.safe.jungle.ambience.volume_db=normal_db
	d.black.modulate.a=1.
	d.black.hide()
	pose.look=Vector2.ZERO

func enter(stage):
	d.seva._set_target(mattress,stage==s.REST)
	match stage:
		s.TAAVIZ:
			d.model.speak()
			d.pass_start=-1.
			d.cues=[[.27,48,.55],[0.,49,.48],[0.,50,.38],[0.,51,.35]]
			pair=preload("res://scripts/chapters/sanctuary/taaviz_pair.gd").new()
			add_child(pair)
			pair.hide()
		s.PRANAM:
			d.model.rest()
			d.cues=[[.12,52,.1]]
		s.REST:
			d.objective.text="Get some rest."
		s.LIE_DOWN:
			start_player=d.player.global_transform
			pose.look=Vector2.ZERO
			pose.cam.set_cull_mask_value(17,false)
			hud_shown=d.hud.visible
			d.hud.hide()
			loop_ambience(d.room,"wind0",-32.)
			loop_ambience(d.bed,"night0",-30.)
		s.TRY_SLEEP:
			progress=0.
			last_press=0.
			down=false
			next_breath=0.
			eyelids(1.)
			d.cues=[[.55,53+attempt,.12]]
		s.ASLEEP:
			bar.hide()
			eyelids(1.)
		s.MORNING:
			bar.hide()
			final_closure=closure
			eyelids(closure)
			d.cues=[[11.,57,0.]]
			night_view=pose.cam.environment
			morning=d.sanctuary.get_node("../WorldEnvironment").environment.duplicate()
			morning.background_mode=Environment.BG_COLOR
			morning.background_color=Color("#ffedc4")
			morning.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
			morning.ambient_light_color=Color(1.,.86,.71)
			morning.ambient_light_energy=.84
			morning.fog_enabled=false
			sunlight=DirectionalLight3D.new()
			add_child(sunlight)
			sunlight.rotation_degrees=Vector3(-29.,61.,0.)
			sunlight.light_color=Color(1.,.773,.49)
			sunlight.light_energy=0.
			sunlight.shadow_enabled=false
		s.SURVIVED:
			eyes.hide()
			d.room.stop()
			d.bed.stop()
			d.music.stop()
			d.black.show()
			d.black.modulate.a=1.
			ending()

func loop_ambience(channel,clip,db):
	channel.stream=load("res://assets/audio/forest/"+clip+".ogg").duplicate()
	channel.stream.loop=true
	channel.volume_db=db
	channel.play()

func handle_input(event):
	if d.stage!=s.TRY_SLEEP or not event is InputEventKey:return false
	if (event.physical_keycode if event.physical_keycode else event.keycode)!=KEY_E:return false
	if event.echo:return true
	if event.pressed and not down and bar.visible:
		last_press=d.age
		progress=minf(progress+1.,PRESSES[attempt])
		bar.value=progress/PRESSES[attempt]
		if progress>=PRESSES[attempt]:
			d._change(s.MORNING if attempt==3 else s.ASLEEP)
	down=event.pressed
	return true

func tick(dt):
	var t=d.age
	match d.stage:
		s.TAAVIZ:handover(t,dt)
		s.PRANAM:pranam(t)
		s.LIE_DOWN:
			lie_down(t)
			if t>=4.8:
				d.black.show()
				d.black.modulate.a=smoothstep(4.8,6.8,t)
			if t>=9.8:d._change(s.TRY_SLEEP)
		s.TRY_SLEEP:
			sleep_pose(t)
			if t>=next_breath:
				var breaths=["soft3","strain1","strain2","pant2"]
				d.sound("res://assets/audio/breathing/"+breaths[attempt]+".res",-20.+attempt*2.)
				next_breath=t+maxf(4.7-attempt*.6,d.fx.stream.get_length()+.25)
			if d._done(1.):
				bar.show()
				d.hint.text="Repeatedly press E to fall asleep."
				# Sustained tapping at two presses/second earns full credit.
				if t-last_press>.6:progress=maxf(0.,progress-dt*LOSS[attempt])
			bar.value=progress/PRESSES[attempt]
			var target=bar.value*(.86 if attempt==3 else 1.)
			eyelids(1.-smoothstep(0.,.62,t) if t<.62 else lerpf(closure,target,1.-exp(-12.*dt)))
		s.ASLEEP:
			if t>=DARK[attempt]:
				attempt+=1
				d._change(s.TRY_SLEEP)
		s.MORNING:dawn(t,dt)

func handover(t,dt):
	var home=d.model.home.basis.get_euler().y
	var face=d.priest.global_position.direction_to(d.player.global_position)
	var w=smoothstep(0.,.93,t)
	var yaw=lerp_angle(home,atan2(face.x,face.z),w)
	var eye=pose.start_cam
	var at=eye.origin.direction_to(d.priest.global_position+Vector3.UP*1.47)
	eye.basis=eye.basis.slerp(Basis.looking_at(at),w)
	pose.cam.global_transform=eye
	d.model.pose(dt,d.cast==0,.09,.15,0.,yaw-home,-1.)
	if d.line_id==50 and d.pass_start<0.:d.pass_start=t
	if d.pass_start<0.:return
	var phase=t-d.pass_start
	if phase<3.88:d.props.handover(d.model,phase,eye,pair)
	else:pair.hide()
	if phase>=2.1 and not granted:
		granted=true
		# Any unused charge from the tapri counts toward the existing two-slot cap.
		var state=d.safe.state
		var space=state.item_capacity(&"taaviz")-state.quantity(&"taaviz")
		if space>0:state.grant_item(&"taaviz",mini(2,space),&"sanctuary_final_pair")
		d.hint.text="Taaviz acquired ×2"
	if phase>=4.6 and not d.hint.text.is_empty():d.hint.text=""
	if d._done(0.) and phase>=4.6:
		d.previous_camera=eye
		d._change(s.PRANAM)

func pranam(t):
	var eye=d.previous_camera
	var turn=smoothstep(0.,2.,t)
	var join=smoothstep(2.,3.,t)*(1.-smoothstep(5.,6.,t))
	var bow=smoothstep(3.,5.,t)*(1.-smoothstep(5.,6.,t))
	var toward=eye.origin.direction_to(idol.global_position+Vector3.UP*.16)
	var facing=eye.basis.slerp(Basis.looking_at(toward),turn)
	var yaw=facing.get_euler().y
	d.player.global_rotation=Vector3(0,yaw,0)
	pose.cam.global_transform=Transform3D(facing*Basis(Vector3.RIGHT,-.276*bow),eye.origin-Vector3.UP*.135*bow)
	pose._spine(Vector3(0,.926-.045*bow,0),Basis.IDENTITY,Basis(Vector3.RIGHT,-.21*bow))
	for i in 2:
		var side=i*2.-1.
		var palm=Basis(Vector3.UP,side*PI*.5)*Basis(Vector3.RIGHT,PI*.5-.090)
		var wrist=Vector3(side*(.021+.065*(1.-join)),1.345-.141*bow,-.369-.047*bow)
		pose.hand(i,d.player.global_transform*Transform3D(palm,wrist),join,0.)
		if join>0.:
			for j in 12:
				pose.rig.set_bone_pose_rotation(pose.body._arms[i]+3+j,Quaternion(Vector3.RIGHT,-.018))
	if d._done(6.):
		pose.cam.rotation=Vector3(asin(toward.y),0,0)
		d._free()
		d._change(s.REST)
		d._save()

func lie_down(t):
	# Walk to the existing bedside marker, then play the original rise in reverse.
	if t<1.45:
		var stand=d.sanctuary.to_global(pose.stand)
		var target=Transform3D(Basis(Vector3.UP,PI),stand)
		var weight=smoothstep(0.,1.45,t)
		d.player.global_transform=start_player.interpolate_with(target,weight)
		var seated=Transform3D(Basis.looking_at(Vector3(-.625,.03,.78).normalized()),stand+Vector3.UP*1.6)
		pose.cam.global_transform=pose.start_cam.interpolate_with(seated,weight)
	else:
		pose.bed(1.-smoothstep(3.45,4.8,t),maxf(0.,3.45-t),1.,d.moment)

func sleep_pose(t):
	var restlessness=attempt*.008
	var move=sin(d.moment*(2.+.32*attempt))
	pose.look=Vector2(.033*attempt+restlessness*move,.012*move+.07*sin(t*3.)*exp(-t))
	pose.bed(0.,0.,1.,d.moment)
	if attempt==3:
		var weight=smoothstep(0.,1.1,t)
		pose.arm(1,Transform3D(Basis(Vector3.UP,-1.22),Vector3(.24,.47,-.13).lerp(Vector3(.115,.599+.014*move,.072),weight)),.27)

func eyelids(value):
	closure=value
	eyes.show()
	eyes.material.set_shader_parameter("closed",value)

func dawn(t,dt):
	var hush=smoothstep(2.,5.,t)
	eyelids(lerpf(final_closure,1.,smoothstep(0.,2.,t)) if t<2. else 1.-smoothstep(8.,11.,t))
	d.safe.jungle.ambience.volume_db=lerpf(normal_db,-80.,hush)
	if t<5.:
		d.room.volume_db=lerpf(-32.,-80.,hush)
		d.bed.volume_db=lerpf(-30.,-80.,hush)
		return
	if t-dt<5.:
		pose.cam.environment=morning
		loop_ambience(d.bed,"bird0",-80.)
	if t-dt<7.9 and t>=7.9:d.sound("res://assets/audio/forest/bird1.ogg",-24.,d.music)
	if t-dt<13.1 and t>=13.1:d.sound("res://assets/audio/breathing/soft1.res",-13.)
	d.bed.volume_db=lerpf(-80.,-18.,smoothstep(5.,8.,t))
	d.room.volume_db=lerpf(-80.,-29.,smoothstep(5.,8.,t))
	sunlight.light_energy=1.22*smoothstep(5.,11.,t)
	pose.look=Vector2(.11,.012*sin(d.moment*1.65))
	pose.bed(.54*smoothstep(8.,13.,t),0.,1.,d.moment)
	var opening=d.sanctuary.to_global(Vector3(4.52,1.62,-1.53))
	var view=Basis.looking_at(pose.cam.global_position.direction_to(opening))
	pose.cam.global_basis=pose.cam.global_basis.slerp(view,smoothstep(8.,13.,t))
	if t>=17. and d._done(17.):
		d.black.show()
		d.black.modulate.a=smoothstep(17.,18.25,t)
		d.bed.volume_db=lerpf(-18.,-80.,d.black.modulate.a)
		d.room.volume_db=lerpf(-29.,-80.,d.black.modulate.a)
		if t>=18.25:d._change(s.SURVIVED)

func ending():
	card=preload("res://scripts/chapters/sanctuary/survived.gd").new()
	d.canvas.add_child(card)
	card.menu_requested.connect(return_to_menu)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func return_to_menu():
	if menu_requested:return
	menu_requested=true
	if get_tree().change_scene_to_file(MENU)!=OK:
		menu_requested=false
		push_error("Could not return to the main menu")
