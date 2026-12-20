extends Node
## Drive the same character and limb solver as the introduction.
var actor
var rig
var c
var path
var old=Vector3.ZERO
var last_warp=-100.
var scare_at=-100.
var last_side=0.
var lit=false
var saved_light
var saved_energy
var launch=Vector3.ZERO

func bind(owner_node):
	c=owner_node
	path=c.route
	rig=c.intro.motion
	actor=rig.actor

func reset():
	scare_at=-100.
	c.intro.scare.hide()
	_fill(false)
	actor.hide()
	old=Vector3.ZERO
	last_warp=-100.
	last_side=0.
	perch=Vector2.ZERO
	destination=Vector2.ZERO
	pushed_at=-1.
	planted_at=0.
	progress=0.
	last_pose_time=0.
	warp_time=-1.
	prev_event=-1
	c.encounter.departure.reset()
	c.encounter.departure.ring.show()

func _pose(p,forward,grip,leap,bank,low,cry,reach=0.,roll=0.):
	rig.stride+=clampf(c.clock-last_pose_time,0.,.05)*(2.3+leap*1.46)
	last_pose_time=c.clock
	var frame=Basis.looking_at(forward.normalized(),Vector3.UP,true)*Basis(Vector3.BACK,roll)
	rig._pose(Transform3D(frame,c.to_global(p)),c.clock+20.,grip,leap,bank,low,cry,c.local)
	old=p
	# Rake downward at the attacked verge. A higher guard obscures her eyes.
	for sign_x in [-1.,1.]:
		var suffix=".L" if sign_x>0. else ".R"
		var start=actor._pose("hand"+suffix).origin
		var f=clampf(reach*(1. if sign_x*c.actor_side>0. else .63),0.,1.)
		if f>.01:
			var target=Vector3(.3*sign_x,.91+.47*sin(PI*f),.77-.1*sign_x)
			actor._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,start.lerp(target,f),Vector3(sign_x,.51,-.24))
			actor._fingers(suffix,.54*f)
		var id=actor.ids["CurtainL" if sign_x<0 else "CurtainR"]
		actor.sk.set_bone_pose_rotation(id,Quaternion(Vector3.BACK,-sign_x*.065)*Quaternion(Vector3.RIGHT,.08*bank))
	if roll==0.:
		var tilt=actor._pose("head").basis*actor.rest.head.basis.inverse()
		tilt=tilt*Basis(Vector3.RIGHT,.29+.09*reach)
		actor._rotate("head",tilt)
		actor.tresses.set_shader_parameter("head_basis",tilt)

# Borrow the same short-range shadowless bounce used in the reveal.
func _fill(enabled):
	var bounce=c.intro.bounce
	if enabled and not lit:
		lit=true
		saved_light=bounce.transform
		saved_energy=bounce.light_energy
		bounce.show()
	if not enabled and lit:
		lit=false
		bounce.hide()
		bounce.transform=saved_light
		bounce.light_energy=saved_energy

# A perch is an actual mountain trunk station and signed lateral offset.
# Latch both ends of the jump. Changes in steering only affect the NEXT jump.
var perch=Vector2.ZERO
var destination=Vector2.ZERO
var planted_at=0.
var pushed_at=-1.
var flight_time=.5
var launch_heading=Vector3.FORWARD
var grip_side=0.
var surprise=false
var windup=.32
var progress=0.
var hand=Vector3.ZERO
var impact_from=Vector3.ZERO
var impact_heading=Vector3.FORWARD
var impact_progress=0.
var return_tree=Vector2.ZERO
var landed=false
var prev_event=-1
var warp_time=-1.
var warp_from=Vector3.ZERO
var warp_to=Vector3.ZERO
var jumping=false
var last_pose_time=0.

func _tree(side,station):
	var row=path.trunks[int(side>0.)]
	var i=clampi(row.bsearch(Vector2(station,-100.)),0,row.size()-1)
	if i and absf(row[i-1].x-station)<absf(row[i].x-station):i-=1
	return row[i]

func _base(tree):
	return path.point(tree.x,tree.y,.99+.28*sin(tree.x*1.42))

func _contact(tree):
	return _base(tree)-Vector3.RIGHT*signf(tree.y)*.51

func _land(tree):
	perch=tree
	destination=Vector2.ZERO
	last_side=signf(tree.y)
	planted_at=c.clock
	pushed_at=-1.
	c.storm.cue("step",_contact(tree),-16.,.86+.14*sin(tree.x))

func _anticipate(tree):
	# Select a destination once the supporting limbs have taken her weight.
	destination=tree
	var span=_contact(perch).distance_to(_contact(tree))
	# Quicker bounds at full throttle leave time for the planted anticipation.
	var pace=lerpf(1.,1.65,smoothstep(6.5,13.,c.speed))
	flight_time=clampf((.18+span*.042)/(c.pursuit_speed*pace),.24,.85)
	pushed_at=c.clock+.15
	launch_heading=actor.global_basis.z.slide(Vector3.UP).normalized()

func _choose_tree(d):
	var attack=c.kind in c.COMBOS or c.kind in c.DIRECT
	var side=c.actor_side
	var rate=maxf(0.,c.bike.velocity.dot((path.point(c.depth+3.)-path.point(c.depth)).normalized()))
	var ambush=c.target+clampf(rate*.77,3.4,10.)
	var alongside=c.depth+rate*.47-4.7
	var gain=smoothstep(maxf(42.,rate*6.4),maxf(19.,rate*2.9),d)
	if c.kind in ["PASS","RUSH","SCREAM"]:
		alongside=lerpf(alongside,c.depth+maxf(14.,rate*1.65),gain)
	elif attack:
		alongside=lerpf(alongside,minf(ambush,c.depth+rate*2.6+5.),gain)
	else:
		alongside+=gain*(10.+rate*.52)
	var goal=_tree(side,minf(ambush,alongside) if attack else alongside)
	if perch==Vector2.ZERO:
		if c.t>=145. and last_warp<0.:
			# Leave room to see the return through the trees at riding speed.
			_land(_tree(side,c.depth+maxf(12.,rate*1.5)))
			_blink(_contact(perch))
		else:
			_land(goal if d<19. else _tree(side,c.depth-3.))
		return
	if goal==perch or c.clock-planted_at<.125:return
	if side==last_side and goal.x<=perch.x:return
	# Limit each takeoff to a reachable neighbouring trunk. Allow a cross-canopy
	# leap when changing banks, before committing to an attack from that side.
	var span=clampf(rate*1.18+1.6,5.,14.)
	if last_side!=side:span=minf(span,5.5)
	var next=_tree(side,minf(goal.x,perch.x+span))
	if next==perch:
		var row=path.trunks[int(side>0.)]
		next=row[mini(row.size()-1,row.bsearch(perch)+1)]
	if next!=perch:_anticipate(next)

func _aim(from,to,u):
	var a=atan2(from.x,from.z)
	var y=lerp_angle(a,atan2(to.x,to.z),clampf(u,0.,1.))
	return Vector3(sin(y),0.,cos(y))

func _trunk_pose():
	var pos=_contact(perch)
	var side=last_side
	var age=c.clock-planted_at
	var plant=smoothstep(0.,.28,age)
	var load=smoothstep(0.,.13,c.clock-pushed_at+.15) if pushed_at>=0. else 0.
	var compress=.12*sin(PI*clampf(age/.23,0.,1.))+.15*load
	var inward=Vector3.RIGHT*side
	var rider=(c.local-pos).slide(Vector3.UP).normalized()
	var ambush=c.kind in c.COMBOS or c.kind in c.DIRECT
	var watch=plant*(.53 if ambush else .22)
	var face=_aim(inward,rider,watch)
	if destination!=Vector2.ZERO:
		face=_aim(launch_heading,(_contact(destination)-pos).normalized(),load*.61)
	var d=c.target-c.depth
	var gesture=smoothstep(c.warning_distance+1.,c.warning_distance-1.5,d)*smoothstep(3.,9.,d)
	gesture*=1.-load
	pos.y-=compress
	_pose(pos,face,1.,0.,side*(.09+.31*load),.19+compress,.38+.46*gesture)
	rig.plant(c.to_global(_base(perch)),side,1.,plant,1. if sin(perch.x)>0. else -1.)
	if gesture>.002:
		# One palm casts across the road. Keep the other palm and both feet planted.
		var suffix=".L" if side>0 else ".R"
		var initial=actor._pose("hand"+suffix).origin
		var sweep=clampf((c.warning_distance-d)/5.,0.,1.)
		var toward=path.point(c.target,c.side*1.6,1.5)
		var goal=actor.sk.to_local(c.to_global(toward))
		var shoulder=actor._pose("upper_arm"+suffix).origin
		goal=shoulder+Vector3.UP*(.39-.51*sweep)+shoulder.direction_to(goal)*(.29+.34*sweep)
		actor._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,initial.lerp(goal,gesture),Vector3(side,-.52,-.49))
		actor._fingers(suffix,.48-.39*sweep)

func _bound():
	var u=clampf((c.clock-pushed_at)/flight_time,0.,1.)
	var start=_contact(perch)
	var end=_contact(destination)
	var side=signf(destination.y)
	var arc=4.*u*(1.-u)
	var gap=start.distance_to(end)
	var across=last_side!=side
	var h=2.52 if across else clampf(gap*.155,.53,1.56)
	var p=start.lerp(end,u)
	p.y+=arc*h-.15*(1.-smoothstep(0.,.14,u))
	if not across:p.x-=side*arc*(.54+.045*gap)
	var direction=(end-start).slide(Vector3.UP).normalized()
	var forward=_aim(launch_heading,direction,.61+.39*smoothstep(0.,.28,u))
	forward=_aim(forward,Vector3.RIGHT*side,smoothstep(.62,1.,u))
	var grip=1.-smoothstep(0.,.09,u)+smoothstep(.83,1.,u)
	_pose(p,forward,grip,arc,side*.39*sin(TAU*u),.22,.32)
	_air_limbs(u,signf(sin(perch.x)),1.-grip)
	if u>.65:rig.plant(c.to_global(_base(destination)),side,smoothstep(.75,.98,u),0.,1. if sin(destination.x)>0. else -1.)
	if u<.1:rig.plant(c.to_global(_base(perch)),last_side,grip,1.,1. if sin(perch.x)>0. else -1.)
	if u>=1.:_land(destination)

func _air_limbs(u,lead,weight):
	# Fold the trailing leg, send the other knee into the landing, and reach
	# over the leading shoulder. No distance-driven ground gait in flight.
	for s in [-1.,1.]:
		var suffix=".L" if s>0 else ".R"
		var flank=lead*s
		var catch=smoothstep(.49,.98,u)
		var sweep=sin(PI*u)
		var heel=Vector3(.19*s,.12+.24*sweep+.11*flank*sweep,-.46+.61*catch+.24*flank)
		var foot=actor._pose("foot"+suffix).origin
		actor._chain("thigh"+suffix,"shin"+suffix,"foot"+suffix,foot.lerp(heel,weight),Vector3(s,.34,.94))
		actor._rotate("foot"+suffix,Basis(Vector3.RIGHT,.79-.95*catch+.14*flank))
		var palm=Vector3(s*(.26+.14*sweep),.86+.36*catch+.14*flank,.38+.45*sweep+.29*flank)
		var wrist=actor._pose("hand"+suffix).origin
		actor._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,wrist.lerp(palm,weight),Vector3(s,-.53,-.42))
		actor._fingers(suffix,.39-.23*catch)

func _pursue(d):
	if pushed_at<0.:_choose_tree(d)
	if warp_time>=0. and _warp_frame():return
	if pushed_at>=0. and c.clock>=pushed_at:_bound()
	else:_trunk_pose()

func update_glow():
	# The existing blink already lights the departure and arrival. Follow the
	# moving attacker as that fades, without telegraphing her next location.
	var final=c.kind=="END"
	var age=c.clock-scare_at
	var duration=.64 if final else .97
	c.intro.scare.follow(actor,c.cam,age,duration,final)

func start_attack():
	scare_at=c.clock+(.49 if c.kind in c.DIRECT else 0.)
	progress=0.
	grip_side=last_side if last_side else c.actor_side
	launch=old
	launch_heading=actor.global_basis.z.slide(Vector3.UP).normalized()
	surprise=c.kind in c.DIRECT
	if c.kind=="END":
		windup=.105
		return
	if launch==Vector3.ZERO:
		_land(_tree(grip_side,c.depth+5.))
		_trunk_pose()
		launch=old
	if surprise:
		var bike=c.bike
		# Both banks are valid after an explicit blink. Re-enter ahead of the
		# moving bars and already oriented along the inward intercept.
		grip_side=c.side
		last_side=grip_side
		var predicted=bike.global_position+bike.velocity*.35
		var lead=maxf(3.66,c.speed*.45)
		var aim=predicted-bike.global_basis.z*lead+bike.global_basis.x*(grip_side*2.23)
		aim.y=c.to_global(path.point(c.depth+5.,0.,.68)).y
		launch=c.to_local(aim)
		launch_heading=(predicted-aim).slide(Vector3.UP).normalized()
		_blink(launch)
		windup=.51
	else:
		windup=clampf(.13+launch.distance_to(c.local)*.034,.26,.45)

func resolve():
	impact_from=old
	impact_heading=actor.global_basis.z.slide(Vector3.UP).normalized()
	impact_progress=progress
	if c.kind=="END":return
	var station=c.depth+clampf(c.speed*1.62,6.,15.8)
	return_tree=_tree(grip_side,station)
	if warp_time>=0.:
		warp_time=-1.
		c.encounter.departure.reset()
		c.encounter.departure.ring.show()

func _repel():
	var u=clampf(c.q_age/.69,0.,1.)
	var target=_contact(return_tree)
	var p=impact_from.lerp(target,1.-pow(1.-u,1.46))
	p.y+=1.27*4.*u*(1.-u)
	var grip=smoothstep(.82,1.,u)
	var turn=_aim(impact_heading,Vector3.RIGHT*grip_side,smoothstep(.14,1.,u))
	_pose(p,turn,grip,sin(PI*u),grip_side*.73*sin(TAU*u),.19,.93*(1.-u))
	_air_limbs(u,-grip_side,1.-grip)
	hand=rig.reach_shirt(grip_side,palm_goal,1.-smoothstep(0.,.24,u),0.)
	if grip:rig.plant(c.to_global(_base(return_tree)),grip_side,grip,0.,1.)
	if u>=1. and (perch!=return_tree or planted_at<c.clock-c.q_age):_land(return_tree)

var palm_goal=Vector3.ZERO
func _reach():
	var stage=c.q_stage
	var age=c.q_age
	if stage==c.Beat.REPEL:
		_repel()
		return
	if warp_time>=0. and _warp_frame():return
	var side=grip_side
	var bike=c.bike
	var right=bike.global_basis.x*side
	var ahead=-bike.global_basis.z
	var shoulder=rig.shoulder(side)
	var start=.35 if surprise else 0.
	var wind=windup-start
	# One trajectory split at the slow-motion boundary. Only the final interval
	# uses wall-clock progress, never a second time-scale multiplication.
	var time_left=c.reaction.WINDOW*c.reaction.SLOW
	var takeoff=wind/(wind+time_left)
	var capture=0.
	if stage==c.Beat.WINDUP:
		var elapsed=clampf(age-start,0.,wind)
		progress=takeoff*elapsed/wind
		time_left+=wind-elapsed
	elif stage==c.Beat.CHANT:
		var fraction=clampf(age/c.reaction.WINDOW,0.,1.)
		progress=lerpf(takeoff,1.,fraction)
		time_left*=1.-fraction
	else:
		progress=1.
		time_left=0.
		capture=smoothstep(0.,.16,age)
	var u=progress
	var target=bike.global_position+bike.velocity*time_left+right*.62+ahead*.59+Vector3.UP*.12
	var p=launch.lerp(c.to_local(target),u)
	p.y+=(.16 if surprise else .24)*4.*u*(1.-u)
	var turn=(shoulder+bike.velocity*time_left-c.to_global(p)).slide(Vector3.UP).normalized()
	var facing=_aim(launch_heading,turn,smoothstep(0.,.56,u) if not surprise else .67+.33*u)
	if stage==c.Beat.CAUGHT:
		p=impact_from.lerp(c.to_local(bike.global_position+right*.53+ahead*.32+Vector3.UP*.09),capture)
		facing=_aim(impact_heading,turn,capture)
	var launch_weight=1. if surprise else smoothstep(0.,.19,u)
	_pose(p,facing,1.-launch_weight,.48*launch_weight,side*(.47-.61*u),.21+.16*u,.72+.21*u)
	_air_limbs(.16+.56*u,side,launch_weight)
	if launch_weight<1. and perch!=Vector2.ZERO:rig.plant(c.to_global(_base(perch)),side,1.-launch_weight,1.,side)
	palm_goal=shoulder+right*(.48-.395*u)+ahead*(.82-.68*u)+Vector3.UP*(.16-.125*u)
	palm_goal=palm_goal.lerp(shoulder+right*.052,capture)
	hand=rig.reach_shirt(side,palm_goal,smoothstep(.04,.58,u),.34*(1.-u)+capture*.89)
	# Carry the wrist along the forearm and curl toward the shirt. A full
	# swing directly to the target can otherwise fold the wrist backwards.
	var suffix=".R" if side>0. else ".L"
	var axis=(actor.rest["middle.01"+suffix].origin-actor.rest["hand"+suffix].origin).normalized()
	var wrist=actor._pose("hand"+suffix).origin
	var forearm=actor._pose("forearm"+suffix).origin.direction_to(wrist)
	var aim=wrist.direction_to(actor.sk.to_local(shoulder))
	var direction=forearm.lerp(aim,.38).normalized()
	actor._rotate("hand"+suffix,Basis(Quaternion(axis,direction)))

func _inverted():
	var cam=c.cam
	var stage=c.q_stage
	var recoil=smoothstep(0.,.52,c.q_age) if stage==c.Beat.REPEL else 0.
	var close=smoothstep(0.,.29,c.q_age) if stage==c.Beat.CAUGHT else 0.
	var frame=cam.global_basis*Basis(Vector3.BACK,PI)
	if stage==c.Beat.WINDUP:progress=.24*clampf(c.q_age/windup,0.,1.)
	elif stage==c.Beat.CHANT:progress=.24+.76*clampf(c.q_age/c.reaction.WINDOW,0.,1.)
	else:progress=impact_progress
	var gap=.599-.242*progress
	var goal=cam.to_global(Vector3(.013,.035+recoil*2.,-gap+.088*close-recoil*3.6))
	# Anchor to the authored face point, not the rig origin at her feet.
	rig._pose(Transform3D(frame,goal-frame*Vector3(0,1.58,.16)),c.clock+20.,0.,0.,.03,.05,.93,c.local)
	actor._rotate("head",Basis.from_euler(Vector3(.04,0.,.07)))
	actor.tresses.set_shader_parameter("head_basis",Basis.from_euler(Vector3(.04,0.,.07)))
	actor.face=actor.sk.to_global(actor._pose("head")*Vector3(0,.068,.145))
	actor.global_position+=goal-actor.face
	actor.face=goal
	old=c.to_local(actor.global_position)
	for s in [-1.,1.]:
		var suffix=".R" if s<0 else ".L"
		var reach=progress
		var palm=cam.to_global(Vector3(-s*(.37-.14*reach),-.05-.10*reach,-.22-.29*(1.-reach)-3.*recoil))
		actor._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,actor.sk.to_local(palm),Vector3(s,-.26,-.51))
		actor._fingers(suffix,.37-.23*progress+.48*close)
		hand=palm
	if recoil>.92:actor.hide()

func _blink(destination):
	warp_time=c.clock
	last_warp=c.clock
	warp_from=old
	warp_to=destination
	if old==Vector3.ZERO:
		warp_time-=.26
		scare_at=c.clock+.23
	else:
		c.storm.burst("shade",old+Vector3.UP)
		c.storm.cue("blink",old,-8.,1.27)
	jumping=false

func _warp_frame():
	var fx=c.encounter.departure
	var age=c.clock-warp_time
	if age>.64:
		warp_time=-1.
		fx.reset()
		fx.ring.show()
		return false
	var arrival=age>=.26
	if arrival and not jumping:
		c.storm.cue("blink",warp_to,-7.,1.14)
		if surprise and c.q_stage==c.Beat.WINDUP:c.storm.cue("scream",warp_to,-8.,1.13)
		c.storm.burst("shade",warp_to+Vector3.UP)
		jumping=true
	var center=warp_to if arrival else warp_from
	fx.ring.hide()
	fx.sparks.show()
	fx.halo.show()
	fx.begin_at(c.to_global(center),c.cam.global_position)
	var life=clampf((age-.26)/.38 if arrival else age/.26,0.,1.)
	fx.halo.material_override.set_shader_parameter("age",life*.69)
	fx.ember_material.set_shader_parameter("age",life*.69)
	fx.glow.light_energy=2.6*sin(PI*life)
	if age>.14 and age<.35:
		actor.hide()
		return true
	return not arrival

func _telekinesis():
	var u=c.throw_phase
	var tree=c.kind=="T01"
	var lift=smoothstep(.17,.5,u)
	var brace=smoothstep(.49,.63,u)
	var fire=smoothstep(.63,.74,u)
	var p=path.point(c.target-9.1,-c.side*1.38,1.45+.67*lift+.13*sin(c.clock*3.1)-.28*fire)
	if prev_event!=c.index:
		landed=false
		_blink(p)
		prev_event=c.index
	if warp_time>=0. and _warp_frame():return
	var turn=(c.local-p).slide(Vector3.UP).normalized()
	if turn.is_zero_approx():turn=Vector3.BACK
	_pose(p,turn,0.,.18,c.side*(.12-.41*brace+.52*fire),fire*.59,.4+.54*fire)
	for s in [-1.,1.]:
		var suffix=".L" if s>0 else ".R"
		var emphasis=1. if s==c.side or not tree else .4
		var sweep=Vector3(s*.44,.91+emphasis*(.65*lift+.21*brace),.34-.48*brace)
		sweep=sweep.lerp(Vector3(s*.28,.84 if tree else 1.08,.89),fire)
		actor._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,sweep,Vector3(s,-.4,-.53))
		actor._fingers(suffix,.24+.49*(brace-fire))
	if u>=.925:
		if not landed:
			c.storm.burst("shade",p+Vector3.UP)
			landed=true
		actor.hide()
		old=Vector3.ZERO

func tick(t):
	_fill(c.q_stage>=c.Beat.CHANT or c.throw_phase>0. and c.throw_phase<1.)
	if lit:
		var bounce=c.intro.bounce
		if c.q_stage>=c.Beat.CHANT:
			bounce.global_position=c.cam.to_global(Vector3(-.6*last_side,.55,.36))
			bounce.light_energy=.39 if c.kind!="END" else .21
		else:
			var lift=smoothstep(.16,.46,c.throw_phase)*(1.-smoothstep(.68,1.,c.throw_phase))
			bounce.global_position=c.to_global(path.point(c.target+1.,c.side*1.7,2.34+2.8*lift))
			bounce.light_energy=2.65*lift
	var kind=c.kind
	var d=c.target-c.depth
	if kind=="END":
		if c.q_stage:_inverted()
		else:actor.hide()
		return
	if c.q_stage>=c.Beat.CHANT:
		_reach()
		return
	if c.warned and kind in ["T01","S03"]:
		_telekinesis()
		return
	if (c.stun>0. and kind not in c.COMBOS and kind not in c.DIRECT) or (t>111. and t<145.):
		if t<145.:last_warp=-100.
		actor.hide()
		perch=Vector2.ZERO
		pushed_at=-1.
		old=Vector3.ZERO
		return
	_pursue(d)


