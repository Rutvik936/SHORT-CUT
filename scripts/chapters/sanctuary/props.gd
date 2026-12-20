extends RefCounted
var pose
var phone: Node3D
var table:Transform3D
var glass:MeshInstance3D
var screen:SubViewport
var contact:Label
var status:Label
var lighter:Node3D
var tip:MeshInstance3D
var palm:Transform3D
var light:OmniLight3D
var tap_count=0
var pools={}

func piece(parent,dim,at,tint):
	var item=MeshInstance3D.new()
	item.mesh=BoxMesh.new()
	item.mesh.size=dim
	var m=StandardMaterial3D.new()
	m.albedo_color=tint
	m.roughness=.46
	item.mesh.material=m
	parent.add_child(item)
	item.position=at
	return item

func label(y,height,font):
	var l=Label.new()
	screen.add_child(l)
	l.position=Vector2(4,y)
	l.size=Vector2(412,height)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size",font)
	return l

func _init(p,seva):
	pose=p
	phone=Node3D.new()
	phone.name="Smartphone"
	seva.phone.add_child(phone)
	phone.position=Vector3(0,-.038,0)
	phone.rotation=Vector3(-PI/2.,.12,0.)
	table=phone.transform
	piece(phone,Vector3(.081,.164,.009),Vector3.ZERO,Color(.12,.12,.13))
	piece(phone,Vector3(.003,.024,.005),Vector3(.041,.032,0),Color.DIM_GRAY)
	glass=MeshInstance3D.new()
	glass.mesh=QuadMesh.new()
	glass.mesh.size=Vector2(.076,.151)
	glass.position.z=.0047
	phone.add_child(glass)
	screen=SubViewport.new()
	screen.size=Vector2i(420,836)
	screen.disable_3d=true
	screen.render_target_update_mode=SubViewport.UPDATE_DISABLED
	phone.add_child(screen)
	var bg=ColorRect.new()
	bg.color=Color(.033,.065,.085)
	bg.size=screen.size
	screen.add_child(bg)
	var top=label(16,42,22)
	top.text="  23:08                                      No Service  "
	contact=label(154,109,50)
	status=label(267,70,33)
	status.modulate=Color(.96,.8,.56)
	var keypad=label(459,302,35)
	keypad.text="1       2       3\n\n4       5       6\n\n7       8       9\n\n*       0       #"
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture=screen.get_texture()
	glass.mesh.material=m
	lighter=preload("res://assets/temple/pocket_lighter.scn").instantiate()
	seva.add_child(lighter)
	tip=MeshInstance3D.new()
	tip.mesh=seva.flames.values()[0].mesh
	tip.position=NOZZLE
	tip.scale=Vector3.ONE*.42
	tip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lighter.add_child(tip)
	light=warm(tip)
	light.position=Vector3.UP*.013
	light.omni_range=.48
	reset()

func warm(parent):
	var l=OmniLight3D.new()
	l.light_color=Color(1.,.53,.19)
	l.omni_range=.88
	l.shadow_enabled=false
	l.light_energy=0.
	parent.add_child(l)
	l.position.y=.06
	return l

func reset():
	phone.transform=table
	glass.mesh.material.albedo_color=Color.BLACK
	screen.render_target_update_mode=SubViewport.UPDATE_DISABLED
	stow()
	tap_count=0
	for l in pools.values(): l.queue_free()
	pools.clear()

func display(title,detail):
	if title==contact.text and status.text==detail and glass.mesh.material.albedo_color==Color.WHITE:return
	glass.mesh.material.albedo_color=Color.WHITE
	contact.text=title
	status.text=detail
	screen.render_target_update_mode=SubViewport.UPDATE_ONCE

# Positions relative to the 76 x 151 mm glass, in keypad row order.
const TAPS=[8,7,3,4,1,5,9,0,6,2]
func key_at(i):
	var key=TAPS[clampi(i,0,9)]
	var row=3 if key==0 else floori((key-1)/3.)
	var col=0 if key==0 else (key-1)%3-1
	return Vector3(.0152*col,-.013-.0187*row,.0105)

func dial(t,touch):
	var phase=clampf((t-4.)/.28,0.,10.)
	var idx=floori(phase)
	var f=phase-idx
	var point=key_at(idx-1).lerp(key_at(idx),smoothstep(.12,.87,f))
	point.z+=.019*sin(f*PI)+.018*(1.-smoothstep(3.98,4.28,t))+.02*smoothstep(6.8,7.18,t)
	var basis=Basis.looking_at(Vector3(.70,.34,-.62).normalized())
	var rig=pose.rig
	var first=pose.body._arms[0]+3
	var tip=Vector3(0,0,-.018)
	for j in range(2,-1,-1):
		tip=rig.get_bone_rest(first+j)*(Basis(Vector3.RIGHT,-.047)*tip)
	pose.hand(0,phone.global_transform*Transform3D(basis,point-basis*tip),touch,.28)
	for j in 3:
		var r=rig.get_bone_pose_rotation(first+j)
		rig.set_bone_pose_rotation(first+j,r.slerp(Quaternion(Vector3.RIGHT,-.047),touch))

func pickup(t,sound):
	var home=phone.get_parent().global_transform*table
	var take=smoothstep(.76,2.,t)*(1.-smoothstep(16.,17.75,t))
	var reach=smoothstep(0.,.79,t)*(1.-smoothstep(17.76,18.6,t))
	var focus=smoothstep(7.,9.,t)*(1.-smoothstep(12.24,14.,t))
	pose.reach(home.origin,reach*(1.-take),false)
	var cam=pose.cam
	var base=pose.start_cam
	var horiz=pose.player.global_basis
	var view=Transform3D(horiz*Basis(Vector3.RIGHT,-.21),base.origin)
	cam.global_transform=cam.global_transform.interpolate_with(view,take)
	cam.fov=lerpf(pose.normal_fov,34.,focus)
	var desired=home.interpolate_with(cam.global_transform*Transform3D(Basis(Vector3.UP,-.06),Vector3(.008,-.013,-.387)),take)
	var grip=Transform3D(Basis(Vector3.UP,-.25)*Basis(Vector3.RIGHT,1.06)*Basis(Vector3.BACK,-1.46),Vector3(.067,-.116,.013))
	var wrist=pose.hand(1,desired*grip,reach,.22+.10*take)
	phone.global_transform=home.interpolate_with(wrist*grip.affine_inverse(),smoothstep(.76,1.15,t)*(1.-smoothstep(17.35,17.75,t)))
	if t>=2.:
		var digits=clampi(int((t-4.)/.28),0,10)
		if digits>tap_count:
			tap_count=digits
			sound.call("tap",-23.)
		var touch=smoothstep(3.35,4.,t)*(1.-smoothstep(6.8,7.25,t))
		if touch>0.:
			dial(t,touch)
		if t>=9.:display("No Network","Unable to connect")
		elif t>=6.8:display("Mummy","Calling…")
		else:display("•".repeat(digits),"Dial number")
	if t>=17.9:glass.mesh.material.albedo_color=Color.BLACK

# Dimensions in metres. Wheel and lever pivots come from the downloaded mesh.
const NOZZLE=Vector3(-.008,.0386,0)
const GRIP=Transform3D(Basis(Vector3.BACK,-PI/2.),Vector3(.029,-.013,.081))

func stow():
	lighter.hide()
	lighter.get_node("Lever").rotation.z=0.
	lighter.get_node("Wheel").rotation.z=0.
	tip.hide()
	light.light_energy=0.

func handover(model,t,eye,prop=lighter):
	# Follow the wrist until both hands meet, then follow the player's grip.
	var offer=smoothstep(.0,1.25,t)*(1.-smoothstep(2.16,3.53,t))
	var accept=smoothstep(.77,1.96,t)
	var draw=smoothstep(2.07,3.24,t)
	var lower=smoothstep(2.93,3.87,t)
	var close=smoothstep(-.3,1.31,t)*(1.-lower)
	var reach=accept*(1.-lower)
	var rig=model.rig
	var shoulder=Quaternion.from_euler(Vector3(.37*offer,0.,-.71*offer))
	rig.set_bone_pose_rotation(6,shoulder)
	rig.set_bone_pose_rotation(7,Quaternion(Vector3.BACK,-.14-1.02*offer))
	var hand=rig.global_transform*rig.get_bone_global_pose(8)
	var held=hand*Vector3(0.,-.054,.004)
	var direction=Basis.looking_at(Vector3(model.actor.global_position.x-eye.origin.x,0.,model.actor.global_position.z-eye.origin.z))
	var gift=Transform3D(direction,held+Vector3.UP*.049+direction.z*.015)
	if t<=2.03:palm=gift
	var point=palm.origin if t>2.03 else gift.origin
	var target=Transform3D(direction,eye.origin+direction*Vector3(.18,-.22,-.405))
	var take=palm.interpolate_with(target,draw)
	var distance=eye.origin.distance_to(point)
	var shift=clampf(distance-.69,0.,.65)*(1.-draw)
	pose.reach(point,close,false)
	var look=eye.origin.direction_to(take.origin)
	var follow=Transform3D(Basis.looking_at(look),eye.origin+look*shift)
	pose.cam.global_transform=eye.interpolate_with(follow,close)
	pose.cam.fov=lerpf(pose.normal_fov,54.,close)
	var wrist=pose.hand(1,take*GRIP,reach,.21+.67*smoothstep(1.63,2.14,t))
	prop.global_transform=gift.interpolate_with(wrist*GRIP.affine_inverse(),smoothstep(1.91,2.1,t))
	prop.visible=t<3.83

func ignite(wick,t):
	var reach=smoothstep(0.,.5,t)*(1.-smoothstep(2.,2.5,t))
	var cross=smoothstep(.8,1.4,t)*(1.-smoothstep(1.75,2.24,t))
	var press=smoothstep(.5,.69,t)*(1.-smoothstep(1.7,1.92,t))
	pose.reach(wick.global_position,reach,true)
	var frame=pose.player.global_basis
	var tilt=frame*Basis(Vector3.BACK,.14+1.08*cross)*Basis(Vector3.UP,-.26)
	var close=wick.global_position+frame*Vector3(.006,.001,0.)
	var ready=pose.cam.global_position+pose.cam.global_basis*Vector3(.107,-.035,-.348)
	var point=ready.lerp(close,cross)-tilt*NOZZLE
	var hand=pose.hand(1,Transform3D(tilt,point)*GRIP,reach,.89)
	pose.body._fingers(pose.body._arms[1]+3,1.,.91,0.,press)
	lighter.global_transform=hand*GRIP.affine_inverse()
	lighter.visible=t>.015 and t<2.49
	lighter.get_node("Lever").rotation.z=-.23*press
	lighter.get_node("Wheel").rotation.z=-2.65*smoothstep(.5,.67,t)
	tip.visible=t>=.66 and t<1.84
	light.light_energy=.33 if tip.visible else 0.
	if t>=1.4:light_wick(wick,smoothstep(1.4,1.7,t))

func light_wick(wick,amount):
	if not pools.has(wick):
		pools[wick]=warm(wick)
	wick.show()
	wick.scale=Vector3.ONE*lerpf(.19,1.,amount)
	pools[wick].light_energy=amount*.61
