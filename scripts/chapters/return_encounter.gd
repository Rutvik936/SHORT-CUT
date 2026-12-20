extends Node3D
## Production-only bridge between CP1 and free riding. The prototype encounter and
## thirty-count escape remain isolated in their original scenes.
enum Phase { RETURN_FROM_JEEP, SHADOW_CINEMATIC, TWIG_CINEMATIC, SHOULDER_JUMPSCARE,
	SIDE_PASSAGE_ESCAPE, LEG_GRAB_CINEMATIC, BHAKSHI_CHALLENGE, COUNTDOWN_ESCAPE,
	REFUELLING, IGNITION_ATTEMPTS, MOUNTING, FREE_RIDE }
const STINGER = preload("res://assets/audio/jumpscares/rabbit/sting.res")
const CLIPS = {
	"rush":preload("res://assets/audio/return/kick_rush.res"),
	"bajrang":preload("res://assets/audio/return/jai_bajrangbali.res"),
	"teleport":preload("res://assets/audio/return/teleport.res"),
	"sting": STINGER,
	"twig":preload("res://assets/audio/forest/twig0.ogg"),
	"metal":preload("res://assets/audio/forest/can0.ogg"),
	"step":preload("res://assets/audio/forest/step1.ogg"),
	"pulse":preload("res://assets/audio/return/pulse.res"),
	"laugh":preload("res://assets/audio/return/laugh.res"),
	"mock":preload("res://assets/audio/return/mock.res"),
	"slap":preload("res://assets/audio/return/slap.res"),
	"kick":preload("res://assets/audio/return/kick.res"),
	"clack":preload("res://assets/audio/return/clack.res"),
	"final_kick":preload("res://assets/audio/return/final_kick.res"),
	"launch":preload("res://assets/audio/return/launch.res"),
	"bullet_catch":preload("res://assets/audio/return/bullet_catch.res"),
	"bullet_run":preload("res://assets/audio/return/bullet_run.res"),
	"cough":preload("res://assets/audio/return/cough.res"),
	"cloth":preload("res://assets/audio/return/cloth.res"),
	"pour":preload("res://assets/audio/return/pour.res"),
	"scream":preload("res://assets/audio/return/scream.res"),
	"bhakshi_lunge":preload("res://assets/audio/return/bhakshi_lunge.res"),
	"bhakshi_departure":preload("res://assets/audio/return/bhakshi_departure.res"),
}
const COUNTS = [
	preload("res://assets/audio/return/count1.res"),
	preload("res://assets/audio/return/count2.res"),
	preload("res://assets/audio/return/count3.res"),
	preload("res://assets/audio/return/count4.res"),
	preload("res://assets/audio/return/count5.res"),
	preload("res://assets/audio/return/count6.res"),
	preload("res://assets/audio/return/count7.res"),
	preload("res://assets/audio/return/count8.res"),
	preload("res://assets/audio/return/count9.res"),
	preload("res://assets/audio/return/count10.res"),
	preload("res://assets/audio/return/count11.res"),
	preload("res://assets/audio/return/count12.res"),
	preload("res://assets/audio/return/count13.res"),
	preload("res://assets/audio/return/count14.res"),
	preload("res://assets/audio/return/count15.res"),
	preload("res://assets/audio/return/count16.res"),
	preload("res://assets/audio/return/count17.res"),
	preload("res://assets/audio/return/count18.res"),
	preload("res://assets/audio/return/count19.res"),
	preload("res://assets/audio/return/count20.res"),
]
const KICK_TIMES = [1.1,.8,1.2,.9,2.]
@onready var jungle = get_parent()
@onready var game = jungle.get_parent()
@onready var actor = $Bhakshi
@onready var rabbit = $"../RabbitRun"
@onready var timeline = $Timeline
@onready var targets = $BulletTargets
@onready var cap
var player
var bike
var prior_engine_stream:AudioStream
var can
var cam
var body
var io
var subtitle
var state := Phase.RETURN_FROM_JEEP
var locked := false
var busy := false
var attempts := 0
var number := 0
var awaiting_bees := false
var next_number := 0.
var run_distance := 0.
var urgency := 0.
var pulse_at := 0.
var line_at := 0.
var laughter_at := 0.
var phase_age := 0.
var previous := -1.
var start := Transform3D.IDENTITY
var start_eye := Transform3D.IDENTITY
var eye := Vector3.ZERO
var anchor := Transform3D.IDENTITY
var initial_cap := Transform3D.IDENTITY
var old_visual := Vector3.ZERO
var start_fuel := 0.
var spectator: DevSpectatorCamera
var left_grip := 0.
var left_hand := Transform3D.IDENTITY
var stance := 0.
var bend := 0.
var gait := 0.
var recoil := 0.
var prior_controls := []
var fx := []
var elapsed := 0.
var retreat := 0.
var step_back := 0.
var turn := 0.
var lunge := 0.
var flinch := 0.
var spread := 0.
var strain := 0.
var advance := 0.
var rise := 0.
var slap := 0.
var gesture := 0.
var aside := 0.
var pour := 0.
var cap_open := 0.
var foot_contact := 0.
var stroke := 0.
var grasp := 0.
var swing := 0.
var settle := 0.

var departure = preload("res://scripts/chapters/bhakshi_teleport.gd").new()
const LOOK_BACK := 1.4
const TELEPORT_START := LOOK_BACK + 0.7

func _ready():
	add_child(departure)
	departure.setup(actor)
	set_physics_process(false)
	# Compile the skinned surface variants with the existing one-frame warm-up.
	if DisplayServer.get_name()!="headless":
		actor.position=Vector3(0,-40,0)
		# Build the seated skin before the two-second attachment, then restore the original.
		actor.seated_skin_visible(true)
		actor._drape("shoulder")
		actor.show()
		# Compile the particles offstage rather than on the impact frame.
		var sparks=$BulletTargets/KickSparks.duplicate()
		add_child(sparks)
		sparks.position=actor.position+Vector3.UP
		sparks.show()
		sparks.restart()
		RenderingServer.frame_post_draw.connect(sparks.queue_free,CONNECT_ONE_SHOT)
		# Warm the local light on the actual road and vegetation in the loading viewport.
		# Only the shadowless light is active here, below visible intensity.
		var road=jungle.to_global(Vector3(0,0,-406))
		departure.global_position=road
		departure.glow.position=Vector3.UP
		departure.glow.light_energy=.00001
		departure.show()
		departure.sparks.hide()
		$"../PetrolDiscovery"._prime_view(road+Vector3(-9,1.5,0),road+Vector3.UP)
		$"../PetrolDiscovery"._prime_view(actor.global_position+Vector3(0,1.3,2),actor.global_position+Vector3.UP)
		RenderingServer.frame_post_draw.connect(actor.hide,CONNECT_ONE_SHOT)
		RenderingServer.frame_post_draw.connect(actor.seated_skin_visible.bind(false),CONNECT_ONE_SHOT)
		RenderingServer.frame_post_draw.connect(_prime_departure,CONNECT_ONE_SHOT)
	jungle.checkpoint_prepared.connect(_register)
	for i in 5:
		var channel = AudioStreamPlayer.new()
		add_child(channel)
		fx.append(channel)

func _register(store):
	player = game.player
	bike = game.bike
	can = jungle.canister
	cam = player.camera
	io = game.interaction
	body = player.get_node("Rutvik")
	subtitle = game.get_node("HUD/OptionalSubtitle")
	cap = bike.find_child("Pivot_FillerCap",true,false)
	if cap: initial_cap = cap.transform
	old_visual = bike.get_node("Visuals").position
	store.register_participant(&"return_encounter", _capture, _restore)
	set_physics_process(true)

func _prime_departure():
	# Compile the dissolve offstage after the shoulder material has been restored.
	departure.reset()
	departure.sparks.show()
	if state!=Phase.RETURN_FROM_JEEP or actor.position.y > -39.:return
	var point=actor.global_position
	var eye_point=point+Vector3(0,1.3,2)
	departure.begin_at(point,eye_point)
	departure.sample_at(.28)
	actor.show()
	$"../PetrolDiscovery"._prime_view(eye_point,point+Vector3.UP)
	RenderingServer.frame_post_draw.connect(actor.hide,CONNECT_ONE_SHOT)
	RenderingServer.frame_post_draw.connect(departure.reset,CONNECT_ONE_SHOT)

func _capture():
	return {"eye":cam.position}

func _restore(saved):
	$"../ChaseIntro".reset_attempt()
	if state==Phase.MOUNTING:_end_tracking()
	game.soundscape.bike_sequence=false
	if prior_engine_stream:
		bike._engine_audio.stream=prior_engine_stream
		prior_engine_stream=null
	_clear_kick_vision()
	_reset_run()
	departure.reset()
	bike.remove_collision_exception_with(player)
	if locked:
		_unlock()
	timeline.stop(true)
	state = Phase.RETURN_FROM_JEEP
	attempts = 0
	number = 0
	awaiting_bees=false
	$BulletTargets/KickSparks.emitting=false
	$BulletTargets/KickSparks.hide()
	$BulletTargets/KickFlash.hide()
	next_number = 0.
	urgency = 0.
	$DistantLaugh.stop()
	actor.hide()
	$Twig.hide()
	$Twig/Snap.rotation.y = -.12
	targets.hide()
	cam.make_current()
	cam.position = saved.eye
	if cap:cap.transform = initial_cap
	bike.get_node("Visuals").position = old_visual
	can.max_contacts_reported = old_contacts
	io.encounter_vehicle_blocked = false
	$Breathing.reset_breath()
	for sound in fx+[$Heart,$Voice,$Effects]:
		sound.stop()
	subtitle.clear()
	_clear_pose()

func _clear_pose():
	spread=0.
	strain=0.
	stance=0.
	bend=0.
	grasp=0.
	foot_contact=0.
	stroke=0.
	left_grip=0.
	gait=0.
	recoil=0.
	flinch=0.
	swing=0.
	settle=0.
	step_back=0.
	turn=0.
	waiting_for_metal=false
	body.hold.pouring=false

func _lock():
	if locked:return
	locked=true
	for child in game.get_children():
		if child is DevSpectatorCamera and child.is_processing_unhandled_input():
			spectator=child
			child.set_process_unhandled_input(false)
	prior_controls=[player.is_physics_processing(),player.is_processing_unhandled_input(),jungle.is_processing_unhandled_key_input()]
	player.velocity=Vector3.ZERO
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	jungle.set_process_unhandled_key_input(false)
	io._pending_actions.clear()
	eye=cam.position
	body.encounter=self
	game.objective.text=""
	subtitle.clear()

func _unlock():
	if state==Phase.SHOULDER_JUMPSCARE:
		_unseat_bhakshi()
		cam.far=shoulder_far
		io.set_physics_process(shoulder_input)
		shoulder_load=0.
	locked=false
	if spectator:
		spectator.set_process_unhandled_input(true)
		spectator=null
	busy=false
	cam.make_current()
	cam.position=eye
	player.set_physics_process(prior_controls[0])
	player.set_process_unhandled_input(prior_controls[1])
	jungle.set_process_unhandled_key_input(prior_controls[2])
	body.encounter=null
	io._pending_actions.clear()
	_clear_pose()

func _play(phase,clip):
	_lock()
	state=phase
	phase_age=0.
	previous=-1.
	start=player.global_transform
	start_eye=cam.global_transform
	busy=true
	timeline.play(clip)
	timeline.advance(0.)
	_pose()

func _cue(t):
	return previous<t and elapsed>=t

func _sound(key,db=-10.,pitch=1.,channel=null,offset=0.):
	if channel==null:
		for c in fx:
			if not c.playing:
				channel=c
				break
	if channel==null:return
	channel.stream=CLIPS[key]
	channel.volume_db=db
	channel.pitch_scale=pitch
	channel.play(offset)

func _talk(text,duration):
	subtitle.show_line(text)
	subtitle.get_node("Timer").start(duration)

func _unhandled_input(event):
	if not locked or get_tree().paused:return
	if state==Phase.IGNITION_ATTEMPTS and not busy and event.is_action_pressed("bike_engine",false):
		if attempts==4:
			# Commit the fifth press now, but finish the spoken count before Kick5.
			awaiting_bees=true
			busy=true
		else:
			attempts+=1
			_play(state,"Kick"+str(attempts))
		get_viewport().set_input_as_handled()

func _physics_process(delta):
	actor.clock+=delta
	phase_age+=delta
	if state==Phase.RETURN_FROM_JEEP:
		if not rabbit.triggered or rabbit.running:return
		io.encounter_vehicle_blocked=true
		if can.is_carried and player.velocity.x>.05 and $BhakshiShadowEncounterTrigger.overlaps_body(player):
			targets.global_transform=bike.global_transform
			_play(Phase.SHADOW_CINEMATIC,"Shadow")
		return
	if state==Phase.FREE_RIDE:return
	if state==Phase.SIDE_PASSAGE_ESCAPE:
		_run()
	elif state==Phase.COUNTDOWN_ESCAPE:
		if locked:
			_lift_can()
			return
		_run_vision(delta)
		_escape()
	if state==Phase.MOUNTING and bike.engine_running:
		# Keep the same powered frames with their shots (0.14 s at catch,
		# 0.35 s on the grip, 0.21 s on the wide). No extra throttle or fuel
		# consumption for the camera travel between them.
		if elapsed<3.34 or (elapsed>=THROTTLE_IN and elapsed<THROTTLE_OUT) or (elapsed>=WIDE_IN and elapsed<RIDE_BLEND):
			bike._update_riding(1.,0.,delta)
	if state>=Phase.COUNTDOWN_ESCAPE:
		_count(delta)
	if state>=Phase.COUNTDOWN_ESCAPE and state<=Phase.IGNITION_ATTEMPTS:
		_escape_audio(delta)
	elif state>=Phase.SIDE_PASSAGE_ESCAPE and state<Phase.COUNTDOWN_ESCAPE:
		pulse_at-=delta
		if pulse_at<=0.:
			_sound("pulse",-15.,.96,$Heart)
			pulse_at=.58 if state==Phase.SIDE_PASSAGE_ESCAPE else .73
	if not locked:return
	io.prompt.text=""
	if awaiting_bees:
		if number<COUNTS.size() or next_number>0. or ($Voice.playing and DisplayServer.get_name()!="headless"):return
		awaiting_bees=false
		attempts=5
		_play(state,"Kick5")
		return
	if not busy:
		io.prompt.text="F — Kick-start motorcycle."
		return
	previous=elapsed
	timeline.advance(delta)
	elapsed=snappedf(elapsed,.00001)
	_pose()
	if not timeline.is_playing() or elapsed>=snappedf(timeline.current_animation_length,.00001):
		_finish()

func _pose():
	match state:
		Phase.SHADOW_CINEMATIC:_shadow(elapsed)
		Phase.TWIG_CINEMATIC:
			if timeline.assigned_animation == &"Bolt": _bolt(elapsed)
			else: _twig(elapsed)
		Phase.SHOULDER_JUMPSCARE:_shoulder(elapsed)
		Phase.LEG_GRAB_CINEMATIC:_grab(elapsed)
		Phase.BHAKSHI_CHALLENGE:_challenge(elapsed)
		Phase.REFUELLING:_pour(elapsed)
		Phase.IGNITION_ATTEMPTS:_kick(elapsed)
		Phase.MOUNTING:_mount(elapsed)

func _finish():
	match state:
		Phase.SHADOW_CINEMATIC:_play(Phase.TWIG_CINEMATIC,"Twig")
		Phase.TWIG_CINEMATIC:
			if timeline.assigned_animation != &"Bolt":
				departure.reset()
				actor.hide()
				_play(Phase.TWIG_CINEMATIC,"Bolt")
				return
			_seat_bhakshi()
			_play(Phase.SHOULDER_JUMPSCARE,"Shoulder")
		Phase.SHOULDER_JUMPSCARE:
			_unlock()
			state=Phase.SIDE_PASSAGE_ESCAPE
			phase_age=0.
			line_at=0.
			laughter_at=1.
			game.objective.text="RUN!"
		Phase.LEG_GRAB_CINEMATIC:_play(Phase.BHAKSHI_CHALLENGE,"Challenge")
		Phase.BHAKSHI_CHALLENGE:
			actor.hide()
			subtitle.clear()
			state=Phase.COUNTDOWN_ESCAPE
			phase_age=0.
			can.timed_refuelling=true
			can.refuelling_enabled=true
			_begin_run()
		Phase.REFUELLING:
			_set_down()
			state=Phase.IGNITION_ATTEMPTS
			game.objective.text="Start the motorcycle."
			busy=false
		Phase.IGNITION_ATTEMPTS:
			busy=false
			if attempts==5:_play(Phase.MOUNTING,"Mount")
		Phase.MOUNTING:
			_end_tracking()
			io.encounter_vehicle_blocked=false
			cam.position=eye
			var mounted=bike.begin_use(io,false)
			bike.remove_collision_exception_with(player)
			if mounted:
				eye=cam.position
				body.blend=1.
				bike.fuel_consumption_enabled=true
				jungle.stage=jungle.Stage.HANDOFF
				state=Phase.FREE_RIDE
				_unlock()
				$"../ChaseIntro".begin_ride()
				game.objective.text=""
				$Heart.stop()
				targets.hide()
			else:
				_unlock()
				game.objective.text="Mount the motorcycle."

func _aim(point,amount=1.):
	var aim=Basis.looking_at(point-cam.global_position,Vector3.UP)
	cam.global_basis=start_eye.basis.slerp(aim,amount)


func _shadow(t):
	var mark=$BulletTargets/Shadow.global_position
	actor.perform(Transform3D(Basis(Vector3.UP,PI*.5),mark),"shadow",t,self)
	if _cue(.8):$Breathing.rest=0.
	if _cue(2.5):_talk("Mujhe yeh theek nahi lag raha...",2.3)
	for at in [4.55,5.24,5.91]:
		if _cue(at):_sound("step",-16.,.98+retreat*.1)
	gait=sin(retreat*3.*PI)
	player.global_position=start.origin.lerp(Vector3(-16.18,start.origin.y,to_global(Vector3(0,0,-406)).z),retreat)
	var a=smoothstep(.4,1.5,t)
	player.rotation.y=lerp_angle(start.basis.get_euler().y,-PI/2.,a)
	cam.position=eye+Vector3(0,.006*sin(t*4.)+.028*absf(gait),0)
	_aim(mark+Vector3.UP*1.31,a)
	if t>=5.95:
		$Twig.global_transform=player.global_transform.translated_local(Vector3(.112,.013,.263))
		$Twig.show()

func _bolt(t):
	var drive := clampf((t-.22)/.38,0.,1.)
	var push := drive*drive
	var direction:Vector3 = bike.global_position-start.origin
	direction.y=0.
	player.global_position=start.origin+direction.normalized()*.29*push
	step_back=1.-sin(PI*drive)*.45
	gait=sin(PI*drive)*.58
	cam.position=eye+Vector3(.012*gait,-.034*gait,-.045*gait)
	_aim(bike.global_position+Vector3.UP*1.04,smoothstep(0.,.31,t))
	if _cue(.56):_sound("step",-15.,1.08)

func _twig(t):
	if _cue(0.):
		$Twig/Insert.look_at($Twig.global_position+Vector3.UP*.064)
		$Twig/Insert.make_current()
	if _cue(1.):
		_sound("twig",-5.,1.12)
		$Twig/Snap.rotation.y=.62
	if _cue(LOOK_BACK):cam.make_current()
	# Hold the final shadow pose once the original insert returns to the player.
	if t<LOOK_BACK:
		actor.perform(actor.global_transform,"shadow",t,self)
	if _cue(TELEPORT_START):
		departure.begin_at(actor.global_position,cam.global_position)
		_sound("teleport",-9.)
	if departure.visible:departure.sample_at(t-TELEPORT_START)
	if _cue(TELEPORT_START+1.15):actor.hide()

# The actor is a child of the animated spine only for the seated beat.
# Its source scene contains visual meshes and no collision objects.
var shoulder_socket: BoneAttachment3D
var shoulder_load := 0.
var shoulder_input := false
var shoulder_shadows := {}
const CHANT_START := 10.3
const CHANT := preload("res://assets/audio/return/jai_hanuman.res")
const FIRST_SYLLABLE := 4410. / 22050. # Silent lead-in in the PCM clip.
var shoulder_far:float
var chant_latency:float

func _seat_bhakshi():
	shoulder_socket=BoneAttachment3D.new()
	shoulder_socket.name="BhakshiShoulderSeat"
	body.rig.add_child(shoulder_socket)
	shoulder_socket.bone_name="Spine"
	actor.seated_skin_visible(true)
	actor.reparent(shoulder_socket,false)
	actor.transform=Transform3D(Basis(Vector3.UP,PI),Vector3(0,.394,.092))
	for mesh in actor.find_children("*","MeshInstance3D",true,false):
		shoulder_shadows[mesh]=mesh.cast_shadow
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	actor.reset_physics_interpolation()

func _unseat_bhakshi():
	if not shoulder_socket:return
	actor.hide()
	actor.reparent(self)
	actor.seated_skin_visible(false)
	shoulder_socket.get_parent().remove_child(shoulder_socket)
	shoulder_socket.queue_free()
	shoulder_socket=null
	for mesh in shoulder_shadows:mesh.cast_shadow=shoulder_shadows[mesh]
	shoulder_shadows.clear()

func _shoulder_audio(t):
	if _cue(7.):
		$Heart.stop()
	for beat in [2.62,3.29,3.97]:
		if _cue(beat):
			_sound("step",-15.,.94+.051*sin(beat*6.))
			_sound("cloth",-23.,1.04+.04*cos(beat*3.))
	for beat in [5.5,6.16,6.73]:
		if _cue(beat):_sound("pulse",-17.+(beat-5.5)*2.,.96,$Heart)
	if _cue(9.7):
		$Breathing.startle()
		_sound("sting",-7.,.88)
		_sound("laugh",-13.,1.18)
		_sound("scream",-11.)
	# Queue silent samples early so mixer scheduling and output buffering do not
	# push the first syllable past the approved cue. Effects is a dedicated 2D player.
	if _cue(CHANT_START-.15):
		chant_latency=AudioServer.get_output_latency()
		# Match the presentation of this physics tick to the centre of a mix block.
		var next_mix=AudioServer.get_time_to_next_mix()
		var mix_period=next_mix+AudioServer.get_time_since_last_mix()
		var lead=next_mix+chant_latency-1./Engine.physics_ticks_per_second-.5*mix_period
		$Effects.stream=CHANT
		$Effects.volume_db=-4.
		$Effects.play(clampf(FIRST_SYLLABLE-(CHANT_START-t)+lead,0.,FIRST_SYLLABLE))
	if shoulder_socket and t>=CHANT_START:
		var heard=$Effects.get_playback_position()+AudioServer.get_time_since_last_mix()-chant_latency
		var silent=DisplayServer.get_name()=="headless" or not $Effects.playing
		if silent or heard+1./Engine.physics_ticks_per_second>=FIRST_SYLLABLE:
			_unseat_bhakshi()
	if _cue(CHANT_START):
		_talk("JAI HANUMAN GYAN GUN SAGAR!",1.95)
	if _cue(11.31) or _cue(11.64) or _cue(11.95):_sound("step",-13.,1.07)

func _shoulder(t):
	if _cue(0.):
		# The shoulder turn otherwise first draws Tapri over 400 m away.
		# Full depth fog ends at 53 m. Keep a generous margin for the entire shot.
		shoulder_far=cam.far
		cam.far=minf(shoulder_far,155.)
		shoulder_input=io.is_physics_processing()
		io.set_physics_process(false)
		io._pending_actions.clear()
	_shoulder_audio(t)
	var check=smoothstep(.8,1.31,t)-smoothstep(1.48,2.,t)
	var turn_out=smoothstep(10.56,11.43,t)
	var run=clampf(t-11.,0.,1.)
	var ahead=-start.basis.z
	var walk=clampf((t-2.)*.5,0.,1.)
	# Three measured strides with a short ease into the stop.
	var progress=walk-.046*sin(TAU*walk)
	var walk_cycle=walk*3.*PI
	var bob=sin(walk_cycle)
	var point=start.origin+ahead*(1.86*progress)
	var exit_point=Vector3(-17.15,start.origin.y,start.origin.z-.83)
	player.global_position=point.lerp(exit_point,run*run*(2.-run))
	var dir=$Passage.global_position-exit_point
	var yaw=start.basis.get_euler().y
	player.rotation.y=lerp_angle(yaw,atan2(-dir.x,-dir.z),turn_out)+2.22*check
	gait=-bob+sin(3.*PI*run)
	step_back=1.-smoothstep(.8,1.34,t)
	recoil=flinch*.48
	bend=.025*absf(bob)+.053*run*(1.-run)
	var look_right=smoothstep(4.,5.09,t)-smoothstep(5.5,6.7,t)
	var look_left=smoothstep(5.5,6.7,t)-smoothstep(7.,7.72,t)
	var side=look_right-look_left
	var down=smoothstep(4.,5.06,t)-smoothstep(7.,7.76,t)
	var up=smoothstep(7.8,9.5,t)
	var unwind=smoothstep(CHANT_START,11.24,t)
	var breath=.005*sin(4.9*t)*(1.-smoothstep(6.8,7.1,t))
	var pitch=-.019-.674*down+.702*up-.16*lunge+.083*flinch
	pitch=lerpf(pitch,-.04,unwind)
	var glance=(PI-2.22)*check-1.04*side
	var motion=cam.get_node("Hands").camera_motion
	cam.position=eye+Vector3(.032*side+.012*bob,.019*absf(bob)+breath-.027*down+.016*flinch+.026*absf(gait)*run,-.023*absf(side)+.036*flinch-.005*up*(1.-unwind))
	cam.rotation=Vector3(pitch,glance,motion*(.009*bob-.015*side+.072*flinch))
	if t<.8:
		cam.global_basis=start_eye.basis.slerp(cam.global_basis,smoothstep(0.,.8,t))
	if shoulder_socket:
		actor.seated(t,bob,up,lunge)
	# Keep the same physical grip and prop while input is suspended.
	if can.is_carried:
		shoulder_load=smoothstep(.84,1.93,t)-smoothstep(10.37,11.61,t)
		io._update_carry_pose()
		body.hold.curl+=.072*(smoothstep(7.,7.34,t)-smoothstep(10.45,11.18,t))

func _run():
	if phase_age>=line_at:
		_talk("Jai Hanuman gyan gun sagar... Jai Hanuman gyan gun sagar...",3.)
		line_at=phase_age+randf_range(3.4,4.8)
	if phase_age>=laughter_at:
		$Voice.global_position=player.global_position+Vector3(7. if int(phase_age)%2 else -7.,1.5,3.)
		_sound("mock",-11.,randf_range(.88,1.07),$Voice)
		laughter_at=phase_age+randf_range(3.5,6.)
	if not can.is_carried:
		game.objective.text="Pick up the petrol canister."
	else:game.objective.text="RUN!"
	if can.is_carried and $BhakshiLegGrabTrigger.overlaps_body(player):
		$Voice.stop()
		_play(Phase.LEG_GRAB_CINEMATIC,"Ankles")

var old_contacts := 0
var waiting_for_metal := false
func _grab(t):
	if _cue(0.):
		anchor=start.translated_local(Vector3(0,0,-.61))
		old_contacts=can.max_contacts_reported
	# The feet stay caught while the hips and knees fight the grip.
	strain=sin(21.*t)*(smoothstep(.38,.58,t)-smoothstep(1.36,1.63,t))
	var jerk=sin(PI*minf(1.,t/.45))
	bend=.23*jerk+.075*strain+.13*spread
	recoil=flinch
	actor.crawl(start,t,self)
	var look=smoothstep(.5,1.49,t)
	var follow=smoothstep(1.64,2.48,t)
	var shake=cam.get_node("Hands").camera_motion
	var stoop=smoothstep(.52,1.48,t)-smoothstep(3.49,5.63,t)
	cam.position=eye+Vector3(.016*strain,-.115*spread-.14*bend-.268*stoop,-.111*spread-.4*bend+.052*recoil-.052*stoop)
	# Pitch independently of yaw while the face passes directly below the eyes.
	var focus=Vector3(0,.154,-.278).lerp(player.to_local(actor.face),follow)
	focus.x-=.066*follow*(1.-smoothstep(6.9,8.5,t))
	var delta=focus-cam.position
	var pitch=atan2(delta.y,maxf(.064,-delta.z))
	var yaw=atan2(-delta.x,maxf(1.29,-delta.z))
	var aim=start.basis*Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
	cam.global_basis=start_eye.basis.slerp(aim,look)
	cam.rotation.x-=.103*jerk
	cam.rotation.z=shake*(.012*strain-.148*flinch)
	cam.rotation.y-=.83*flinch
	if _cue(0.):_sound("cloth",-10.,.8)
	if _cue(.29):_sound("step",-13.,.91)
	if _cue(2.12):
		$Breathing.startle()
		_sound("sting",-14.,1.37)
		_talk("JAI HANUMAN GYAN GUN SAGAR!",2.52)
	if _cue(4.71):_talk("JAI HANUMAN GYAN GUN SAGAR!",2.76)
	for plant in [3.33,3.86,4.45,5.32]:
		if _cue(plant):_sound("cloth",-17.,.78+.08*sin(plant*5.))
	if _cue(7.5):
		_talk("CHUP!",.67)
		_sound("scream",-12.,.95)
	if _cue(7.8):
		_sound("slap",-5.)
		can.max_contacts_reported=3
		waiting_for_metal=true
		io._release_prop(player.global_basis*Vector3(.58,-.28,-.16))
		if can.is_carried:io.drop_for_encounter(can,player.to_global(Vector3(.65,1.,-.24)))
	if waiting_for_metal and (can.get_contact_count()>0 or t>=8.48):
		waiting_for_metal=false
		can.max_contacts_reported=old_contacts
		_sound("metal",-9.,.86)

func _challenge(t):
	var pose=anchor.translated_local(Vector3(.97*aside,0,.102*smoothstep(6.,9.5,t)-.12*aside))
	pose.basis=pose.basis*Basis(Vector3.UP,-.85*aside)
	actor.perform(pose,"challenge",t,self)
	cam.position=eye+Vector3(.005*sin(3.*t),.008*sin(5.*t),0)
	_aim(actor.face)
	if _cue(0.):_talk("Bhaagna hai tujhe?",1.98)
	if _cue(2.):_talk("Chal, bhaag! Main bhi dekhti hoon kitna door bhaagta hai tu.",3.98)
	if _cue(6.):_talk("Itni aasaan maut nahi dungi tujhe.",3.87)
	if _cue(10.):_sound("mock",-9.,.96)
	if _cue(11.5):_talk("Chal... bees tak ginti karti hoon.",2.5)
	if _cue(14.):
		player.rotation.y+=cam.rotation.y
		cam.rotation.y=0.

const RUN_TEXT := "RUN TOWARDS THE BULLET."
const RUN_FONT := preload("res://assets/fonts/yatraone/YatraOne-Regular.ttf")
var run_style: LabelSettings
var normal_style: LabelSettings
var pickup_input := false
var pickup_yaw := 0.
var exit_yaw := 0.
var in_clearing := false
var vision_active := false
var vision_seen := false
var vision_time := 0.
var normal_fov := 0.
var prayer_spoken := false

func _run_objective(show_run:bool):
	if show_run:
		game.objective.label_settings=run_style
		game.objective.text=RUN_TEXT
	elif run_style and game.objective.label_settings==run_style:
		game.objective.label_settings=normal_style

func _begin_run():
	run_distance=player.global_position.distance_to(bike.global_position)
	urgency=0.
	pulse_at=0.
	normal_style=game.objective.label_settings
	run_style=LabelSettings.new()
	run_style.font=RUN_FONT
	run_style.font_size=26
	run_style.font_color=Color("#ffe9bc")
	run_style.outline_color=Color("#430b14")
	run_style.outline_size=5
	run_style.shadow_color=Color("#ce231939")
	run_style.shadow_size=10
	run_style.shadow_offset=Vector2.ZERO
	# Let the normal physical hold drive the spine, hand and eye dip.
	body.encounter=null
	pickup_input=io.is_physics_processing()
	io.set_physics_process(false)
	io._pending_actions.clear()
	start=player.global_transform
	start_eye=cam.global_transform
	var prop:Vector3=can.global_position-start.origin
	pickup_yaw=atan2(-prop.x,-prop.z)+.31
	var gate:Rect2=jungle.terrain.PASSAGES[3]
	var path:Vector3=jungle.terrain.to_global(Vector3(gate.get_center().x,0.,gate.position.y))-start.origin
	exit_yaw=atan2(-path.x,-path.z)
	can.interact(io)
	# The normal collected signal writes the earlier Jeep objective synchronously.
	_run_objective(true)

func _lift_can():
	if can.is_carried:
		var t:float=body.hold.age
		var reach:=smoothstep(0.,body.hold.REACH,t)
		var rise:=smoothstep(body.hold.REACH,body.hold.LIFT,t)
		var yaw:=lerp_angle(start.basis.get_euler().y,pickup_yaw,reach)
		player.rotation.y=lerp_angle(yaw,exit_yaw,rise)
		cam.rotation.x=lerpf(lerpf(start_eye.basis.get_euler().x,-.76,reach),-.08,rise)
		io._update_carry_pose()
		if t<body.hold.LIFT:return
	io.set_physics_process(pickup_input)
	_unlock()
	_escape()

func _reset_run():
	$RunChant.stop()
	if state==Phase.COUNTDOWN_ESCAPE and locked:io.set_physics_process(pickup_input)
	_run_objective(false)
	if vision_active:_end_vision()
	in_clearing=false
	vision_seen=false

func _end_vision():
	vision_active=false
	cam.fov=normal_fov
	actor.hide()
	$DistantLaugh.stop()
	$Heart.volume_db=-15.

func _run_vision(delta:float):
	var terrain=jungle.terrain
	var local:Vector3=terrain.to_local(player.global_position)
	if not vision_seen:
		var inside:bool=terrain.PASSAGES[4].has_point(Vector2(local.x,local.z))
		var exited:=in_clearing and not inside
		in_clearing=inside
		if not exited:return
		vision_seen=true
		vision_active=true
		vision_time=0.
		prayer_spoken=false
		normal_fov=cam.fov
		pulse_at=0.
		# Reuse the original shadow at the far edge of the bend.
		var edge:Vector3=terrain.to_global(Vector3(-17.05,0.,-404.06))
		actor.perform(Transform3D(Basis(Vector3.UP,.35),edge),"shadow",0.,self)
		actor.reset_physics_interpolation()
		$DistantLaugh.global_position=edge
		_sound("laugh",-11.,.84,$DistantLaugh)
	if not vision_active:return
	vision_time+=delta
	# Widen the perspective with travel, leaving all world transforms alone.
	var distance:float=player.global_position.distance_to(bike.global_position)
	if distance<=can.REFUEL_REACH:
		_end_vision()
		return
	var spur:Rect2=terrain.PASSAGES[3]
	if not prayer_spoken and local.x > spur.end.x and player.velocity.x>.25:
		prayer_spoken=true
		_talk("Jai Hanuman…",1.1)
		$RunChant.play()
	var approach:=1.-smoothstep(6.,18.,distance)
	var release:=smoothstep(can.REFUEL_REACH,5.5,distance)
	cam.fov=normal_fov+(4.+8.*approach)*smoothstep(0.,.9,vision_time)*release

func _escape():
	if not can.is_carried:
		_run_objective(false)
		game.objective.text="Pick up the petrol canister."
	elif vision_active or not can.can_refuel(bike,io):
		_run_objective(true)
	else:
		_run_objective(false)
		game.objective.text="Refuel the motorcycle."
		io.prompt.text="Hold E — Refuel motorcycle"
		if Input.is_action_pressed("interact") and body.hold.age>=.63:
			targets.global_transform=bike.global_transform
			_sync_kick_mount(0.)
			targets.show()
			bike.add_collision_exception_with(player)
			start_fuel=can.remaining_fuel
			next_number=minf(next_number,.56)
			game.soundscape.bike_sequence=true
			game.soundscape.step.stop()
			game.soundscape.stride=0.
			_play(Phase.REFUELLING,"Pour")

func _escape_audio(delta:float):
	# Leave headroom for the spoken count, prayer and final shout.
	var duck:=4. if $Voice.playing or $RunChant.playing else 0.
	if awaiting_bees or attempts==5:duck=7.
	pulse_at-=delta
	if pulse_at<=0.:
		_sound("pulse",-13.+4.*urgency-duck,1.+.21*urgency,$Heart)
		pulse_at=lerpf(.58,.35,urgency)
	if state==Phase.REFUELLING and _cue(.18):
		$DistantLaugh.global_position=player.to_global(Vector3(-1.7,1.52,2.3))
		_sound("laugh",-14.,1.07,$DistantLaugh)
	if $DistantLaugh.playing:
		$DistantLaugh.volume_db=-15.+3.*urgency-duck

func _count(delta):
	next_number-=delta
	if number>=20:return
	# Advance with the closest approach so a sidestep cannot slow the count.
	if state==Phase.COUNTDOWN_ESCAPE:
		var distance:float=player.global_position.distance_to(bike.global_position)
		var progress:=1.-clampf((distance-can.REFUEL_REACH)/maxf(.1,run_distance-can.REFUEL_REACH),0.,1.)
		urgency=maxf(urgency,.72*progress)
	elif state==Phase.REFUELLING:
		urgency=lerpf(.8,1.,smoothstep(0.,2.7,elapsed))
	else:
		urgency=1.
	$Voice.global_position=player.to_global(Vector3(1.4,1.53,lerpf(7.,1.,urgency)))
	if next_number>0. or ($Voice.playing and DisplayServer.get_name()!="headless"):return
	# Keep the last words in reserve even if the player takes a long detour.
	var limit=10
	if state==Phase.REFUELLING:limit=14
	if state==Phase.IGNITION_ATTEMPTS:
		# Leave eighteen through twenty for a continuous, accelerating finish.
		limit=COUNTS.size() if awaiting_bees else 13+attempts
	if number>=limit:return
	$Voice.stream=COUNTS[number]
	$Voice.volume_db=-6.+urgency
	$Voice.pitch_scale=.96+.14*urgency
	if awaiting_bees:$Voice.pitch_scale+=.035*maxi(0,number-17)
	$Voice.play()
	number+=1
	var spacing:=lerpf(1.06,.47,urgency)
	next_number=maxf(spacing,$Voice.stream.get_length()/$Voice.pitch_scale+.075)
	if awaiting_bees:next_number=$Voice.stream.get_length()/$Voice.pitch_scale+(.10 if number==18 else .05)
	if number==COUNTS.size():
		next_number=$Voice.stream.get_length()/$Voice.pitch_scale

func _tank():
	return cap.global_position if cap else $BulletTargets/Tank.global_position

func _pour(t):
	var a=smoothstep(0.,.6,t)
	var end=$BulletTargets/Stand.global_transform
	player.global_transform=start.interpolate_with(end,a)
	var tank=_tank()
	bend=.19*a+.15*pour+.56*smoothstep(2.58,3.,t)
	cam.position=eye+Vector3(-.046*a,-.20*bend,-.052*bend)
	_aim(tank+Vector3.UP*.055,a)
	if cap:
		cap.transform=initial_cap.rotated_local(Vector3.RIGHT,-1.58*cap_open)
	if _cue(.36) or _cue(2.75):_sound("clack",-14.,1.23)
	if _cue(.6):_sound("pour",-12.)
	var amount=smoothstep(.6,2.4,t)
	if t>=.6:can.transfer_fuel(bike,maxf(0.,can.remaining_fuel-start_fuel*(1.-amount)))
	var hold=body.hold
	if _cue(0.):anchor=can.global_transform
	# Bring the can in from the seat side, then rotate about its actual spout.
	var tilt=Basis(Vector3.UP,1.95)*Basis(Vector3.BACK,-1.32*pour)
	var ready:=Vector3(-.12,.105,.29)
	var spout:Vector3=can.get_node("Cap").position
	var tipped:Vector3=Vector3(-.012,.055+.004*sin(10.*t),.016)-tilt*spout
	var centre=tank+bike.global_basis*ready.lerp(tipped,pour)
	var target=Transform3D(bike.global_basis*tilt,centre)
	target=target.interpolate_with(bike.global_transform.translated_local(Vector3(-.93,.266,-.27)),smoothstep(2.42,3.,t))
	hold.pouring=true
	can.visible=true
	can.global_transform=anchor.interpolate_with(target,a)
	hold.hand=(player.global_transform.affine_inverse()*can.global_transform*hold.grip).translated_local(hold.PALM)
	var assist=smoothstep(.55,.78,t)-smoothstep(2.28,2.55,t)
	left_grip=smoothstep(0.,.34,t)-smoothstep(2.75,3.,t)
	left_hand=Transform3D(Basis(Vector3.RIGHT,-.6),player.to_local(tank).lerp(player.to_local(centre)+Vector3(-.084,-.13,.07),assist))

func _set_down():
	var location=can.global_position
	if can.remaining_fuel<=.00001:can.empty_on_ground(io,location)
	else:io.drop_for_encounter(can,location)
	can.refuelling_enabled=false
	_sound("metal",-15.)
	body.hold.pouring=false
	left_grip=0.
	if cap:cap.transform=initial_cap
	anchor=cam.global_transform

var kick_vision_active := false
var scare_exit:Transform3D
var kick_scream:AudioStreamPlayer
var kick_eyes := {}
var kick_red := StandardMaterial3D.new()

func _clear_kick_vision():
	if kick_scream:
		if kick_scream.stream==CLIPS.bhakshi_lunge:kick_scream.stop()
		kick_scream=null
	_hide_kick_actor()

func _hide_kick_actor():
	if kick_vision_active:
		kick_vision_active=false
		for iris in kick_eyes:iris.material_override=kick_eyes[iris]
		kick_eyes.clear()
		actor.hide()
		departure.reset()
		departure.ring.show()
		departure.sparks.show()

func _kick_vision(t:float):
	# The voice continues after the camera leaves Bhakshi.
	if t>=.64:
		if kick_vision_active:
			_hide_kick_actor()
		# _kick supplies the original live pedal view. Ease out of the
		# close-up instead of jumping several metres on the hide frame.
		cam.global_transform=scare_exit.interpolate_with(cam.global_transform,smoothstep(.64,timeline.current_animation_length,t))
		return
	# The glance, launch, close-up and return together occupy 48 physics ticks.
	var trail:Rect2=jungle.terrain.PASSAGES[0]
	var rush:=clampf((t-.22)/.20,0.,1.)
	var drive:=rush*rush
	var point:Vector3=jungle.terrain.to_global(Vector3(trail.end.x-2.6+1.85*drive,0.,trail.get_center().y))
	var toward:Vector3=(bike.global_position-point).slide(Vector3.UP).normalized()
	var intensity:=smoothstep(.22,.40,t)
	if not kick_vision_active or t>=.22:
		var pose:=Transform3D(Basis.looking_at(toward,Vector3.UP,true),point)
		actor.perform(pose,"challenge",0.,{"gesture":.9*intensity})
		actor._expression(.02,intensity*(.94+.06*sin(43.*t)),.98,0.)
	if _cue(0.):
		kick_vision_active=true
		actor.reset_physics_interpolation()
		kick_red.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		kick_red.albedo_color=Color(1.,.008,.004)
		kick_red.emission_enabled=true
		kick_red.emission=Color(.85,.002,0.)
	if _cue(.22):
		$Breathing.startle()
		_sound("rush",-6.)
		kick_scream=fx.back()
		_sound("bhakshi_lunge",-5.,1.,kick_scream)
		for key in ["AmberL","AmberR"]:
			var iris=actor.features[key]
			kick_eyes[iris]=iris.material_override
			iris.material_override=kick_red
		departure.ring.hide()
		departure.sparks.hide()
		departure.begin_at(point,cam.global_position)
	# Reuse only the red halo and its light, without the teleport dissolve.
	departure.global_position=point
	departure.halo.material_override.set_shader_parameter("age",.17*intensity)
	departure.glow.position=Vector3.UP*1.68+toward*.69+toward.cross(Vector3.UP)*.58
	departure.glow.light_energy=1.12*intensity
	# The actor stops inside the forest. Close the remaining distance optically.
	var impact:=smoothstep(.37,.42,t)*(1.-smoothstep(.42,.64,t))
	var shake:float=cam.get_node("Hands").camera_motion*impact*.045
	var close:Vector3=actor.face+toward*(.175+.013*impact)
	cam.global_position=cam.global_position.lerp(close,smoothstep(.22,.42,t))
	var focus:=Basis.looking_at(actor.face-cam.global_position,Vector3.UP)
	var glance:=smoothstep(0.,.14,t)
	cam.global_basis=cam.global_basis.slerp(focus,glance)*Basis.from_euler(Vector3(sin(t*65.),cos(t*47.),0.)*shake)
	scare_exit=cam.global_transform

@onready var lever_rest:Vector3=$BulletTargets/KickMount.position

func _sync_kick_mount(angle:float):
	# The fixed bracket follows the cradle, including suspension travel.
	# Only the crank and pedal turn about the spindle.
	var frame:Node3D=bike.get_node("Visuals/Lean")
	var mount:Node3D=$BulletTargets/KickMount
	mount.global_transform=frame.global_transform.translated_local(lever_rest)
	$BulletTargets/Lever.global_transform=mount.global_transform.rotated_local(Vector3.RIGHT,angle)

func _kick(t):
	var at=KICK_TIMES[attempts-1]
	var load=sin(PI*stroke)
	var reach=smoothstep(0.,.4,t) if attempts==1 else 1.
	stance=reach
	bend=lerpf(.75,.36,reach)+.16*load
	bike.get_node("Visuals").position=old_visual-Vector3.UP*.023*load
	_sync_kick_mount(-.30-1.92*stroke)
	var tremble=.002*attempts*sin(t*31.)
	var lean=smoothstep(0.,.38,t) if attempts==1 else 1.
	cam.position=eye+Vector3(-.178*lean+tremble,-.29*bend,-.195*lean)
	var aim=$BulletTargets/Lever/Pedal.global_position-bike.global_basis.z*.024
	if attempts==3:aim=aim.lerp($BulletTargets/Forest.global_position,smoothstep(0.,.4,t)-smoothstep(.4,.8,t))
	if attempts==4:aim=aim.lerp(_tank(),smoothstep(1.3,2.27,t))
	_aim(aim,smoothstep(0.,.4,t))
	if attempts==5:
		_kick_vision(t)
		return
	if _cue(at-.28):_sound("kick",-8.,.86+.063*attempts)
	if _cue(at):_sound("cough",-11.,.77+attempts*.07)
	if _cue(at+.25):_sound("clack",-15.,.91)
	if attempts==4 and _cue(1.32):_talk("Chalu ho ja na yaar!",1.17)

const ENGINE_CATCH := 3.2
const ORIGINAL_MOUNT_END := 3.90
const THROTTLE_IN := 4.52
const THROTTLE_OUT := THROTTLE_IN+.35
const WIDE_IN := THROTTLE_OUT+1.05
const RIDE_BLEND := WIDE_IN+.21
@onready var tracking_fov:float=$EscapeCamera.fov

func _end_tracking():
	game.soundscape.bike_sequence=false
	actor.hide()
	departure.reset()
	departure.ring.show()
	departure.sparks.show()
	departure.halo.show()
	$EscapeBounce.hide()
	$EscapeCamera.fov=tracking_fov
	$EscapeCamera.set_cull_mask_value(19,true)
	bike.get_node("Rider").launch_twist=0.
	bike.get_node("Visuals").position=old_visual
	cam.make_current()

func _approach(t:float):
	# Walk out of the same trail as the lunge. Stop just inside the treeline.
	var trail:Rect2=jungle.terrain.PASSAGES[0]
	var step:=t/.86
	var advance:=.43*(step-sin(TAU*step)/TAU*.56)
	var point:Vector3=jungle.terrain.to_global(Vector3(trail.end.x-2.23+advance,.018*absf(sin(PI*step)),trail.get_center().y+.08*sin(PI*step)))
	var toward:Vector3=(bike.global_position-point).slide(Vector3.UP).normalized()
	var pose:=Transform3D(Basis.looking_at(toward,Vector3.UP,true),point)
	actor.perform(pose,"challenge",0.,{"gesture":.15+.18*smoothstep(2.,3.5,t)})
	for side in [-1.,1.]:
		var suffix:=".L" if side>0 else ".R"
		var stride:float=side*PI*.5+PI*step
		var foot:=Vector3(.148*side,.106+.08*maxf(0.,sin(stride)),.026-.19*cos(stride))
		actor._chain("thigh"+suffix,"shin"+suffix,"foot"+suffix,foot,Vector3(.33*side,.32,1.))
	actor._expression(.04,.1+.85*smoothstep(3.14,3.24,t),.95,0.)
	departure.global_position=point
	departure.glow.global_position=point+Vector3.UP*1.46+toward*.92
	departure.glow.light_energy=.85+1.1*smoothstep(3.12,3.3,t)

func _mount(t:float):
	var lever=$BulletTargets/Lever
	var lens=$EscapeCamera
	var rider=bike.get_node("Rider")
	if _cue(0.):
		game.objective.text=""
		$EscapeBounce.show()
		departure.ring.hide()
		departure.sparks.hide()
		departure.halo.hide()
		departure.show()
		lens.make_current()
		cam.rotation=Vector3(-.26,0,0)
		$Heart.stop()
	_approach(minf(t,ORIGINAL_MOUNT_END))
	if _cue(0.):actor.reset_physics_interpolation()
	var travel:=smoothstep(.43,1.86,t)
	player.global_transform=start.interpolate_with(bike.ride_pose.global_transform,travel)
	stance=1.-travel
	grasp=1.
	var hit:=t-ENGINE_CATCH
	# Lift off the saddle, stamp through the compression point, rebound once.
	var load:=smoothstep(2.12,2.86,t)-smoothstep(2.92,3.18,t)
	var drive:=smoothstep(2.93,ENGINE_CATCH,t)-smoothstep(3.23,3.48,t)
	var spring:=sin(PI*smoothstep(3.32,3.64,t))
	var vibration:=smoothstep(0.,.04,hit)*.006*sin(hit*82.)
	var compress:=.061*drive-.012*spring+vibration
	player.global_position+=bike.global_basis*Vector3(-.04*load-.045*drive,.086*load-compress,-.07*foot_contact-.055*drive)
	bend=.32-.13*sin(PI*swing)-.11*load+.32*drive
	recoil=.76*(smoothstep(.015,.14,hit)-smoothstep(.14,.39,hit))
	var suspension:=Vector3(-.026*drive,-compress,0)
	bike.get_node("Visuals").position=old_visual+suspension
	targets.global_transform=bike.global_transform
	_sync_kick_mount(-.30-2.44*stroke)
	if _cue(.35):_sound("cloth",-12.)
	if _cue(2.23):
		_talk("JAI BAJRANGBALI!",1.18)
		_sound("bajrang",-2.,1.06)
	# The recorded stroke leads the metal stop and combustion by 200 ms.
	if _cue(ENGINE_CATCH-.2):_sound("final_kick",-2.)
	if _cue(ENGINE_CATCH):
		bike.engine_running=true
		bike.fuel_consumption_enabled=true
		_sound("bullet_catch",-9.)
		if bike._engine_audio:
			prior_engine_stream=bike._engine_audio.stream
			bike._engine_audio.stream=CLIPS.bullet_run
		$Voice.global_position=actor.face
		_sound("bhakshi_departure",-5.,1.,$Voice)
		var contact:Vector3=lever.get_node("Pedal").global_position-bike.global_basis.x*.084
		$BulletTargets/KickSparks.global_position=contact
		$BulletTargets/KickSparks.direction=Vector3(-.75,.51,-.4)
		$BulletTargets/KickSparks.show()
		$BulletTargets/KickSparks.restart()
		$BulletTargets/KickFlash.global_position=contact+Vector3.UP*.18-bike.global_basis.x*.09
	if hit>=0.:
		# Use the existing grip pivot, wrist solver and engine loop during the launch.
		rider.launch_twist=smoothstep(THROTTLE_IN,THROTTLE_IN+.25,t)
		bike._update_engine_audio(rider.launch_twist)
		if bike._engine_audio:
			# Crossfade from combustion to running, then hand volume back to riding.
			bike._engine_audio.volume_db+=9.*smoothstep(.45,1.35,hit)*(1.-smoothstep(RIDE_BLEND,timeline.current_animation_length,t))
		if _cue(THROTTLE_IN):_sound("launch",-8.)
		$BulletTargets/KickFlash.visible=hit<.17
		$BulletTargets/KickFlash.light_energy=.78*(1.-smoothstep(0.,.17,hit))
		if hit>.3:$BulletTargets/KickSparks.hide()
	_track_escape(t,rider,hit,vibration)

# Interpolating a moving look-at point can flip the horizon when passing
# overhead. Ease heading and pitch separately through the overhead arcs.
func _pan_direction(a:Vector3,b:Vector3,weight:float,dip:float)->Vector3:
	var yaw:=lerp_angle(atan2(-a.x,-a.z),atan2(-b.x,-b.z),weight)
	var pitch:=lerpf(asin(a.normalized().y),asin(b.normalized().y),weight)-dip*sin(PI*weight)
	return Vector3.FORWARD.rotated(Vector3.RIGHT,pitch).rotated(Vector3.UP,yaw)

# Interpolate in bike space. The arc offsets keep the lens outside the
# tank, front wheel and bars and go to zero at both original shot poses.
func _track_escape(t:float,rider:Node3D,hit:float,vibration:float):
	var lens:Camera3D=$EscapeCamera
	var enter:=smoothstep(0.,1.02,t)
	var to_foot:=smoothstep(1.57,2.63,t)
	var to_grip:=smoothstep(3.30,THROTTLE_IN,t)
	var to_wide:=smoothstep(THROTTLE_OUT,WIDE_IN,t)
	var to_ride:=smoothstep(RIDE_BLEND,timeline.current_animation_length,t)
	var trail:Rect2=jungle.terrain.PASSAGES[0]
	var mouth:Vector3=jungle.terrain.to_global(Vector3(trail.end.x,0.,trail.get_center().y))
	var entrance:Vector3=bike.to_local(mouth).slide(Vector3.UP).normalized()
	var angle:=(-entrance).rotated(Vector3.UP,.79)
	var wide:=angle*(1.83+.105*minf(t,ORIGINAL_MOUNT_END))+Vector3.UP*.65
	var wide_aim:=wide-angle.rotated(Vector3.UP,-.35)-Vector3.UP*.145
	var jolt:float=cam.get_node("Hands").camera_motion*smoothstep(-.016,.015,hit)*(1.-smoothstep(.015,.19,hit))
	var foot:=Vector3(-1.05+.07*(minf(t,3.34)-2.1),.49,-1.035)
	var foot_aim:=Vector3(-.445,.416-.202*stroke+.023*jolt*sin(hit*74.),-.445)
	var grip:Vector3=bike.to_local(rider.right.global_position)
	var hand:=grip+Vector3(.166,.16,.15+.026*rider.launch_twist)
	var hand_aim:=grip+Vector3(-.035,.018-vibration*.29,.016)
	var pos:=wide.lerp(foot,to_foot)+Vector3.FORWARD*.68*sin(PI*to_foot)
	var focus:=wide_aim.lerp(foot_aim,to_foot)
	if to_grip>0.:
		pos=foot.lerp(hand,to_grip)+Vector3(.38,.69,-.65)*sin(PI*to_grip)
		focus=pos+_pan_direction(foot_aim-foot,hand_aim-hand,to_grip,.69)*lerpf(1.,hand.distance_to(hand_aim),to_grip)
	pos=pos.lerp(wide,to_wide)+Vector3(.46,.12,0)*sin(PI*to_wide)
	focus=focus.lerp(wide_aim,to_wide)
	if enter<1.:
		var eye_local:Transform3D=bike.global_transform.affine_inverse()*start_eye
		# Orbit the tank so the bike remains framed throughout the pan.
		var ray:=_pan_direction(-eye_local.basis.z,wide_aim-wide,enter,.50)
		focus=(eye_local.origin-eye_local.basis.z*1.06).lerp(wide+(wide_aim-wide).normalized()*1.95,enter)
		# Pass over the headlamp, clear of the rider's shoulders and face.
		focus+=Vector3(.05,-.16,-.54)*pow(sin(PI*enter),2)
		pos=focus-ray*lerpf(1.06,1.95,enter)
	if to_ride>0.:
		# Match the normal seat_rider eye and pitch on the exact handoff frame.
		var seat:=Vector3(0,1.506,.029)
		pos=pos.lerp(seat,to_ride)+Vector3(.78,.29,.18)*sin(PI*to_ride)
		focus=pos+_pan_direction(wide_aim-wide,Vector3.FORWARD.rotated(Vector3.RIGHT,-.385),to_ride,.45)
	# Use the first-person head filter when crossing the rider's eye position.
	lens.set_cull_mask_value(19,enter>.2 and to_ride<.65)
	$EscapeBounce.global_position=bike.to_global(Vector3(1.38,1.57,-1.36).lerp(Vector3(-1.25,.93,-.85),to_foot*(1.-to_grip)))
	lens.fov=lerpf(tracking_fov,cam.fov,1.-enter+to_ride)
	lens.global_position=bike.to_global(pos)
	lens.look_at(bike.to_global(focus))
	if _cue(0.):lens.reset_physics_interpolation()

# IK end effectors in Rutvik's local space. Keep both boots at bind length.
func foot_goal(side,rest):
	var goal=rest
	if state==Phase.SHOULDER_JUMPSCARE and elapsed>=2. and elapsed<=4.:
		# Drive the existing leg IK with three slow alternating footfalls.
		var phase=(elapsed-2.)*1.5
		var direction=side
		goal.origin.z+=direction*.265*(cos(phase*PI)-1.+smoothstep(0.,1.,phase)+smoothstep(2.,3.,phase))
		goal.origin.y+=.095*maxf(0.,side*sin(phase*PI))
		return goal
	if state==Phase.LEG_GRAB_CINEMATIC:
		goal.origin=goal.origin.lerp(Vector3(side*.38,.086,-.166),spread)
		goal.basis=Basis(Vector3.UP,-side*.19*spread)*goal.basis
		return goal
	goal.origin.z+=side*.145*gait
	goal.origin.y+=maxf(0.,side*gait)*.076
	if side>0.:
		goal.origin.z+=step_back*.225
		goal.origin.y+=.052*sin(step_back*PI)
	if state==Phase.IGNITION_ATTEMPTS and side>0.:
		var pedal=player.to_local($BulletTargets/Lever/Pedal.global_position)
		goal.basis=Basis(Vector3.RIGHT,-.14*stroke)*goal.basis
		goal.origin=goal.origin.lerp(pedal+goal.basis*Vector3(0,.099,.115),foot_contact)
	if state==Phase.MOUNTING:
		var pad=Vector3(side*.301,.086,.182)
		var arc=sin(swing*PI)
		goal.origin=goal.origin.lerp(pad,swing)
		if side>0.:
			goal.origin+=Vector3(.11*arc,.902*arc,.565*arc)
		else:
			# Once astride, the left boot is beside the original near-side lever.
			var pedal=player.to_local($BulletTargets/Lever/Pedal.global_position)
			goal.basis=Basis(Vector3.RIGHT,-.18*stroke)*goal.basis
			goal.origin=goal.origin.lerp(pedal+goal.basis*Vector3(.026,.099,.115),foot_contact)
		goal.origin=goal.origin.lerp(Vector3(.245*side,.275,.02),smoothstep(3.39,3.88,elapsed))
	return goal

func wrist_goal(side):
	return player.global_transform.affine_inverse()*bike.get_node("Rider").wrist_goal(side)
