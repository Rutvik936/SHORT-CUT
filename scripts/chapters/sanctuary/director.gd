extends Node
## Runs only on the Chapter 5 collapse handoff. Regular temple targets still own ray interaction.
const Lines = preload("res://scripts/chapters/sanctuary/lines.gd")
const History = preload("res://scripts/chapters/sanctuary/history.gd")
const Pose = preload("res://scripts/chapters/sanctuary/pose.gd")
const Props = preload("res://scripts/chapters/sanctuary/props.gd")
const SOUND="res://assets/temple/voices/"
const TASKS=[&"MandapEastMiddle",&"MandapWestMiddle",&"MandapWestRear",&"MandapEastRear",&"ShrineNortheast",
	&"TulsiDiya",&"DeepstambhMiddle2",&"DeepstambhMiddle4",&"DeepstambhMiddle6"]
const SEEN=&"temple_sanctuary_seen"
enum Stage { OFF, TEMPLE_AWAKENING, PRIEST_INTRODUCTION, BHAKSHI_BACKSTORY, PRESENT,
	PRIEST_DIALOGUE, ANSWER, FINAL_WARNING, EXIT_ROOM, GET_OUT_OF_BED, STAND,
	FIND_PHONE, PHONE_INTERACTION, TALK_TO_PRIEST, OFFER, LIGHT_DIYAS, IGNITING, DIYAS_COMPLETED,
	INVESTIGATE, AT_GATE, SANCTUARY_FREE, TAAVIZ, PRANAM, REST, LIE_DOWN, TRY_SLEEP,
	ASLEEP, MORNING, SURVIVED }
var finale
var visitor
var stage=Stage.OFF
var age=0.
var active=false
var asked=[]
var answer=-1
var lamp
var pass_start=-1.
var pose
var props
var comic
var canvas=CanvasLayer.new()
var black=ColorRect.new()
var lids=ColorRect.new()
var hint=Label.new()
var caption
var voice=AudioStreamPlayer.new()
var music=AudioStreamPlayer.new()
var room=AudioStreamPlayer.new()
var fx=AudioStreamPlayer.new()
var bed=AudioStreamPlayer.new()
var cast=-1
var cues=[]
var next=0
var wait_until=0.
var talking_until=0.
var hold=0.
var behind_wall=false
var previous_camera
var line_id=-1
var muted_hud=[]
var locked=false
var cue_log=[]
var base_turn=0.
var repeat_time=0.
var departure=0.
var moment=0.
var original_3d_disabled=false
var seen_panels=[]
var light_home={}
@onready var sanctuary=get_parent()
@onready var escape=sanctuary.escape
@onready var safe=escape.safe
@onready var player=safe.player
@onready var priest=sanctuary.pandit
@onready var model=priest.get_node("Pandit")
@onready var choices=priest.choices
@onready var seva=sanctuary.get_node("../TempleSeva")
@onready var hud=sanctuary.get_node("../HUD")
@onready var objective=hud.get_node("Objective")

func _ready():
	set_process(false)
	set_process_input(false)
	safe.jungle.checkpoint_prepared.connect(_register)
	escape.sanctuary_reset.connect(reset)
	process_priority=48

func _exit_tree():
	if active and stage==Stage.BHAKSHI_BACKSTORY:get_viewport().disable_3d=original_3d_disabled
	if pose==null:
		for unused in [canvas,black,lids,hint,voice,music,room,fx,bed]:unused.free()

func _register(store):
	store.register_participant(&"temple_sanctuary",capture,restore)

func _setup():
	pose=Pose.new(sanctuary)
	props=Props.new(pose,seva)
	add_child(canvas)
	canvas.layer=5
	for item in [black,lids]:
		canvas.add_child(item)
		item.mouse_filter=Control.MOUSE_FILTER_IGNORE
		item.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.color=Color.BLACK
	lids.material=ShaderMaterial.new()
	lids.material.shader=preload("res://scripts/chapters/sanctuary/waking.gdshader")
	caption=safe.subtitle.duplicate()
	canvas.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.offset_left=100
	caption.offset_right=-100
	caption.offset_bottom=-38
	caption.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_constant_override("outline_size",6)
	caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	hint.offset_bottom=-100
	hint.add_theme_constant_override("outline_size",6)
	hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for speaker in [voice,music,room,fx,bed]:
		add_child(speaker)
		speaker.bus=&"Sound Effects"
	if AudioServer.get_bus_index("Dialogue")>=0:voice.bus=&"Dialogue"
	voice.volume_db=-3.
	for id in TASKS:light_home[id]=seva.flames[id].scale

func start(saved={}):
	if active:return
	if pose==null:_setup()
	active=true
	set_process(true)
	set_process_input(true)
	canvas.show()
	moment=0.
	safe.pending_lines.clear()
	safe.subtitle.clear()
	priest.introduction_started=true
	sanctuary.pandit.choices.hide()
	for child in seva.phone.get_children():
		if child is MeshInstance3D:child.hide()
	props.phone.show()
	props.reset()
	asked=saved.get("asked",[]).duplicate()
	behind_wall=false
	seen_panels.clear()
	cue_log.clear()
	hint.text=""
	objective.text=""
	pose.look=Vector2.ZERO
	priest.choices.get_node("Text").add_theme_font_size_override("font_size",18)
	for node in [hud.get_node("Subtitle"),hud.get_node("Choices")]:
		if node.visible:
			muted_hud.append(node)
			node.hide()
	var dest=saved.get("stage",Stage.TEMPLE_AWAKENING)
	if dest<=Stage.PRIEST_DIALOGUE:
		_lock()
		model.bedside()
		pose.bed(0. if dest==Stage.TEMPLE_AWAKENING else 1.,0.,1.,0.)
		player.reset_physics_interpolation()
		_change(dest)
	elif dest==Stage.GET_OUT_OF_BED:
		_lock()
		model.rest()
		pose.bed(1.,0.,1.,0.)
		_change(dest)
	else:
		model.rest()
		player.global_transform=saved.avatar
		player.camera.transform=saved.view
		player.reset_physics_interpolation()
		seva.lit=saved.lit.duplicate()
		for id in seva.lit:props.light_wick(seva.flames[id],1.)
		seva.accepted=dest>=Stage.LIGHT_DIYAS
		if dest>=Stage.DIYAS_COMPLETED and seva.lit.size()<TASKS.size():dest=Stage.LIGHT_DIYAS
		seva.completed=dest>=Stage.DIYAS_COMPLETED
		_change(dest,true)
		if dest==Stage.INVESTIGATE:
			age=4.
			visitor.resume_search()
	_update_targets()

func _lock():
	if locked:return
	locked=true
	pose.lock()
	objective.hide()

func _free(restore_view=false):
	if not locked:return
	locked=false
	if restore_view:pose.restore_camera()
	else:pose.unlock()
	objective.show()

func capture():
	if not active:return {}
	return {"avatar":player.global_transform,"view":player.camera.transform,"stage":stage,"asked":asked.duplicate(),"lit":seva.lit.duplicate(),
		"prayed":sanctuary.get_node("../TempleReligiousInteractions").prayed,
		"vibhuti":sanctuary.get_node("../TempleReligiousInteractions").vibhuti.visible}

func restore(saved):
	if saved.is_empty():return
	escape.started=true
	sanctuary.wake_after_collapse(saved)
	var religion=sanctuary.get_node("../TempleReligiousInteractions")
	religion.prayed=saved.prayed
	religion.vibhuti.visible=saved.vibhuti
	if not saved.vibhuti:religion.vibhuti.collision_layer=0

func _save():
	safe.jungle.checkpoint.save_sanctuary()

func reset():
	if not active:return
	active=false
	if finale:
		finale.reset()
		finale.queue_free()
		finale=null
	_clear_visitor()
	_free()
	_cut()
	_drop_panels()
	props.reset()
	props.phone.hide()
	props.stow()
	seva.phone.prompt="E — Use keypad phone"
	for child in seva.phone.get_children():
		if child is MeshInstance3D:child.show()
	for id in TASKS:
		seva.flames[id].scale=light_home[id]
		seva.get_node(NodePath(id)).prompt="E — Light diya"
	for n in muted_hud:n.show()
	muted_hud.clear()
	choices.hide()
	model.rest()
	canvas.hide()
	for s in [music,room,fx,bed]:s.stop()
	stage=Stage.OFF
	set_process(false)
	set_process_input(false)

func _clear_visitor():
	if visitor:
		visitor.finish()
		visitor.queue_free()
		visitor=null

func _cut():
	voice.stop()
	caption.clear()
	cast=-1
	line_id=-1

func sound(id,db=-14.,speaker=null):
	var channel=fx if speaker==null else speaker
	channel.stream=load(id if id.begins_with("res://") else SOUND+id+".res")
	channel.volume_db=db
	channel.play()

func _say(id):
	line_id=id
	cast=1 if id in Lines.RUTVIK else (2 if id==16 else 0)
	voice.stream=load(SOUND+"%02d.res"%id)
	voice.play()
	talking_until=age+voice.stream.get_length()
	caption.show_line(["Pandit ji","Rutvik","Bhakshi"][cast]+": "+Lines.TEXT[id])
	caption.get_node("Timer").stop()
	cue_log.append(id)

func _dialogue():
	if cast!=-1 and age>=talking_until and not voice.playing:
		caption.clear()
		cast=-1
	if next<cues.size() and age>=maxf(cues[next][0],wait_until) and cast==-1:
		_say(cues[next][1])
		wait_until=talking_until+cues[next][2]
		next+=1

func _done(duration):
	return age>=duration and next==cues.size() and cast==-1 and age>=wait_until

func _drop_panels():
	if comic:
		if stage==Stage.BHAKSHI_BACKSTORY or comic.visible:get_viewport().disable_3d=original_3d_disabled
		comic.clear()
		comic.queue_free()
		comic=null
	music.stop()
	bed.stop()
	room.stop()

func _change(to,resuming=false):
	_cut()
	stage=to
	age=0.
	hold=0.
	next=0
	cues=[]
	wait_until=0.
	black.hide()
	lids.hide()
	choices.hide()
	hint.text=""
	match stage:
		Stage.TEMPLE_AWAKENING:
			lids.show()
			lids.material.set_shader_parameter("elapsed",0.)
			cues=Lines.WAKE
			sound("res://assets/audio/breathing/soft2.res",-13.,room)
		Stage.PRIEST_INTRODUCTION:
			cues=Lines.INTRO
			_start_history()
		Stage.BHAKSHI_BACKSTORY:
			black.show()
			black.modulate.a=1.
			original_3d_disabled=get_viewport().disable_3d
			get_viewport().disable_3d=true
			comic.show()
			comic.seek(0.)
			sound("res://assets/forest5/sanctuary/warm.res",-33.,music)
			_panel(0)
		Stage.PRESENT:
			_drop_panels()
			black.show()
			black.modulate.a=1.
			cues=Lines.RETURN
		Stage.PRIEST_DIALOGUE:_options()
		Stage.ANSWER:
			cues=[[0.,answer, .76],[0.,answer+1,.65]]
		Stage.FINAL_WARNING:
			cues=Lines.WARNING
		Stage.EXIT_ROOM:
			departure=0.
		Stage.GET_OUT_OF_BED:
			hint.text="[E] Get out of bed"
		Stage.FIND_PHONE:
			objective.text="Find a phone inside the temple."
		Stage.PHONE_INTERACTION:
			cues=Lines.PHONE
			props.tap_count=0
		Stage.TALK_TO_PRIEST:
			objective.text="Talk to Pandit ji."
		Stage.OFFER:
			pass_start=-1.
			cues=Lines.HELP
			model.speak()
			base_turn=priest.rotation.y
			previous_camera=player.camera.global_transform
		Stage.LIGHT_DIYAS:
			objective.text="Light the diyas: %d/%d"%[seva.lit.size(),TASKS.size()]
		Stage.DIYAS_COMPLETED:
			objective.text="Objective Completed"
			if not resuming:_say(47)
		Stage.INVESTIGATE,Stage.AT_GATE,Stage.SANCTUARY_FREE:
			objective.text=""
	if stage>=Stage.SANCTUARY_FREE:
		if not finale:
			finale=preload("res://scripts/chapters/sanctuary/finale.gd").new()
			add_child(finale)
			finale.setup(self)
		finale.enter(stage)
	if not visitor and stage in [Stage.LIGHT_DIYAS,Stage.DIYAS_COMPLETED,Stage.INVESTIGATE]:
		visitor=preload("res://scripts/chapters/sanctuary/visitor.gd").new()
		sanctuary.add_child(visitor)
		visitor.setup(self)
	_update_targets()

func _update_targets():
	seva.phone_available=stage in [Stage.FIND_PHONE,Stage.TALK_TO_PRIEST,Stage.LIGHT_DIYAS,Stage.DIYAS_COMPLETED,Stage.INVESTIGATE,Stage.SANCTUARY_FREE]
	seva._set_target(seva.phone,seva.phone_available)
	for id in TASKS:
		var target=seva.get_node(NodePath(id))
		target.prompt="E – Light Diya"
		seva._set_target(target,stage==Stage.LIGHT_DIYAS and not seva.lit.has(id))

func _start_history():
	comic=History.new()
	canvas.add_child(comic)
	canvas.move_child(comic,1)
	comic.hide()

func _panel(index):
	seen_panels.append(index)
	_say([10,11,12,13,14,15,17,18][index])
	match index:
		0:sound("village",-25.,room)
		2:room.stop()
		3:sound("embers",-29.,room)
		4:
			sound("crowd",-21.,bed)
			sound("embers",-20.,room)
		5:
			bed.stop()
			sound("embers",-16.,room)
		6:sound("res://assets/audio/forest/wind0.ogg",-29.,room)
		7:room.stop()

func _history(last):
	var before=comic.panel
	comic.seek(age)
	if comic.panel!=before:_panel(comic.panel)
	if last<63.84 and age>=63.84:_say(16)
	if last<66.5 and age>=66.5:
		room.stop()
		music.stop()
	if last<88.6 and age>=88.6:sound("res://assets/forest5/bell.res",-21.)
	if age>=94.:_change(Stage.PRESENT)

func _options():
	var rows=PackedStringArray()
	for i in 3:
		var id=23+i*2
		if not asked.has(id):rows.append("[%d]  "%(i+1)+Lines.TEXT[id])
	if 23 in asked:rows.append("[4]  Continue")
	choices.get_node("Text").text="\n\n".join(rows)
	choices.show()

func _input(event):
	if not active or not locked:return
	if finale and finale.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if stage==Stage.GET_OUT_OF_BED and event is InputEventMouseMotion:
		pose.look-=event.screen_relative*player.mouse_sensitivity
		pose.look=pose.look.clamp(Vector2(-.55,-.55),Vector2(.55,.31))
	elif event is InputEventKey and event.pressed and not event.echo:
		var key=event.physical_keycode if event.physical_keycode else event.keycode
		if stage==Stage.PRIEST_DIALOGUE:
			var id=23+2*(key-KEY_1)
			if key>=KEY_1 and key<=KEY_3 and id not in asked:
				answer=id
				_change(Stage.ANSWER)
			elif key==KEY_4 and 23 in asked:_change(Stage.FINAL_WARNING)
		elif stage==Stage.GET_OUT_OF_BED and event.is_action_pressed("interact"):_change(Stage.STAND)
		else:return
	else:return
	get_viewport().set_input_as_handled()

func talk_prompt():
	if stage==Stage.SANCTUARY_FREE and player.global_position.distance_to(priest.global_position)<=1.55:return "E – Talk"
	if stage==Stage.TALK_TO_PRIEST and not voice.playing and player.global_position.distance_to(priest.global_position)<=1.55:return "[E] Talk to Pandit ji"
	return ""

func talk():
	if locked or talk_prompt().is_empty():return
	_lock()
	_change(Stage.TAAVIZ if stage==Stage.SANCTUARY_FREE else Stage.OFFER)

func near_phone():
	return player.camera.global_position.distance_to(props.phone.global_position)<=1.5

func use(target):
	if locked or voice.playing or not sanctuary.protects(player.global_position) or target.collision_layer==0:return
	if target==seva.phone and near_phone():
		if stage!=Stage.FIND_PHONE:
			props.display("No Network","Unable to connect")
			repeat_time=4.
			return
		_lock()
		_change(Stage.PHONE_INTERACTION)
	elif stage==Stage.LIGHT_DIYAS and safe.state.quantity(&"lighter")==1 and target.name in TASKS and not seva.lit.has(target.name):
		lamp=target
		_lock()
		_change(Stage.IGNITING)

func _offer():
	var face=priest.global_position.direction_to(player.global_position)
	var target=atan2(face.x,face.z)
	var w=smoothstep(0.,1.2,age)*(1.-smoothstep(19.,21.,age))
	if line_id==45 and pass_start<0.:pass_start=age
	var passing=age-pass_start if pass_start>=0. else -1.
	var yaw=lerp_angle(base_turn,target,w)
	var at=previous_camera.origin.direction_to(priest.global_position+Vector3.UP*1.49)
	player.camera.global_transform=Transform3D(previous_camera.basis.slerp(Basis.looking_at(at),w),previous_camera.origin)
	model.pose(0.,cast==0,.12,0.,0.,yaw-base_turn,-1.)
	if passing>=0. and passing<3.88:
		props.handover(model,passing,player.camera.global_transform)
	elif passing>=3.88 and not seva.accepted:
		props.stow()
		seva.accepted=safe.state.grant_item(&"lighter",1,&"pandit_ji_lighter") or safe.state.quantity(&"lighter")==1
	if _done(21.5) and seva.accepted:
		model.rest()
		_free(true)
		_change(Stage.LIGHT_DIYAS)
		_save()

func _exit(dt):
	departure+=dt
	model.pose(dt,false,0.,0.,0.,0.,departure)
	if departure<model.WALK:return
	# Every extreme of the departing actor must be outside the frustum and behind masonry.
	var cam=player.camera
	var origin=cam.global_position
	var space=player.get_world_3d().direct_space_state
	for x in [-.44,.44]:
		for y in [.08,1.73]:
			for z in [-.27,.27]:
				var edge=priest.global_position+Vector3(x,y,z)
				if cam.is_position_in_frustum(edge):return
				var ray=PhysicsRayQueryParameters3D.create(origin,edge,1,[priest.get_rid(),player.get_rid()])
				var hit=space.intersect_ray(ray)
				if hit.is_empty() or hit.collider.name!=&"Walls":return
	behind_wall=true
	model.rest()
	Engine.set_meta(SEEN,true)
	_change(Stage.GET_OUT_OF_BED)
	_save()

func _skip(dt):
	if not Engine.get_meta(SEEN,false):return
	if stage not in [Stage.TEMPLE_AWAKENING,Stage.PRIEST_INTRODUCTION,Stage.BHAKSHI_BACKSTORY,Stage.PRESENT,Stage.FINAL_WARNING]:return
	hold=hold+dt if Input.is_key_pressed(KEY_ENTER) else 0.
	if hold<1.:return
	if stage==Stage.FINAL_WARNING:
		_change(Stage.EXIT_ROOM)
	else:
		_drop_panels()
		_change(Stage.PRIEST_DIALOGUE)

func _process(dt):
	if not active:return
	var last=age
	age+=dt
	moment+=dt
	if repeat_time>0.:
		repeat_time-=dt
		if repeat_time<=0.:props.glass.mesh.material.albedo_color=Color.BLACK
	seva.phone.prompt="[E] Use Phone" if near_phone() else ""
	for id in props.pools:
		if id.visible:props.pools[id].light_energy=.58+.032*sin(9.*moment+id.position.z)
	_dialogue()
	_skip(dt)
	if finale and stage>=Stage.SANCTUARY_FREE:
		finale.tick(dt)
		return
	if stage>=Stage.TEMPLE_AWAKENING and stage<=Stage.GET_OUT_OF_BED:
		var wake=stage==Stage.TEMPLE_AWAKENING
		var sit=smoothstep(10.,15.6,age) if wake else 1.
		pose.bed(sit,0.,smoothstep(5.,8.5,age) if wake else 1.,moment)
		if stage<Stage.EXIT_ROOM:
			var lower=1.-sit
			var serious=0.
			if stage==Stage.PRIEST_INTRODUCTION:serious=smoothstep(21.,26.,age)*(1.-smoothstep(28.,31.,age))
			if stage==Stage.FINAL_WARNING:serious=smoothstep(11.,14.,age)*(1.-smoothstep(18.,20.,age))
			var reassure=smoothstep(17.,19.,age)*(1.-smoothstep(23.,25.,age)) if stage==Stage.PRESENT else 0.
			model.pose(dt,cast==0,lower,serious,reassure,2.21-model.home.basis.get_euler().y,-1.)
	match stage:
		Stage.TEMPLE_AWAKENING:
			lids.visible=age<8.1
			lids.material.set_shader_parameter("elapsed",age)
			if last<10. and age>=10.:sound("res://assets/audio/breathing/strain1.res",-15.)
			if _done(19.5):_change(Stage.PRIEST_INTRODUCTION)
		Stage.PRIEST_INTRODUCTION:
			if age>=35. and cast==-1 and next==cues.size():
				black.show()
				black.modulate.a=smoothstep(35.,36.5,age)
			if _done(36.5):_change(Stage.BHAKSHI_BACKSTORY)
		Stage.BHAKSHI_BACKSTORY:_history(last)
		Stage.PRESENT:
			black.modulate.a=1.-smoothstep(0.,1.1,age)
			if _done(31.5):
				_change(Stage.PRIEST_DIALOGUE)
				_save()
		Stage.ANSWER:
			if _done(0.):
				asked.append(answer)
				_change(Stage.PRIEST_DIALOGUE)
				_save()
		Stage.FINAL_WARNING:
			if _done(40.):_change(Stage.EXIT_ROOM)
		Stage.EXIT_ROOM:_exit(dt)
		Stage.STAND:
			pose.bed(1.,age,1.,moment)
			if age>=2.:
				_free()
				_change(Stage.FIND_PHONE)
				_say(36)
				_save()
		Stage.PHONE_INTERACTION:
			props.pickup(age,sound)
			if last<9. and age>=9.:sound("fail",-16.)
			if _done(21.):
				_free(true)
				_change(Stage.TALK_TO_PRIEST)
				_say(41)
				_save()
		Stage.OFFER:
			model.phase+=dt
			_offer()
		Stage.IGNITING:
			var wick=seva.flames[lamp.name]
			if last<.605 and age>=.605:sound("click",-9.)
			props.ignite(wick,age)
			if age>=2.5:
				props.stow()
				if not wick.visible or not props.pools.has(wick):
					_free(true)
					_change(Stage.LIGHT_DIYAS)
					return
				seva.lit[lamp.name]=true
				seva.diya_lit.emit(lamp.name)
				_free(true)
				seva.completed=seva.lit.size()==TASKS.size()
				_change(Stage.DIYAS_COMPLETED if seva.completed else Stage.LIGHT_DIYAS)
				_save()
		Stage.DIYAS_COMPLETED:
			if last<2. and age>=2.:objective.text=""
			if age>=3. and cast==-1:
				_change(Stage.INVESTIGATE)
				_save()
		Stage.INVESTIGATE:
			if visitor.investigate(age,dt):
				_lock()
				_change(Stage.AT_GATE)
				visitor.begin()
		Stage.AT_GATE:
			visitor.play(age)
			if age>=63.:
				_clear_visitor()
				_free()
				_change(Stage.SANCTUARY_FREE)
				_save()
