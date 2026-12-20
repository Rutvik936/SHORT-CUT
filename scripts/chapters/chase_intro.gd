extends Node3D
## The production return encounter hands over its actual seated player and actor.
enum Phase { WAITING, RIDING, REVEAL, CHASE }
@export_range(15.,20.,.1) var ride_seconds:=16.
@export_range(5.,13.,.1) var escape_speed:=13.
@export var line_times:=PackedFloat32Array([1.65,6.91,11.38])
@export var question_at:=3.05
@export var scream_at:=8.05
@export var reaction_at:=9.27
@export var evade_at:=10.52
@export var twist_at:=10.35
@export var duration:=16.15
@export_group("Camera beats")
@export var rear_at:=1.64
@export var side_at:=3.84
@export var close_at:=7.48
@export var glance_at:=9.48
@export var hand_at:=11.33
@export var pull_out_at:=11.86
@export var return_at:=14.64
const LINES = ["Bhai... ye kya ho raha hai mere saath?", "Kahan phas gaya yaar...", "Bas kisi tarah yahan se nikal jaun.", "Arey teri maa ki...!"]
const SPEECH = [
	preload("res://assets/audio/chase_intro/confused.res"),
	preload("res://assets/audio/chase_intro/lost.res"),
	preload("res://assets/audio/chase_intro/leave.res"),
	preload("res://assets/audio/chase_intro/panic.res")
]
@onready var escape=$"../ReturnEncounter"
@onready var game=$"../.."
@onready var bike=$"../../Motorcycle"
@onready var rider=bike.get_node("Rider")
@onready var eye:Camera3D=$"../../Player/Camera3D"
@onready var lens:Camera3D=$Tracking
@onready var shutter:MeshInstance3D=$Tracking/Shutter
@onready var hands=eye.get_node("Hands")
@onready var base_fov=lens.fov
@onready var road=$Road
@onready var motion=$Motion
@onready var bounce=$"../ReturnEncounter/EscapeBounce"
var original_bounce:Transform3D
var brightness:float
var interaction_enabled:bool
var reticle_visible:bool
var normal_speed:float
@onready var scare=$ScareGlow
var normal_acceleration:float
var launch_gain:=0.
var wind_tail:=0.
var phase:=Phase.WAITING
var travel:=0.
var elapsed:=0.
var spoken:=0
var start_angle:Basis
var next_call:=0.
var side:=1.
var reserved:=0.
var power:=1.
var entry_speed:=0.

func _ready():
	set_physics_process(false)
	# Compile the screen/depth pass during loading, before the throttle shot.
	if DisplayServer.get_name()!="headless" and hands.motion_blur:
		var warmup:=shutter.duplicate() as MeshInstance3D
		eye.add_child(warmup)
		warmup.show()
		RenderingServer.frame_post_draw.connect(warmup.queue_free,CONNECT_ONE_SHOT)

func begin_ride():
	if phase!=Phase.WAITING:return
	phase=Phase.RIDING
	normal_speed=bike.max_speed
	reserved=bike.fuel_floor
	bike.fuel_floor=minf(bike.fuel,bike.fuel_capacity*.05)
	road.barrier.collision_layer=0
	# Resume the two quiet beds only. Random calls stay disabled after the Jeep.
	for bed in [game.soundscape.wind,escape.jungle.ambience]:
		bed.volume_db=-40.
		bed.play()
	set_physics_process(true)

func reset_attempt():
	if phase==Phase.WAITING:return
	if phase==Phase.REVEAL:
		_release()
		escape.subtitle.clear()
	bike.fuel_floor=reserved
	bike.max_speed=normal_speed
	wind_tail=0.
	road.barrier.collision_layer=1
	for child in get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D:child.stop()
	motion.reset()
	motion.previous=Vector3.ZERO
	for bed in [game.soundscape.wind,escape.jungle.ambience]:bed.stop()
	phase=Phase.WAITING
	travel=0.
	elapsed=0.
	spoken=0
	side=1.
	set_physics_process(false)

func _say(i:int):
	$Speech.stream=SPEECH[i]
	$Speech.pitch_scale=1. if i==3 else [.96,1.,1.03][i]
	$Speech.play()
	escape._talk(LINES[i],SPEECH[i].get_length()+.49)

func _physics_process(delta:float):
	match phase:
		Phase.RIDING:
			game.soundscape.wind.volume_db=move_toward(game.soundscape.wind.volume_db,-31.,delta*5.)
			escape.jungle.ambience.volume_db=move_toward(escape.jungle.ambience.volume_db,-32.,delta*5.)
			if bike.mode!=bike.Mode.RIDING or not bike.engine_running or bike.fallen:return
			var distance:float=bike.get_position_delta().dot(Vector3.FORWARD)
			if distance<=.1*delta:return
			travel+=delta
			if spoken<3 and travel>=line_times[spoken] and not $Speech.playing:
				_say(spoken)
				spoken+=1
			if travel<ride_seconds or spoken<3 or $Speech.playing:return
			var p:=road.to_local(bike.global_position) as Vector3
			if bike.global_basis.z.z<.74 or p.z>road.trees[1].z or bike._speed<1.:return
			var index:=floori((road.trees[0].z-p.z)/road.spacing)
			if index<0 or index+4>=road.trees.size():return
			# Start when the motorcycle has just passed the first launch tree.
			if road.trees[index].z-p.z<.62:_start(index)
		Phase.REVEAL:
			var previous=elapsed
			elapsed+=delta
			_direct(previous,elapsed)
			if elapsed>=duration:
				_release()
				phase=Phase.CHASE
				motion.reset()
				next_call=1.6
				$Score.play()
				if has_node("../MountainChase"):
					set_physics_process(false)
					$"../MountainChase".begin()
		Phase.CHASE:
			if wind_tail>0.:
				wind_tail=move_toward(wind_tail,0.,delta*.5)
				game.soundscape.wind.volume_db=lerpf(-31.,-18.5,wind_tail)
			next_call-=delta
			if next_call<=0.:
				side=-side
				$Distant.global_position=bike.to_global(Vector3(7.*side,2.,9.))
				$Distant.pitch_scale=.87+side*.069
				$Distant.play()
				next_call=randf_range(8.,13.)

func _start(index:int):
	phase=Phase.REVEAL
	motion.first=index
	if has_node("../MountainChase"):$"../MountainChase"._focus()
	elapsed=0.
	power=bike.drive_power
	normal_acceleration=bike.acceleration
	entry_speed=bike._speed
	escape._lock()
	interaction_enabled=escape.io.is_physics_processing()
	reticle_visible=escape.io.get_node("HUD/Crosshair").visible
	escape.io.get_node("HUD/Crosshair").hide()
	escape.io.set_physics_process(false)
	escape.io.prompt.text=""
	original_bounce=bounce.transform
	brightness=bounce.light_energy
	bounce.show()
	escape.body.encounter=null
	start_angle=eye.basis
	bike.cinematic_drive=true
	lens.global_transform=eye.global_transform
	lens.fov=eye.fov
	lens.cull_mask=eye.cull_mask
	lens.make_current()
	lens.reset_physics_interpolation()
	_direct(-1.,0.)

func _release():
	escape.departure.reset()
	escape.departure.ring.show()
	if has_node("../MountainChase"):$"../MountainChase"._unfocus()
	shutter.hide()
	scare.hide()
	launch_gain=0.
	bike.acceleration=normal_acceleration
	bounce.hide()
	bounce.transform=original_bounce
	bounce.light_energy=brightness
	escape.io.set_physics_process(interaction_enabled)
	escape.io.get_node("HUD/Crosshair").visible=reticle_visible
	bike.cinematic_drive=false
	bike.cinematic_input=Vector2.ZERO
	rider.throttle_closeup=0.
	bike.drive_power=power
	escape.body.look_back=0.
	escape.body.panic_lean=0.
	escape._unlock()
	eye.make_current()

func _direct(previous:float,t:float):
	# Unload the wrist, then roll it open just before her fingers close.
	# Use the same input for the rider's hand and the actual drivetrain.
	var roll_on:=smoothstep(twist_at,twist_at+.29,t)
	rider.throttle_closeup=smoothstep(glance_at,twist_at-.12,t)*(1.-smoothstep(pull_out_at+.22,return_at,t))
	var take_up:=lerpf(.33,.08,smoothstep(glance_at,twist_at-.04,t))
	var p:Vector3=road.to_local(bike.global_position)
	var steer:=wrapf(bike.rotation.y-atan2(p.x,4.9),-PI,PI)
	bike.cinematic_input=Vector2(clampf(steer*2.25,-1.,1.),lerpf(take_up,1.,roll_on))
	bike.max_speed=lerpf(normal_speed,escape_speed,smoothstep(twist_at+.29,pull_out_at+2.167,t))
	bike.drive_power=lerpf(lerpf(entry_speed/normal_speed,.60,smoothstep(0.,1.68,t)),power,roll_on)
	eye.basis=start_angle.slerp(Basis(Vector3.RIGHT,-.385+.177*smoothstep(return_at,duration,t)),smoothstep(0.,rear_at,t))
	escape.body.look_back=smoothstep(scream_at+.12,glance_at-.26,t)*(1.-smoothstep(glance_at+.12,hand_at-.1,t))
	escape.body.panic_lean=smoothstep(glance_at+.38,hand_at,t)*(1.-smoothstep(return_at,duration,t))
	var cry:=smoothstep(scream_at-.15,scream_at+.03,t)*(1.-smoothstep(glance_at,glance_at+1.,t))
	motion.sample(t,p,cry)
	if escape.actor.visible:
		$Question.global_position=escape.actor.face
		$Cry.global_position=escape.actor.face
	# Reuse the escape's existing shadowless bounce as the subject changes.
	var key:=Vector3(-1.35,2.21,.25)
	var pass_to_tree:=smoothstep(2.32,3.55,t)*(1.-smoothstep(motion.launch_time-.14,motion.launch_time+.05,t))
	key=key.lerp(bike.to_local(escape.actor.face)+Vector3(-1.19,.53,-.92),pass_to_tree)
	key=key.lerp(Vector3(.78,1.84,-.48),smoothstep(motion.launch_time+.53,hand_at,t))
	bounce.global_position=bike.to_global(key)
	bounce.light_energy=.84*smoothstep(.05,1.17,t)*(1.-smoothstep(return_at,duration,t))
	if previous<question_at and t>=question_at:
		$Question.play()
		escape._talk("Kahan ja raha hai...?",2.63)
	if previous<scream_at and t>=scream_at:$Cry.play()
	if previous<reaction_at and t>=reaction_at:_say(3)
	if previous<twist_at and t>=twist_at:$Engine.play()
	$Cry.volume_db=-4.-11.*smoothstep(reaction_at-.25,reaction_at,t)
	if t>=twist_at:
		_launch(t,t-previous,roll_on)
	_track(t,cry)
	_blink(previous,t)
	scare.follow(escape.actor,lens,t-scream_at,.85)
	# Let the tree portrait, near miss and throttle detail read cleanly.
	var passing:=smoothstep(0.,.9,t)*(1.-smoothstep(4.25,5.58,t))
	var launch:=launch_gain*smoothstep(twist_at,twist_at+.68,t)
	_expose(shutter,bike.get_position_delta()/maxf(.001,t-previous),.097*passing+.115*launch)

func _blink(previous:float,t:float):
	var age:float=t-motion.launch_time
	if age<-.36:return
	var fx=escape.departure
	if age>=.42:
		if previous<motion.launch_time+.42:
			fx.reset()
			fx.ring.show()
		return
	var arrival:=age>=0.
	if previous<motion.launch_time-.27 and age>=-.27:escape._sound("teleport",-10.)
	var life:=age/.42 if arrival else (age+.36)/.36
	var point:Vector3=escape.actor.global_position
	fx.begin_at(point,lens.global_position)
	fx.ring.hide()
	fx.sparks.show()
	fx.halo.show()
	fx.halo.material_override.set_shader_parameter("age",life*.69)
	fx.ember_material.set_shader_parameter("age",life*.69)
	fx.glow.light_energy=(.82 if arrival else 2.5)*sin(PI*life)
	if previous<motion.launch_time and arrival:fx.reset_physics_interpolation()

func _expose(quad:MeshInstance3D,velocity:Vector3,seconds:float):
	quad.visible=hands.motion_blur and seconds>.001 and velocity.length_squared()>.05
	if not quad.visible:return
	var mat:ShaderMaterial=quad.material_override
	var actor=escape.actor
	var center:Vector3=actor.global_position.lerp(actor.face,.55)-bike.global_position if actor.visible else Vector3.UP*100.
	mat.set_shader_parameter("bike_origin",bike.global_position)
	mat.set_shader_parameter("hunter_center",center)
	mat.set_shader_parameter("exposure_travel",velocity*seconds)

func _launch(t:float,delta:float,roll_on:float):
	# Give the throttle a short pull through the normal motorcycle physics.
	var pull:=roll_on*(1.-smoothstep(.55,.88,t-twist_at))
	bike.acceleration=lerpf(normal_acceleration,10.5,pull)
	var travel_step:Vector3=bike.get_position_delta()
	var speed:=travel_step.length()/delta
	launch_gain=clampf(inverse_lerp(normal_speed*.60,escape_speed,speed),0.,1.)
	var tracking:=1.-smoothstep(return_at,duration,t)
	# The rising speed cap would otherwise make the running engine pitch dip.
	if bike._engine_audio:
		bike._engine_audio.pitch_scale=lerpf(1.21,1.45,launch_gain)
		bike._engine_audio.volume_db+=launch_gain*6.*tracking
	wind_tail=move_toward(wind_tail,launch_gain,delta)
	game.soundscape.wind.volume_db=lerpf(-31.,-18.5,wind_tail)

func _track(t:float,cry:float):
	var rear:=smoothstep(0.,rear_at,t)
	var side_view:=smoothstep(rear_at,side_at,t)
	var close:=smoothstep(side_at+.09,close_at,t)
	var turn:=smoothstep(close_at+.34,glance_at-.25,t)
	# Finish the sleeve pan before the rev. Keep the grip framed through the roll.
	var grip:=smoothstep(glance_at-.12,twist_at-.19,t)
	var pull_out:=smoothstep(pull_out_at,return_at-.18,t)
	var home:=smoothstep(return_at,duration,t)
	var start:Transform3D=bike.global_transform.affine_inverse()*eye.global_transform
	var pos:Vector3=$Rear.position.lerp($Side.position+Vector3.BACK*3.42,side_view)
	pos.x-=.86*sin(PI*side_view)
	var aim:=Vector3(0,1.06,-.35).lerp(Vector3(.18,1.36,1.14),side_view)
	var face:Vector3=bike.to_local(escape.actor.face)
	if close>0.:
		# Arc around the saddle and follow the moving face down from the branches.
		pos=pos.lerp(Vector3(-.49,1.52,.57),close)+Vector3(-.63,.19,3.67)*sin(PI*close)
		var focus=face-Vector3.UP*.16
		# Match the sightline across the blink, without sweeping over the empty road.
		var blink:=smoothstep(motion.launch_time-.24,motion.launch_time+.23,t)
		var tree=bike.to_local(road.to_global(motion.mark(3)))+Vector3.UP*1.24
		var arrival=Vector3(1.79,2.03,2.57)
		if blink>0. and blink<1.:
			focus=tree.normalized().slerp((arrival if t<motion.launch_time else focus).normalized(),blink)*lerpf(tree.length(),arrival.length(),blink) + Vector3(0,1.36,0)*sin(PI*blink)
		focus=focus.lerp(Vector3(.32,1.3,.21),smoothstep(6.93,8.35,t)*.48)
		aim=aim.lerp(focus,smoothstep(0.,.4,close))
	# Track from inside the tree line to keep her face in front of the lens.
	var portrait:=smoothstep(4.74,6.27,t)*(1.-smoothstep(6.73,7.48,t))
	pos=pos.lerp(face+Vector3(-1.12,.04,-1.23),portrait)
	aim=aim.lerp(face-Vector3.UP*.12,portrait)
	var shirt:Vector3=bike.to_local(motion.shoulder(1.))
	# Side-on detail of the last few centimetres between nail tips and cloth.
	var wrist:Vector3=bike.to_local(motion.reaching_hand)
	# Once she falls behind, finish the original pan on the sleeve and grip.
	wrist=wrist.lerp(shirt+Vector3(.27,.05,.36),smoothstep(evade_at+.07,evade_at+.6,t))
	var edge:=shirt+Vector3(.1,.028,.072)
	var insert:=shirt+Vector3(.01,.225,.32)
	pos=pos.lerp(insert,turn)
	aim=aim.lerp(edge.lerp(wrist,.18),turn)
	var bar:Vector3=bike.to_local(rider.right.global_position)
	var hand:Vector3=bar+$WristOffset.position
	# Bow out above the sleeve so the reaching fingers and rotating wrist
	# share one sightline before settling into the throttle close-up.
	pos=pos.lerp(hand,grip)+Vector3(.19,.12,.062)*sin(grip*PI)
	aim=aim.lerp(bar+Vector3(-.035,.018,.016),smoothstep(.03,.93,grip))-Vector3.UP*.035*sin(PI*grip)
	pos=pos.lerp($Launch.position,pull_out)
	pos.z+=.54*sin(PI*pull_out)
	aim=aim.lerp(Vector3(.04,.98,-.21),pull_out)
	var expansion:=smoothstep(pull_out_at,pull_out_at+.99,t)
	pos.z+=.17*sin(PI*expansion)
	var direction:Vector3=(aim-pos).normalized()
	# Open the view at the twist, keeping the rider off-centre and road in sight.
	var behind:=smoothstep(pull_out_at+.16,pull_out_at+1.26,t)
	direction=direction.slerp(pos.direction_to(Vector3(.28,1.035,-1.15)),behind)
	if rear<1.:
		pos=start.origin.lerp(pos,rear)+Vector3(-.83,.39,0)*sin(PI*rear)
		direction=escape._pan_direction(-start.basis.z,direction,rear,.18)
	if home>0.:
		pos=pos.lerp(start.origin,home)+Vector3(.23,.19,0)*sin(PI*home)
		direction=escape._pan_direction(direction,-start.basis.z,home,.15)
	var shake:float=eye.get_node("Hands").camera_motion*cry*exp(-maxf(t-scream_at,0.)*3.4)
	pos+=Vector3(.014*sin(t*59.),.022*sin(t*51.),0)*shake
	lens.set_cull_mask_value(19,rear>.23 and home<.84)
	lens.set_cull_mask_value(17,rear>.23 or eye.get_cull_mask_value(17))
	lens.fov=lerpf(eye.fov,base_fov,rear*(1.-home))-6.*grip*(1.-pull_out)
	if launch_gain>0.:
		var surge:float=launch_gain*(1.-home)*hands.camera_motion
		pos+=Vector3(sin(t*61.),sin(t*97.),0.)*lerpf(.0009,.004,pull_out)*surge
		lens.fov+=6.*surge*smoothstep(twist_at,twist_at+1.,t)
	lens.fov=lerpf(lens.fov,69.+12.*home,expansion*hands.camera_motion)
	lens.global_transform=bike.global_transform*Transform3D(Basis.looking_at(direction),pos)
