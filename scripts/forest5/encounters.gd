extends Node3D
## Transient beats belong to one walk from CP5, independent of the loop counter.
enum Beat { RITUAL, STRIKE, WALK, TREES, THROW, DONE }
const Deer=preload("res://assets/forest5/axis.scn")
const Owl=preload("res://assets/forest5/strix.scn")
const Clips={
	"strike":preload("res://assets/audio/return/slap.res"),
	"leaves":preload("res://assets/audio/jumpscares/rabbit/leaves.res"),
	"bush":preload("res://assets/audio/jumpscares/rabbit/bush.res"),
	"impact":preload("res://assets/audio/jumpscares/rabbit/land.res"),
	"gasp":preload("res://assets/audio/jumpscares/rabbit/gasp.res"),
	"breath":preload("res://assets/audio/jumpscares/rabbit/breath.res"),
	"owl":preload("res://assets/forest5/owl.res"),
	"snap":preload("res://assets/audio/forest/twig1.ogg")
}
var watch_scene=preload("res://scripts/forest5/watch.gd").new()
var world
var player
var cam
var land
var hold
var spirit
var cue=AnimationPlayer.new()
var deer=Deer.instantiate()
var owl=Owl.instantiate()
var ember=OmniLight3D.new()
var stone=MeshInstance3D.new()
var voices=[]
var phase=Beat.RITUAL
var age=0.
var old=0.
var active=false
var eye:Transform3D
var bearing:float
var prior_look:Callable
var home:Vector3
var heading:Vector3
var start:Vector3
var finish:Vector3
var focal:Vector3
var rock:Vector3
var release:Vector3
var stone_hit_at=-1.
var cast:Transform3D
var previous_stone:Vector3
var crossing=false
var contact_time=0.
var leaves=[]
var ignored:Array[RID]=[]
# Shared reaction channels consumed by Rutvik's existing full-body IK.
var guard=0.
var fall=0.
var lean=0.
var legs=0.
var kick=0.
var brace=0.

func bind(pass_node):
	world=pass_node
	player=world.cam.get_parent()
	cam=world.cam
	hold=player.get_node("Rutvik/Hold")
	spirit=world.get_node("../JungleEntry/ReturnEncounter/Bhakshi")
	# Pale flight feathers retain their detail in the phone LED's central cone.
	for part in owl.find_children("*","MeshInstance3D",true,false):
		var feathers=part.get_active_material(0).duplicate()
		feathers.albedo_color=Color(.68,.65,.61)
		part.material_override=feathers
	for item in [deer,owl,stone,ember]:
		add_child(item)
		item.hide()
	add_child(cue)
	add_child(watch_scene)
	watch_scene.bind(self)
	ember.light_color=Color(.95,.065,.024)
	ember.omni_range=2.45
	ember.light_specular=.12
	for i in 5:
		var source=AudioStreamPlayer3D.new()
		source.unit_size=3.8
		source.max_distance=28.
		add_child(source)
		voices.append(source)

func prime(eye_cam):
	deer.global_transform=eye_cam.global_transform.translated_local(Vector3(-.42,-1.,-2.6))
	owl.global_transform=eye_cam.global_transform.translated_local(Vector3(.58,.26,-1.98))
	world.phone.global_transform=eye_cam.global_transform
	deer.show()
	owl.show()
	world.phone.show()

func _sound(id,at,volume,channel,pitch=1.):
	var v=voices[channel]
	v.position=at
	v.stream=Clips[id]
	v.volume_db=volume
	v.pitch_scale=pitch
	v.play()

func _animate(unit,clip,speed):
	var a=unit.find_children("*","AnimationPlayer",true,false)[0]
	a.play(clip,-1,speed)
	a.advance(0.)
	unit.show()

func _quiet(unit):
	unit.hide()
	unit.find_children("*","AnimationPlayer",true,false)[0].stop()

func _clear():
	if not active:return
	if watch_scene.staged:watch_scene.finish()
	active=false
	_brush(0.)
	leaves.clear()
	cam.transform=eye
	player.rotation.y=bearing
	player.encounter_look=prior_look
	player.encounter_motion_locked=false
	player.haveli_pull_velocity=Vector3.ZERO
	hold.sequence=null
	hold.defense=0.
	hold.weight=0.
	hold.bend=0.
	hold.curl=0.
	guard=0.
	lean=0.
	fall=0.
	legs=0.
	kick=0.
	brace=0.
	_quiet(deer)
	_quiet(owl)
	if phase==Beat.THROW:spirit.hide()
	ember.hide()
	stone.hide()
	world.audio.ringing=maxf(3.,world.audio.ringing)
	world.audio.next_noise=maxf(5.,world.audio.next_noise)

func reset():
	_clear()
	watch_scene.finish()
	for item in watch_scene.scope.get_children():item.queue_free()
	if player.crouched:player.restore_stance(false)
	for v in voices:v.stop()
	phase=Beat.RITUAL
	age=0.

func _can_act():
	return world.open and world.safe.active and not world.loop.ending.running and cam.current and player.is_on_floor() and not player.encounter_motion_locked and not world.safe.relief_active and not cam.get_node("Hands").visible and not hold.sequence and not hold.item and hold.weight==0.

func available():
	if phase!=Beat.RITUAL or not _can_act():return false
	var g=world.loop.ghat
	var target=g.standing_position(g.rites.TREE)+Vector3(0,.65,.33)
	var ray=target-to_local(cam.global_position)
	return ray.length()<3.45 and ray.normalized().dot(global_basis.inverse()*(-cam.global_basis.z))>.77

func begin():
	if not available():return false
	_start(Beat.STRIKE)
	focal=land.standing_position(land.rites.TREE)+Vector3(0,.48,.38)
	var to_site=(focal-home).slide(Vector3.UP).normalized()
	var right=to_site.cross(Vector3.UP)
	# Sideways, grazing pass. Lead shoulder strikes before the antlers reach the eye.
	heading=(right*.94-to_site*.34).normalized()
	crossing=false
	# Find a few of the original instanced ferns along the animal's run.
	var best=INF
	for strip in land.get_children():
		if not (strip is MultiMeshInstance3D and strip.has_meta("ferns")):continue
		var mm=strip.multimesh
		for i in mm.instance_count:
			var tr=mm.get_instance_transform(i)
			var score=tr.origin.distance_squared_to(home-heading*4.3)
			if score<best:
				best=score
				leaves=[[mm,i,tr]]
	return true

func _brush(angle):
	for item in leaves:
		var pose:Transform3D=item[2]
		pose.basis=Basis(Vector3.BACK,angle)*pose.basis
		item[0].set_instance_transform(item[1],pose)

func _start(beat):
	land=world.loop.ghat
	ignored=[player.get_rid()]
	for edge in get_tree().get_nodes_in_group("pass_edge"):
		ignored.append(edge.get_rid())
	phase=beat
	active=true
	age=0.
	eye=cam.transform
	bearing=player.rotation.y
	home=to_local(player.global_position)
	heading=(global_basis.inverse()*(-cam.global_basis.z)).slide(Vector3.UP).normalized()
	prior_look=player.encounter_look
	player.encounter_look=func(_event):pass
	player.encounter_motion_locked=true
	hold.sequence=cue
	world.audio.bell.stop()
	world.audio.noise.stop()

func _end(next):
	_clear()
	phase=next
	age=0.

func _at(time):return old<time and age>=time

func _ground(v):
	return land.standing_position(Vector2(v.x,v.z))

func _aim(target,blend,tilt=0.):
	var ray=(to_global(target)-cam.global_position).normalized()
	player.rotation.y=lerp_angle(bearing,atan2(-ray.x,-ray.z),blend)
	cam.rotation=Vector3(lerpf(eye.basis.get_euler().x,asin(clampf(ray.y,-1.,1.)),blend),0,tilt)

func tick(dt):
	watch_scene.handoff(dt)
	if world.loop.ending.running or not world.safe.active:
		_clear()
		return
	if not active:
		if phase!=Beat.WALK or not _can_act() or world.audio.talk.playing:return
		if player.get_real_velocity().slide(Vector3.UP).length()<.42:return
		var at=to_local(player.global_position)
		for site in world.loop.ghat.sightings:
			var d=at-world.loop.ghat.standing_position(site.at)
			if absf(d.dot(site.forward))<1.25 and d.slide(Vector3.UP).length()<4.15:
				_prepare_trees(site)
				break
		return
	old=age
	age+=dt
	match phase:
		Beat.STRIKE:_deer()
		Beat.TREES:_trees()
		Beat.THROW:_throw()

func hip_position():
	return Vector3(.037*fall,.928-.782*fall,.162+.049*fall)

func _deer():
	var t=age
	var toward=(focal-home).slide(Vector3.UP).normalized()
	var motion=cam.get_node("Hands").camera_motion
	var approach=home+toward*.409+heading*(t-5.56)*7.15
	if t>=4.46 and old<5.44:
		var sway=clampf((t-4.46)/.98,0.,1.)
		_brush(.29*sin(sway*TAU*2.)*sin(PI*sway))
	if _at(4.46):
		_sound("bush",home-heading*2.-toward,-9.,0)
		_animate(deer,"run",1.06)
	if deer.visible:
		var floor_at=_ground(approach)
		deer.position=floor_at
		deer.basis=Basis.looking_at(heading,Vector3.UP,true).scaled(Vector3.ONE*.79)
		if _at(4.46):deer.reset_physics_interpolation()
		if _at(5.02) or _at(5.36) or _at(5.79) or _at(6.12):
			_sound("impact",floor_at,-9.,1,1.36)
		# Intersect the swept shoulder point with the combined torso and shoulder radii.
		var chest=approach+heading*.21
		var near=Geometry3D.get_closest_point_to_segment(home,chest-heading*7.15*(age-old),chest)
		if not crossing and near.distance_to(home)<.51:
			crossing=true
			contact_time=t
			_sound("gasp",home+Vector3.UP,-6.,2)
			_sound("leaves",floor_at,-3.,3)
		if t>6.92:
			_quiet(deer)
			if not crossing:
				_end(Beat.WALK)
				return
	if crossing and _at(contact_time+.59):_sound("impact",home,-1.,1,.68)
	if crossing and _at(contact_time+.90):_sound("breath",home,-8.,2)
	if crossing and _at(contact_time+3.41):_sound("leaves",home,-13.,0,.91)
	var inspect=smoothstep(0.,1.25,t)*(1.-smoothstep(4.48,5.21,t))
	var hit=t-contact_time if crossing else -1.
	var drop=smoothstep(.02,.61,hit)
	fall=drop*(1.-smoothstep(3.15,4.76,hit))
	lean=.94*fall-.37*sin(PI*smoothstep(3.,4.61,hit))
	legs=drop*(1.-smoothstep(2.89,4.29,hit))
	kick=sin(PI*smoothstep(.42,.81,hit))
	guard=smoothstep(0.,.16,hit)*(1.-smoothstep(.33,.76,hit))
	brace=smoothstep(2.51,3.1,hit)*(1.-smoothstep(3.42,4.38,hit))
	var jolt=motion*(exp(-absf(hit)*15.)+.74*exp(-absf(hit-.59)*16.))*sin(58.*hit)
	var recovery=smoothstep(4.55,5.82,hit)
	var height=hip_position()+Vector3.UP*.14+Basis(Vector3.RIGHT,lean)*Vector3(0,.533,-.162)
	cam.position=eye.origin.lerp(height,smoothstep(0.,.23,hit)*(1.-smoothstep(4.51,4.77,hit)))
	cam.position+=Vector3(.015*jolt,.054*fall+.01*sin(t*6.)+.02*jolt-.15*inspect,-.115*fall-.1*inspect)*(1.-recovery)
	var watch=home+toward*2.6+Vector3.UP*1.15
	var sweep=-2.3*smoothstep(4.52,5.27,t)+4.6*smoothstep(5.26,5.89,t)-2.3*smoothstep(5.89,6.9,t)
	watch+=heading*sweep
	watch.y-=1.52*fall+.55*brace
	watch+=heading*.9*sin((t-9.55)*4.)*smoothstep(9.55,10.16,t)
	_aim(watch.lerp(focal+Vector3.UP*.25*sin(t*1.4),inspect),smoothstep(0.,1.3,t)*(1.-recovery),.052*jolt-.109*fall)
	if hit>=5.82:_end(Beat.WALK)

func _prepare_trees(site):
	_start(Beat.TREES)
	watch_scene.stage(site)
	start=land.standing_position(site.first)
	finish=land.standing_position(site.perch)

func _trees():
	var t=age
	var plan=watch_scene.site
	watch_scene.shade(t)
	var turn=smoothstep(6.98,8.62,t)
	var recover=smoothstep(15.,17.92,t)
	var peek=smoothstep(4.3,5.68,t)*(1.-smoothstep(6.23,7.,t))-smoothstep(11.16,12.47,t)*(1.-smoothstep(13.08,13.84,t))
	var a=start+Vector3.UP*(1.17+.19*peek)
	var b=watch_scene.perch
	var pass_time=t-14.38
	var flinch=cam.get_node("Hands").camera_motion*exp(-absf(pass_time-.48)*10.)
	cam.position=eye.origin+Vector3(.35*peek,.018*sin(t*3.)+.02*flinch,.098*flinch)*(1.-recover)
	var from_eye=to_local(cam.global_position)
	var axis_a=(a-from_eye).normalized()
	var axis_b=(b-from_eye).normalized()
	var yaw=lerp_angle(atan2(axis_a.x,axis_a.z),atan2(axis_b.x,axis_b.z),turn)
	var angle=lerpf(asin(axis_a.y),asin(axis_b.y),turn)
	var dir=Vector3(sin(yaw)*cos(angle),sin(angle),cos(yaw)*cos(angle))
	_aim(from_eye+dir,smoothstep(.26,1.88,t)*(1.-recover),.04*peek+.058*flinch*sin(46.*t))
	cam.rotation.x+=.088*flinch-.16*sin(recover*PI)
	var focus=smoothstep(.35,2.6,t)-smoothstep(6.15,7.24,t)+smoothstep(7.98,10.17,t)-smoothstep(13.42,14.65,t)
	cam.fov=lerpf(watch_scene.original_fov,36.,focus)
	# A quiet step towards the verge after the flinch. Use the movement
	# controller and actual collision response, including on sloping terrain.
	if t<2.6:_walk_to(land.standing_position(plan.at),1.74)
	elif t>15.32:_walk_to(watch_scene.marks.Trigger.position,1.08)
	else:player.haveli_pull_velocity=Vector3.ZERO
	if _at(6.85):_sound("leaves",finish,-16.,0)
	if t<13.96:watch_scene.sit(t)
	if _at(14.84):watch_scene.reveal_shadow()
	if _at(13.96):
		_animate(owl,"takeoff",1.18)
	if owl.visible and t>=13.96:
		var fwd=(finish-to_local(player.global_position)).slide(Vector3.UP).normalized()
		var side=fwd.cross(Vector3.UP)
		var s=pass_time-.47
		var lift=clampf((finish.y-home.y+.14)/maxf(1.,(finish-home).length()),-.21,.7)
		var fly=to_local(player.global_position)+Vector3.UP*(1.68+.81*s*s+.48*smoothstep(-.024,.099,s)+lift*maxf(0.,.61-8.75*s))+fwd*(.61-8.75*s)+side*(.143+3.47*maxf(s,-.34)-12.*clampf(s,-.24,0.)*clampf(s,-.24,0.))
		# Close on the eye line, then bank over the shoulder clear of the lens.
		var approach=smoothstep(-.26,-.062,s)*(1.-smoothstep(.10,.25,s))
		var depth=.39-4.8*s+22.*minf(s,0.)*minf(s,0.)
		var pass_at=from_eye+axis_b*depth+side*(.045+2.1*s)
		pass_at.y+=-.073+.61*smoothstep(-.024,.104,s)
		fly=fly.lerp(pass_at,approach)
		var bank=Basis.looking_at((-fwd+side*.29+Vector3.DOWN*.08).normalized(),Vector3.UP,true)*Basis(Vector3.BACK,.24*sin(4.*s))
		var u=smoothstep(13.96,14.63,t)
		var perch=watch_scene.perch
		fly=perch.lerp(fly,u)+Vector3.UP*.22*sin(PI*u)
		owl.transform=Transform3D(Basis.looking_at(-fwd,Vector3.UP,true).slerp(bank,u),fly)
		if _at(14.38):owl.find_children("*","AnimationPlayer",true,false)[0].play("flight",.09,1.37)
		if _at(14.66):_sound("owl",fly,-3.,1,1.08)
		if _at(14.89):_sound("gasp",home+Vector3.UP,-8.,2)
		if t>15.44:_quiet(owl)
	if t>=17.93:
		player.haveli_pull_velocity=Vector3.ZERO
		_prepare_throw()

func _prepare_throw():
	phase=Beat.THROW
	age=0.
	home=to_local(player.global_position)
	focal=watch_scene.marks.Watcher.position
	cast=Transform3D(watch_scene.facing,focal)
	var away=cast.basis.z
	var lateral=away.cross(Vector3.UP)
	ember.position=focal-away*.71+Vector3.UP*1.51
	stone_hit_at=-1.
	ember.light_energy=0.
	ember.hide()
	stone.mesh=land.rock_mesh
	stone.material_override=land.stone
	stone.scale=Vector3(.143,.103,.145)
	rock=_ground(home+away*.739+lateral*.18)+Vector3.UP*.052
	stone.position=rock
	stone.show()
	stone.reset_physics_interpolation()

func _toss(t):
	var down=smoothstep(3.0,4.32,t)*(1.-smoothstep(4.74,5.51,t))
	var draw=smoothstep(4.61,5.84,t)
	var pitch=smoothstep(5.79,6.01,t)
	var release_at=Vector3(.143,1.49,-.536)
	hold.weight=smoothstep(3.12,4.11,t)*(1.-smoothstep(6.10,6.82,t))
	hold.bend=down
	hold.curl=smoothstep(4.24,4.61,t)*(1.-smoothstep(5.96,6.03,t))
	var palm=Vector3(.002,-.038,-.07)
	var wrist=player.to_local(to_global(rock))-Vector3(0,-.117,-.021)
	var target=wrist.lerp(Vector3(.256,1.45,-.345),draw).lerp(release_at,pitch)
	hold.hand=Transform3D(Basis(Vector3.RIGHT,-1.08*(1.-draw)+.26*draw),target)
	cam.position=eye.origin+Vector3(.035,-.66,-.586)*down
	cam.rotation.x=lerpf(cam.rotation.x,-1.29,down)
	if _at(4.36):_sound("leaves",rock,-14.,3)
	if t>=4.43 and t<6.01:
		stone.position=rock.lerp(to_local(player.to_global(target+palm)),smoothstep(4.43,4.74,t))
		stone.rotation.x=draw
	if _at(6.01):
		release=to_local(player.to_global(release_at+palm))
		previous_stone=release
		_sound("leaves",release,-11.,1,1.64)
	if t>=6.01 and stone.visible:
		var elapsed=t-6.01
		var skull=to_local(spirit.sk.to_global(spirit._pose("head").origin))+Vector3.UP*.075
		var goal=skull-cast.basis.z*.095
		var fly=minf(1.,elapsed/.79)
		stone.position=release.lerp(goal,fly)+Vector3.UP*(3.06*fly*(1.-fly))
		stone.rotation.x=1.+elapsed*15.6
		# Sweep the stone into the back of the head, including its radius.
		# This local contact test doesn't add a collider to the walking route.
		if stone_hit_at<0.:
			var hit=Geometry3D.segment_intersects_sphere(previous_stone,stone.position,skull,.126)
			previous_stone=stone.position
			if not hit.is_empty():
				stone.position=hit[0]
				stone_hit_at=t
				_sound("impact",stone.position,-4.,1,1.16)
				_sound("strike",stone.position,-9.,3,1.21)
				ember.show()
				watch_scene.impact()
		if stone_hit_at>=0.:
			var d=t-stone_hit_at
			stone.position+=Vector3.DOWN*minf(1.43,4.9*d*d)+cast.basis.x*.67*d
			if d>.48:stone.hide()

func _walk_to(point,speed):
	var diff=(to_global(point)-player.global_position).slide(Vector3.UP)
	player.haveli_pull_velocity=diff.limit_length(speed*.125)*8.

func _throw():
	cam.position=eye.origin
	if watch_scene.hidden_at>=0.:cam.position.y=watch_scene.floor_y
	_aim(focal+Vector3.UP*1.27,smoothstep(.07,1.38,age))
	if _at(.64):watch_scene.line(true)
	if age<3.0:
		var anger=sin(PI*age/3.0)
		cam.rotation.x+=anger*.023*sin(age*7.30)
		cam.rotation.z+=anger*.014*sin(age*6.10)
	if _at(2.04):
		watch_scene.inhale.stream=preload("res://assets/audio/breathing/strain2.res")
		watch_scene.inhale.play()
	if age<7.55:_toss(age)
	if age>5.62 and age<7.55:
		cam.rotation.x+=.047*sin(PI*smoothstep(5.62,6.23,age))+.033*sin(PI*smoothstep(6.04,7.55,age))
	if watch_scene.advance(age):_end(Beat.DONE)
