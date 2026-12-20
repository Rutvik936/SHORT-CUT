extends Node3D
## The AnimationPlayer is the single clock for the pose, flight and one-shot cues.
# Only the pickup lead-in uses absolute clip time. Everything after it
# (including the audio events below) is measured from the rabbit launch.
const LAUNCH := 1.8
const APPROACH := .20
const START := Vector3(-47.19,.008,-378.61)
const EXIT := Vector3(-42.45,.012,-379.66)
const CLIPS := {
	"sting": preload("res://assets/audio/jumpscares/rabbit/sting.res"),
	"gasp": preload("res://assets/audio/jumpscares/rabbit/gasp.res"),
	"cry": preload("res://assets/audio/jumpscares/rabbit/cry.res"),
	"breath": preload("res://assets/audio/jumpscares/rabbit/breath.res"),
	"leaves": preload("res://assets/audio/jumpscares/rabbit/leaves.res"),
	"bush": preload("res://assets/audio/jumpscares/rabbit/bush.res"),
	"hop": preload("res://assets/audio/jumpscares/rabbit/hop.res"),
	"land": preload("res://assets/audio/jumpscares/rabbit/land.res"),
}
var elapsed := -1.
var bend := 0.
var reach := 0.
var grasp := 0.
var lift := 0.
var guard := 0.
var recoil := 0.
var fall := 0.
var lean := 0.
var brace := 0.
var legs := 0.
var kick := 0.
var _retreat := 0.
var _dropped := false
var _waiting_for_impact := false
var _contact_limit := 0
var triggered := false
var player: CharacterBody3D
var hold
var start_pose: Transform3D
var start_look: Vector3
var grip_yaw: float
var flight_yaw: float
var step: Vector3
var eye: Vector3
var side: float
var apex: Transform3D
var land: Vector3
var running := false
var prior_controls: Array
@onready var timeline: AnimationPlayer = $Timeline
var foliage: MultiMeshInstance3D
var leaves := {}
var audio
var camera: Camera3D
var shift := 0.
var side_shift := 0.
@onready var rabbit = $WildRabbit
@onready var back = $WildRabbit/Back
@onready var head = $WildRabbit/Back/Head
@onready var rustle := $Rustle as AudioStreamPlayer3D
@onready var pads := $Paws as AudioStreamPlayer3D

func setup(soundscape) -> void:
	audio = soundscape
	process_physics_priority = -5
	player = audio.game.player
	hold = player.get_node("Rutvik/Hold")
	camera = audio.game.player.camera
	foliage = audio.jungle.terrain.find_child("JeepThickets",true,false)
	if foliage:
		# Only this small patch is animated, never the shared packed forest.
		foliage.multimesh = foliage.multimesh.duplicate()
		for i in foliage.multimesh.instance_count:
			var t := foliage.multimesh.get_instance_transform(i)
			var local := to_local(foliage.to_global(t.origin))
			if local.distance_to(Vector3(-42.66,0,-379.65)) < 1.29:
				leaves[i] = t
	reset()

func reset() -> void:
	if running: _release_controls()
	_retreat = 0.
	_dropped = false
	kick = 0.
	timeline.stop()
	set_physics_process(false)
	triggered = false
	elapsed = -1.
	rabbit.position = START
	rabbit.hide()
	for voice in [pads,rustle,$Breath,$Cry,$Impact,$BodyFall,$Metal,$Brush]: voice.stop()
	_flinch(0.)
	_brush(0.)

func arm() -> void:
	if triggered: return
	triggered = true
	audio.game.get_node("HUD/OptionalSubtitle").clear()
	running = true
	prior_controls = [player.is_physics_processing(),player.is_processing_unhandled_input(),audio.jungle.is_processing_unhandled_key_input()]
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	audio.jungle.set_process_unhandled_key_input(false)
	start_pose = player.global_transform
	start_look = camera.rotation
	eye = camera.position
	var handle: Vector3 = (hold.origin * hold.grip).origin
	var approach := (handle - start_pose.origin).slide(Vector3.UP)
	grip_yaw = atan2(-approach.x,-approach.z)+.21
	# A short planted step puts the bar in arm's reach. Never pull a loose
	# canister across the ground before contact or move through the Jeep.
	step = approach.normalized()*maxf(0.,approach.length()-.735)
	var from_jeep := (start_pose.origin+step-to_global(START)).slide(Vector3.UP)
	flight_yaw = atan2(from_jeep.x,from_jeep.z)
	side = signf((to_global(EXIT)-start_pose.origin-step).dot(Basis(Vector3.UP,flight_yaw).x))
	if side == 0.: side = -1.
	hold.sequence = timeline
	timeline.play("Pickup")
	timeline.advance(0.)
	set_physics_process(true)

func _release_controls() -> void:
	running = false
	if _waiting_for_impact:
		audio.jungle.canister.max_contacts_reported = _contact_limit
		_waiting_for_impact = false
	hold.sequence = null
	hold.defense = 0.
	camera.position = eye
	player.set_physics_process(prior_controls[0])
	player.set_process_unhandled_input(prior_controls[1])
	audio.jungle.set_process_unhandled_key_input(prior_controls[2])
	set_physics_process(false)

func _flinch(strength: float) -> void:
	var scale_factor: float = camera.get_node("Hands").camera_motion
	camera.v_offset -= shift
	camera.h_offset -= side_shift
	shift = .023*strength*scale_factor
	side_shift = -.012*strength*scale_factor
	camera.v_offset += shift
	camera.h_offset += side_shift

func _brush(angle: float) -> void:
	for i in leaves:
		var pose: Transform3D = leaves[i]
		pose.basis = Basis(Vector3.BACK,angle)*pose.basis
		foliage.multimesh.set_instance_transform(i,pose)

func hip_position() -> Vector3:
	return Vector3(.037*fall,.928-.782*fall,.162+.049*fall)

func _stumble(t: float) -> void:
	var retreat := .39*smoothstep(.60,1.01,t)+.09*smoothstep(.76,1.10,t)
	if retreat > _retreat:
		player.move_and_collide(player.global_basis.z*(retreat-_retreat))
		_retreat = retreat
	kick = smoothstep(.97,1.10,t)*(1.-smoothstep(1.10,1.38,t))
	if t >= .655 and not _dropped:
		# Use the same swept placement test and rigid body release as G.
		# A blocked release is retried after the next backward step.
		audio.game.interaction._release_prop(player.global_basis*Vector3(.45,-.28,.34))
		if not audio.jungle.canister.is_carried:
			_dropped = true
			_waiting_for_impact = true
			_contact_limit = audio.jungle.canister.max_contacts_reported
			audio.jungle.canister.max_contacts_reported = 4
			audio.jungle.canister.angular_velocity = player.global_basis*Vector3(.53,.14,-.47)
	if _waiting_for_impact and audio.jungle.canister.get_contact_count() > 0:
		var can = audio.jungle.canister
		$Metal.global_position = can.global_position
		$Metal.stream = audio.clips["can1"]
		$Metal.volume_db = -9.
		$Metal.play()
		can.max_contacts_reported = _contact_limit
		_waiting_for_impact = false

func _pose(t: float) -> void:
	var beat := t-LAUNCH
	if beat >= .60: _stumble(beat)
	if t < .53:
		var destination := start_pose.origin+step*smoothstep(0.,.50,t)
		player.move_and_collide(destination-player.global_position)
	var align := smoothstep(0.,.49,t)
	var look_up := smoothstep(1.05,1.81,t)
	var follow := smoothstep(.60,.82,beat)*(1.-smoothstep(.82,1.10,beat))
	var yaw := lerp_angle(start_pose.basis.get_euler().y,grip_yaw,align)
	player.rotation.y = lerp_angle(yaw,flight_yaw,smoothstep(1.24,1.81,t))
	var pitch := lerpf(start_look.x,-1.176,align)
	pitch = lerpf(pitch,-.31,look_up)+.18*smoothstep(0.,APPROACH,beat)-.32*follow
	var motion: float = camera.get_node("Hands").camera_motion
	var shake := sin(57.*(beat-APPROACH))*recoil*motion
	camera.position = eye + hold.eye_shift + Vector3(.005*shake,.003*shake,.063*recoil*motion)
	if beat > APPROACH:
		# Same spine pivot and length as the skin. A tucked chin keeps the
		# feet in view without moving the eye behind the shoulders.
		var spine := hip_position()+Vector3.UP*.14
		var head_offset := Basis(Vector3.RIGHT,lean)*Vector3(0,.533,-.162)
		camera.position += (spine+head_offset-eye)*smoothstep(APPROACH,.38,beat)
		# Let the chin tuck forward on landing, clear of the raised collar.
		var breath := sin((beat-1.10)*8.4)*smoothstep(1.10,1.32,beat)*(1.-smoothstep(2.60,3.20,beat))
		camera.position += Vector3(0.,.046*fall+.009*breath,-.103*fall)
		pitch += .009*breath
		var ray := PhysicsRayQueryParameters3D.create(player.to_global(Vector3(0.,camera.position.y,0.)),camera.global_position,player.collision_mask,[player.get_rid()])
		var obstacle := get_world_3d().direct_space_state.intersect_ray(ray)
		if not obstacle.is_empty():
			camera.global_position = obstacle.position + obstacle.normal*.09
		pitch += .16*sin(PI*smoothstep(.66,1.10,beat))-.265*fall-.25*smoothstep(2.60,3.52,beat)
		pitch += .079*motion*kick
		if beat >= 3.52 and _dropped:
			var aim: Vector3 = audio.jungle.canister.global_position-camera.global_position
			var focus := smoothstep(3.52,4.59,beat)
			player.rotation.y = lerp_angle(flight_yaw,atan2(-aim.x,-aim.z),focus)
			pitch = lerpf(pitch,-atan2(-aim.y,aim.slide(Vector3.UP).length()),focus)
	camera.rotation = Vector3(pitch+.055*recoil*motion,start_look.y*(1.-align)-side*.24*follow,(-.026*side*recoil-.092*fall+.066*kick)*motion)
	_flinch(.22*shake)
	hold.age = t

func _face_pose(close: float) -> Transform3D:
	# Rotate around the muzzle rather than the feet at arm's length.
	var depth := maxf(.084,camera.near+.023)+.006*close
	var roll := .06+.044*sin(close*PI)
	var facing := Basis(Vector3.BACK,roll)*Basis(Vector3.UP,PI)
	var nose: Vector3 = back.position + back.basis*(head.position+head.basis*Vector3(0,-.012,-.134))
	var focus := Vector3(.006*side*sin(close*PI),-.012+.004*sin(close*TAU),-depth)
	var pose := Transform3D(facing,focus-facing*nose)
	return global_transform.affine_inverse()*camera.global_transform*pose

func _flight(t: float) -> void:
	rabbit.visible = t >= 0. and t < 1.26
	if not rabbit.visible: return
	var jump := clampf(t/APPROACH,0.,1.)
	var close := clampf((t-APPROACH)/.4,0.,1.)
	var stretch := smoothstep(.18,.94,jump)*(1.-smoothstep(.60,.90,t))
	var phase := fposmod(maxf(t-.90,0.)/.18,1.)
	var cycle := sin(phase*TAU)
	var twist := sin(close*TAU)*stretch
	back.rotation.x = cycle*.21+twist*.026
	head.rotation = Vector3(-cycle*.15-.32*stretch,.21*stretch+.05*twist,.033*twist)
	for suffix in ["L","R"]:
		var sign_side := -1. if suffix=="L" else 1.
		var ear = head.get_node("Ear"+suffix)
		ear.rotation.x = .78-.55*stretch+.18*cycle+.11*sign_side+.096*twist
		ear.rotation.z = -sign_side*(.24+.18*stretch+.065*sin(PI*close))
		back.get_node("Haunch"+suffix).rotation.x = -.81*sin(phase*PI)-.86*stretch
		var fore = back.get_node("Fore"+suffix)
		fore.rotation.x = .86*sin(phase*PI)+1.29*stretch+sign_side*.087*twist
		fore.rotation.y = -sign_side*(.35*stretch+.074*sin(PI*close))
	if t <= .60:
		apex = _face_pose(close)
		var out := jump*jump*jump*(4.-3.*jump)
		# Leave the chassis before rising, then ease into the moving eyeline.
		var pos := START.lerp(apex.origin,out)
		pos.y = lerpf(START.y,apex.origin.y,smoothstep(.08,1.,out))
		rabbit.transform = Transform3D(apex.basis,pos)
		land = to_local(player.global_position+player.global_basis*Vector3(side*.94,0.,-.24))
		land.y = .012
	elif t < .90:
		var u := (t-.60)/.30
		var pos := apex.origin.lerp(land,smoothstep(0.,.63,u))
		pos.y = lerpf(apex.origin.y,land.y,u*u)
		var heading := Basis.looking_at((EXIT-land).normalized(),Vector3.UP)
		rabbit.transform = Transform3D(apex.basis.slerp(heading,smoothstep(.31,.94,u)),pos)
	else:
		var u := clampf((t-.90)/.36,0.,1.)
		rabbit.position = land.lerp(EXIT,u)+Vector3.UP*(.54*phase*(1.-phase))
		rabbit.basis = Basis.looking_at((EXIT-land).normalized(),Vector3.UP)
	$Cry.position = rabbit.position

func _play(voice: Node, key: String, db: float, pitch := 1.) -> void:
	if voice is AudioStreamPlayer3D: voice.position = rabbit.position
	voice.stream = CLIPS[key]
	voice.pitch_scale = pitch
	voice.volume_db = db
	voice.play()

const CUES = [0.,0.09,APPROACH,0.24,0.90,1.08,1.10,1.14,1.25,3.27]

func _physics_process(delta: float) -> void:
	if not running: return
	# Round away float32 track noise so a cue on a tick isn't a tick late.
	var prev := snappedf(elapsed,.00001)
	timeline.advance(delta)
	var now := snappedf(elapsed,.00001)
	var beat := snappedf(now-LAUNCH,.00001)
	_pose(now)
	_flight(beat)
	if prev < .72 and now >= .72: audio.handle_canister()
	for cue in CUES:
		if snappedf(prev-LAUNCH,.00001) < cue and beat >= cue:
			match cue:
				0.: _play(rustle,"leaves",-11.)
				0.09: _play($Cry,"cry",-11.,1.12)
				APPROACH: _play($Impact,"sting",-5.)
				0.24: _play($Breath,"gasp",-11.)
				0.90: _play(pads,"land",-10.)
				1.08: _play(pads,"hop",-13.,1.08)
				1.10:
					_play($BodyFall,"land",-6.,.51)
					_play($Breath,"breath",-14.,.94)
					_play(rustle,"leaves",-9.,.79)
					rustle.global_position = player.global_position
				1.14: _play($Brush,"bush",-11.)
				1.25: _play(pads,"hop",-15.,1.21)
				3.27: audio.jungle._subtitle("Saala khargosh! Jaan nikal di meri!")
	if beat >= 1.14:
		var sway := clampf((beat-1.14)/.82,0.,1.)
		_brush(.17*sin(TAU*2.*sway)*(1.-sway))
	if beat >= 4.60:
		_flinch(0.)
		_release_controls()
		audio.game.objective.text = "Pick up the petrol canister." if _dropped else "Return to the motorcycle."
