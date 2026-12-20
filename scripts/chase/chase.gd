extends Node3D
## Chapter 4 runs on the same motorcycle and world as the reveal.
signal mountain_exhausted(payload:Dictionary)
signal attack_resolved(pattern:String,success:bool)
const Store=preload("res://scripts/state/checkpoint_store.gd")
const EVENTS=[
	[10,"R01",-1],[20,"R01",1],[30,"B01",-1],[40,"S01",1],[50,"PASS",-1],
	[65,"R02",1],[75,"B02",-1],[85,"QA",1],[98,"S02",1],[101,"S02",-1],[104,"S02",1],[110,"T01",-1],
	[145,"WARP",1],[155,"R01",-1],[158,"R03",1],[165,"LEAP",1],[174,"S02",-1],[177,"S02",1],
	[185,"RUSH",-1],[195,"QD",-1],[208,"R01",1],[212,"S01",-1],[220,"GRAB",-1],
	[228,"B02",-1],[231,"B03",1],[234,"B01",-1],[240,"QA",1],[250,"SCREAM",1],[265,"S03",1],
	[300,"END",-1]]
const COMBOS=["QA","QD"]
const GESTURES=["PASS","WARP","SCREAM","RUSH","END"]
const DIRECT=["LEAP","GRAB"]
const SEAT=Vector3(0,1.506,.029)
@export_group("Hunt")
@export_range(12.,22.,.25) var trigger_distance:=17.
@export_range(1.4,3.5,.1) var warning_seconds:=2.5
@export_range(.8,1.4,.05) var obstacle_speed:=1.
@export_range(6.,24.,1.) var damage:=12.
@export_range(.35,1.3,.05) var attack_cooldown:=.65
@export_range(0.,1.,.05) var peripheral_blur:=.68
@export_range(.85,1.35,.05) var pursuit_speed:=1.
@export_range(1.45,3.,.05) var teleport_interval:=2.32
@export_group("Atmosphere")
@export_range(0.,1.25,.05) var music:=.92
@export_range(0.,1.,.05) var weather:=1.
@export_range(0.,1.,.05) var camera_strength:=.81
@onready var jungle=get_parent()
@onready var game=jungle.get_parent()
@onready var bike=game.get_node("Motorcycle")
@onready var player=game.get_node("Player")
@onready var cam=player.get_node("Camera3D")
@onready var intro=$"../ChaseIntro"
@onready var encounter=$"../ReturnEncounter"
@onready var route=$Mountain
@onready var hazards=$Obstacles
@onready var storm=$Storm
@onready var hunter=$Hunter
@onready var prompt=$Cues/Instruction
@onready var timer=$Cues/Window
var active=false
var finished=false
var origin=0.
var distance=0.
var depth=0.
var lane=0.
var local=Vector3.ZERO
var speed=0.
var clock=0.
var t=0.
var index=0
var side=1.
var actor_side=1.
var target=0.
var kind=""
var warning_distance=17.
var warned=false
var impacted=false
var resolved=false
var cooldown=0.
var crouch=0.
var lean=0.
var shock=0.
var stun=0.
var q_stage=0
var q_age=0.
@onready var reaction=$ReactionLayer/Reaction
var shutter
var clearance=8.
var eruption=-1.
var throw_phase=0.
var lifted=false
var thrown=false
var guide=0.
var glance=0.
var obscured=[]
var q_key=0
var q_answer=false
var dodge=false
var repelled=false
var fall=-1.
var lift=0.
var fall_view=Transform3D.IDENTITY
var cp4=false
var base_fov=75.
var initial_fuel=0.
var variation=1.
var riding=true
var tyres=preload("res://scripts/chase/tyre_response.gd").new()
var original_engine
var rng=RandomNumberGenerator.new()

var ending=preload("res://scripts/chase/temple_handoff.gd").new()

func _ready():
	route.build(intro.road)
	hazards.build(route)
	hunter.bind(self)
	shutter=intro.shutter.duplicate()
	shutter.material_override=intro.shutter.material_override.duplicate()
	shutter.material_override.set_shader_parameter("peripheral",true)
	# Composite the opaque forest before transparent rain, wisps and sparks.
	shutter.material_override.render_priority=-100
	cam.add_child(shutter)
	shutter.hide()
	storm.build(self)
	add_child(ending)
	ending.bind(self)
	tyres.bind(self)
	jungle.checkpoint_prepared.connect(_register)
	set_process_input(false)
	set_physics_process(false)
	$Cues.hide()
	# Cache granite, wood and debris variants during the existing loading pass.
	var lamp=SpotLight3D.new()
	lamp.position=Vector3(0,-38,4)
	lamp.spot_range=12.
	lamp.spot_angle=49.
	lamp.light_energy=.02
	add_child(lamp)
	RenderingServer.frame_post_draw.connect(lamp.queue_free,CONNECT_ONE_SHOT)
	for i in 3:
		var item=hazards.pieces[i]
		item.mesh=hazards.models[["rock0","tree","root"][i]]
		item.position=Vector3(0,-39,-i)
		item.show()
	RenderingServer.frame_post_draw.connect(hazards.clear,CONNECT_ONE_SHOT)

func _register(store):
	store.register_participant(&"mountain_chase",_capture,_restore)

func _capture():
	return {"active":active,"origin":origin,"distance":distance,"fuel":initial_fuel,
		"index":index,"clock":clock,"cp4":cp4,"variation":variation,"fov":base_fov}

func _restore(data):
	ending.reset()
	reaction.cancel()
	_clear_view()
	if active or finished:
		_release()
		storm.reset()
		hunter.reset()
		hazards.clear()
		route.rain(0.)
		cam.fov=base_fov
		cam.rotation.z=0.
		encounter.body.panic_lean=0.
		$Cues.hide()
		bike.cinematic_drive=false
		bike.drive_power=1.
		player.encounter_motion_locked=false
		set_physics_process(false)
		set_process_input(false)
	active=false
	finished=false
	if not data.active:return
	origin=data.origin
	distance=data.distance
	initial_fuel=data.fuel
	index=data.index
	clock=data.clock
	cp4=data.cp4
	variation=data.variation
	base_fov=data.fov
	intro.phase=intro.Phase.CHASE
	intro.road.barrier.collision_layer=0
	encounter.state=encounter.Phase.FREE_RIDE
	encounter.io.encounter_vehicle_blocked=false
	if bike._engine_audio:
		encounter.prior_engine_stream=original_engine
		bike._engine_audio.stream=encounter.CLIPS.bullet_run
	bike.max_speed=intro.escape_speed
	bike.fuel_floor=minf(bike.fuel,initial_fuel)
	cam.position=SEAT
	_begin()
	# Gate restoration is the last checkpoint participant and restarts the beds.
	call_deferred("_restore_soundscape")

func _restore_soundscape():
	if not active:return
	game.soundscape.quiet=true
	game.soundscape.wind.volume_db=-19.
	jungle.ambience.volume_db=-25.
	storm.tick(self,t,bike._speed,.05)

func begin():
	if active:return
	origin=route.depth_at(to_local(bike.global_position))
	distance=0.
	clock=0.
	index=0
	cp4=false
	base_fov=cam.fov
	initial_fuel=bike.fuel
	original_engine=encounter.prior_engine_stream
	variation=-1. if rng.randf()<.5 else 1.
	_begin()
	jungle.checkpoint.activate(Store.CP3)

func _begin():
	route.wear.prepare(self)
	tyres.reset(self)
	active=true
	finished=false
	t=distance/intro.escape_speed
	_read_road()
	cooldown=0.
	stun=0.
	fall=-1.
	lift=0.
	lean=0.
	crouch=0.
	shock=0.
	riding=true
	game.objective.text=""
	set_physics_process(true)
	set_process_input(true)
	hunter.reset()
	_prepare()
	storm.start()

func _read_road():
	local=to_local(bike.global_position)
	depth=route.depth_at(local)
	lane=local.x-route.point(depth).x
	speed=maxf(0.,bike._speed)

func _prepare():
	var ev=EVENTS[index]
	target=origin+ev[0]*intro.escape_speed
	kind=ev[1]
	if kind=="B01":hazards.prepare_duck(target)
	side=float(ev[2])
	if kind in ["S01","S02","B02","B03"] or ev[0]==155:side*=variation
	actor_side=-side if kind in COMBOS or ev[0] in [40,155,212,231] else side
	warned=false
	impacted=false
	resolved=false
	eruption=-1.
	throw_phase=0.
	lifted=false
	thrown=false
	warning_distance=maxf(trigger_distance,warning_seconds*maxf(speed,5.))
	if kind=="S03":warning_distance=10.*intro.escape_speed
	elif kind=="T01":warning_distance=4.4*intro.escape_speed
	elif index>0:warning_distance=minf(warning_distance,(ev[0]-EVENTS[index-1][0])*intro.escape_speed-2.)
	hazards.clear()

func _input(event):
	if not active or get_tree().paused or not event is InputEventKey:return
	var code=event.physical_keycode if event.physical_keycode else event.keycode
	if q_stage>0 or fall>=0.:
		if code in [KEY_A,KEY_D,KEY_C,KEY_W,KEY_S,KEY_F,KEY_E]:
			if q_key and reaction.press(event):q_answer=true
			get_viewport().set_input_as_handled()
	elif event.echo:return
	elif event.pressed and code==KEY_V and game.run_state.apply_vibhuti():
		get_viewport().set_input_as_handled()
	elif event.pressed and code==KEY_B and game.run_state.throw_vibhuti():
		stun=game.run_state.balance.vibhuti_stun_seconds
		storm.cue("jump",local,-10.)
		get_viewport().set_input_as_handled()

func _hint(message,ratio=-1.):
	$Cues.visible=message!=""
	prompt.text=message
	timer.visible=ratio>=0.
	timer.value=100.*ratio

func _focus():
	for item in [encounter.io.get_node("HUD"),game.tapri.gameplay_hud,game.tapri.signal_status]:
		if item.visible:
			obscured.append(item)
			item.hide()

func _lock():
	encounter.io._pending_actions.clear()
	encounter.io.set_physics_process(false)
	player.set_process_unhandled_input(false)
	bike.cinematic_drive=true

func _unfocus():
	for item in obscured:item.show()
	obscured.clear()

func _release():
	_unfocus()
	q_stage=0
	q_key=0
	q_answer=false
	bike.drive_power=1.
	bike.cinematic_input=Vector2.ZERO
	bike.cinematic_drive=false
	encounter.io._pending_actions.clear()
	encounter.io.set_physics_process(true)
	player.set_process_unhandled_input(true)
	_hint("")

# Directional branches and physical reaches share one single-press window.
enum Beat { FREE, DODGE, CHANT, REPEL, WINDUP, CAUGHT }
func _prompt(stage):
	q_age=0.
	q_stage=stage
	q_answer=false
	q_key=0
	_hint("")
	if stage==Beat.DODGE:
		_focus()
		_lock()
		q_key=KEY_A if side>0 else KEY_D
		dodge=false
		repelled=false
		reaction.begin(q_key,cam,to_global(route.point(target,side*1.5,1.)),side)
	elif stage==Beat.WINDUP:
		_focus()
		_lock()
		hunter.start_attack()
		if kind!="END" and kind not in DIRECT:
			storm.cue("scream",hunter.old,-8.,1.1)
			storm.cue("jump",local,-10.)
	elif stage==Beat.CHANT:
		q_key=KEY_C
		reaction.begin(q_key,cam,hunter.hand,0. if kind=="END" else hunter.last_side)
	elif stage==Beat.CAUGHT:
		storm.cue("grip",local,-3.,.86)
		storm.cue("hit",local,-6.,.8)
		shock=.96
	elif stage==Beat.REPEL:
		storm.line("morya")
		storm.burst("shade",hunter.old+Vector3.UP)
		storm.cue("blink",local,-9.,1.38)

func _combo(delta,d):
	if q_stage==Beat.FREE:
		dodge=kind not in COMBOS
		repelled=false
		_prompt(Beat.DODGE if kind in COMBOS else Beat.WINDUP)
	if q_key:
		q_age=reaction.elapsed()
		if q_stage==Beat.CHANT:
			reaction.track(cam,hunter.hand,0. if kind=="END" else hunter.last_side)
		else:
			reaction.track(cam,to_global(route.point(target,side*1.5,1.)),side)
		if q_answer or q_age>=reaction.WINDOW:
			reaction.finish(q_answer)
			q_key=0
			if q_stage==Beat.DODGE:
				dodge=q_answer
				if dodge:storm.cue("skid",local,-14.,1.23)
				else:_hit()
			else:
				repelled=q_answer
				hunter.resolve()
				_prompt(Beat.REPEL if repelled else Beat.CAUGHT)
	else:q_age+=delta
	if q_stage==Beat.DODGE and not q_key and d<=.34:
		hazards.clear()
		_prompt(Beat.WINDUP)
	if q_stage==Beat.WINDUP and q_age>=hunter.windup:
		_prompt(Beat.CHANT)
	# Steer using the current tangent. Never steer across the branch before a press.
	var aim=lane
	if q_stage==Beat.DODGE and dodge:aim=-side*2.46
	if q_stage==Beat.REPEL:aim=0.
	var desired=route.point(depth+maxf(3.4,speed*.56),clampf(aim,-3.,3.))
	var yaw=atan2(local.x-desired.x,local.z-desired.z)
	bike.cinematic_input=Vector2(clampf(wrapf(bike.rotation.y-yaw,-PI,PI)*2.3,-1.,1.),1.)
	bike.drive_power=1. if q_stage==Beat.REPEL else .84
	if q_stage==Beat.CAUGHT and q_age>=.46:
		# The existing health/death handler consumes protection and selects the checkpoint.
		game.run_state.apply_damage(game.run_state.meter_bounds(&"health").y,true)
		_finish_attack()
	elif q_stage==Beat.REPEL and q_age>=.72:
		_finish_attack()

func _finish_attack():
	if kind!="END":attack_resolved.emit(kind,dodge and repelled)
	_release()
	if kind!="END":_next()
	elif repelled:ending.begin()

func _hit(severe=false):
	game.run_state.apply_damage(25. if severe else damage)
	game.run_state.change_meter(&"fear",14. if severe else 6.)
	shock=1.
	storm.cue("hit",local,-5.,.78)
	storm.cue("skid",local,-8.,.87)
	storm.burst("dust",local+Vector3(0,.1,-1.))
	if not severe:
		bike._speed*=.72
		cooldown=attack_cooldown

func _warn():
	warned=true
	var pos=route.point(target,side*3.,1.4)
	# The longest throws now start beyond the 62 m positional audio range.
	var warning_source=local+local.direction_to(pos)*minf(30.,local.distance_to(pos))
	var rock=kind.begins_with("S")
	if kind in COMBOS or kind in ["T01","S03","RUSH","WARP"]:
		storm.lightning(pos)
	if kind in ["SCREAM","RUSH","PASS"]:
		hunter.scare_at=clock
	if kind=="SCREAM":
		storm.cue("scream",hunter.old,-2.,.88)
	elif kind in DIRECT:
		storm.cue("ghost",pos,-3.)
	elif kind not in GESTURES:
		storm.cue("rock" if rock else ("snap" if kind.begins_with("R") else "wood"),warning_source,-2.,.83)
		if kind=="T01":storm.cue("tree",warning_source,0.,.73)
		if kind=="S03":storm.cue("thunder",local+Vector3(3,4,-11),-5.,.74)
		storm.burst("pebbles" if rock else ("dust" if kind.begins_with("R") else "leaves"),pos+Vector3.UP*(3. if rock else 0.))

func _obstacle(d):
	if kind in GESTURES or kind in DIRECT or q_stage>Beat.DODGE:return
	var visual="B02" if kind in COMBOS else kind
	var u=clampf((warning_distance-d)/maxf(warning_distance-clearance,1.)*obstacle_speed,0.,1.)
	var huge=kind in ["T01","S03"]
	if huge:
		# Keep lift, windup and impact aligned to approach even if the rider brakes.
		throw_phase=maxf(throw_phase,clampf((warning_distance-d)/(warning_distance-clearance),0.,1.))
		u=throw_phase
		if not lifted and u>=.21:
			lifted=true
			var bank=route.point(target+4.,side*5.,.3)
			storm.burst("dust",bank)
			storm.burst("leaves" if kind=="T01" else "pebbles",bank)
		if not thrown and u>=.63:
			thrown=true
			hunter.scare_at=clock
			storm.cue("jump",route.point(target+4.,side*3.,3.),-1.,.61)
			storm.burst("leaves",route.point(target,side*2.,3.))
	elif visual.begins_with("R"):
		if eruption<0. and d<=clearance+maxf(speed,1.)*.25:
			eruption=clock
			var seam=route.point(target,side*2.1,.06)
			storm.cue("wood",seam,-4.,.68)
			storm.burst("dust",seam)
			storm.burst("chips",seam)
		if eruption<0.:return
		u=smoothstep(0.,.225,clock-eruption)
	if impacted:u=1.
	hazards.display(0,visual,target,side,u)
	if kind=="R02":hazards.display(1,visual,target,-side,u)
	if u>=1. and not impacted:
		impacted=true
		var p=route.point(target,side*1.45,.3)
		storm.cue("impact" if visual.begins_with("S") or huge else "wood",p,-2. if huge else -7.,.73 if huge else 1.)
		storm.burst("pebbles" if visual.begins_with("S") else "chips",p)
		if huge:
			storm.burst("dust",p)
			storm.burst("chips",p+Vector3.LEFT*side*1.7)
			shock=.63
		if kind=="T01":storm.burst("leaves",p+Vector3.UP)

func _unsafe():
	if hazards.ROOT_TIP.has(kind):
		if kind=="R03" and crouch>=.61:return false
		# At the crossing, project both wheel caps onto the road's lateral axis.
		var front=bike.get_node("CollisionFront")
		var rear=bike.get_node("CollisionRear")
		var centre=route.point(target).x
		var a=to_local(front.global_position).x-centre
		var b=to_local(rear.global_position).x-centre
		var reach=maxf(a*side,b*side) if kind!="R02" else maxf(absf(a),absf(b))
		return reach+front.shape.radius>hazards.ROOT_TIP[kind]
	match kind:
		"B01":return hazards.duck_hit(lane,crouch)
		"B03":return side*lane>-.96 and crouch<.61
		"T01":return lane*side> -2.64
		"S03":return lane*side> -2.91
		"S01","S02":return lane*side> -1.35
	return lane*side> -1.12

func _next():
	_hint("")
	if index+1<EVENTS.size():
		index+=1
		_prepare()

func _attack(dt):
	var d=target-depth
	if kind=="END":
		if q_stage:_combo(dt,d)
		return
	if not warned:
		# Predict the approach under acceleration up to the current speed cap.
		var rate=clampf(speed+.4*maxf(bike.acceleration,0.),3.4,intro.escape_speed)
		var gap=EVENTS[index][0]-EVENTS[index-1][0] if index else 10.
		warning_distance=minf(maxf(trigger_distance*.68,warning_seconds*rate),gap*intro.escape_speed-1.)
		clearance=maxf(5.,rate*1.18)
		if kind in ["T01","S03"]:
			warning_distance=maxf(25.,rate*(5.12 if kind=="T01" else 5.86))
			clearance=maxf(9.,rate*1.94)
		if d<=warning_distance:_warn()
	if not warned:return
	if kind in GESTURES:
		if d<=0.:
			attack_resolved.emit(kind,true)
			_next()
		return
	_obstacle(d)
	if kind in COMBOS or kind in DIRECT:
		if not q_stage and d>maxf(7.8,speed*(1.58 if kind in COMBOS else 1.02)):return
		_combo(dt,d)
		return
	if kind in ["B01","R03","B03"] and d>0.:_hint("CTRL    DUCK" if kind=="B01" else "CTRL    DUCK   /   STEER CLEAR")
	if kind in ["T01","S03"] and throw_phase>.71 and d>0.:_hint("STEER LEFT" if side>0 else "STEER RIGHT")
	if not resolved and d<=.81 and impacted:
		resolved=true
		_hint("")
		var struck=_unsafe()
		attack_resolved.emit(kind,not struck)
		if struck:
			_hit(kind in ["T01","S03"])
			if kind=="T01":
				_crash()
				return
	if resolved and d< -1.1:_next()

func _crash():
	_lock()
	fall=0.
	fall_view=cam.global_transform
	bike._speed=0.
	bike.velocity=Vector3.ZERO
	bike.cinematic_input=Vector2.ZERO
	bike._try_leave()
	if bike.mode!=bike.Mode.PARKED:
		_release()
		fall=-1.
		_next()
		return
	bike.fallen=true
	player.encounter_motion_locked=true

func _recover(dt):
	if fall>=0.:
		fall+=dt
		var lean_over=smoothstep(.01,.63,fall)
		bike.get_node("Visuals").rotation.z=-1.08*lean_over
		var ground_view=fall_view
		ground_view.origin=player.global_position+Vector3.UP*.4
		ground_view.basis=fall_view.basis*Basis(Vector3.BACK,.92)
		var rise=smoothstep(1.25,2.79,fall)
		var upright=Transform3D(player.global_basis*Basis(Vector3.RIGHT,-.42),player.to_global(encounter.io._standing_eye))
		cam.global_transform=fall_view.interpolate_with(ground_view,lean_over).interpolate_with(upright,rise)
		if fall>=2.79:
			fall=-1.
			player.encounter_motion_locked=false
			_release()
		return
	if bike.fallen:
		var near=player.global_position.distance_to(bike.global_position)<2.7
		if near and Input.is_action_pressed("interact") and game.run_state.meter_value(&"stamina")>=20.:
			lift+=dt
		else:lift=0.
		_hint("HOLD E    LIFT MOTORCYCLE" if near else "RETURN TO THE MOTORCYCLE",lift*.5)
		bike.get_node("Visuals").rotation.z=-1.08*(1.-smoothstep(0.,2.,lift))
		if lift>=2.:
			game.run_state.change_meter(&"stamina",-20.)
			bike.fallen=false
			lift=0.
			_hint("")
			storm.cue("grip",local)
			_next()
			game.objective.text="Mount the Bullet and restart the engine."

func _clear_view():
	tyres.reset(self)
	intro.scare.hide()
	shutter.hide()
	cam.rotation.x-=guide
	cam.rotation.y-=glance
	glance=0.
	guide=0.

func _camera(dt):
	var ctrl=Input.is_physical_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_CTRL) or (InputMap.has_action(player.CROUCH) and Input.is_action_pressed(player.CROUCH))
	crouch=move_toward(crouch,1. if ctrl and not q_stage else 0.,dt*5.8)
	encounter.body.panic_lean=crouch*2.64
	var gain=clampf(speed/intro.escape_speed,0.,1.)
	var scale=camera_strength*cam.get_node("Hands").camera_motion
	var power=smoothstep(0.,1.6,t)*(1.-smoothstep(289.,300.,t))
	lean=lerpf(lean,bike.get_node("Visuals/Lean").rotation.z,1.-exp(-dt*6.))
	var shake=shock*.039
	if kind=="S03" and warned:shake+=.009
	cam.fov=base_fov+cam.get_node("Hands").camera_motion*gain*(1.-smoothstep(289.,300.,t))*(6.+2.*power+1.5*smoothstep(179.,199.,t))
	cam.rotation.z=scale*(lean*.33+shake*sin(clock*45.))
	cam.position=SEAT+Vector3(0,-.43*crouch,-.18*crouch)
	cam.position+=scale*Vector3(shake*sin(clock*63.),shake*cos(clock*56.),0.)
	shock=move_toward(shock,0.,dt*2.7)
	var baseline=cam.rotation.x-guide
	var look=clampf(.04-baseline,-.43,.53)*scale*smoothstep(.01,.31,throw_phase)*(1.-smoothstep(.74,1.,throw_phase))
	var goal=0.
	if kind!="END" and q_stage>=Beat.CHANT and q_stage!=Beat.REPEL:
		var track=.31 if hunter.surprise else .48
		goal=clampf(-hunter.last_side*track-(cam.rotation.y-glance),-1.64,1.64)*scale
		var elevation=lerpf(.09 if not hunter.surprise else -.045,-.21,smoothstep(.61,.99,hunter.progress))
		look=clampf(elevation-baseline,-.92,.92)*scale
	var gaze=lerpf(glance,goal,1.-exp(-dt*9.))
	cam.rotation.y+=gaze-glance
	glance=gaze
	var pitch=lerpf(guide,look,1.-exp(-dt*11.))
	cam.rotation.x=baseline+pitch
	guide=pitch

func _milestones(prev):
	if not cp4 and kind=="WARP" and t>112. and bike.is_on_floor() and game.run_state.meter_value(&"health")>0:
		cp4=true
		cp4=jungle.checkpoint.activate(Store.CP4)
	if prev<122. and t>=122.:storm.line("relief")
	if prev<280. and t>=280.:storm.line("gone")
	if prev<285. and t>=285.:
		storm.cue("sting",local+Vector3(0,1.,-2.),-5.)
		storm.cue("scream",local+Vector3(0,2.,-3.),-7.,.93)
		shock=.91
		dodge=true
		repelled=false
		_prompt(Beat.WINDUP)
	if t>290.:
		bike.fuel_floor=initial_fuel*(1.-smoothstep(290.,300.,t))
		bike.drain_fuel(bike.fuel-bike.fuel_floor)
		if prev<297. and t>=297. and jungle.sputter.stream:jungle.sputter.play()
	if t>=300.:
		bike.fuel_floor=0.
		bike.drain_fuel(bike.fuel)
		finished=true
		ending.stage=ending.Stage.COAST

func _physics_process(dt):
	if not active:return
	_read_road()
	if ending.stage!=ending.Stage.OFF:
		clock+=dt
		var last_time=t
		distance=maxf(distance,depth-origin)
		t=distance/intro.escape_speed
		ending.tick(dt)
		if not finished:_milestones(last_time)
		return
	clock+=dt
	stun=maxf(0.,stun-dt)
	if bike.mode!=bike.Mode.RIDING:
		if riding:
			_clear_view()
			riding=false
			cam.fov=base_fov
			cam.rotation.z=0.
			encounter.body.panic_lean=0.
			if fall<0.:_hint("")
		hunter.actor.hide()
		_recover(dt)
		storm.tick(self,t,0.,dt)
		return
	if not riding:
		riding=true
		game.objective.text=""
	var prev=t
	distance=maxf(distance,depth-origin)
	t=distance/intro.escape_speed
	if cooldown>0.:
		cooldown=maxf(0.,cooldown-dt)
		if not q_stage:bike.drive_power=1.-.4*cooldown/attack_cooldown
	_camera(dt)
	tyres.tick(self,dt)
	route.wind(depth,clock,storm.intensity)
	_milestones(prev)
	if finished:return
	_attack(dt)
	if ending.stage!=ending.Stage.OFF:return
	if fall<0.:
		hunter.tick(t)
		hunter.update_glow()
	# Use the current tree pose for the protected area, including warp frames.
	var blur=peripheral_blur*clampf(speed/intro.escape_speed,0.,1.)*(1.-reaction.focus)*(1.-smoothstep(289.,300.,t))
	intro._expose(shutter,bike.velocity,.17*blur if q_stage==0 and fall<0. else 0.)
	storm.tick(self,t,speed,dt)
