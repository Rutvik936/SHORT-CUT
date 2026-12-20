extends RefCounted
## Per-axle impulses are local to the chase. No changes to motorcycle collisions.
var previous=[]
var impulses=[]
var suspension
var steer
var resting_height
var resting_roll
var normal_rate
var spray=[]
var wash
var splash_age=1.

func bind(c):
	var visuals=c.bike.get_node("Visuals")
	suspension=visuals.get_node("Lean")
	steer=visuals.steering
	resting_height=suspension.position.y
	resting_roll=steer.rotation.z
	normal_rate=c.bike.steering_rate
	for i in 2:
		var mist=CPUParticles3D.new()
		mist.emitting=false
		mist.amount=16
		mist.one_shot=true
		mist.explosiveness=.94
		mist.lifetime=.31
		mist.direction=Vector3.UP
		mist.spread=72.
		mist.gravity=Vector3(0,-10.,0)
		mist.initial_velocity_min=1.3
		mist.initial_velocity_max=3.1
		mist.scale_amount_min=.4
		mist.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var drop=QuadMesh.new()
		drop.size=Vector2(.018,.052)
		var mat=StandardMaterial3D.new()
		mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_color=Color(.51,.65,.72)
		mat.roughness=.2
		drop.material=mat
		mist.mesh=drop
		c.add_child(mist)
		spray.append(mist)
	wash=AudioStreamPlayer3D.new()
	wash.stream=preload("res://assets/audio/chase/shower.res")
	wash.bus="Sound Effects"
	wash.unit_size=3.
	wash.max_distance=9.
	c.add_child(wash)

func reset(c):
	previous.clear()
	if impulses.size():
		suspension.position.y=resting_height
		steer.rotation.z=resting_roll
		c.bike.steering_rate=normal_rate
		impulses.clear()
	wash.stop()
	for mist in spray:mist.emitting=false

func _impact(c,h,axle,at):
	var speed=absf(c.bike._speed)
	var size=h.size
	var force=[.007,.019,.036][size]*clampf(speed/11.,.18,1.)
	impulses.append({"age":0.,"force":force,"axle":axle,"size":size,"fast":smoothstep(8.,13.,speed) if size==2 else 0.})
	if axle==0 and size>0:
		c.bike._speed*=1.-[0.,.043,.069][size]*smoothstep(2.,10.,speed)
	at.y=h.centre.y+.012
	c.storm.cue("hit",at,-18.+size*3.-axle*3.,1.38-.18*size+.09*axle)
	if h.wet:
		var mist=spray[axle]
		mist.position=at
		mist.restart()
		mist.emitting=true
		if axle==0 or not wash.playing:
			wash.position=at
			wash.pitch_scale=1.61
			wash.volume_db=-11.
			wash.play()
			splash_age=0.

func tick(c,dt):
	if wash.playing:
		splash_age+=dt
		wash.volume_db=-11.-44.*smoothstep(.055,.25,splash_age)
		if splash_age>=.25:wash.stop()
	var visuals=c.bike.get_node("Visuals")
	var wheels=[c.to_local(visuals.front_axle.global_position),c.to_local(visuals.rear_axle.global_position)]
	if previous.size() and c.speed>.45 and not c.q_stage:
		for h in c.route.wear.patches:
			if absf(c.depth-h.depth)>3.:continue
			for axle in 2:
				var start=previous[axle]
				var end=wheels[axle]
				var distance=start.distance_to(end)
				if distance>1.5 or Geometry2D.is_point_in_polygon(Vector2(start.x,start.z),h.polygon):continue
				var steps=maxi(1,ceili(distance/.065))
				for j in steps:
					var p=start.lerp(end,float(j+1)/steps)
					if Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),h.polygon):
						_impact(c,h,axle,p)
						break
	previous=wheels
	if impulses.is_empty():return
	var travel=0.
	var bars=0.
	var bounce=0.
	var wobble=0.
	for i in range(impulses.size()-1,-1,-1):
		var hit=impulses[i]
		hit.age+=dt
		if hit.age>=.34:
			impulses.remove_at(i)
			continue
		var a=hit.age
		var decay=exp(-12.*a)*(1.-smoothstep(.23,.34,a))
		var amount=hit.force*decay*(1. if hit.axle==0 else .63)
		travel-=amount*sin(36.*a)
		bars+=amount*sin(68.*a)*.81
		if hit.size>0:bounce-=amount*.54*sin(32.*a)
		if hit.axle==0:wobble+=hit.fast*sin(32.*a)*exp(-8.*a)*(1.-smoothstep(.22,.34,a))
	suspension.position.y=resting_height+travel
	steer.rotation.z=resting_roll+bars
	c.cam.position.y+=bounce*c.camera_strength*c.cam.get_node("Hands").camera_motion
	c.bike.steering_rate=normal_rate*(1.-.23*wobble)
