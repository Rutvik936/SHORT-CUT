extends Node3D
## One sanctuary-only timeline. Coordinates are local to the temple floor (+Z out).
const VOICE_PATH="res://assets/temple/voices/m%02d.res"
const TEXT=[
	"Rutvik... beta...", "Maa?...",
	"Rutvik beta... chal, ghar chalte hain.",
	"Haan maa, par pehle aap andar toh aao. Thodi der baithte hain.",
	"Nahi beta... tu bahar aa ja. Humein ghar jaana hai na?",
	"Arey, do minute andar aa jao na.",
	"Beta, meri baat maan... mere paas aa ja.",
	"Pata hai teri sabse badi galti kya thi?",
	"Sach mein meri maa hoti na, toh itne pyaar se nahi bulati. Pehle do gaali deti, phir daant ke ghar le jaati!",
	"Seriously? Tujhe laga main tere jaal mein phas jaunga?",
	"Chhee! Muh se baas aa rahi hai teri... chal, ja idhar se!",
	"Pagal aurat..."
]
const START=[0.,1.96,0.,4.,9.,14.,18.,26.,30.,38.,49.5,60.42]
const CLOSE_IN=47.2
const CLOSE_OUT=CLOSE_IN+.6
var d
var mother
var witch
var blink
var camera=Camera3D.new()
var speech=AudioStreamPlayer3D.new()
var laughter=AudioStreamPlayer3D.new()
var sounds=[]
var next=0
var until=-1.
var speaking=-1
var ambience
var normal_db
var gate
var origin
var rush_origin
var stop
var home
var look_time=0.
var last=-1.
var close=false
var face
var veil
var initial_view
var started=false

func setup(director):
	d=director
	name="CourtyardVisitor"
	ambience=d.safe.jungle.ambience
	normal_db=ambience.volume_db
	gate=d.sanctuary.bounds.position.z+d.sanctuary.bounds.shape.size.z*.5
	# Keep her feet on the approach, past the threshold but level with Rutvik.
	origin=on_ground(Vector3(0.,0.,gate+.82))
	# The teleport hides the switch to Bhakshi's original flight path.
	rush_origin=on_ground(Vector3(.08,0.,gate+10.4))
	mother=preload("res://assets/temple/mother.scn").instantiate()
	mother.hide()
	add_child(mother)
	mother.position=origin
	mother.rotation.y=PI
	for part in mother.get_children():
		part.skeleton=NodePath("..")
		part.extra_cull_margin=.7
		if not veil:veil=part.mesh.surface_get_material(0).duplicate()
		part.material_override=veil
	veil.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	witch=preload("res://scripts/chapters/bhakshi_performance.gd").new()
	var rig=preload("res://assets/characters/bhakshi_return.scn").instantiate()
	rig.name="Rig"
	witch.add_child(rig)
	witch.hide()
	add_child(witch)
	blink=preload("res://scripts/chapters/bhakshi_teleport.gd").new()
	add_child(blink)
	blink.setup(witch)
	add_child(camera)
	camera.attributes=CameraAttributesPractical.new()
	camera.near=.032
	camera.far=d.player.camera.far
	for channel in [speech,laughter]:
		add_child(channel)
		channel.unit_size=12.
		channel.max_db=0.
		channel.position=origin+Vector3.UP*1.46
	speech.bus=d.voice.bus
	laughter.bus=d.fx.bus
	laughter.stream=preload("res://assets/forest5/laugh.res")
	for i in TEXT.size():sounds.append(load(VOICE_PATH%i))

func on_ground(point:Vector3)->Vector3:
	var ray=PhysicsRayQueryParameters3D.create(to_global(point+Vector3.UP*4.),to_global(point-Vector3.UP*9.),1,[d.player.get_rid()])
	var hit=get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():point.y=to_local(hit.position).y
	return point

func lines(t,limit):
	if speaking!=-1 and t>=until:
		d.caption.clear()
		speaking=-1
	if next>=limit or t<START[next]:return
	speaking=next
	next+=1
	var her=speaking in [0,2,4,6]
	var player=speech if her else d.voice
	player.stream=sounds[speaking]
	if her:speech.volume_db=-2. if speaking!=0 else -4.
	player.play()
	until=t+player.stream.get_length()
	d.caption.show_line(("Mother: " if her else "Rutvik: ")+TEXT[speaking])
	d.caption.get_node("Timer").stop()

func reveal(u):
	ambience.volume_db=lerpf(normal_db,normal_db-18.,u)
	mother.visible=u>0.
	veil.albedo_color.a=u
	if u>=1. and veil.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
		for part in mother.get_children():part.material_override=null
		veil.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED

func resume_search():
	reveal(1.)
	next=2

# Isolated insert from the existing face surface. Never animate the player rig.
const SMILE_IN=1.12
const SMILE_OUT=1.88
var lips:MeshInstance3D

func prepare_lips():
	var source=d.pose.rig.get_node("HeadAndNeck").mesh
	var mesh=ArrayMesh.new()
	mesh.add_blend_shape("LipCorners")
	mesh.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	# The lip and surrounding skin triangles span two UV surfaces.
	for surface in [0,1]:
		var arrays=source.surface_get_arrays(surface)
		arrays[Mesh.ARRAY_BONES]=null
		arrays[Mesh.ARRAY_WEIGHTS]=null
		var smile=[]
		smile.resize(Mesh.ARRAY_MAX)
		var vertices=arrays[Mesh.ARRAY_VERTEX].duplicate()
		for i in vertices.size():
			var v=vertices[i]
			var corner=smoothstep(.003,.019,absf(v.x))*(1.-smoothstep(.024,.037,absf(v.x)))
			var influence=corner*(1.-smoothstep(-.104,-.08,v.z))*(1.-smoothstep(.006,.021,absf(v.y-1.55)))
			vertices[i]+=Vector3(.001*signf(v.x),.0047,0.)*influence
		smile[Mesh.ARRAY_VERTEX]=vertices
		smile[Mesh.ARRAY_NORMAL]=arrays[Mesh.ARRAY_NORMAL]
		smile[Mesh.ARRAY_TANGENT]=arrays[Mesh.ARRAY_TANGENT]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[smile])
		var mat=source.surface_get_material(surface).duplicate()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color=Color(.77,.71,.68)
		mesh.surface_set_material(surface,mat)
	lips=MeshInstance3D.new()
	lips.mesh=mesh
	lips.layers=1<<19
	lips.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lips.hide()
	camera.add_child(lips)
	lips.rotation.y=PI
	lips.position=Vector3(0,-1.553,-.325)

# Start looking out through the corridor at standing eye height. The last
# diya may be in a different room, so never relocate the live player.
func opening(t):
	if t<SMILE_IN:
		camera.cull_mask=d.player.camera.cull_mask
		for layer in [17,18,19]:camera.set_cull_mask_value(layer,false)
		camera.attributes.exposure_multiplier=1.82
		shot(Vector3(0.,1.60,gate-1.55),origin+Vector3.UP*.86,lerpf(62.,48.,smoothstep(0.,SMILE_IN,t)))
		if not camera.current:camera.make_current()
		return
	if t>=SMILE_IN and t<SMILE_OUT:
		if not lips:
			prepare_lips()
			camera.attributes.exposure_multiplier=1.
			camera.cull_mask=lips.layers
			camera.global_transform=d.player.camera.global_transform
			camera.fov=9.
			lips.show()
			camera.make_current()
		lips.set_blend_shape_value(0,smoothstep(SMILE_IN+.06,SMILE_OUT-.16,t))
	elif lips:
		end_insert()

func end_insert():
	if started:return
	if lips:
		lips.hide()
		lips.queue_free()
		lips=null
	if camera.current:d.player.camera.make_current()
	camera.cull_mask=d.player.camera.cull_mask


func investigate(t,dt):
	lines(t,2)
	opening(t)
	reveal(1.)
	_mother(t-4.)
	var p=to_local(d.player.global_position)
	var eye=d.player.camera
	var target=mother.global_position+Vector3.UP*1.43
	# Face the actual approach, including off-centre entries.
	mother.rotation.y=PI-smoothstep(SMILE_IN,SMILE_OUT,t)*atan2(p.x-origin.x,maxf(.82,origin.z-p.z))
	var facing=-eye.global_basis.z.dot(eye.global_position.direction_to(target))
	var in_gate=absf(p.x)<1.17 and p.z>=gate-1.95 and d.sanctuary.protects(d.player.global_position)
	if t<3.12 or not in_gate or facing<.949 or speaking!=-1:
		look_time=0.
		return false
	var line=PhysicsRayQueryParameters3D.create(eye.global_position,target,1,[d.player.get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(line).is_empty():
		look_time=0.
		return false
	look_time+=dt
	return look_time>=.18

func begin():
	started=true
	home=to_local(d.player.global_position)
	stop=Vector3(home.x*.58,.02,gate+1.04)
	initial_view=d.player.camera.global_transform
	camera.global_transform=initial_view
	camera.cull_mask=d.player.camera.cull_mask
	camera.set_cull_mask_value(19,false)
	camera.set_cull_mask_value(17,false)
	camera.make_current()
	until=-1.

func window(t,a,b,c,e):
	return smoothstep(a,b,t)*(1.-smoothstep(c,e,t))

func _mother(t):
	var freeze=minf(t,43.)
	var call=window(t,9.48,10.87,12.5,14.3)+window(t,18.61,20.27,21.55,23.88)
	var breathe=sin(freeze*2.16)*.012*(1.-smoothstep(41.,43.,t))
	var tilt=smoothstep(43.15,45.89,t)
	var talking=speaking in [0,2,4,6]
	var jaw=(.055+.046*sin(t*22.)+.019*sin(t*13.)) if talking else 0.
	mother.set_bone_pose_rotation(1,Quaternion(Vector3.RIGHT,.032+breathe+.042*call))
	mother.set_bone_pose_rotation(2,Quaternion.from_euler(Vector3(-.078+.3*jaw,-.014+.023*sin(freeze*.82),.043+.032*sin(freeze*1.35)-.52*tilt)))
	mother.set_bone_pose_rotation(3,Quaternion(Vector3.RIGHT,jaw))
	mother.set_bone_pose_position(4,mother.get_bone_rest(4).origin+Vector3.UP*.0024*(1.-smoothstep(26.,29.8,t)))
	for side in [-1.,1.]:
		var b=5 if side<0 else 8
		var ask=call if side<0 else 0.
		var arm=Vector3(.096*side,-.229,.037+breathe)
		var forearm=Vector3(-.01*side,-.175,.066)
		arm=arm.lerp(Vector3(.124*side,-.197,.124),ask)
		forearm=forearm.slerp(Vector3(-.123*side,.093,.087),ask)
		var upper=Quaternion(Vector3(.235*side,-.084,0).normalized(),arm.normalized())
		var lower=Quaternion(Vector3.RIGHT if side>0 else Vector3.LEFT,forearm.normalized())
		mother.set_bone_pose_rotation(b,upper)
		mother.set_bone_pose_rotation(b+1,upper.inverse()*lower)
		mother.set_bone_pose_rotation(b+2,Quaternion.from_euler(Vector3(.72*side,.22*side*ask,.03*side)))

func _rutvik(t):
	var recoil=window(t,47.8,48.31,48.41,49.68)
	var step=smoothstep(47.82,48.62,t)
	var cover=window(t,48.49,49.53,51.72,52.53)
	var insist=window(t,14.,14.86,16.,17.64)
	var doubt=window(t,23.,25.9,41.6,43.2)
	var talk=speaking in [3,5,7,8,9,10]
	var p=d.pose
	var pos=home-Vector3.BACK*.56*step
	d.player.global_position=to_global(pos)
	var dir=pos.direction_to(origin)
	d.player.rotation.y=atan2(-dir.x,-dir.z)
	var hip=Vector3(0,.929-.075*recoil,0)
	var lean=.012*sin(2.7*t)+.21*recoil-.08*doubt
	p._spine(hip,Basis.IDENTITY,Basis.from_euler(Vector3(lean,.33*insist,0)))
	var nod=.033*sin(t*8.) if talk else 0.
	p.rig.set_bone_pose_position(2,p.rig.get_bone_rest(2).origin-Vector3.UP*.042)
	p.rig.set_bone_pose_rotation(2,Quaternion.from_euler(Vector3(-.066-lean+nod+.064*doubt,-.24*insist,.086*doubt-.085*cover)))
	for i in 2:
		var sign_x=i*2.-1.
		var lift=sin(PI*smoothstep(47.82+i*.36,48.27+i*.36,t))
		var foot=Vector3(sign_x*.122,.086+.079*lift,.016*sign_x+.56*(smoothstep(47.82+i*.36,48.27+i*.36,t)-step))
		p.body._solve(p.body._legs[i],hip+Vector3.RIGHT*.092*sign_x,Transform3D(Basis.IDENTITY,foot),Vector3(sign_x*.19,.32,-1.),Vector3.RIGHT,Basis.IDENTITY,p.body.LEG)
		var rest=Transform3D(p.body.DOWN,Vector3(.266*sign_x,.819,-.093))
		var raised=Transform3D(Basis(Vector3.RIGHT,.58),Vector3(.27*sign_x,1.34,-.37))
		var palm=rest.interpolate_with(raised,recoil)
		if i==1:
			palm=palm.interpolate_with(Transform3D(Basis(Vector3.UP,1.18)*Basis(Vector3.RIGHT,.32),Vector3(.13,1.537,-.238)),cover)
		else:
			palm=palm.interpolate_with(Transform3D(Basis(Vector3.UP,1.92),Vector3(-.527,1.31,.133)),insist)
		p.arm(i,palm,.15+.12*cover)
	return pos

func _attack(t):
	var approach=smoothstep(46.,47.2,t)
	var rush=window(t,46.,46.64,47.81,48.82)
	var grin=smoothstep(54.16,55.96,t)
	var laugh=sin(18.*t)*smoothstep(56.,58.,t)
	var point=rush_origin.lerp(stop,approach)+Vector3.UP*(.49*sin(PI*approach)+.024*laugh)
	var anchor=Transform3D(Basis(Vector3.UP,PI),to_global(point))
	witch.clock=t
	witch.perform(anchor,"still",t,{})
	witch._rotate("spine_03",Basis(Vector3.RIGHT,.135+.49*rush+.05*laugh))
	witch._rotate("head",Basis.from_euler(Vector3(.022+.084*rush-.053*laugh,.05*sin(t*4.),-.126*grin+.02*laugh)))
	for side in [-1.,1.]:
		var suffix=".L" if side>0 else ".R"
		var hand=Vector3(.30*side,.83,.129).lerp(Vector3(.32*side,1.47,.59),rush)
		witch._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,hand,Vector3(side,-.39,-.4))
		witch._rotate("hand"+suffix,Basis(Vector3.RIGHT,-1.33*rush))
		witch._fingers(suffix,.24+.27*rush)
	witch._expression(.7*(1.-rush)*(1.-grin),.92*rush+.31*grin+.21*laugh,1.-.76*grin,0.)
	face=to_local(witch.sk.to_global(witch._pose("head")*Vector3(0,.082,.135)))

func _effects(t):
	if last<46. and t>=46.:
		mother.hide()
		d.sound("res://assets/audio/return/teleport.res",-12.)
		blink.begin_at(mother.global_position,camera.global_position)
	if t>=46. and t<46.52:blink.sample_at((t-46.)*3.)
	if last<46.52 and t>=46.52:blink.reset()
	if last<CLOSE_IN and t>=CLOSE_IN:d.sound("res://assets/audio/return/scream.res",-5.)
	if last<56. and t>=56.:
		laughter.position=stop+Vector3.UP*1.5
		laughter.pitch_scale=.91
		laughter.play()
	if t>=56.:
		laughter.pitch_scale=lerpf(.91,.72,smoothstep(56.,59.3,t))
		laughter.volume_db=-19.+16.*smoothstep(56.,59.1,t)-32.*smoothstep(61.05,61.87,t)
		if last<58.91 and t>=58.91:laughter.play()
	if last<59. and t>=59.:
		blink.begin_at(witch.global_position,camera.global_position)
		d.sound("res://assets/audio/return/teleport.res",-15.)
	if t>=59. and t<59.65:blink.sample_at((t-59.)*2.5)
	if t>=59.43:witch.hide()
	if last<59.65 and t>=59.65:blink.reset()

func shot(eye,subject,fov,roll=0.):
	camera.position=eye
	camera.look_at(to_global(subject))
	camera.rotate_object_local(Vector3.BACK,roll)
	camera.fov=fov

func frame(t):
	camera.attributes.exposure_multiplier=1.+.82*smoothstep(0.,3.,t)*(1.-smoothstep(59.,63.,t))
	var first=to_local(d.player.camera.global_position)
	var target=origin+Vector3.UP*1.40
	var side=-1. if home.x>0 else 1.
	close=t>=CLOSE_IN and t<CLOSE_OUT
	if t<46.:
		var tilt=smoothstep(42.99,46.,t)
		# Keep her in a frontal chest-up shot regardless of where Rutvik stops.
		var half_height=lerpf(.455,.25,tilt)
		var portrait=target+Vector3.UP*(-.10+.164*tilt)
		var framing=rad_to_deg(2.*atan2(half_height,first.distance_to(portrait)))
		var fov=lerpf(d.player.camera.fov,framing,smoothstep(0.,2.,t))
		shot(first,portrait,fov)
		camera.global_transform=initial_view.interpolate_with(camera.global_transform,smoothstep(0.,1.55,t))
	elif t<CLOSE_IN:
		shot(first,face,47.+15.*smoothstep(46.,47.2,t))
	elif close:
		var jerk=exp(-10.*(t-CLOSE_IN))
		var height=(.35+.07*jerk)*tan(deg_to_rad(20.5))
		var fov=rad_to_deg(2.*atan2(height,first.distance_to(face)))
		shot(first,face-Vector3.UP*.042*jerk,fov,side*(.061+.13*jerk))
	elif t<60.:
		var zoom=lerpf(72.,30.,smoothstep(47.8,49.5,t))
		shot(first,face,zoom+27.*smoothstep(58.,59.25,t))
	else:
		shot(first,stop+Vector3.UP*1.48,lerpf(49.,d.player.camera.fov,smoothstep(60.,63.,t)))

func play(t):
	lines(t,TEXT.size())
	_rutvik(t)
	if t<46.:_mother(t)
	elif t<59.43:_attack(t)
	ambience.volume_db=lerpf(normal_db-18.,-70.,smoothstep(42.95,44.,t))+smoothstep(60.,63.,t)*(normal_db+70.)
	frame(t)
	_effects(t)
	last=t

func finish():
	end_insert()
	ambience.volume_db=normal_db
	speech.stop()
	laughter.stop()
	blink.reset()
	hide()
	if started:
		d.pose.rig.reset_bone_pose(2)
		d.player.camera.rotation=Vector3(-.048,0,0)
		d.player.camera.make_current()
