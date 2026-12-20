extends Node
## Four trunk contacts followed by one airborne reach for the rider.
@export var contacts:=PackedFloat32Array([3.35,4.38,5.39,6.43,7.46])
@export var heights:=PackedFloat32Array([1.66,2.39,1.21,1.92,0.])
@export var leap_height:=PackedFloat32Array([.89,.76,1.25,.69])
@export var touchdown_x:=2.05
@onready var grove=$"../Road"
@onready var actor=$"../../ReturnEncounter/Bhakshi"
@onready var rustle=$"../Branches"
var first:=0
var beat:=-1
var previous:=Vector3.ZERO
var stride:=0.
var reaching_hand=Vector3.ZERO

# Actual upper-arm attachments move with the leaning rider and shirt.
func shoulder(side):
	var body=get_parent().escape.body
	var slot=body._arms[int(side>0)]
	return body.rig.to_global(body.rig.get_bone_global_pose(slot).origin)

func reach_shirt(side,goal,amount,close):
	var suffix=".R" if side>0 else ".L"
	var wrist=actor._pose("hand"+suffix).origin
	var target=actor.sk.to_local(goal)
	actor._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,wrist.lerp(target,amount),Vector3(-side,-.44,-.55))
	var axis=(actor.rest["middle.01"+suffix].origin-actor.rest["hand"+suffix].origin).normalized()
	var direction=(actor.sk.to_local(shoulder(side))-actor._pose("hand"+suffix).origin).normalized()
	actor._rotate("hand"+suffix,Basis(Quaternion(axis,direction)))
	actor._fingers(suffix,.26+.54*close)
	reaching_hand=actor.sk.to_global(actor._pose("hand"+suffix).origin)
	return reaching_hand

# Solve into stable trunk space after posing the spine. Opposite hand/foot pairs
# lift in turn, with the other diagonal planted through impact and compression.
func plant(trunk,side,weight,phase,variation):
	if weight<=.001:return
	var bark=trunk-Vector3.RIGHT*side*.158
	for sign_x in [-1.,1.]:
		var s=".L" if sign_x>0 else ".R"
		for arm in [false,true]:
			var first_joint="upper_arm" if arm else "thigh"
			var mid_joint="forearm" if arm else "shin"
			var end="hand" if arm else "foot"
			var late=(sign_x*variation>0.)==arm
			var step=smoothstep(.4,.87,phase) if late else smoothstep(.03,.46,phase)
			var height=(1.14 if arm else .09)+sign_x*variation*.073+step*.142
			var z=-side*sign_x*(.126 if arm else .095)
			var anchor=bark+Vector3(-side*(.045+.093*sin(step*PI)),height,z)
			var goal=actor._pose(end+s).origin.lerp(actor.sk.to_local(anchor),weight)
			var pole=Vector3(sign_x,-.56,-.48) if arm else Vector3(sign_x,.06,.93)
			actor._chain(first_joint+s,mid_joint+s,end+s,goal,pole)
			actor._rotate(end+s,Basis(Vector3.RIGHT,(.19 if arm else -.85)*weight))
			if arm:actor._fingers(s,.41*weight)


func reset():
	for i in 4:grove.shake(first+i,1.)
	beat=-1
	stride=0.
	actor.seated_skin_visible(false)
	actor.hide()

func mark(i):
	var p:Vector3=grove.trees[first+i]
	p.x=touchdown_x if i==4 else p.x-.51
	p.y=heights[i]
	return p

# Intro-only poses. The pursuit below still uses its original solver and gait.
var launch_point: Vector3
var launch_time: float:
	get: return get_parent().scream_at-.25

func sample(t:float,bike:Vector3,cry:float):
	if t<1.82:return
	if t>=launch_time:
		_near_miss(t,bike,cry)
		return
	if t>=launch_time-.13:
		actor.hide()
		return
	var i:=0
	while i<3 and t>=contacts[i+1]:i+=1
	var p:Vector3=mark(i)
	var air:=0.
	var bank:=0.
	var turn:=smoothstep(contacts[3]+.18,launch_time-.18,t)
	var load:=smoothstep(launch_time-.69,launch_time-.13,t)
	if t<contacts[0]:
		var rise:=smoothstep(1.82,contacts[0],t)
		p.y*=rise
		p.z+=1.72*(1.-rise)
		p.x+=(1.-rise)*.58
	else:
		var hold:=clampf((t-contacts[i])/.31,0.,1.)
		p.y-=.14*sin(hold*PI)
		if i<3:
			var a:=clampf(inverse_lerp(contacts[i]+.31,contacts[i+1],t),0.,1.)
			air=sin(PI*a)
			p=p.lerp(mark(i+1),smoothstep(0.,1.,a))
			p.x-=.82*air
			p.y+=leap_height[i]*air
			bank=sin(a*TAU)
		else:
			p.x-=.08*turn
			p.y+=.03*sin(t*4.)-.14*load
	if t>=contacts[i] and i!=beat:
		beat=i
		rustle.global_position=grove.to_global(p)
		rustle.pitch_scale=.78+.12*(i%3)
		rustle.play()
	grove.shake(first+i,t-contacts[i])
	var yaw:=lerpf(1.61,2.97,maxf(air,turn))
	var frame:=Transform3D(Basis(Vector3.UP,yaw),grove.to_global(p))
	_opening_pose(frame,t,.18+.31*air+.16*load,.09*bank,.38*(1.-air)+.14*turn,cry,air)
	# Keep the elbows below the shoulders. Leave the near arm free as she
	# pivots around the far hand to face the passing bike.
	for s in [-1.,1.]:
		var side=".L" if s>0 else ".R"
		var anchor=Vector3(.20*s,1.26+.075*s,.38)
		var hand=Vector3(.28*s,1.16+.11*s*bank,.71+.072*s)
		var release=smoothstep(.0,.87,air)
		# Work in trunk-facing space. Swinging an IK target between distant
		# trunks would snap the elbow through full extension on each landing.
		anchor.y+=.07*sin(clampf((t-contacts[i])/.31,0.,1.)*PI)
		anchor=anchor.lerp(Vector3(.32,1.02+.16*cry,.34+.25*load) if s>0 else Vector3(-.43,1.34,.15),turn)
		_arm(side,anchor.lerp(hand,release),Vector3(s,-.66,-.27),.36,Vector3(0.,.86,.51).lerp(Vector3(.24*s,-.4,1.),maxf(release,turn)))
		var foot=Vector3(.145*s,.29+.09*s,.32).lerp(Vector3(.16*s,.20+.09*s,-.34),air)
		foot=foot.lerp(Vector3(-.29+.11*s,.27+.09*s,.13*s),turn)
		actor._chain("thigh"+side,"shin"+side,"foot"+side,foot,Vector3(.52*s,.12,1.))
		actor._rotate("foot"+side,Basis(Vector3.RIGHT,-.62+.94*air))

func _opening_pose(frame:Transform3D,t:float,pitch:float,bank:float,yaw:float,cry:float,wind:float):
	actor.global_transform=frame
	if not actor.visible:
		actor._drape("crawl")
		actor.tresses.set_shader_parameter("prone",0.)
		actor.hair.panel.material_override=actor.hair.guard
		actor.show()
		actor.reset_physics_interpolation()
	var sk=actor.sk
	sk.set_bone_pose_position(actor.ids.root,sk.get_bone_rest(actor.ids.root).origin)
	actor._rotate("pelvis",Basis(Vector3.RIGHT,pitch*.67))
	var bend:=0.
	for joint in ["spine_01","spine_02","spine_03","neck"]:
		bend+=.25
		actor._rotate(joint,Basis.from_euler(Vector3(pitch*(1.-.51*bend*bend),yaw*.52*bend,bank*bend)))
	var stare:=Basis.from_euler(Vector3(.09-.11*cry+.034*sin(t*4.),yaw,bank-.13*cry))
	actor._rotate("head",stare)
	var head:Transform3D=actor._pose("head")
	actor.face=sk.to_global(head*Vector3(0,.068,.145))
	actor.tresses.set_shader_parameter("nape",head.origin)
	actor.tresses.set_shader_parameter("head_basis",stare)
	for s in [-1.,1.]:
		var lock=actor.ids["CurtainL" if s<0 else "CurtainR"]
		var part=(-.15 if s>0 else .075)+.024*sin(5.*t+s)-.06*bank
		sk.set_bone_pose_rotation(lock,Quaternion(Vector3.BACK,part)*Quaternion(Vector3.RIGHT,.08*wind))
	var whisper=smoothstep(3.02,3.21,t)*(1.-smoothstep(4.64,4.93,t))
	actor._expression(.16,.44*smoothstep(5.2,6.13,t)*(1.-smoothstep(6.88,7.12,t))+cry*(.93+.066*sin(t*41.))+whisper*(.23+.16*sin(t*16.)),.69+.31*cry,0.)

func _arm(side:String,target:Vector3,pole:Vector3,curl:float,point:Vector3):
	var hand="hand"+side
	var upper="upper_arm"+side
	var forearm="forearm"+side
	var shoulder_pos=actor._pose(upper).origin
	var reach=actor.rest[upper].origin.distance_to(actor.rest[forearm].origin)+actor.rest[forearm].origin.distance_to(actor.rest[hand].origin)
	if target.distance_to(shoulder_pos)>reach-.018:
		target=shoulder_pos+shoulder_pos.direction_to(target)*(reach-.018)
	actor._chain(upper,forearm,hand,target,pole)
	var axis=(actor.rest["middle.03"+side].origin-actor.rest[hand].origin).normalized()
	actor._rotate(hand,Basis(Quaternion(axis,point.normalized())))
	actor._fingers(side,curl)

func _near_miss(t:float,bike:Vector3,cry:float):
	var intro=get_parent()
	var age:float=t-intro.evade_at
	var u:=clampf(inverse_lerp(launch_time,intro.evade_at,t),0.,1.)
	var miss:=smoothstep(.17,.74,age)
	var sleeve:Vector3=shoulder(1.)
	var toward:=Vector3(.81,.30,.57).normalized()
	var arc:=sin(u*PI)
	var distance:=.435-.165*smoothstep(launch_time,9.65,t)-.015*smoothstep(9.65,intro.evade_at,t)
	var palm:=sleeve+toward*distance+Vector3(.93,.36,2.19)*pow(1.-smoothstep(launch_time-.24,9.26,t),1.5)
	# Establish the skinned shoulder before placing the airborne body. The
	# arm extends within its rest length, then the bike outruns the closed hand.
	var frame:=Transform3D(Basis(Vector3.UP,-2.66+.20*u),grove.to_global(bike))
	_opening_pose(frame,t,.65+.11*u-.21*miss,.07+.08*arc,-.11+.06*u,maxf(cry,.54*(1.-miss)),.77+.21*arc)
	var joint=actor.sk.to_global(actor._pose("upper_arm.L").origin)
	var extension:=Vector3(.24,.11,.19).lerp(Vector3(.321,.145,.31),smoothstep(.0,.65,u))
	var offset:Vector3=palm+extension-joint
	if age<0.:
		launch_point=actor.global_position+offset+Vector3.FORWARD*3.*minf(-age,1./Engine.physics_ticks_per_second)
	else:
		# Carry her remaining forward momentum in world space, independent of
		# the accelerating motorcycle. Cap the descent above the verge.
		var drift=Vector3(.05*miss,-.045*miss,-3.*age/(1.+age*.12))
		offset=launch_point+drift-actor.global_position
	actor.global_position+=offset
	actor.face+=offset
	if t-launch_time<1./Engine.physics_ticks_per_second:actor.reset_physics_interpolation()
	var goal=actor._pose("upper_arm.L").origin-actor.sk.global_basis.inverse()*extension
	goal+=Vector3(.08,-.12,-.10)*miss
	var point=goal.direction_to(actor.sk.to_local(sleeve+Vector3.UP*.058))
	_arm(".L",goal,Vector3(.61,-.53,-.59),.12+.25*smoothstep(-.30,.56,age)+.35*miss,point)
	_arm(".R",Vector3(-.47,.96+.07*arc,.57-.49*u),Vector3(-1.,.04,-.6),.33+.23*miss,Vector3(-.21,-.6,.8))
	for s in [-1.,1.]:
		var side=".L" if s>0 else ".R"
		var heel=Vector3(.11*s,.19+.046*s+.065*arc,-.47+.07*s+.18*miss)
		actor._chain("thigh"+side,"shin"+side,"foot"+side,heel,Vector3(.43*s,.16,1.))
		actor._rotate("foot"+side,Basis(Vector3.RIGHT,.68-.35*miss))
	reaching_hand=actor.sk.to_global(actor._pose("hand.L").origin)

func _pose(frame:Transform3D,t,grip,air,bank,fall,cry,bike):
	actor.global_transform=frame
	if not actor.visible:
		actor.show()
		actor.reset_physics_interpolation()
	actor._drape("crawl")
	actor.hair.panel.material_override=actor.hair.guard
	var sk=actor.sk
	var ids=actor.ids
	var cycle=stride
	var pull=sin(cycle)
	var rear=cry*(.63+.051*sin(cycle*2.))
	var low=clampf(fall+air*.74-rear,0.,1.)
	var hip=.71-.39*low+.044*cos(cycle*2.)-.12*grip
	sk.set_bone_pose_position(ids.root,sk.get_bone_rest(ids.root).origin+Vector3.UP*(hip-.72))
	var pitch=.29+1.04*low+.21*grip-.35*rear
	actor._rotate("pelvis",Basis.from_euler(Vector3(pitch,.1*pull,.12*bank)))
	var k=0.
	for joint in ["spine_01","spine_02","spine_03","neck"]:
		k+=.32
		actor._rotate(joint,Basis.from_euler(Vector3(pitch+.095*sin(cycle-k)-.14*k,.15*sin(cycle+k),.12*bank-.13*cry)))
	var head=actor._pose("head").origin
	var ray=actor.to_local(grove.to_global(bike+Vector3.UP*1.53))-head
	var yaw=clampf(atan2(ray.x,ray.z),-1.17,1.17)
	var stare=Basis.from_euler(Vector3(-.06*cry+.2*grip-.04*fall,yaw,.15*sin(t*4.)-.23*cry))
	actor._rotate("head",stare)
	actor.tresses.set_shader_parameter("head_basis",stare)
	actor.tresses.set_shader_parameter("nape",head)
	actor.tresses.set_shader_parameter("prone",low)
	for panel in actor.drapes:
		actor.drapes[panel].set_shader_parameter("prone",low)
		actor.drapes[panel].set_shader_parameter("sway",pull)
	for side in [-1.,1.]:
		var s=".L" if side>0 else ".R"
		var wave=pull*side
		var lift=maxf(0.,cos(cycle)*side)
		var leg=Vector3(.17*side,.085+.21*lift,-.48*low+.26*wave)
		leg=leg.lerp(Vector3(side*.124,.25+.24*wave,.265),grip)
		leg=leg.lerp(Vector3(side*.19,.37+.15*wave,-.49),air)
		actor._chain("thigh"+s,"shin"+s,"foot"+s,leg,Vector3(.89*side,.09,.85))
		actor._rotate("foot"+s,Basis(Vector3.RIGHT,.32*lift-.75*grip+.64*air))
		var palm=Vector3(side*.29,.061+.17*maxf(0.,-side*cos(cycle)),.61-.29*wave)
		palm=palm.lerp(Vector3(.13*side,1.23-.27*wave,.31),grip)
		palm=palm.lerp(Vector3(.34*side,.49+.19*wave,1.02),air)
		palm=palm.lerp(Vector3(.32*side,.76-.22*wave,.32-.32*wave),cry)
		actor._chain("upper_arm"+s,"forearm"+s,"hand"+s,palm,Vector3(side,.28,-.72))
		actor._rotate("hand"+s,Basis(Vector3.RIGHT,-1.24*low+.8*grip))
		actor._fingers(s,.18+.35*grip)
		var curtain=ids["CurtainL" if side<0 else "CurtainR"]
		var sweep=(-.26 if side>0 else .043)+.036*pull
		sk.set_bone_pose_rotation(curtain,Quaternion(Vector3.BACK,sweep)*Quaternion(Vector3.RIGHT,.19*bank-.12*air))
	actor.face=sk.to_global(actor._pose("head")*Vector3(0,.068,.145))
	var whisper=smoothstep(3.02,3.21,t)*(1.-smoothstep(4.64,4.93,t))
	actor._expression(.16,.44*smoothstep(5.2,6.13,t)*(1.-smoothstep(6.88,7.12,t))+cry*(.93+.066*sin(t*41.))+whisper*(.23+.16*pull),.69+.31*cry,0.)
