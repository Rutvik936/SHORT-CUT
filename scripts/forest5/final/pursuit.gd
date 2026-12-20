extends Node
## Encounter-local controller. Movement follows input except during committed
## dodge, vault and slide arcs. Slow motion does not shorten the input window.
const CUES=["Sweep","BeforeLog","FallenTree","Roots","Grab","Slant","AfterSlant"]
const ORDER=[0,3,1,2,3,4,3,5]
var cursor=0
var flank=-1.
var grab=preload("res://scripts/forest5/final/foot_grab.gd").new()
var falling=-1.
var acceleration=0.

const KEYS=[KEY_D,KEY_CTRL,KEY_SPACE,KEY_C,KEY_CTRL,KEY_SPACE]
const WINDOWS=[.9,1.2,.96,preload("res://scripts/chase/reaction.gd").WINDOW,1.2,1.08]
const RUN_SPEED=4.
const LOG_HEIGHT=.74
var g
var hero
var cam
var hunter
var objects=preload("res://scripts/forest5/final/obstacles.gd").new()
var points=[]
var index=0
var cue_time=-1.
var committed=false
var warned=false
var elapsed=0.
var start_z=0.
var side=1.
var route_end=0.
var intro=false
var approach=false
var distance_run=0.
var slide=0.
var lift=0.
var action=0.
var saved_height=0.
var saved_radius=0.
var saved_offset=0.
var sliding_shape=CapsuleShape3D.new()
var stall=0.
var step=0.
var pant=0.
var early_x=0.
var diver=false
var dive_start
var pursuit_from
var dive_at=0.
var shot_start
var landing_shot
var transition=0.
var warp_origin
var impact=false
var contact=false
var last_gap=0.
var night_fog=0.

var ward=preload("res://scripts/forest5/final/ward.gd").new()
var cry
var blink=preload("res://scripts/chapters/bhakshi_teleport.gd").new()
var aura=preload("res://scripts/chase/scare_glow.gd").new()
var shadow_sources=[]
var wind=ColorRect.new()
var heavy=0.
var previous_phase=0.
var launch_sound=false
var moon
var moon_tint
var moon_energy=0.
var initial_energy=0.
var initial_fog
var in_chase=false

func _effects():
	g.add_child(ward)
	g.add_child(blink)
	blink.setup(g.actor)
	blink.ring.hide()
	g.add_child(aura)
	aura.hide()
	g._full(wind)
	g.overlay.move_child(wind,0)
	wind.material=ShaderMaterial.new()
	wind.material.shader=preload("res://scripts/forest5/final/sweep.gdshader")
	wind.hide()
	moon=g.get_node("NightLight")
	moon_tint=moon.light_color
	moon_energy=moon.light_energy
	initial_energy=g.night.ambient_light_energy
	initial_fog=g.night.fog_light_color

func _light_chase(active):
	if active==in_chase:return
	in_chase=active
	if active:
		for light in g.find_children("*","Light3D",true,false):
			if light.shadow_enabled:
				shadow_sources.append(light)
				light.shadow_enabled=false
		for surface in g.grove.find_children("*","GeometryInstance3D",true,false):
			surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		for light in shadow_sources:
			if is_instance_valid(light):light.shadow_enabled=true
		shadow_sources.clear()
		g.night.ambient_light_energy=initial_energy
		g.night.fog_light_color=initial_fog

func prepare(game,road):
	g=game
	hero=g.player
	cam=g.eye
	hunter=g.watcher
	saved_height=hero.standing_camera_height
	saved_radius=hero.standing_shape.radius
	saved_offset=hero.standing_collision_height
	night_fog=g.night.fog_depth_end
	sliding_shape.radius=minf(.275,saved_radius)
	sliding_shape.height=.58
	g.add_child(objects)
	objects.build(g.grove.trail)
	_effects()
	g.add_child(grab)
	grab.setup(g,road)
	for id in CUES:points.append(g.grove.trail.get_node(id).position)
	route_end=-g.get_node("Mandir").position.z

func reset():
	grab.finish()
	objects.reset()
	g.get_node("Mandir/Threshold").illuminate(false)
	moon.light_color=moon_tint
	moon.light_energy=moon_energy
	_light_chase(false)
	wind.hide()
	aura.hide()
	blink.reset()
	g.night.fog_depth_end=night_fog
	g.body.set_process(true)
	g.body.rig.get_node("OfficeShirt").show()
	g.body.rig.show()
	g.body.hold.defense=0.
	g.body.hold.weight=0.
	g.body.rotation=Vector3.ZERO
	g.body.position=Vector3.ZERO
	g.shot.set_cull_mask_value(19,true)
	cam.fov=g.base_fov
	cam.position=Vector3(0,saved_height,0)
	hero.capsule.shape=hero.standing_shape
	hero.capsule.position.y=saved_offset
	hero.crouched=false
	hero.collision_mask=mask_before
	g.reaction.window=2.
	g.reaction.cancel()
	g.muffle.cutoff_hz=20000.

var mask_before=1
func start():
	hunter=g.watcher
	mask_before=hero.collision_mask
	_light_chase(true)
	g.get_node("Mandir/Threshold").illuminate(true)
	heavy=0.
	hero.set_physics_process(false)
	hero.restore_stance(false)
	hero.velocity=Vector3.ZERO
	hero.encounter_look=_look_input
	hero.encounter_motion_locked=true
	start_z=hero.position.z
	cursor=0
	index=ORDER[cursor]
	elapsed=0.
	intro=false
	approach=false
	stall=0.
	slide=0.
	lift=0.
	action=0.
	step=0.
	pant=0.
	diver=false
	impact=false
	contact=false
	cue_time=-1.
	warned=false
	committed=false
	g.score.cut()
	g.text.text=""
	g.body.hold.weight=0.
	g.shot.set_cull_mask_value(19,false)
	g.shot.set_cull_mask_value(17,false)
	g.shot.set_cull_mask_value(18,false)
	g._enter_stage(g.Stage.SPRINT)

func _look_input(m):
	if diver or slide>0.:return
	hero.rotation.y=clampf(hero.rotation.y-m.x*hero.mouse_sensitivity,-.78,.78)
	cam.rotation.x=clampf(cam.rotation.x-m.y*hero.mouse_sensitivity,-.67,.66)

func _cue():
	cue_time=0.
	committed=false
	g.answer=false
	early_x=hero.position.x
	var key=KEY_A if index==0 and side<0. else KEYS[index]
	var q=g.reaction
	q.slow_motion=false
	q.window=WINDOWS[index]
	if index==3 and grab.q_stage==grab.Beat.WINDUP:
		grab.chant()
		q.begin(key,g.shot,grab.hunter.hand,flank)
	else:q.begin(key,cam,g.to_global(hunter.at+Vector3.UP),side if index==0 else 0.)
	q.attack_elapsed=0.
	if key==KEY_CTRL:q.label="Ctrl"
	if key==KEY_SPACE:q.label="Space"
	g.sound("cloth",hero.position,-9.)
	if index==3:
		g.score.music.volume_db=-29.
		g.muffle.cutoff_hz=3500.

func _miss():
	var state=hero.run_state
	var fatal=index==3 or index==5
	var saved=state.apply_damage(state.meter_bounds(&"health").y if fatal else 25.,true)
	g.sound("fall",hero.position,-5.)
	if state.meter_value(&"health")<=0.:
		g._fail()
		return
	if saved:g.sound("chime",hero.position,-3.)
	# A glancing impact costs health. A surviving player tumbles through.
	g.answer=true
	g.reaction.finish(false)
	impact=true

func _read_cue(dt):
	if cue_time<0.:return
	var window=WINDOWS[index]
	cue_time+=dt
	if g.reaction.key:g.reaction.attack_elapsed=cue_time
	if cue_time>=window and not g.answer:
		_miss()
		if g.stage!=g.Stage.SPRINT:return
	if g.answer and not committed:
		committed=true
		if not g.reaction.stopped:g.reaction.finish(true)
		if index==3:
			if not impact:g.score.say("morya")
			g.muffle.cutoff_hz=20000.
			grab.repel()
		if index==5:
			dive_start=hero.position
			pursuit_from=hunter.at
			shot_start=cam.global_transform
			g.shot.global_transform=shot_start
			g.shot.make_current()
			hero.encounter_look=func(_motion):pass
			diver=true
			dive_at=0.
			g.body.set_process(false)
			g.body.rig.hide()
			hero.collision_mask=0

func _telegraph(p,d,dt):
	heavy=maxf(0.,heavy-dt)
	if index>=5:return
	var point=points[cursor]
	var gap=-point.z-d
	var lead=[3.94,4.95,3.86,3.01,4.95][index]
	var pre=[7.6,7.23,7.8,5.08,6.81][index]
	if gap<pre and not warned:
		warned=true
		previous_phase=0.
		falling=-1.
		flank=1. if cursor==4 else -1.
		launch_sound=false
		side=-1. if p.x>.0 else 1.
		objects.direction=side
		if index==3:
			g.shot.global_transform=cam.global_transform
			grab.begin(flank)
		else:g.sound("wood",point+Vector3(-3.*side,1.,0),-3.)
	if not warned:return
	if index==3:
		if grab.q_stage==grab.Beat.WINDUP and grab.q_age>=grab.hunter.windup:_cue()
		return
	if gap<=lead and cue_time<0. and index not in [1,4]:_cue()
	var anchor=point
	var u=0.
	if index==0:
		anchor.x=early_x if cue_time>=0. else p.x
		# A sharp lateral throw followed by continued travel in slow motion.
		var launch=smoothstep(4.62,3.28,gap)
		u=.825*launch+.175*smoothstep(3.32,.04,gap)
		if u>.04 and not launch_sound:
			launch_sound=true
			g.sound("swish",anchor+Vector3(-side*2.,1.,0.),-1.).pitch_scale=1.48
		var strength=sin(PI*launch)
		wind.visible=strength>.02
		if wind.visible:wind.material.set_shader_parameter("sweep",side*strength)
		if u>=.47 and previous_phase<.47:
			objects.debris.erupt(anchor+Vector3(-2.51*side,1.26,.1),Vector3(side,.23,.27),.29,7.3)
			g.sound("twig",anchor,-2.)
	elif index==2:
		u=smoothstep(5.42,3.94,gap)
		if previous_phase<.22 and u>=.22:
			g.sound("rock",point,-2.).pitch_scale=.84
			objects.debris.erupt(point+Vector3(p.x,.17,.1),Vector3.UP,.97,4.9)
	elif index in [1,4]:
		var duration=.42 if index==1 else .35
		if falling<0. and gap<=lead+duration*RUN_SPEED:
			falling=0.
			g.sound("swish",point+Vector3.UP*2.,-3.).pitch_scale=1.42
		if falling>=0.:
			falling+=dt
			u=minf(1.,falling/duration)
		if previous_phase<1. and u>=1.:
			_cue()
			heavy=.27
			g.sound("timber",point,-1.).pitch_scale=.82
			g.sound("rock",point,-5.)
			objects.debris.erupt(point+Vector3(p.x,.61,0.),Vector3(0,.82,.59),2.82,5.3)
	previous_phase=u
	objects.animate(index,anchor,u)

func _move(dt):
	var p=hero.position
	var d=-p.z
	var input=Input.get_vector("move_left","move_right","move_forward","move_back")
	var running=Input.is_action_pressed("sprint")
	var forward=maxf(0.,-input.y)*(1. if running else .68)
	var factor=1.
	if cue_time>=0.:
		forward=1.
		if index==0 and cue_time<.9:factor=.73
		if index==3 and not committed:factor=g.reaction.SLOW
		if index==5:factor=.28
	stall=stall+dt if forward<.1 else maxf(0.,stall-dt*1.6)
	var speed=RUN_SPEED*forward*factor
	var lane=clampf(p.x+input.x*dt*2.6,-2.62,2.62)
	if d>route_end-18.:lane=move_toward(lane,0.,dt*1.74)
	var gap=-points[cursor].z-d if index<5 else route_end-d
	last_gap=gap
	# Preserve the clearance needed to enter the pose on even a late press.
	if not committed and cue_time>=0. and index in [1,2,4]:
		speed=minf(speed,maxf(.36,(gap-(1.64 if index==2 else 1.92))/maxf(dt,WINDOWS[index]-cue_time)))
	var before=slide
	slide=0.
	lift=0.
	action=0.
	if committed:
		if index==0:
			action=smoothstep(2.62,.35,gap)*(1.-smoothstep(-.83,-3.02,gap))
			lane=early_x+side*1.22*action
		elif index==1 or index==4:
			# One metre fore and aft at full clearance. Camera and boots
			# follow the same interval as the shortened collision capsule.
			slide=smoothstep(1.9,1.08,gap)*(1.-smoothstep(-1.08,-1.98,gap))
			action=slide
		elif index==2:
			var u=clampf((1.6-gap)/3.2,0.,1.)
			lift=3.96*u*(1.-u)
			action=lift
		elif index==3:
			action=1.-smoothstep(.19,.62,grab.q_age) if grab.q_stage==grab.Beat.REPEL else 0.
	if slide>0. and before==0.:
		saved_pitch=cam.rotation.x
		g.sound("cloth",p,-4. if index==1 else -2.)
		objects.debris.erupt(p+Vector3(0,.085,-.92),Vector3.UP,.52,2.4,true)
		hero.capsule.shape=sliding_shape
		hero.capsule.position.y=.30
	elif slide==0. and before>0.:
		cam.rotation.x=saved_pitch
		hero.capsule.shape=hero.standing_shape
		hero.capsule.position.y=saved_offset
	if slide>0. or before>0.:objects.debris.scrape(p,slide,index==4)
	var y=lift
	hero.velocity=g.global_basis*Vector3((lane-p.x)/dt,(y-p.y)/dt,speed*-1.)
	hero.move_and_slide()
	var moved=p.distance_to(hero.position)
	distance_run=start_z-hero.position.z
	if speed>0. and moved<dt*.12:stall+=dt*3.
	step-=moved
	if step<=0. and slide==0. and lift<.01 and moved>.004:
		step=1.32
		g.sound("soil",p,-9.)
	pant-=dt
	if pant<=0.:
		g.sound("exhale",p,-10. if index<4 else -5.)
		pant=1.29 if cursor<5 else .96
	if index==2 and previous_gap> -1.6 and gap<= -1.6:
		g.sound("fall",p,-6.)
		objects.debris.erupt(p+Vector3(0,.06,-.73),Vector3.UP,.44,2.24,true)
	previous_gap=gap
	if index<5 and gap< -3.2 and committed:
		objects.clear(index)
		if index==3:grab.finish()
		cursor+=1
		index=ORDER[cursor]
		warned=false
		cue_time=-1.
		committed=false
		impact=false
		g.answer=false

var saved_pitch=0.
var previous_gap=100.
func _view(dt):
	var rhythm=distance_run*2.65
	acceleration=lerpf(acceleration,clampf(-hero.velocity.dot(g.global_basis.z)/RUN_SPEED,0.,1.),minf(1.,dt*6.))
	var roll=.013*sin(rhythm)
	if index==0:roll+=side*.24*action
	if index==3:roll+=flank*action*.19
	if slide>0.:roll+=slide*(.11 if index==1 else -.19)
	if impact:roll+=.064*sin(elapsed*38.)
	# The camera, legs and capsule share the player's moving origin every tick.
	var kick=heavy*.11*sin(74.*heavy)
	cam.position=Vector3(.028*sin(rhythm)*(1.-slide),lerpf(saved_height+.034*sin(2.*rhythm),.375,slide)+kick,0.)
	cam.rotation.z=roll
	cam.fov=g.base_fov+6.*acceleration+4.*slide+.41*sin(rhythm)*acceleration
	g.body.hold.defense=action if index==3 else lift*.74
	g.body.hold.weight=maxf(lift,maxf(slide,action if index==3 else .0))
	g.body.hold.curl=.18
	var palm=Vector3(.24,1.51,-.47)
	if index==3:palm=Vector3(flank*(.26-.32*smoothstep(.02,.24,grab.q_age)),1.57,-.44)
	if slide==0. and lift==0. and (index!=3 or cue_time<0.):
		var swing=.5+.5*sin(rhythm)
		g.body.hold.defense=.86*pow(1.-swing,2.)*acceleration
		g.body.hold.weight=.91*swing*swing*acceleration
		palm=Vector3(.269,1.294,-.39)
	g.body.hold.hand=Transform3D(Basis(Vector3.RIGHT,1.2),palm)
	if index==3 and grab.q_stage!=grab.Beat.FREE:
		if not g.shot.current:g.shot.make_current()
		var look=cam.global_transform
		var repel=grab.q_stage==grab.Beat.REPEL
		var aiming=smoothstep(.27,.59,grab.clock-grab.hunter.last_warp)
		var release=smoothstep(.0,.44,grab.q_age) if repel else 0.
		var strength=aiming*(1.-release)
		var close=smoothstep(.45,.87,grab.hunter.progress)*(1.-release)
		if strength>0. and g.actor.visible:
			var face=g.actor.face
			var ray=face-look.origin
			look.origin+=ray.normalized()*clampf(ray.length()-.58,-.17,.43)*close
			look=look.interpolate_with(look.looking_at(face,Vector3.UP),strength)
		g.shot.global_transform=look
		g.shot.fov=lerpf(cam.fov,38.,close)
		g.shot.set_cull_mask_value(18,true)
		g.shot.set_cull_mask_value(17,false)
		grab.hunter.update_glow()
	elif not cam.current and (not intro or elapsed-transition>=1.88):
		cam.make_current()
	if slide>0.:
		if not cam.current:cam.make_current()
		cam.rotation.x=lerpf(saved_pitch,.033,slide)
		_slide_pose(slide)
	elif not g.body.is_processing():
		g.body.set_process(true)
		g.body.rig.get_node("OfficeShirt").show()
		g.body.position=Vector3.ZERO
		g.body.rotation=Vector3.ZERO

func _slide_pose(u):
	var body=g.body
	body.set_process(false)
	# The walking controller hides the skin below crouch height. Pose the
	# feet and hands explicitly here with the active slide camera instead.
	var rig=body.rig
	body.show()
	rig.get_node("OfficeShirt").hide()
	var pelvis=Vector3(0,lerpf(.88,.148,u),lerpf(.11,-.126,u))
	rig.set_bone_pose_position(0,pelvis)
	var lean=Basis(Vector3.RIGHT,1.14*u)
	rig.set_bone_pose_rotation(1,lean.get_rotation_quaternion())
	for i in 2:
		var s=i*2.-1.
		var shoulder=pelvis+lean*Vector3(.195*s,.49,0.)
		var wrist=Transform3D(Basis(Vector3.RIGHT,1.27),pelvis+Vector3(.455*s,.034,-.315))
		body._solve(body._arms[i],shoulder,wrist,Vector3(s,-.3,0.),Vector3.RIGHT,lean,body.ARM)
		var hip=pelvis+Vector3(.092*s,0.,0.)
		var foot=Vector3(.13*s,.085,-.16).lerp(Vector3(.173*s,.118,-.943+.021*s),u)
		var goal=Transform3D(Basis(Vector3.RIGHT,1.21*u),foot)
		body._solve(body._legs[i],hip,goal,Vector3(.14*s,u,u-1.),Vector3.RIGHT,Basis.IDENTITY,body.LEG)

func _pursue(dt):
	var p=hero.position
	var left=route_end+p.z
	var forest=smoothstep(0.,6.,distance_run)*(1.-smoothstep(26.,10.,left))
	var dusk=smoothstep(0.,6.,distance_run)
	moon.light_color=moon_tint.lerp(Color(.57,.696,.89),dusk)
	moon.light_energy=lerpf(moon_energy,.272,dusk)
	g.night.ambient_light_energy=lerpf(initial_energy,.286,forest)
	g.night.fog_light_color=initial_fog.lerp(Color(.092,.149,.2),forest)
	if not intro and distance_run>4.6:
		intro=true
		transition=elapsed
		g.sound("scream",hunter.at,1.)
		g.score.say("ruk")
		g.score.bed("panic",-27.)
	if intro:
		var t=elapsed-transition
		if t<1.88:
			g.body.rig.hide()
			var u=smoothstep(0.,.56,t)*(1.-smoothstep(1.25,1.88,t))
			var target=g.to_global(hunter.at+Vector3.UP*1.14)
			var tracking=cam.global_transform
			tracking.origin+=g.global_basis*Vector3(1.4*u,.38*u,-.35*u)
			g.shot.global_transform=cam.global_transform.interpolate_with(tracking.looking_at(target,Vector3.UP),u)
			g.shot.fov=lerpf(cam.fov,28.,u)
			g.shot.make_current()
		elif index!=3 or cue_time<0.:
			g.body.rig.show()
			g.score.music.volume_db=lerpf(-24.,-8.,1.-left/130.)
		if index==3 and warned and grab.q_stage!=grab.Beat.FREE:
			grab.sample(dt)
			return
		var behind=lerpf(6.7,1.78,smoothstep(19.,3.,left))
		var goal=p+Vector3(-.72,0,behind)
		if index==4 and cue_time>=0.:
			goal.x=2.92
			goal.z-=5.8*smoothstep(0.,1.63,cue_time)
		hunter.walk(goal,clampf(4.33+(hunter.at.z-goal.z)*.67,3.,9.67))
		if index==4 and cue_time>=0.:
			hunter.at.y=2.35*sin(PI*clampf((cue_time-.82)/1.93,0.,1.))
		else:hunter.at.y=0.
		hunter.pose(.54)
	else:
		hunter.walk(g.landing,1.86,.13*sin(elapsed*3.))
		hunter.pose()
	if not approach and left<18.:
		approach=true
		g.score.say("last")
		g.sound("chime",Vector3(0,2,-route_end),-6.)
	if left<32.:g.night.fog_depth_end=lerpf(night_fog,96.,smoothstep(32.,18.,left))
	if stall>2.1 or hunter.at.distance_to(p)<.77:
		if not hero.run_state.apply_damage(hero.run_state.meter_bounds(&"health").y,true):
			if hero.run_state.meter_value(&"health")<=0.:g._fail()
		stall=0.
	if index==5 and left<3.16 and cue_time<0.:
		pursuit_from=hunter.at
		g.sound("fury",hunter.at,-4.)
		_cue()
	if index==5 and cue_time>=0.:
		var a=smoothstep(0.,1.1,cue_time)
		hunter.at=pursuit_from.lerp(p+Vector3(-.38,.14,1.29),a)
		hunter.facing=Vector3.FORWARD
		hunter.pose(.9)
		_reach(a)

func _reach(u):
	var a=g.actor
	for s in [-1.,1.]:
		var suffix=".L" if s>0. else ".R"
		var hand=Vector3(.32*s,1.12,.29).lerp(Vector3(s*.23,1.5,.81),u)
		a._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,hand,Vector3(.67*s,-.41,-.5))
		a._fingers(suffix,.23+.24*u)
	a._expression(.1,.77*u,.89,0.)

func run(dt):
	elapsed+=dt
	if diver:
		_dive(dt)
		return
	_telegraph(hero.position,-hero.position.z,dt)
	_read_cue(dt)
	if g.stage!=g.Stage.SPRINT or diver:return
	_move(dt)
	_pursue(dt)
	if g.stage==g.Stage.SPRINT:_view(dt)

func _leap_pose(t,u,dt):
	var body=g.body
	var rig=body.rig
	var plant=smoothstep(.02,.34,t)
	var extend=smoothstep(.28,.92,t)
	var land=smoothstep(.67,1.,u)
	var bend=smoothstep(1.82,2.1,t)
	var down=smoothstep(2.07,2.82,t)
	body.transform=Transform3D.IDENTITY
	body._process(dt)
	var height=.91-.13*(plant-extend)-.32*bend-.39*down
	var pelvis=Vector3.UP*height
	rig.set_bone_pose_position(0,pelvis)
	rig.set_bone_pose_rotation(0,Quaternion.IDENTITY)
	var tilt=Basis.from_euler(Vector3(-.2-.26*plant-.29*bend-.72*down,.15*(extend-land),.04*sin(PI*u)))
	rig.set_bone_pose_rotation(1,tilt.get_rotation_quaternion())
	rig.set_bone_pose_rotation(2,Quaternion(Vector3.RIGHT,.32-.25*down))
	for i in 2:
		var s=i*2.-1.
		var hip=pelvis+Vector3(.092*s,0.,0.)
		var launch=Vector3(.135*s,.086,.26*s+.03)
		var stride=Vector3(.146*s,.66,-.754) if i==1 else Vector3(-.16,.47,.649)
		var boot=launch.lerp(stride,extend).lerp(Vector3(.143*s,.094,-.31*s),land)
		boot=boot.lerp(Vector3(.187*s,.107,.82),down)
		var toe=lerpf((.82 if i==1 else -.95)*(extend-land),-1.24,down)
		var pole=Vector3(.21*s,.16,-1.).lerp(Vector3(.23*s,-1.,-.22),bend)
		body._solve(body._legs[i],hip,Transform3D(Basis(Vector3.RIGHT,toe),boot),pole,Vector3.RIGHT,Basis.IDENTITY,body.LEG)
		var bone=body._arms[i]
		var shoulder=rig.get_bone_global_pose(bone).origin
		var punch=Vector3(.05*s,-.32,-.24*s).lerp(Vector3(.09*s,-.085+.1*s,-.54),extend)
		var brace=Vector3(.33*s,.045,-1.03+.086*s)
		var goal=Transform3D(Basis(Vector3.RIGHT,1.39), (shoulder+punch).lerp(brace,smoothstep(1.74,2.58,t)))
		body._solve(bone,shoulder,goal,Vector3(s,-1.,.04),Vector3.RIGHT,tilt,body.ARM)
	return rig.to_global(rig.get_bone_global_pose(body._legs[0]+2).origin)

func _intercept(p,t,u,boot):
	var launch=smoothstep(.05,.81,t)
	var reach=launch-smoothstep(1.52,2.27,t)
	var recoil=smoothstep(1.66,2.42,t)
	var at=p+Vector3(-.17,.39-.56*reach,1.95-.59*reach)
	at.z=maxf(-route_end+1.49,at.z)+.98*recoil
	at.y=lerpf(at.y,.47+.14*sin(PI*recoil),smoothstep(1.52,1.92,t))*(1.-smoothstep(2.62,3.8,t))
	hunter.at=pursuit_from.lerp(at,smoothstep(0.,.53,t))
	hunter.facing=Vector3.FORWARD
	hunter.pose(.81*(1.-recoil))
	var a=g.actor
	var hip=Vector3.UP*.94
	var pitch=1.12*reach-.32*sin(PI*recoil)
	var lean=a.basis*Basis(Vector3.RIGHT,pitch)
	a.transform=Transform3D(lean,hunter.at+hip-lean*hip)
	var stare=Basis(Vector3.RIGHT,-.82*reach)
	a._rotate("head",stare)
	a._drape("crawl" if reach>.02 else "")
	a.tresses.set_shader_parameter("head_basis",stare)
	a.tresses.set_shader_parameter("nape",a._pose("head").origin)
	a.tresses.set_shader_parameter("prone",reach)
	for panel in a.drapes:
		a.drapes[panel].set_shader_parameter("prone",reach)
		a.drapes[panel].set_shader_parameter("sway",reach*sin(7.*t))
	for s in [-1.,1.]:
		var suffix=".L" if s>0 else ".R"
		var target=a.sk.to_local(boot+g.global_basis*Vector3(.045*s,.06,.21))
		var rest=Vector3(s*.31,1.3-.16*recoil,.42)
		if s<0.:target=Vector3(-.47,1.78,.53)
		var heel=a._pose("foot"+suffix).origin
		var trail=Vector3(.155*s,.13+.07*s,-.23+.065*s)
		a._chain("thigh"+suffix,"shin"+suffix,"foot"+suffix,heel.lerp(trail,reach),Vector3(s,.14,.83))
		a._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,rest.lerp(target,reach),Vector3(s,-.4,-.14))
		var axis=(a.rest["middle.01"+suffix].origin-a.rest["hand"+suffix].origin).normalized()
		var direction=a._pose("forearm"+suffix).origin.direction_to(a._pose("hand"+suffix).origin)
		a._rotate("hand"+suffix,Basis(Quaternion(axis,direction)))
		a._fingers(suffix,.23-.1*reach)
	a._expression(.1,.77*reach,.89,0.)

func _dive(dt):
	dive_at+=dt
	var t=dive_at
	# Map shot time to ballistic progress. The middle .70 seconds run at
	# roughly one third speed, with both rigs driven by the same clock.
	var u=clampf((t-.42)/.38,0.,1.)*.39+clampf((t-.8)/.7,0.,1.)*.24+clampf((t-1.5)/.36,0.,1.)*.37
	var edge=Vector3(0,0,-route_end+2.03)
	var p=dive_start.lerp(edge,clampf(t/.42,0.,1.))
	p.z-=2.49*u+.88*(1.-pow(1.-smoothstep(1.86,2.86,t),2.))
	p.y=.6*u+1.75*u*(1.-u)
	g._place(p,dt)
	hero.rotation=Vector3.ZERO
	var handoff=smoothstep(.0,.45,t)
	var boot=_leap_pose(t,u,dt)
	g.body.rig.visible=handoff>.19
	_intercept(p,t,u,boot)
	if t>=.37 and t-dt<.37:
		g.sound("swish",hunter.at,-2.)
		g.sound("cloth",p,-5.)
	if t>=1.86 and t-dt<1.86:
		g.sound("fall",p,-3.)
		g.sound("exhale",p,-4.)
		objects.debris.erupt(p+Vector3(0,.04,-.29),Vector3.UP,.51,2.1,true)
	if t>=2.61 and t-dt<2.61:g.sound("cloth",p,-4.)
	if t>3.73:ward.follow(g.actor,t-3.73,smoothstep(3.73,4.43,t))
	var camera=p+Vector3(2.87,1.03,.82)
	camera.y-=p.y*.69
	camera.z=maxf(camera.z,-route_end+1.46)
	var focus=p+Vector3(0,1.05-.46*smoothstep(1.86,2.76,t),.73)
	var inside=smoothstep(1.68,3.54,t)
	camera.x=lerpf(camera.x,.39,smoothstep(1.61,3.39,t))
	camera.y+=1.12*sin(PI*inside)
	camera.z=lerpf(camera.z,-route_end-2.53,smoothstep(2.38,3.69,t))
	focus=focus.lerp(Vector3(0,.82,-route_end-.26),inside)
	focus.y-=.53*sin(PI*inside)
	g._look(camera,focus,58.+4.*inside)
	g.shot.global_transform=shot_start.interpolate_with(g.shot.global_transform,handoff)
	for layer in [17,18,19]:g.shot.set_cull_mask_value(layer,handoff>.19)
	if not contact and p.z<=-route_end:
		contact=true
		_light_chase(false)
		g.score.bed("")
		g.sound("chime",p,-10.)
	if t>=4.5:
		landing_shot=g.shot.global_transform
		hero.velocity=Vector3.ZERO
		g._enter_stage(g.Stage.FAINT)

func _recoil(t):
	# Remain outside the door. The sound and flash have single crossings,
	# even when several physics ticks run between rendered frames.
	var a=g.actor
	if t>=4.:
		a.hide()
		blink.reset()
		ward.follow(a,t,0.)
		return
	hunter.at=Vector3(-.17-.22*smoothstep(0.,2.4,t),0.,-route_end+2.47+.62*smoothstep(.04,1.22,t))
	hunter.facing=Vector3.FORWARD
	hunter.pose()
	var pain=smoothstep(-.04,.45,t)*(1.-smoothstep(2.44,3.8,t))
	var twist=sin(6.*t)*pain
	a._rotate("spine_03",Basis.from_euler(Vector3(-.28*pain,.18*twist,.087*twist)))
	a._rotate("head",Basis.from_euler(Vector3(-.47*pain+.14*sin(7.*t),-.26*twist,.16*twist)))
	a._expression(.05,pain*(.92+.08*sin(t*16.)),.24,.5*pain)
	for side in [-1.,1.]:
		var suffix=".L" if side>0. else ".R"
		var hand=Vector3(side*.23,1.47,.45).lerp(Vector3(side*(.48+.12*twist),1.58+.18*side*twist,.22),pain)
		a._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,hand,Vector3(side,-.4,-.14))
		a._fingers(suffix,.24+.26*pain)
	if g._at(.035):
		cry=g.sound("pain",hunter.at+Vector3.UP*1.52,1.)
		cry.pitch_scale=1.07
	if cry and cry.playing:
		cry.pitch_scale=1.07-.31*smoothstep(.28,2.48,t)
		cry.volume_db=1.-32.*smoothstep(2.26,3.42,t)
	ward.follow(a,t+.77,1.-smoothstep(2.78,3.59,t))
	if g._at(2.54):g.sound("warp",hunter.at,-2.)
	if t>=2.54:
		blink.begin_at(g.to_global(hunter.at),g.shot.global_position)
		# The pose refreshes the skin every tick. Reapply the dissolve to it.
		blink.applied=false
		blink.sample_at(t-2.54)
		if t>=3.55:a.hide()

func collapse(t):
	_recoil(t)
	if g._at(.1) or g._at(1.68) or g._at(3.24):g.sound("exhale",hero.position,-5.-t*1.4)
	if g._at(4.):g.sound("chime",hero.position,-12.)
	if g._at(3.68) or g._at(4.79) or g._at(6.18):g.sound("pulse",hero.position,-7.-t)
	var turn=smoothstep(.74,2.04,t)
	var pos=Vector3(.38,.82+.16*(1.-smoothstep(0.,1.42,t))+.012*sin(6.*t),-route_end-1.92)
	var focus=Vector3(-.28,.6,-route_end-.18).lerp(hunter.at+Vector3.UP*1.28,turn)
	g._look(pos,focus,62.-8.*turn)
	g.shot.rotate_object_local(Vector3.BACK,.29-.16*turn)
	g.shot.global_transform=landing_shot.interpolate_with(g.shot.global_transform,smoothstep(0.,1.21,t))
	if t>4.:
		g.blur.show()
		g.blur.material.set_shader_parameter("drift",smoothstep(4.,6.6,t))
		g.muffle.cutoff_hz=lerpf(20000.,390.,smoothstep(4.,7.1,t))
	# The existing ward and dissolve end at 3.55. Only the short edition
	# branches here. Leave the sanctuary transition and run state intact.
	if g.short_release_ending_enabled and t>=3.55:
		var tail=t-3.55
		if tail>=1.8:g.close_eyes(smoothstep(1.8,2.6,tail))
		g.dark.modulate.a=smoothstep(2.6,3.6,tail)
		AudioServer.set_bus_volume_db(g.mix,-80.*smoothstep(1.85,3.6,tail))
		if tail>=4.25:g.release_end()
		return
	g.dark.modulate.a=smoothstep(6.,8.,t)
	AudioServer.set_bus_volume_db(g.mix,-80.*g.dark.modulate.a)
	if t>=8.:
		g._enter_stage(g.Stage.LOAD)
		g._prepare_next()
