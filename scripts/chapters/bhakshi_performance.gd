extends Node3D
## World contact targets, solved on the source Bhakshi skeleton. Local +Z faces the viewer.
@onready var sk: Skeleton3D = $Rig.find_children("*","Skeleton3D",true,false)[0]
var ids := {}
var rest := {}
var clock := 0.
var face: Vector3
var foot: Vector3
var hair=preload("res://scripts/chapters/bhakshi_hair.gd").new()

func _ready():
	for i in sk.get_bone_count():
		var key = String(sk.get_bone_name(i))
		ids[key] = i
		rest[key] = sk.get_bone_global_rest(i)
	# Godot glTF import may substitute underscores for stops in joint names.
		if "_" in key:
			ids[key.replace("_",".")] = i
			rest[key.replace("_",".")] = rest[key]
	for mesh in $Rig.find_children("*","MeshInstance3D",true,false):
		mesh.extra_cull_margin = 2.
		# Retain the original skin and embedded materials, including the strand atlas.
		if mesh.name.begins_with("V05 Scalp"):
			_groom(mesh,preload("res://assets/characters/bhakshi_crown.res"))
		elif mesh.name=="V05Mantle":
			_groom(mesh,preload("res://assets/characters/bhakshi_waves.res"))
			hair.attach(sk,mesh)

func _groom(instance:MeshInstance3D,geometry:ArrayMesh):
	var material=instance.get_active_material(0)
	geometry.surface_set_material(0,material)
	instance.mesh=geometry

func _pose(key):
	return sk.get_bone_global_pose(ids[key])

func _rotate(key,rot):
	var i = ids[key]
	var parent = sk.get_bone_parent(i)
	var base = sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(i,(base.inverse()*rot*rest[key].basis).orthonormalized().get_rotation_quaternion())

func _chain(a,b,c,target,pole):
	var start = _pose(a).origin
	var u = rest[b].origin-rest[a].origin
	var v = rest[c].origin-rest[b].origin
	var line = target-start
	var d = clampf(line.length(),absf(u.length()-v.length())+.001,u.length()+v.length()-.001)
	var dir = line.normalized()
	var along = (d*d+u.length_squared()-v.length_squared())/(2.*d)
	var bend = dir*along + pole.slide(dir).normalized()*sqrt(maxf(0.,u.length_squared()-along*along))
	_rotate(a,Basis(Quaternion(u.normalized(),bend.normalized())))
	_rotate(b,Basis(Quaternion(v.normalized(),(dir*d-bend).normalized())))

# Reuse each garment's dye. Only the loose panels need pose-specific draping.
var drapes := {}
var locks := []
var tresses: ShaderMaterial
var drape_mode := ""

func _drape(mode):
	if drape_mode==mode:return
	drape_mode=mode
	if drapes.is_empty():
		for panel in $Rig.find_children("Saree*","MeshInstance3D",true,false):
			var cloth=ShaderMaterial.new()
			cloth.shader=preload("res://scripts/chapters/bhakshi_drape.gdshader")
			var threads=panel.get_active_material(0)
			cloth.set_shader_parameter("fabric",threads.albedo_texture)
			cloth.set_shader_parameter("weave",threads.normal_texture)
			drapes[panel]=cloth
		tresses=ShaderMaterial.new()
		tresses.shader=preload("res://scripts/chapters/bhakshi_drape.gdshader")
		tresses.set_shader_parameter("locks",true)
		for m in $Rig.find_children("V05*","MeshInstance3D",true,false):
			if not "Scalp" in m.name:locks.append(m)
		tresses.set_shader_parameter("fabric",locks[0].get_active_material(0).albedo_texture)
	tresses.set_shader_parameter("perched",mode=="shoulder")
	for m in locks:m.material_override=tresses if mode!="" else null
	for panel in drapes:
		drapes[panel].set_shader_parameter("prone",0.)
		drapes[panel].set_shader_parameter("perched",mode=="shoulder")
		panel.material_override=drapes[panel] if mode!="" else null

# This version uses its own continuous skin atlas for the exposed calves.
func seated_skin_visible(active:bool):
	if not active:
		for suffix in [".L",".R"]:sk.reset_bone_pose(ids["toe"+suffix])
		_drape("")

var features={}
func _expression(relax:float,jaw:float,anger:float,blink:float):
	if features.is_empty():
		for m in $Rig.find_children("*","MeshInstance3D",true,false):
			if m.get_blend_shape_count():features[m.name]=m
	for part in ["Vermilion","Cavity","Dentition"]:
		features[part].set_blend_shape_value(0,relax)
		features[part].set_blend_shape_value(1,jaw)
	for key in ["OrbitalL","OrbitalR"]:
		features[key].set_blend_shape_value(0,blink)
		features[key].set_blend_shape_value(1,anger)
	var camera=get_viewport().get_camera_3d()
	if not camera:return
	var gaze=_pose("head").basis*rest.head.basis.inverse()
	var ray=gaze.inverse()*(sk.to_local(camera.global_position)-_pose("head").origin-Vector3(0,.102,.122))
	var aim=ray.normalized()
	for key in ["PupilL","PupilR","AmberL","AmberR"]:
		features[key].set_blend_shape_value(0,clampf(aim.x*3.4,-.83,.83))
		features[key].set_blend_shape_value(1,clampf(-aim.y*1.7,-.31,.31))

# Seated hip origin is the spine attachment. +Z points over Rutvik's chest.
func seated(t:float,sway:float,lean:float,rush:float):
	_drape("shoulder")
	var shiver=.026*sin(clock*24.) if t>9.7 else 0.
	var breath=.009*sin(4.1*t)
	sk.set_bone_pose_position(ids.root,sk.get_bone_rest(ids.root).origin-Vector3.UP*.72)
	_rotate("pelvis",Basis.IDENTITY)
	# Curl from the thorax, leaving the pelvis on the upper shoulders.
	var angles=[.21,.58,.93,1.17]
	var bowed=[.29,.88,1.27,1.95]
	var joints=["spine_01","spine_02","spine_03","neck"]
	for i in joints.size():
		var pitch=lerpf(.045+breath,angles[i],lean)
		pitch=lerpf(pitch,bowed[i],rush)
		_rotate(joints[i],Basis.from_euler(Vector3(pitch,.021*sway,.023*sway)))
	var nod=lerpf(.31+breath,2.03,lean)+.46*rush+shiver
	_rotate("head",Basis.from_euler(Vector3(nod,.031*sin(t*3.5),.034*sin(clock*3.5))))
	face=sk.to_global(_pose("head")*Vector3(0,.068,.145))
	var mouth=ids.Grin
	sk.set_bone_pose_position(mouth,sk.get_bone_rest(mouth).origin+Vector3(0,shiver*.095,0))
	sk.set_bone_pose_scale(mouth,Vector3(.99,1.14+absf(shiver)*25.,1.))
	for panel in drapes:drapes[panel].set_shader_parameter("sway",sway)
	tresses.set_shader_parameter("nape",_pose("head").origin)
	tresses.set_shader_parameter("sway",sway)
	for side in [-1.,1.]:
		var suffix=".L" if side>0. else ".R"
		var curtain=ids["CurtainL" if side<0. else "CurtainR"]
		var part=lerpf(-.12,-.055,lean) if side>0. else -.045
		sk.set_bone_pose_rotation(curtain,Quaternion(Vector3.BACK,part+.024*sway)*Quaternion(Vector3.RIGHT,-.034+.018*sin(clock*4.+side)))
		# Bent knee extends forward, the shin hangs freely down the chest.
		var flick=sin(6.*t+side)*.012
		var brace=smoothstep(7.,7.8,t)-smoothstep(8.29,9.04,t)
		var swing=.024*side*sway
		var reveal=smoothstep(3.94,4.98,t)-smoothstep(7.,7.8,t)
		var ankle=Vector3(side*(.208-.036*reveal-.033*brace),-.236+.071*brace,.351+.102*reveal+.105*brace+swing+flick)
		_chain("thigh"+suffix,"shin"+suffix,"foot"+suffix,ankle,Vector3((.54-.43*brace)*side,.19+.46*brace,1.))
		_rotate("foot"+suffix,Basis.from_euler(Vector3(.28+2.*swing+flick,side*(.073-.39*reveal),.04*side)))
		_rotate("toe"+suffix,Basis.from_euler(Vector3(.31+2.*swing+.05*sin(8.*t+side),side*(.073-.39*reveal),.04*side)))
		var hand=Vector3(side*.329,.071,.105).lerp(Vector3(side*.323,.047,.19),lean)
		_chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,hand,Vector3(side,-.23,-.63))
		_rotate("hand"+suffix,Basis(Vector3.RIGHT,-.32))
		_fingers(suffix,.21)
	_expression(.06,shiver*4.,.32,0.)
	show()

func perform(anchor:Transform3D,pose:String,t:float,track):
	show()
	global_transform = anchor
	_drape("")
	var reveal = 1.
	var laugh = pose=="challenge" and t>10. and t<11.5
	var twitch = sin(clock*24.)*.026 if laugh else .0
	var tilt = .13*sin(clock*2.) if pose=="challenge" else .035*sin(clock*3.5)
	var bend = .095
	var nod = -.04+twitch
	var yaw = .045*sin(clock*2.6)
	if pose=="shadow":
		yaw = -1.43*track.turn
		nod = .27
	var pivot = Vector3.ZERO
	_rotate("pelvis",Basis.IDENTITY)
	sk.set_bone_pose_position(ids.root,sk.get_bone_rest(ids.root).origin+pivot)
	for part in ["spine_01","spine_02","spine_03","neck"]:
		var a = bend if part!="neck" else lerpf(bend,nod,.51)
		_rotate(part,Basis.from_euler(Vector3(a,yaw*.26,tilt*.27)))
	_rotate("head",Basis.from_euler(Vector3(nod,yaw,tilt)))
	var opening = (-.39 if pose=="shadow" else .055) + .01*sin(clock*6.)
	for sign_x in [-1.,1.]:
		var lock = ids["CurtainL" if sign_x<0 else "CurtainR"]
		sk.set_bone_pose_rotation(lock,Quaternion(Vector3.BACK,sign_x*opening)*Quaternion(Vector3.RIGHT,-.034+.018*sin(clock*4.+sign_x)))
	var mouth = ids.Grin
	sk.set_bone_pose_position(mouth,sk.get_bone_rest(mouth).origin+Vector3(0,twitch*.095,0))
	sk.set_bone_pose_scale(mouth,Vector3(.91+.08*reveal,1.14+absf(twitch)*25.,1.))
	face = sk.to_global(_pose("head")*Vector3(0,.068,.145))
	for side in [-1.,1.]:
		var suffix = ".L" if side>0. else ".R"
		var ankle = Vector3(side*.138,.106,.026)
		_chain("thigh"+suffix,"shin"+suffix,"foot"+suffix,ankle,Vector3(.35*side,.32,1.))
		_rotate("foot"+suffix,Basis(Vector3.UP,.16*side))
		foot = sk.to_global(_pose("foot"+suffix).origin + Vector3(0,-.05,.11))
		var hand = Vector3(.295*side,.827+.014*sin(clock*3.+side),.124)
		var curl = .16
		if pose=="challenge" and side>0.:
			hand = hand.lerp(Vector3(.59,1.28,.31),track.gesture)
		_chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,hand,Vector3(side,-1.,-.56))
		var wrist = Basis.IDENTITY
		_rotate("hand"+suffix,wrist)
		_fingers(suffix,curl)
	var speaking=pose=="challenge" and (t<1.98 or (t>2. and t<5.98) or (t>6. and t<9.87) or (t>=11.5 and t<14.))
	var jaw=.47+.31*sin(t*21.) if laugh else (.16+.13*sin(t*24.)+.07*sin(t*13.) if speaking else .0)
	_expression(.9 if pose=="shadow" else .09,jaw,0.,1.-smoothstep(.0,.076,abs(t-6.17)))

func _fingers(suffix,curl):
	for finger in ["index","middle","ring","pinky"]:
		for joint in ["01","02","03"]:
			var name_key = finger+"."+joint+suffix
			var id = ids[name_key]
			var side=1. if suffix==".L" else -1.
			var bend_axis=rest[name_key].basis.inverse()*Vector3.BACK
			var spread_axis=rest[name_key].basis.inverse()*Vector3.RIGHT
			var fan=.055*(1.5-["index","middle","ring","pinky"].find(finger)) if joint=="01" else 0.
			var angle=curl*(.65 if joint=="01" else .87)
			sk.set_bone_pose_rotation(id,sk.get_bone_rest(id).basis.get_rotation_quaternion()*Quaternion(bend_axis.normalized(),-side*angle)*Quaternion(spread_axis.normalized(),fan))



# The prone rig travels along Rutvik's local -Z, then pivots as the knees
# clear his boots. All planted targets stay in his original, fixed frame.
func crawl(frame: Transform3D,t: float,track):
	show()
	_drape("crawl" if t<7.4 else "")
	var lift=smoothstep(1.57,2.53,t)
	var pivot=smoothstep(4.27,5.51,t)
	var low=1.-track.rise
	var pull=smoothstep(3.,3.36,t)-smoothstep(5.14,5.55,t)
	var arch=sin(10.7*t+.7)*pull
	var curl=sin(PI*pivot)
	var yaw=PI*(1.-pivot)
	var base=Transform3D(Basis(Vector3.UP,yaw),Vector3(-.33*curl+.027*arch,0,track.advance))
	global_transform=frame*base
	var hip=.72-low*(.52-.03*arch-.065*pivot)
	sk.set_bone_pose_position(ids.root,sk.get_bone_rest(ids.root).origin+Vector3.UP*(hip-.72))
	var fold=1.-smoothstep(5.96,7.36,t)
	var pitch=.095+fold*(1.436+.09*arch-.078*pivot)
	_rotate("pelvis",Basis(Vector3.RIGHT,1.47*low))
	var bend=.0
	for joint in ["spine_01","spine_02","spine_03","neck"]:
		bend+=.46
		var sway=sin(10.7*t-bend)*pull
		_rotate(joint,Basis.from_euler(Vector3(pitch+.082*sway,.095*sway,.052*arch)))
	# Uncoil the neck last. In the prone pose the face turns upwards
	# independently of the shoulder pivot, keeping one eye on the viewer.
	var head=_pose("head").origin
	tresses.set_shader_parameter("nape",head)
	tresses.set_shader_parameter("prone",fold)
	for panel in drapes:drapes[panel].set_shader_parameter("prone",fold)
	var local_eye=to_local(track.cam.global_position)-head
	var up=-atan2(local_eye.y,maxf(.12,Vector2(local_eye.x,local_eye.z).length()))
	var angle=lerpf(.76,up,lift)
	var cant=-.19*lift+.055*arch+.04*sin(t*4.)
	var stare=Basis(Vector3.UP,atan2(local_eye.x,local_eye.z))*Basis(Vector3.RIGHT,angle)
	var prone=base.basis.inverse()*Basis(Vector3.RIGHT,angle)
	var facing=prone.slerp(stare,smoothstep(2.67,3.81,t))*Basis(Vector3.BACK,cant)
	var relax=smoothstep(7.45,8.5,t)
	var idle=Basis.from_euler(Vector3(-.04,.045*sin(clock*2.6),.13*sin(clock*2.)))
	_rotate("head",facing.slerp(idle,relax))
	tresses.set_shader_parameter("head_basis",_pose("head").basis*rest.head.basis.inverse())
	face=sk.to_global(_pose("head")*Vector3(0,.068,.145))
	var snarl=smoothstep(7.45,7.58,t)-smoothstep(7.94,8.32,t)
	for side in [-1.,1.]:
		var lock=ids["CurtainL" if side<0 else "CurtainR"]
		var part=lerpf(.09,-.042,lift) if side<0. else .044
		var gap=lerpf(part,side*.055,relax)
		sk.set_bone_pose_rotation(lock,Quaternion(Vector3.BACK,gap)*Quaternion(Vector3.RIGHT,-.033+.025*sin(t*5.+side)))
		_crawl_leg(side,t,low,pivot)
		_crawl_arm(side,t,base,track)
	sk.set_bone_pose_position(ids.Grin,sk.get_bone_rest(ids.Grin).origin-Vector3.UP*(.004*snarl))
	sk.set_bone_pose_scale(ids.Grin,Vector3(.9+.23*lift-.26*snarl-.14*relax,1.14+1.25*snarl,1.))

	_expression(.7*(1.-lift)+.18*snarl,.84*snarl,.25+.75*snarl,0.)

func _crawl_leg(side,t,low,pivot):
	var s=".L" if side>0. else ".R"
	var stride=(smoothstep(3.,3.32,t)-smoothstep(4.58,5.16,t))*(.5+.5*sin(9.*t+side*1.57))
	var trail=Vector3(side*(.116+.029*stride),.089,-.58+.167*stride)
	var crouch=Vector3(.19*side,.105,-.087)
	var goal=Vector3(.138*side,.106,.026).lerp(trail.lerp(crouch,pivot),low)
	var pole=Vector3(.86*side,-.25,.35).lerp(Vector3(.35*side,.32,1.),pivot)
	_chain("thigh"+s,"shin"+s,"foot"+s,goal,pole)
	_rotate("foot"+s,Basis(Vector3.UP,.16*side)*Basis(Vector3.RIGHT,1.32*(1.-pivot)))

func _crawl_arm(side,t,base,track):
	var s=".L" if side>0. else ".R"
	var release=smoothstep(3.,3.33,t)
	var raise=smoothstep(5.85,6.87,t)
	var far=side>0.
	var ankle=track.foot_goal(-side,Transform3D(Basis.IDENTITY,Vector3(-side*.112,.086,.094)))
	var grip=ankle.origin+Vector3(.087*side,.104,.073)
	# Alternating fixed contacts, with a low lifted wrist between plants.
	var first=smoothstep(3.37 if far else 3.1,3.85 if far else 3.38,t)
	var second=smoothstep(4.11 if far else 3.83,4.52 if far else 4.21,t)
	var plant=Vector3(-side*.196,.05,-.324-(.17 if far else 0.))
	plant.z-=.242*first+.405*second
	plant.x-=side*.128*second
	plant.y+=.067*(sin(PI*first)+sin(PI*second))
	var floor_goal=grip.lerp(plant,release)
	var hand=base.affine_inverse()*floor_goal
	var turn=smoothstep(4.29 if far else 4.49,5.34 if far else 5.51,t)
	hand=hand.lerp(Vector3(.27*side,.05,.564),turn)
	hand.y+=.091*sin(PI*turn)
	var idle=Vector3(.295*side,.827+.014*sin(clock*3.+side),.124)
	hand=hand.lerp(idle,raise)
	var slap=track.slap if side<0. else 0.
	if slap>0.:
		hand=idle.lerp(Vector3(-.57,1.37,.17),minf(1.,slap/.24))
		hand=hand.lerp(Vector3(-.116,1.523,.49),clampf((slap-.24)/.76,0.,1.))
		if t>7.8:
			hand=Vector3(-.116,1.523,.49).lerp(Vector3(.21,1.422,.367),smoothstep(7.8,7.96,t)).lerp(idle,smoothstep(7.96,8.5,t))
	var elbow=Vector3(side*(.45+1.84*smoothstep(3.46,3.79,t)),.19,-1.).lerp(Vector3(side,-1.,-.56),raise)
	_chain("upper_arm"+s,"forearm"+s,"hand"+s,hand,elbow)
	var wrist=Basis(Vector3.UP,side*lerpf(.29,.17,release))*Basis(Vector3.RIGHT,-PI*.5)*Basis(Vector3.UP,side*lerpf(3.06,1.51,release))
	wrist=Basis(Vector3.RIGHT,.35*release)*wrist
	wrist=wrist.slerp(Basis.IDENTITY,raise)
	if side<0.:
		wrist=wrist.slerp(Basis(Vector3.RIGHT,-2.57),smoothstep(7.5,7.79,t)-smoothstep(7.95,8.48,t))
	_rotate("hand"+s,wrist)
	_fingers(s,lerpf(.63,.012,release)+.11*raise)
