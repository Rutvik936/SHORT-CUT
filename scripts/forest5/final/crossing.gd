extends Node3D
signal chapter_prepared(resources,run_snapshot)
enum Stage { WALK, REVEAL, HIDE, FREE, HOLD, SPRINT, FAINT, CAUGHT, RETRY, LOAD, APPEAR, TURN, HIDDEN, RHYME }
const Hunter=preload("res://scripts/forest5/final/watcher.gd")
const Room=preload("res://scripts/forest5/final/room.gd")
const Loading=preload("res://scripts/ui/parking_loading_screen.gd")
const NEXT=["res://scenes/chapters/office_to_temple_escape.tscn"]
var cover=preload("res://scripts/forest5/final/cover.gd").new()
var pursuit=preload("res://scripts/forest5/final/pursuit.gd").new()
var stone_guard=Vector3.ZERO
var score=preload("res://scripts/forest5/final/score.gd").new()
var origin_spot
var entrance_mark:Vector3
var courtyard_front:float
var aim_time=0.
var aim_from=Vector2.ZERO
var reach=0.
var cast=0.
const SOUNDS={
	"pain":preload("res://assets/audio/chase_intro/shriek.res"),
	"timber":preload("res://assets/audio/chase/fall.res"),
	"warp":preload("res://assets/audio/return/teleport.res"),
	"swish":preload("res://assets/audio/return/kick_rush.res"),
	"wood":preload("res://assets/audio/chase/wood.res"),
	"rock":preload("res://assets/audio/chase/slab.res"),
	"leaves":preload("res://assets/audio/forest/leaves0.ogg"),
	"pulse":preload("res://assets/audio/return/pulse.res"),
	"grit":preload("res://assets/audio/chase/grit.res"),
	"gone":preload("res://assets/audio/chase/gone.res"),
	"fury":preload("res://assets/audio/chase/fury.res"),
	"step":preload("res://assets/audio/forest/step2.ogg"),
	"soil":preload("res://assets/audio/forest/step1.ogg"),
	"twig":preload("res://assets/audio/forest/twig0.ogg"),
	"bush":preload("res://assets/audio/forest/bush0.ogg"),
	"cloth":preload("res://assets/audio/return/cloth.res"),
	"chime":preload("res://assets/chase_exit/bell.res"),
	"scream":preload("res://assets/audio/return/scream.res"),
	"shock":preload("res://assets/audio/return/kick_rush.res"),
	"soft":preload("res://assets/audio/breathing/soft1.res"),
	"exhale":preload("res://assets/audio/breathing/strain1.res"),
	"fall":preload("res://assets/audio/chase/fall.res")
}
@onready var grove=$Grove
@onready var shot=$Shot
@onready var overlay=$Overlay
var player
var eye
var actor
var old
var body
var start_view
var start_dir
var night
var base_fov
var bed
var watcher=Hunter.new()
var reaction=preload("res://scripts/chase/reaction.gd").new()
var breath=preload("res://scripts/forest5/breath_test.gd").new()
var mic=Room.new()
var meter=preload("res://scripts/forest5/final/indicator.gd").new()
var text=Label.new()
var dark=ColorRect.new()
var blur=ColorRect.new()
var voices=[]
var stage=Stage.WALK
var age=0.
var previous=-1.
var progress=0
var checkpoint=0
var retry_point=Vector3.ZERO
var answer=false
var start_at
var hide_at
var hold_id
var hold_start
var hold_end
var passed=false
var carried=false
var flight=false
var velocity=Vector3.ZERO
var landing=Vector3.ZERO
var stone_valid=false
@export var short_release_ending_enabled := true
var ready_to_leave=false
var release_card:Control
var lids:Array[ColorRect]=[]

func close_eyes(amount:float):
	if lids.is_empty():
		for top in [true,false]:
			var lid=ColorRect.new()
			_full(lid)
			lid.color=Color.BLACK
			lids.append(lid)
	lids[0].anchor_bottom=.57*amount
	lids[1].anchor_top=1.-.46*amount

func release_end():
	_enter_stage(Stage.LOAD)
	set_physics_process(false)
	Engine.time_scale=1.
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	release_card=preload("res://scripts/chapters/sanctuary/survived.gd").new()
	release_card.fade_seconds=.95
	overlay.add_child(release_card)
	release_card.button.disabled=true
	release_card.menu_requested.connect(_release_menu)
	await release_card.fade_finished
	ready_to_leave=true
	release_card.button.disabled=false
	release_card.button.grab_focus()

func _release_menu():
	if not ready_to_leave:return
	ready_to_leave=false
	if get_tree().change_scene_to_file(Loading.MAIN_MENU)!=OK:
		ready_to_leave=true
		push_error("Could not reopen the main menu")

var footsteps=0.
var muffle
var mix
var mask_ready=false
var next_assets={}
var origin_view
var bell_timer=0.
var scene_ready=false
var failed_stage

func _full(node):
	overlay.add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE

func begin(loop):
	old=loop.get_parent()
	player=loop.player
	eye=player.camera
	actor=loop.road.encounters.spirit
	body=player.get_node("Rutvik")
	night=loop.road.night.duplicate()
	night.fog_depth_end=49.
	shot.environment=night
	base_fov=eye.fov
	start_view=eye.global_transform
	var forward=(player.velocity if player.velocity.length()>.35 else -player.global_basis.z).slide(Vector3.UP).normalized()
	var north=-loop.road.global_basis.z
	if forward.dot(north)<.5:forward=north
	var axes=Basis.looking_at(forward,Vector3.UP)
	global_transform=Transform3D(axes,player.global_position-axes.z*7.5)
	start_dir=player.global_basis
	loop.road.phone.off()
	loop.road.audio.stop()
	old.process_mode=PROCESS_MODE_DISABLED
	for node in old.find_children("*","CanvasLayer",true,false):node.hide()
	for node in [player,actor,player.run_state,old.get_node("NightLight"),old.get_node("WorldEnvironment")]:
		node.reparent(self)
	actor.hide()
	body.encounter=null
	player.interaction.set_physics_process(false)
	player.interaction.get_node("HUD").hide()
	player.sprint_drain_policy=Callable()
	player.haveli_pull_velocity=Vector3.ZERO
	if not player.crouch_shape:player.enable_crouch(func():return true)
	player.restore_stance(false)
	_lock()
	shot.global_transform=start_view
	shot.make_current()
	eye.environment=night
	$Mandir.hide()
	loop.road.hide()
	grove.show()
	grove.wipe.reparent(self)
	grove.wipe.position=Vector3(2.17,4.9,2.63)
	bed=loop.road.reveal.forest_bed
	bed.reparent(self)
	if not bed.playing:bed.play()
	mix=AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(mix,"ForestEnding")
	if AudioServer.get_bus_index("Sound Effects")>=0:AudioServer.set_bus_send(mix,"Sound Effects")
	muffle=AudioEffectLowPassFilter.new()
	muffle.cutoff_hz=20000
	AudioServer.add_bus_effect(mix,muffle)
	bed.bus="ForestEnding"
	bed.volume_db=-10.
	for i in 14:
		var a=AudioStreamPlayer3D.new()
		add_child(a)
		a.bus="ForestEnding"
		a.max_distance=47.
		a.unit_size=4.
		voices.append(a)
	_full(reaction)
	_full(breath)
	breath.keyboard_required=true
	add_child(mic)
	overlay.add_child(meter)
	meter.mic=mic
	meter.hide()
	_full(text)
	text.anchor_top=.76
	text.anchor_bottom=.94
	text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size",21)
	text.add_theme_constant_override("outline_size",6)
	text.add_theme_color_override("font_outline_color",Color.BLACK)
	_full(blur)
	blur.material=ShaderMaterial.new()
	blur.material.shader=preload("res://scripts/forest5/final/faint.gdshader")
	blur.hide()
	_full(dark)
	dark.color=Color.BLACK
	dark.modulate.a=0.
	add_child(score)
	score.setup(self)
	add_child(pursuit)
	pursuit.prepare(self,loop.ghat.terrain.chase)
	scene_ready=true

func _exit_tree():
	var i=AudioServer.get_bus_index("ForestEnding")
	if i>=0 and muffle:AudioServer.remove_bus(i)

func sound(which,at,db):
	var a=voices.pop_front()
	voices.append(a)
	a.position=at
	a.stream=SOUNDS[which]
	a.volume_db=db
	a.pitch_scale=2.7 if which=="chime" and db< -20. else randf_range(.93,1.05)
	a.play()
	return a

func _lock():
	player.set_physics_process(false)
	player.crouch_allowed=Callable()
	player.encounter_motion_locked=true
	player.encounter_look=func(_mouse):pass
	player.velocity=Vector3.ZERO
	origin_view=eye.global_transform
	shot.global_transform=origin_view
	shot.fov=base_fov
	shot.make_current()

func _free():
	body.set_process(true)
	player.set_physics_process(true)
	player.encounter_motion_locked=false
	player.crouch_allowed=func():return true
	player.encounter_look=Callable()
	player.velocity=Vector3.ZERO
	eye.make_current()
	_enter_stage(Stage.FREE)
	if Room.opted_in and not mic.capture:mic.start()

func _enter_stage(next):
	stage=next
	body.rig.visible=stage not in [Stage.CAUGHT,Stage.FAINT] and (stage!=Stage.HOLD or hold_id==0 or eye.current)
	body.rig.get_node("OfficeShirt").visible=stage!=Stage.FREE and (stage!=Stage.HOLD or hold_id==0)
	age=0.
	previous=-1.
	text.text=""
	answer=false
	if next==Stage.HIDDEN:
		grove.stealth_light(self,true)
	if next not in [Stage.HOLD,Stage.FREE,Stage.HIDE,Stage.RHYME]:
		mic.stop()
		meter.hide()

func _input(event):
	if not scene_ready:return
	if stage==Stage.LOAD and ready_to_leave and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_release_menu()
		return
	if event is InputEventKey and reaction.key and reaction.press(event):
		answer=true
		get_viewport().set_input_as_handled()
	elif stage==Stage.RETRY and event.is_action_pressed("interact"):
		_retry()
		get_viewport().set_input_as_handled()
	elif stage==Stage.FREE and progress==3:
		if event.is_action_pressed("interact") and _can_pick():
			carried=true
			aim_from=Vector2(player.rotation.y,eye.rotation.x)
			aim_time=0.
			player.encounter_motion_locked=true
			player.encounter_look=func(_motion):pass
			sound("cloth",player.position,-14.)
			get_viewport().set_input_as_handled()
		elif carried and event.is_action_pressed("throw_prop"):
			_throw()
			get_viewport().set_input_as_handled()

func _at(t):return previous<t and age>=t

func _place(p,dt):
	player.velocity=global_basis*(p-player.position)/dt
	player.position=p

func _look(pos,target,fov):
	shot.position=pos
	shot.basis=Basis.looking_at(target-pos,Vector3.UP)
	shot.fov=fov

func _physics_process(delta):
	if not scene_ready:return
	var dt=delta/minf(1.,Engine.time_scale)
	var before=player.position
	previous=age
	age+=dt
	watcher.begin(dt)
	score.tick(dt)
	if stage in [Stage.FREE,Stage.HOLD,Stage.HIDE,Stage.RHYME]:
		mic.proximity=1.-smoothstep(1.,19.,watcher.at.distance_to(before))
		mic.update(dt)
		meter.visible=mic.capture!=null
		meter.queue_redraw()
	match stage:
		Stage.WALK:_walk(dt)
		Stage.REVEAL:_reveal()
		Stage.APPEAR:_appear(dt)
		Stage.TURN:_turn()
		Stage.HIDDEN:_hidden()
		Stage.RHYME:_rhyme()
		Stage.HIDE:_hide(dt)
		Stage.FREE:_stealth(dt)
		Stage.HOLD:_hold(dt)
		Stage.SPRINT:pursuit.run(dt)
		Stage.FAINT:pursuit.collapse(age)
		Stage.CAUGHT:_catch()
	if stage!=Stage.WALK:
		grove.update_visibility(shot if shot.current else eye,$Mandir,stage in [Stage.REVEAL,Stage.APPEAR,Stage.TURN])
	if stage in [Stage.WALK,Stage.FREE,Stage.HIDE]:
		footsteps+=player.velocity.slide(Vector3.UP).length()*dt
		if footsteps>.87:
			footsteps=0.
			sound("bush" if grove.concealed(player.position) else "soil",player.position,-19. if player.crouched else -10.)

func _walk(dt):
	var t=minf(age,6.)
	# Fixed camera axis. The near side of the trunk clears the lens by 14 cm.
	var p=Vector3(0,0,7.5-1.25*t)
	_place(p,dt)
	player.global_basis=start_dir.slerp(global_basis,smoothstep(0.,.52,t))
	body.panic_lean=.57
	body.set_process(false)
	body.gait=.94
	body.phase=fmod(1.25*t*PI/.546,TAU)
	body._process(0.)
	_look(p+Vector3(3.72,1.21,.13),p+Vector3(0,1.04,-.23),42.)
	if _at(.2):sound("exhale",p,-10.)
	if _at(2.4):sound("cloth",p,-17.)
	if t>=4. and not mask_ready:
		mask_ready=true
		$Mandir.show()
		old.hide()
		get_tree().current_scene=self
		old.queue_free()
		var pause=preload("res://scripts/ui/pause_menu.gd").new()
		pause.name="PauseMenu"
		add_child(pause)
		pause.gameplay_hud=[overlay]
		pause.setup(null,func():return stage!=Stage.LOAD,_restart_from_pause,
			func():return stage in [Stage.HIDE,Stage.FREE,Stage.HOLD,Stage.RHYME,Stage.SPRINT,Stage.RETRY],
			func():return "Reach the temple." if stage in [Stage.SPRINT,Stage.FAINT] else "Stay hidden and reach the temple.")
	if t>=6.:
		body.set_process(true)
		_enter_stage(Stage.REVEAL)
		score.play("hope")
		score.bed("warm",-32.)

func _reveal():
	var t=age
	var fly=smoothstep(3.,6.,t)-smoothstep(8.5,12.,t)
	var far_view=smoothstep(0.,2.,t)-smoothstep(11.,13.,t)
	night.fog_depth_end=49.+450.*far_view
	var p=Vector3(-1.22,1.64,3.52).lerp(Vector3(-.7,2.5,$Mandir.position.z+10.),fly)
	p.x+=1.46*(1.-smoothstep(.07,.24,fly))
	p.y+=3.7*sin(PI*fly)
	_look(p,Vector3(0,3.,$Mandir.position.z),lerpf(58.,43.,far_view))
	player.velocity=-global_basis.z*1.25*(1.-smoothstep(0.,.92,t))
	player.position.z=-.625*(1.-pow(1.-minf(t,1.),2.))
	body.panic_lean=.57-.49*smoothstep(1.,3.,t)
	if _at(4.):sound("chime",Vector3(0,3,$Mandir.position.z+2.),-12.)
	if _at(9.25):sound("exhale",player.position,-12.)
	if t>=13.:
		_enter_stage(Stage.APPEAR)
		# Measure from the front of the courtyard, not the temple doorway.
		var floor_shape=$Mandir/Collision/Floors/CourtyardAndTerrace
		courtyard_front=to_local(floor_shape.to_global(Vector3.BACK*floor_shape.shape.size.z*.5)).z
		entrance_mark=Vector3(1.48,0,courtyard_front+2.05)
		watcher.reset(self,entrance_mark)
		origin_spot=player.position
		score.bed("unease",-29.)
		score.play("arrival")
		bed.volume_db=-16.
		sound("shock",watcher.at,-6.)
		sound("bush",watcher.at,-12.)

func _appear(dt):
	var t=age
	_look(entrance_mark+Vector3(.95-.32*smoothstep(0.,6.,t),1.69,2.52),entrance_mark+Vector3(-.42,.97,-.11),56.)
	watcher.gaze=-.24
	watcher.pose()
	actor.position.y-=1.9*(1.-smoothstep(0.,.38,t))
	var laugh=smoothstep(3.72,4.35,t)*(.5+.5*sin(t*19.))
	actor._rotate("spine_03",Basis.from_euler(Vector3(.1-.077*laugh,.04,.038*laugh)))
	actor._expression(.36,laugh*.48,.18,0.)
	blur.visible=t<.44
	blur.material.set_shader_parameter("drift",.43*(1.-smoothstep(.09,.44,t)))
	# Move to the first cover while the camera is at the far end of the trail.
	_place(origin_spot.lerp(grove.HOME+HIDING_EDGE,smoothstep(.72,2.06,t)),dt)
	body.panic_lean=smoothstep(.2,.72,t)
	if _at(1.7):player.restore_stance(true)
	if t>=7.:
		score.cut()
		score.bed("")
		_enter_stage(Stage.TURN)
		score.play("turn")

func _turn():
	var t=age
	var tilt=smoothstep(.7,1.5,t)
	var head=smoothstep(1.5,3.,t)
	var shoulders=smoothstep(2.85,4.05,t)
	watcher.facing=Vector3.FORWARD.rotated(Vector3.UP,PI*shoulders)
	watcher.gaze=1.36*(head-shoulders)
	watcher.pose()
	actor._rotate("head",Basis.from_euler(Vector3(.09,watcher.gaze,-.25*tilt*(1.-shoulders))))
	if t<4.42:
		_look(entrance_mark+Vector3(.63,1.69,2.52),entrance_mark+Vector3(-.42,.97+.23*head,-.11),56.-7.*head)
	else:
		# Reverse angle excludes Rutvik and the adjacent bush.
		_look(origin_spot+Vector3(.25,1.12,-2.62),origin_spot+Vector3.UP*.65,38.)
		# Condense the off-screen walk into the empty-location insert.
		# The path bends around the large trunk. No normal patrol uses this clock.
		var u=smoothstep(4.44,5.98,t)
		var z=lerpf(entrance_mark.z,-13.75,u)
		watcher.at=Vector3(lerpf(entrance_mark.x,.35,u)-.65*exp(-pow((z+169.)/6.,2.)),0,z)
	if t>=6.:
		score.cut()
		# Clear travel velocity before the cut to the stationary crouch.
		player.velocity=Vector3.ZERO
		player.restore_stance(true)
		body.gait=0.
		body.phase=0.
		body.set_process(false)
		_enter_stage(Stage.HIDDEN)
		sound("exhale",player.position,-15.)

func _hidden():
	var t=age
	watcher.walk(grove.SEARCH_BUSH,.87,.41)
	watcher.pose()
	_crouch_pose(0.)
	_cover_shot(0.,0.,0.,0.)
	if t>=.65:_begin_hide()

# Follow the gap between the two bushes from behind Rutvik. Keep one
# camera path across the rhyme, hide input, breath hold and withdrawal.
func _cover_shot(push,duck,lean,release):
	var amount=push*(1.-release)
	var pos=Vector3(1.27,1.59,1.71).lerp(Vector3(1.23,1.44,1.71),amount)
	pos+=Vector3(-.035,-.11,-.10)*duck+Vector3(.0,-.17,-.28)*lean
	var center=Vector3(1.02,1.01,-1.16).lerp(Vector3(1.01,.99,-.46),amount)
	center.y-=.07*duck+.23*lean
	_look(grove.HOME+pos,grove.HOME+center,51.-2.*amount+10.*lean)

func _crouch_pose(duck):
	# A shift in cover is not a walking stride. Sample the body only on the
	# same physics clock as the camera. Leave both feet on the ground.
	body.gait=0.
	body._process(0.)
	var rig=body.rig
	var back=rig.get_bone_pose_rotation(1)
	var neck=rig.get_bone_pose_rotation(2)
	rig.set_bone_pose_rotation(1,back*Quaternion(Vector3.RIGHT,-.81*duck))
	rig.set_bone_pose_rotation(2,neck*Quaternion(Vector3.RIGHT,-.34*duck))

# The loud rustle on the opposite side of the gap draws her attention.
# Rutvik has ducked behind the near bush before she turns.
func _rhyme():
	var t=age
	var stop=grove.HOME+PEEK
	var remaining=watcher.at.distance_to(stop)
	var glance=(grove.SEARCH_BUSH-watcher.at).normalized()
	var yaw=watcher.facing.signed_angle_to(glance,Vector3.UP)
	watcher.walk(stop,clampf(remaining/maxf(.25,8.52-t),.22,1.38),yaw+.19*sin(1.7*t))
	watcher.facing=watcher.facing.slerp(Vector3.BACK,smoothstep(7.5,8.4,t))
	watcher.pose()
	var bend=.23*smoothstep(7.42,8.52,t)
	if bend>0.:watcher.inspect_bush(t-8.52,bend,.38)
	if _at(5.6):sound("bush",grove.SEARCH_BUSH,-14.)
	_crouch_pose(1.)
	_cover_shot(smoothstep(0.,8.52,t),1.,0.,0.)
	if t>=8.52:_begin_hold(0)

var duck_at=-1.
# Stay on opposite sides of the shrub's cover boundary.
const HIDING_EDGE=Vector3(.37,0,-.054)
const PEEK=Vector3(1.565,0,-.515)

func _begin_hide():
	_enter_stage(Stage.HIDE)
	score.bed("")
	duck_at=-1.
	body.set_process(false)
	player.restore_stance(true)
	if Room.opted_in:mic.start()

func _hide(dt):
	var t=age
	watcher.walk(grove.SEARCH_BUSH,.94,.46*cos(t*1.53))
	watcher.pose()
	if _at(.32):
		reaction.slow_motion=false
		reaction.cue.volume_db=-50.
		reaction.begin(KEY_C,shot,actor.global_position,0.)
	if answer and duck_at<0.:
		duck_at=t
		sound("bush",player.position,-14.)
	var duck=smoothstep(duck_at,duck_at+.4,t) if duck_at>=0. else 0.
	_place(grove.HOME+HIDING_EDGE+Vector3(-.09,0,.205)*duck,dt)
	_crouch_pose(duck)
	_cover_shot(0.,duck,0.,0.)
	if reaction.started and not reaction.stopped and reaction.elapsed()>=2. and (not answer or duck>=1.):
		reaction.finish(answer)
		reaction.cue.volume_db=-19.
		if not answer:
			_fail()
			return
		_enter_stage(Stage.RHYME)
		sound("twig",grove.SEARCH_BUSH,-8.)
		score.play("search")

const INSPECTION_SECONDS=3.5

func _first_search(t,leave):
	# The close look ends before the breath hold. Allow time to stand and
	# turn away while the player is still keeping quiet.
	var withdraw=hold_start+INSPECTION_SECONDS
	var settle=smoothstep(0.,hold_start,t)
	var rise=smoothstep(withdraw,withdraw+1.32,t)
	var lean=(.23+.77*settle)*(1.-rise)
	var scan=.38+.14*smoothstep(.75,2.34,t)-.22*smoothstep(2.63,3.98,t)+.17*smoothstep(4.34,5.08,t)
	if rise<1.:
		watcher.at=watcher.at.move_toward(grove.HOME+PEEK,.53*watcher.dt)
		watcher.facing=Vector3.BACK
		watcher.gaze=.10*sin(t*1.72)+.47*rise
	else:
		var check_back=smoothstep(withdraw+2.55,withdraw+2.98,t)-smoothstep(withdraw+3.46,withdraw+3.97,t)
		var goal=grove.HOME+Vector3(2.76,0,-10.)
		watcher.walk(goal,1.92*(1.-check_back),1.42*check_back+.17*sin(1.4*t))
		if check_back>.02:watcher.facing=watcher.facing.rotated(Vector3.UP,.76*check_back*watcher.dt)
	watcher.pose()
	if lean>0.:watcher.inspect_bush(t,lean,scan)
	var face=to_local(actor.face)
	if score.voice.playing:score.voice.global_position=actor.face
	if _at(.32):sound("cloth",watcher.at,-15.)
	if _at(.82):sound("chime",face,-25.)
	if _at(1.21):sound("bush",grove.SEARCH_BUSH,-14.)
	if _at(2.65):sound("soft",face,-10.)
	if _at(5.03):sound("soft",face,-13.)
	if _at(withdraw+.32):sound("bush",grove.SEARCH_BUSH,-15.)
	if _at(7.46):score.say("where")
	_crouch_pose(1.-leave)
	_cover_shot(1.,1.-leave,settle*(1.-rise),leave)

func _stealth(dt):
	var p=player.position
	var tree=grove.trail.get_node("CoverTree")
	var second=grove.trail.get_node("WhisperBush").position
	var stone=grove.trail.get_node("StoneBush").position
	var target=[Vector3.ZERO,tree.position+tree.get_node("Hide").position,second,stone][progress]
	var range_xz=(p-target).slide(Vector3.UP).length()
	var concealed=player.crouched and (grove.concealed(p) or (progress==1 and range_xz<1.38))
	var speed=player.velocity.slide(Vector3.UP).length()
	if progress==3 and range_xz<1.48 and player.crouched and checkpoint==0:
		checkpoint=1
		retry_point=p
		stone_guard=watcher.at
		score.say("distract")
	if progress==3 and checkpoint:
		_stone(dt)
		if stone_valid:
			watcher.stone_age+=dt
			var dir=landing.slide(Vector3.UP)
			watcher.walk(dir,2.52 if watcher.stone_age<6. else 1.44,.32*sin(age*3.))
			watcher.pose()
			if watcher.stone_age>3. and watcher.at.distance_to(dir)<.52:
				watcher.gaze=.72*sin(age*1.72)
			if p.z<stone.z-1.18 and (speed>4. or p.z<stone.z-2.6):
				_start_run()
			elif p.z<stone.z-1.6:
				text.text="[Shift] Sprint"
			if stage==Stage.FREE and watcher.stone_age>3. and mic.exposure>=1. and watcher.at.distance_to(p)<9.:_fail()
			return
	var noise=(speed>2.4 and not concealed) or mic.exposure>.54
	var delta_to=p-watcher.at
	var gap=delta_to.length()
	var ray=PhysicsRayQueryParameters3D.create(to_global(watcher.at+Vector3.UP*1.48),eye.global_position,1,[player.get_rid()])
	var seen=not concealed and gap<10. and watcher.facing.dot(delta_to.normalized())>.6 and get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	var bypass=p.z<target.z-1.78
	watcher.suspicion=clampf(watcher.suspicion+dt*(1.85 if bypass or gap<.78 else 1.1 if seen or (noise and gap<10.) else -.65),0.,1.)
	if watcher.suspicion>=1. or (mic.exposure>=1. and gap<10.):
		_fail()
		return
	var post=target+Vector3(2.28,0,-3.14)
	if progress==1:post=tree.position+Vector3(2.7,0,-2.14)
	if progress==3:post=stone+Vector3(2.3,0,-3.42)
	if noise and gap<10.:
		watcher.heard=p.slide(Vector3.UP)
		watcher.listening=.92
	watcher.listening=maxf(0.,watcher.listening-dt)
	if watcher.listening>0.:post=watcher.heard
	var dist=watcher.at.distance_to(post)
	watcher.walk(post if dist>.17 else watcher.at,2.14,.69*sin(age*1.54))
	watcher.pose()
	if progress<3 and range_xz<1.09 and player.crouched and player.is_on_floor():
		_begin_hold(progress)
	elif not checkpoint and not player.crouched:
		text.text="[Ctrl] Hide"
	elif text.text=="[Ctrl] Hide":text.text=""
	if _at(.9):sound("soft",p,-16.)

func _begin_hold(i):
	hold_id=i
	start_at=player.position
	hide_at=grove.HOME+HIDING_EDGE if i==0 else player.position
	hold_start=[1.54,1.9,1.9][i]
	hold_end=hold_start+[5.,4.,3.][i]
	passed=false
	if i==0:
		var view=shot.global_transform
		_lock()
		origin_view=view
		score.play("inspect")
	else:
		# Keep the eye camera live in the second bush.
		eye.make_current()
		sound("leaves",hide_at,-12.)
	_enter_stage(Stage.HOLD)
	if i==1:cover.enter(self)
	if Room.opted_in and not mic.capture:mic.start()

func _can_pick():
	return checkpoint==1 and not carried and not flight and not stone_valid and player.position.distance_to(grove.pebble.position)<2.54

func _throw():
	if aim_time<.68:return
	carried=false
	cast=.45
	flight=true
	var start=grove.pebble.position
	var target=grove.trail.get_node("Distract").position
	var seconds=1.28
	velocity=(target-start)/seconds+Vector3.UP*4.905*seconds
	sound("cloth",player.position,-8.)

func _stone(dt):
	# E turns towards the marked rustling bush. Keep both feet planted until
	# the throw lands, then unwind the glance without leaving cover.
	if player.encounter_motion_locked:
		aim_time+=dt
		var amount=smoothstep(.04,.68,aim_time)
		if stone_valid:amount=1.-smoothstep(.16,.88,watcher.stone_age)
		var heading=grove.trail.get_node("Distract").position-player.position
		player.rotation.y=lerp_angle(aim_from.x,atan2(-heading.x,-heading.z),amount)
		eye.rotation.x=lerpf(aim_from.y,.11,amount)
		if stone_valid and amount<=0.:
			player.encounter_motion_locked=false
			player.encounter_look=Callable()
	if carried:text.text="[LMB] Throw into the far bush" if aim_time>=.68 else ""
	elif flight or stone_valid:text.text=""
	elif score.timer<=0.:text.text="[E] Pick up stone" if _can_pick() else ""
	var grip=body.hold
	reach=move_toward(reach,1. if carried else 0.,dt*2.9)
	cast=maxf(0.,cast-dt)
	grip.weight=maxf(reach,smoothstep(0.,.21,cast))
	grip.curl=reach*.87
	var flick=sin(PI*cast/.45)
	var hand=eye.transform*Vector3(.203,-.172,-.394)+Vector3(-.12,.235,-.18)*flick
	grip.hand=Transform3D(Basis.from_euler(Vector3(1.02+.4*flick,.12,-.36)),hand)
	if carried:
		grove.pebble.position=grove.stone_start.lerp(to_local(eye.to_global(Vector3(.191,-.104,-.466))),smoothstep(0.,1.,reach))
		return
	if not flight:return
	var a=grove.pebble.position
	var b=a+velocity*dt-Vector3.UP*4.905*dt*dt
	velocity.y-=9.81*dt
	var ray=PhysicsRayQueryParameters3D.create(to_global(a),to_global(b),1,[player.get_rid()])
	var hit=get_world_3d().direct_space_state.intersect_ray(ray)
	grove.pebble.position=b
	grove.pebble.rotate_x(dt*7.)
	if hit or b.y<0.:
		flight=false
		landing=to_local(hit.position) if hit else b.slide(Vector3.UP)
		grove.pebble.position=landing+Vector3.UP*.075
		watcher.impact(landing)
		sound("rock",landing,-3.)
		sound("bush",landing,-1.)
		stone_valid=true

func _hold(dt):
	var t=age
	var i=hold_id
	var leave=smoothstep(hold_end,hold_end+[4.5,2.5,2.54][i],t)
	if t>=hold_start-2. and not breath.prepared and not passed:
		breath.duration=hold_end-hold_start
		breath.prepare()
	if i==0:
		var ease=smoothstep(hold_end+2.55,hold_end+4.5,t)
		_place(start_at.lerp(hide_at,ease),dt)
		_first_search(t,ease)
		var blend=smoothstep(hold_end+2.84,hold_end+4.5,t)
		shot.global_transform=shot.global_transform.interpolate_with(eye.global_transform,blend)
		shot.fov=lerpf(shot.fov,base_fov,blend)
		shot.set_cull_mask_value(19,blend<.32)
		if blend>.39:body.rig.hide()
	elif i==1:
		cover.sample(self,t,dt)
	else:
		_later_search(t,i)
		if (player.position-hide_at).slide(Vector3.UP).length()>1.33 or not player.crouched:
			_fail()
			return
	_resolve_hold(dt,t,i,leave)

func _later_search(t,i):
	var bush=grove.trail.get_node("WhisperBush").position
	var target=bush+Vector3(1.83,0,-.7)
	if t>=hold_end:target=grove.trail.get_node("StoneBush").position+Vector3(2.3,0,-3.42)
	if _at(1.42):score.say("whisper")
	var gap=watcher.at.distance_to(target)
	watcher.walk(target if gap>.19 else watcher.at,2.6 if t>=hold_end or t<hold_start else 1.37,.91*sin(1.47*t))
	watcher.pose()
	var scan=smoothstep(.43,1.84,t)*(1.-smoothstep(4.,4.95,t))
	actor._rotate("head",Basis.from_euler(Vector3(.21+.25*scan,watcher.turn,.11*scan)))
	if _at(1.):sound("soft",hide_at,-15.)
	if _at(hold_end-.43):sound("leaves",watcher.at,-12.)

func _resolve_hold(dt,t,i,leave):
	if mic.exposure>=1. and watcher.at.distance_to(player.position)<6.:
		_fail()
		return
	if breath.prepared and not passed:
		var result=breath.update_test(dt,hold_start-t)
		if result<0:
			_fail()
			return
		if result==1:
			passed=true
			breath.cancel()
			sound("exhale",player.position,-12.)
	if passed and leave>=1.:
		progress=i+1
		watcher.suspicion=0.
		watcher.listening=0.
		watcher.stone_age=-1.
		shot.set_cull_mask_value(19,true)
		_free()

func _start_run():
	progress=4
	grove.stealth_light(self,false)
	pursuit.start()

func _prepare_next():
	var loader=Loading.new()
	loader.name="TempleLoading"
	add_child(loader)
	loader._art.texture=preload("res://assets/forest5/sanctuary/temple_loading.res")
	loader._cover.modulate.a=0.
	loader._progress.indeterminate=false
	loader._progress.max_value=NEXT.size()
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
	for path in NEXT:
		if ResourceLoader.load_threaded_request(path)!=OK:
			push_error("Unable to prepare "+path)
			return
	for path in NEXT:
		while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await get_tree().process_frame
		if ResourceLoader.load_threaded_get_status(path)!=ResourceLoader.THREAD_LOAD_LOADED:
			push_error("Invalid temple resource "+path)
			return
		next_assets[path]=ResourceLoader.load_threaded_get(path)
		loader._progress.value=next_assets.size()
	loader.loading_finished=true
	loader.set_process(false)
	_enter_sanctuary.call_deferred()

func _enter_sanctuary():
	# The sanctuary and interaction scenes depend on the complete chapter.
	# Install the chapter behind black before activating its arrival signal.
	var chapter=next_assets[NEXT[0]].instantiate()
	var tree=get_tree()
	var snapshot=player.run_state.snapshot()
	tree.root.add_child(chapter)
	var escape=chapter.get_node("TempleEscape")
	var safe=escape.safe
	safe.jungle._begin({"flags":{}})
	safe.active=true
	safe.jungle.stage=safe.jungle.Stage.HANDOFF
	safe.bike.fuel=0.
	safe.state.restore_snapshot(snapshot)
	var avatar=escape.player
	avatar.global_position=chapter.get_node("IntegratedTemple").to_global(Vector3(0,.63,-1.34))
	avatar.global_rotation=Vector3.ZERO
	avatar.velocity=Vector3.ZERO
	avatar.reset_physics_interpolation()
	avatar.camera.make_current()
	var store=safe.jungle.checkpoint
	store.activate(escape.CP.CP5)
	escape.temple.loop.onward_seen=true
	store.activate(escape.CP.CP6)
	escape.started=true
	chapter.get_node("SacredSanctuary").wake_after_collapse()
	tree.current_scene=chapter
	chapter_prepared.emit(next_assets,safe.state.snapshot())
	queue_free()

func _fail():
	body.set_process(true)
	failed_stage=stage
	if stage==Stage.SPRINT:pursuit.reset()
	score.cut()
	score.bed("")
	muffle.cutoff_hz=20000.
	start_at=shot.global_transform if shot.current else eye.global_transform
	_lock()
	reaction.cancel()
	breath.cancel()
	_enter_stage(Stage.CAUGHT)
	sound("scream",watcher.at,-3.)

func _catch():
	var dir=(watcher.at-player.position).slide(Vector3.UP).normalized()
	watcher.walk(player.position+dir*.48,8.7)
	watcher.pose(smoothstep(.18,.76,age))
	_look(player.position+Vector3.UP*1.39,watcher.at+Vector3.UP*1.55,64.)
	shot.global_transform=start_at.interpolate_with(shot.global_transform,smoothstep(0.,.37,age))
	if watcher.at.distance_to(player.position)>.97 and age<4.:return
	dark.modulate.a=move_toward(dark.modulate.a,1.,get_physics_process_delta_time()*2.8)
	if dark.modulate.a>=1.:
		_enter_stage(Stage.RETRY)
		text.move_to_front()
		text.text="[E] Retry"

func _restart_from_pause():
	if stage!=Stage.RETRY:
		if stage==Stage.SPRINT:pursuit.reset()
		score.cut()
		score.bed("")
		muffle.cutoff_hz=20000.
		reaction.cancel()
		breath.cancel()
		_lock()
		body.set_process(true)
	_retry()
	return true

func _retry():
	grove.stealth_light(self,true)
	shot.set_cull_mask_value(19,true)
	for a in voices:a.stop()
	aim_time=0.
	actor.show()
	reach=0.
	cast=0.
	body.hold.weight=0.
	body.hold.curl=0.
	eye.position.x=0.
	body.rotation=Vector3.ZERO
	body.position=Vector3.ZERO
	body.panic_lean=0.
	eye.rotation=Vector3.ZERO
	player.rotation=Vector3.ZERO
	player.restore_stance(false)
	player.run_state.recover_at_checkpoint()
	player.position=grove.HOME+HIDING_EDGE if checkpoint==0 else retry_point
	player.reset_physics_interpolation()
	dark.modulate.a=0.
	text.text=""
	flight=false
	carried=false
	stone_valid=false
	grove.pebble.position=grove.stone_start
	grove.pebble.show()
	progress=0 if checkpoint==0 else 3
	watcher=Hunter.new()
	var restart=[grove.HOME+Vector3(2.55,0,-12.1),stone_guard]
	watcher.reset(self,restart[checkpoint])
	if checkpoint==0:watcher.facing=Vector3.BACK
	watcher.pose()
	actor.reset_physics_interpolation()
	bell_timer=0.
	footsteps=0.
	if checkpoint==0:
		_begin_hide()
	else:
		player.restore_stance(true)
		_free()
