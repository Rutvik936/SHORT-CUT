extends RefCounted
## A patrol advances between fixed listening posts. Only sight and audible
## events provide a target. No position updates through walls.
var host
var actor
var at=Vector3.ZERO
var facing=Vector3.FORWARD
var stride=0.
var clock=0.
var suspicion=0.
var heard=Vector3.ZERO
var listening=0.
var stone_age=-1.
var post=0
var pause=0.
var route=[]
var turn=0.
var pace=0.
var step=0
var last_sound=0.
var dt=0.
var gaze=0.


func reset(game,p):
	host=game
	actor=game.actor
	at=p
	facing=Vector3.FORWARD
	post=0
	route=[]
	for d in [21,36,52,66,91,119,135,150,159,196,211,232,258,276,290]:
		route.append(Vector3(1.05 if post%2 else -1.05,0,-d))
		post+=1
	post=0
	while post<route.size()-1 and route[post].z>p.z:post+=1

func impact(p):
	heard=p.slide(Vector3.UP)
	stone_age=0.
	listening=0.
	suspicion*=.35
	host.sound("twig",p,-2.)

func begin(delta):
	dt=delta
	clock+=dt
	last_sound-=dt
	pace=0.
	gaze=.24*sin(clock*1.58)

func walk(goal,speed,head=0.):
	var path=(goal-at).slide(Vector3.UP)
	var dir=path.normalized() if path.length()>.035 else facing
	# Keep a free midline between the offset trunks and boulders.
	for points in [host.grove.trunks,host.grove.rocks]:
		for p in points:
			var gap=(p-at).slide(Vector3.UP)
			var clearance=1.55 if points==host.grove.rocks else .96
			if gap.length()>clearance+.8 or gap.dot(dir)<=0:continue
			if absf(gap.cross(dir).y)<clearance:
				var radial=gap.normalized()
				var tangent=radial.cross(Vector3.UP)
				if tangent.dot(dir)<0.:tangent=-tangent
				# Slide around the actual obstruction, even on an outward throw.
				dir=(tangent+radial*clampf((gap.length()-clearance)*.8,-1.,.65)).normalized()
	var angle=facing.signed_angle_to(dir,Vector3.UP)
	gaze=clampf(angle+head,-1.18,1.18)
	facing=facing.rotated(Vector3.UP,clampf(angle,-dt*2.8,dt*2.8)).normalized()
	pace=minf(path.length()/dt,speed)*smoothstep(-.06,.88,dir.dot(facing))
	at+=dir*pace*dt

func pose(anger=0.):
	var weight=smoothstep(0.,.95,pace)
	stride+=minf(4.2,pace)*dt
	actor.clock=clock
	actor.perform(host.global_transform*Transform3D(Basis.looking_at(facing,Vector3.UP,true),at),"shadow",clock,{"turn":0.})
	var phase=stride*PI/.63
	turn=lerpf(turn,gaze,1.-exp(-dt*7.))
	actor._rotate("head",Basis.from_euler(Vector3(.18+.12*sin(clock*1.27),turn,.062*sin(2.1*clock))))
	actor._rotate("spine_03",Basis.from_euler(Vector3(.1+.22*float(listening>0. and pace<.36)+.31*anger+.017*sin(4.*clock),turn*.29,.025*cos(phase))))
	for s in [-1.,1.]:
		var suffix=".L" if s>0 else ".R"
		var reach=sin(phase)*s*weight
		actor._chain("thigh"+suffix,"shin"+suffix,"foot"+suffix,Vector3(s*.138,.106+.09*maxf(0.,cos(phase)*s)*weight,.026+.29*reach),Vector3(.35*s,.32,1.))
		actor._rotate("upper_arm"+suffix,Basis(Vector3.RIGHT,.23*reach))
		if anger>0.:
			actor._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,Vector3(.295*s,.827,.124).lerp(Vector3(.27*s,1.48,.49),anger),Vector3(.64*s,1.25,.01))
		var lock=actor.ids["CurtainL" if s<0 else "CurtainR"]
		actor.sk.set_bone_pose_rotation(lock,Quaternion(Vector3.BACK,s*(-.29+.06*sin(phase)))*Quaternion(Vector3.RIGHT,-.03+.055*sin(clock*3.+s)))
	if anger>0.:actor._expression(.04,anger,.96,0.)
	if int(stride/.63)!=step:
		step=int(stride/.63)
		host.sound("step",at,-6.)
		host.sound("cloth",at+Vector3.UP,-13.)
		if step%3==1:host.sound("chime",at+Vector3.UP,-22.)

# First bush. Keep the feet on the trail while hips, chest and head fold
# forward. Rotations on this rig are absolute in the skeleton's local space.
func inspect_bush(t,lean,scan):
	var a=actor
	var breath=.009*sin(3.1*t)
	var hip=Vector3(0,-.254+breath,-.108)*lean
	var root=a.ids.root
	a.sk.set_bone_pose_position(root,a.sk.get_bone_rest(root).origin+hip)
	a._rotate("pelvis",Basis(Vector3.RIGHT,.29*lean))
	var joints=["spine_01","spine_02","spine_03","neck","head"]
	var pitches=[.91,1.08,1.21,1.03,.33+.09*cos(2.1*t)]
	for i in joints.size():
		var pitch=lerpf(.11 if i<3 else .23,pitches[i]+breath,lean)
		var yaw=lerpf(turn,scan*[.09,.19,.33,.68,1.][i],lean)
		a._rotate(joints[i],Basis.from_euler(Vector3(pitch,yaw,lean*(.06+.052*sin(1.34*t)))))
	for side in [-1.,1.]:
		var suffix=".L" if side>0. else ".R"
		var ankle=Vector3(side*.138,.106,.026+.086*side*lean)
		a._chain("thigh"+suffix,"shin"+suffix,"foot"+suffix,ankle,Vector3(.38*side,.28,1.))
		a._rotate("foot"+suffix,Basis(Vector3.UP,.16*side))
		var brush=smoothstep(.86,2.38,t)-smoothstep(4.7,6.12,t)
		var hand=Vector3(side*.295,.827,.124)
		var reach=Vector3(.21*side,.49+.02*sin(t*3.),.29 if side<0. else .39)
		if side>0.:reach+=Vector3(.26,.018,.14)*brush
		a._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,hand.lerp(reach,lean),Vector3(side,-.4,-.78))
		a._rotate("hand"+suffix,Basis(Vector3.RIGHT,-.41*lean))
		a._fingers(suffix,.16+lean*.14)
		var lock=a.ids["CurtainL" if side<0 else "CurtainR"]
		var swing=-.37*lean+.035*sin(2.6*t+.57*side)
		a.sk.set_bone_pose_rotation(lock,Quaternion(Vector3.BACK,side*(-.29+.72*lean))*Quaternion(Vector3.RIGHT,swing))
	a.face=a.sk.to_global(a._pose("head")*Vector3(0,.068,.145))
	var speaking=host.score.voice.playing
	a._expression(.35,(.16+.11*sin(t*23.)) if speaking else .034,.24,1.-smoothstep(0.,.09,absf(t-4.25)))
	# Look between two patches of foliage rather than tracking the lens.
	for key in ["PupilL","PupilR","AmberL","AmberR"]:
		a.features[key].set_blend_shape_value(0,scan*.92)
		a.features[key].set_blend_shape_value(1,.24+.048*cos(2.6*t))

func patrol(p,speed,hidden,mic):
	var gap=(p-at).slide(Vector3.UP)
	var d=gap.length()
	var exposed=false
	if d<19. and (not hidden or d<.84) and (d<1.3 or facing.dot(gap.normalized())>(.83 if stone_age>=0. else .48)):
		var ray=PhysicsRayQueryParameters3D.create(host.to_global(at+Vector3.UP*1.55),host.eye.global_position,1,[host.player.get_rid()])
		exposed=host.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	var range_m=1.26 if host.player.crouched else 21. if speed>4. else 9.
	var heard_step=speed>.45 and d<range_m
	var heard_room=mic.danger>0. and mic.exposure>.15 and d<8.+mic.danger*18.
	if (heard_step or heard_room or exposed) and last_sound<=0. and (stone_age<0. or exposed or heard_room or d<3.):
		heard=p.snapped(Vector3(1.8,0.,1.8)).slide(Vector3.UP)
		listening=4.8
		stone_age=-1.
		last_sound=.68
	var gain=2.25 if exposed and d<6. else .94 if exposed else .59 if heard_step and d<4. else -.42
	suspicion=clampf(suspicion+gain*dt,0.,1.)
	if suspicion>=1. or (d<12. and mic.exposure>=1.):return true
	if stone_age>=0.:
		stone_age+=dt
		if stone_age<1.:
			gaze=clampf(facing.signed_angle_to((heard-at).normalized(),Vector3.UP),-1.,1.)
		elif at.distance_to(heard)<.43:
			# Inspect from the approach side. Do not overshoot a pebble and spin back.
			walk(at,0.,.61*sin(clock*1.35))
			listening=.25
		else:
			walk(heard,0. if stone_age<3. else 3.45 if stone_age<7. else .78,.12*sin(clock))
		if stone_age>=17.:
			stone_age=-1.
			while post<route.size()-1 and route[post].z>=at.z-3.:post+=1
	elif listening>0.:
		listening-=dt
		walk(heard,1.84 if listening<4.32 else 0.,.48*sin(clock*2.))
	else:
		var goal=route[post]
		# Patrol the next section after the player has passed its approach.
		var stop=[21.,119.,159.,290.,301.][host.progress]
		if -goal.z>stop or (post>0 and -p.z< -route[post-1].z-9.):
			walk(at,0.,.86*sin(clock*1.36))
		elif at.distance_to(goal)<.34:
			pause+=dt
			walk(at,0.,.87*sin(clock*1.4))
			if pause>1.85 and post<route.size()-1:
				post+=1
				pause=0.
		else:walk(goal,3.9 if gap.dot(Vector3.FORWARD)> -5. else 2.12,.34*sin(clock*2.))
	return false
