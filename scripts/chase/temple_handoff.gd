extends Node3D
## Continuous first-person exit, owned by MountainChase after the last successful repel.
const EMPTY=preload("res://assets/chase_exit/empty.res")
const BELL=preload("res://assets/chase_exit/bell.res")
var forest
const EMPTY_LINE="Shit, shit, shit! Isko bhi abhi khatam hona tha!"

enum Stage { OFF, RUNOUT, COAST, CHECK, WALK }
var stage=Stage.OFF
var c
var e
var bike
var cam
var rider
var actor
var bell=AudioStreamPlayer3D.new()
var laughter=AudioStreamPlayer3D.new()
var age=0.
var start_view:Basis
var seat:Vector3
var exit=Vector3.INF
var lamp:Transform3D
var cap_rest:Transform3D
var filler:MeshInstance3D
var wrist=Transform3D.IDENTITY
var initial_rain=0.
var voice
var prior_drive
var previous=-1.

func bind(chase):
	c=chase
	e=c.encounter
	bike=c.bike
	cam=c.cam
	actor=e.actor
	rider=c.intro.rider
	voice=c.storm.voice
	bell.stream=BELL
	bell.unit_size=20.
	bell.max_distance=76.
	bell.volume_db=-7.
	laughter.stream=e.CLIPS.laugh
	laughter.pitch_scale=.89
	laughter.volume_db=-11.
	laughter.unit_size=14.
	for audio in [bell,laughter]:
		add_child(audio)

func reset():
	if stage==Stage.OFF:return
	for sound in [bell,laughter,voice]:sound.stop()
	forest.reveal.finish()
	if filler:
		filler.queue_free()
		filler=null
	if stage!=Stage.WALK:
		c.game.tapri.headlight.transform=lamp
		e.cap.transform=cap_rest
		bike.get_node("Visuals").rotation.z=0.
		bike.ride_pose.position=Vector3.ZERO
		rider.ignition=0.
		rider.release=0.
		rider.cap_reach=0.
		bike.petrol_check=false
		c.player.set_physics_process(prior_drive)
		c.game.soundscape.bike_sequence=false
	actor.hide()
	stage=Stage.OFF

func begin():
	forest=c.game.get_node("ForestPass")
	exit=Vector3.INF
	stage=Stage.RUNOUT
	bell.bus=c.jungle.sputter.bus
	laughter.bus=c.jungle.sputter.bus
	age=0.
	previous=-1.
	lamp=c.game.tapri.headlight.transform
	cap_rest=e.cap.transform
	seat=c.SEAT
	start_view=cam.basis
	prior_drive=c.player.is_physics_processing()
	c._clear_view()
	c._lock()
	c._focus()
	c.set_process_input(false)
	c.player.set_physics_process(false)
	c.game.soundscape.bike_sequence=true
	c.game.objective.text=""
	c.cooldown=0.
	c.crouch=0.
	c.hunter.reset()
	initial_rain=c.storm.intensity
	c.storm.storm_light.hide()
	c.intro.set_physics_process(false)
	c.intro.get_node("Distant").stop()
	# Only the receding laugh remains after the last successful repel.
	laughter.position=c.route.point(c.depth+14.,-6.,3.7)
	actor.hide()

func _cue(t):
	return previous<t and age>=t

func _weather():
	var fade=smoothstep(.6,7.1,age)
	var s=c.storm
	s.intensity=initial_rain*(1.-fade)
	s.rain.position=c.local
	s.rain.multimesh.visible_instance_count=int(1450*s.intensity)
	s.wet.set_shader_parameter("storm",s.intensity)
	s.wet.set_shader_parameter("speed",c.speed/c.intro.escape_speed*4.)
	s.wet.set_shader_parameter("drift",s.drift+Vector2(1.2,4.)*age)
	if absf(s.last_wet-s.intensity)>.02 or _cue(7.1):
		c.route.rain(s.intensity)
		s.last_wet=s.intensity
	s.layers.storm.volume_db=-31.+18.*s.intensity-45.*fade
	c.game.soundscape.wind.volume_db=-16.5-53.*fade
	c.jungle.ambience.volume_db=-25.-48.*fade
	if _cue(7.1):
		s.rain.hide()
		s.layers.storm.stop()

func _view(point):
	var ray=cam.get_parent().global_basis.inverse()*(point-cam.global_position)
	return Basis.looking_at(ray.normalized())

func _runout():
	var road=Basis(Vector3.RIGHT,-.17)
	cam.basis=start_view.slerp(road,smoothstep(0.,.85,age))
	if _cue(.91):laughter.play()
	e.body.panic_lean=0.
	cam.position=cam.position.lerp(seat,smoothstep(0.,.82,age))
	cam.fov=lerpf(cam.fov,c.base_fov,smoothstep(0.,1.,age))
	if age<7.3:_weather()

func _drive():
	var ahead=c.route.point(c.depth+6.)
	var yaw=atan2(c.local.x-ahead.x,c.local.z-ahead.z)
	var steer=clampf(wrapf(bike.rotation.y-yaw,-PI,PI)*2.3,-1.,1.)
	var failing=smoothstep(296.8,300.,c.t)
	var retry=smoothstep(297.3,297.84,c.t)*(1.-smoothstep(298.8,299.5,c.t))
	bike.cinematic_input=Vector2(steer,1.-.82*failing+.48*retry*failing)
	bike.drive_power=1.-.33*failing
	if bike._engine_audio and failing>0.:
		bike._engine_audio.volume_db-=failing*(10.+5.*sin(age*19.))
		bike._engine_audio.pitch_scale*=1.-.18*failing+.05*sin(age*21.)*failing

func tick(dt):
	previous=age
	age+=dt
	if stage==Stage.RUNOUT:
		_runout()
		_drive()
	elif stage==Stage.COAST:
		_drive()
		if bike.is_stopped():_stop()
	elif stage==Stage.CHECK:_check()

func _stop():
	stage=Stage.CHECK
	previous=-1.
	age=0.
	c.mountain_exhausted.emit({"run":c.game.run_state.snapshot(),"world":c.jungle._capture_world(),"distance":c.distance})
	bike.petrol_check=true
	bike.cinematic_input=Vector2.ZERO
	bike.drive_power=1.
	filler=MeshInstance3D.new()
	var neck=CylinderMesh.new()
	neck.top_radius=.022
	neck.bottom_radius=.022
	neck.height=.003
	neck.radial_segments=24
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color(.018,.015,.013)
	mat.roughness=.88
	neck.material=mat
	filler.mesh=neck
	e.cap.get_parent().add_child(filler)
	filler.transform=cap_rest.translated_local(Vector3(0.,.010,0.))
	filler.hide()

func _say(stream,line):
	voice.stream=stream
	voice.volume_db=-4.
	voice.pitch_scale=1.
	voice.play()
	e._talk(line,stream.get_length()+.55)

func _check():
	var t=age
	var press=smoothstep(.32,.66,t)*(1.-smoothstep(1.,1.19,t))
	rider.ignition=press
	if _cue(.63):e._sound("cough",-6.,.92)
	var rock=.078*sin(TAU*(t-1.32)*1.11)*smoothstep(1.32,1.59,t)*(1.-smoothstep(2.74,3.14,t))
	bike.get_node("Visuals").rotation.z=rock
	c.game.tapri.headlight.transform=lamp.rotated(Vector3.BACK,rock)
	var lean=smoothstep(2.78,4.54,t)*(1.-smoothstep(6.74,7.75,t))
	var reach=smoothstep(3.07,3.82,t)*(1.-smoothstep(6.65,7.43,t))
	var lift=smoothstep(3.88,4.53,t)*(1.-smoothstep(6.,6.63,t))
	var cap=cap_rest.rotated_local(Vector3.UP,.85*smoothstep(3.81,4.32,t)*(1.-smoothstep(6.2,6.64,t)))
	cap.origin+=Vector3(-.106*lift,.062*lift+.026*sin(PI*lift),-.035*lift)
	e.cap.transform=cap
	filler.visible=lift>.055
	var hand=Basis.from_euler(Vector3(-.62,.68,-.15))
	rider.cap_hold=bike.global_transform*Transform3D(hand,bike.to_local(e.cap.global_position)+hand*Vector3(0,.041,.081)+Vector3.UP*.075*sin(reach*PI))
	rider.cap_reach=reach
	if _cue(3.88) or _cue(6.57):e._sound("clack",-14.,1.16)
	if _cue(4.64):_say(EMPTY,EMPTY_LINE)
	# Keep the tank check intact. Let the recorded question cue the camera.
	var shot=forest.reveal
	if _cue(shot.notice):_say(forest.audio.Lines.question[1],forest.audio.Lines.question[0])
	if _cue(shot.ring):
		bell.global_position=forest.to_global(Vector3(-10,12,-1481))
		bell.play()
	if _cue(shot.settle-2.18):_say(forest.audio.Lines.bell[1],forest.audio.Lines.bell[0])
	var dismount=t-shot.settle
	var step=smoothstep(2.,3.75,dismount) if exit.is_finite() else 0.
	if dismount>=1.89 and not exit.is_finite():
		for marker in bike.exits.get_children():
			exit=e.io.vehicle_exit_at(marker.global_position)
			if exit.is_finite():break
	rider.release=smoothstep(1.64,2.59,dismount)
	if step>0.:
		bike.ride_pose.position=bike.to_local(exit)*step
		bike._sync_player()
	cam.position=(seat+Vector3(-rock*.65,-.145*lean,-.123*lean)).lerp(e.io._standing_eye,step)
	cam.position.y+=.084*sin(step*PI)
	var idle=Basis(Vector3.RIGHT,-.17-.23*smoothstep(0.,.53,t))
	var restart=smoothstep(.0,.58,t)*(1.-smoothstep(1.1,1.68,t))
	var view=idle.slerp(_view(rider.right.global_position),restart*.57)
	view=view.slerp(_view(filler.global_position),.45*smoothstep(1.22,2.3,t)*(1.-smoothstep(2.95,4.,t))+.96*lean)
	cam.basis=forest.reveal.view(self,t,view)*Basis(Vector3.BACK,rock*.42+.029*sin(PI*step))
	if step>=1.:_walk()

func _walk():
	bike._try_leave()
	if bike.mode!=bike.Mode.PARKED:
		exit=Vector3.INF
		return
	forest.reveal.finish()
	stage=Stage.WALK
	bike.ride_pose.position=Vector3.ZERO
	bike.petrol_check=false
	rider.release=0.
	c._release()
	c.player.set_physics_process(prior_drive)
	c.game.soundscape.bike_sequence=false
	c.jungle.ambience.volume_db=-37.
	c.game.soundscape.wind.volume_db=-45.
	c.game.objective.text="Reach the temple."
	c.active=false
	c.set_physics_process(false)
	c.set_process_input(false)
	forest.dismounted()
