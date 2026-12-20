extends RefCounted
## Reuse Rutvik's bind lengths, limb solver and finger rotations.
var player
var body
var rig
var cam
var sanctuary
var normal_far
var normal_fov
var normal_near
var torso_visible=true
var look=Vector2.ZERO
var stand:Vector3
var start_cam:Transform3D
var start_hip:Vector3
var old_basis:Quaternion

func _init(owner_node):
	sanctuary=owner_node
	player=sanctuary.escape.player
	body=player.get_node("Rutvik")
	rig=body.rig
	cam=player.camera
	normal_far=cam.far
	normal_fov=cam.fov
	normal_near=cam.near
	stand=sanctuary.get_node("../TempleSleep/WakePoint").position

func lock():
	player.velocity=Vector3.ZERO
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	player.interaction.set_physics_process(false)
	player.interaction.prompt.text=""
	body.set_process(false)
	body.show()
	torso_visible=cam.get_cull_mask_value(17)
	cam.near=.025
	start_cam=cam.global_transform
	start_hip=rig.get_bone_pose_position(0)
	old_basis=rig.get_bone_pose_rotation(1)
	
func unlock():
	cam.set_cull_mask_value(17,torso_visible)
	cam.near=normal_near
	cam.far=normal_far
	cam.fov=normal_fov
	body.set_process(true)
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)
	player.interaction.set_physics_process(true)

func _spine(hip,tilt,torso):
	rig.set_bone_pose_position(0,hip)
	rig.set_bone_pose_rotation(0,tilt.get_rotation_quaternion())
	rig.set_bone_pose_rotation(1,torso.get_rotation_quaternion())
	rig.set_bone_pose_rotation(2,Quaternion.IDENTITY)
	body._spine=Transform3D(tilt*torso,hip+tilt.y*.14)

func arm(i,goal,curl):
	var side=i*2.-1.
	var bone=body._arms[i]
	var rest=rig.get_bone_rest(bone).origin
	var shoulder=body._spine*rest
	var reach=goal.origin-shoulder
	var shift=reach.normalized()*clampf(reach.length()-.548,0.,.075)
	rig.set_bone_pose_position(bone,rest+body._spine.basis.transposed()*shift)
	body._solve(bone,shoulder+shift,goal,Vector3(.62*side,-1.,.48),Vector3.RIGHT,body._spine.basis,body.ARM)
	body._fingers(bone+3,side,curl,0.,0.)

func bed(sit:float,rise:float,eye:float,phase:float):
	cam.far=minf(normal_far,19.)
	var feet=smoothstep(.42,1.24,rise)
	var up=smoothstep(1.12,2.,rise)
	var step=smoothstep(.48,1.93,rise)
	var roll=smoothstep(.15,.96,sit)
	var breathing=.006*sin(phase*2.25)
	player.position=sanctuary.position+Vector3(7.02,.615,-2.48).lerp(Vector3(7.02,.615,-2.19),roll).lerp(stand,step)
	player.rotation=Vector3(0,PI*.5+PI*.5*roll,0)
	var hip=Vector3(0,lerpf(.405,.371,sit)+.557*up,0)
	var tilt=Basis(Vector3.RIGHT,(1.-sit)*PI*.5)
	var lean=breathing-.075*sit*(1.-up)-.36*sin(PI*step)
	_spine(hip,tilt,Basis(Vector3.RIGHT,lean))
	for i in 2:
		var side=i*2.-1.
		var foot=Vector3(.114*side,.382,-.815).lerp(Vector3(.139*side,.105,-.68),roll)
		foot=foot.lerp(Vector3(.112*side,.085,-.51+step*.598),feet)
		var boot=Basis(Vector3.RIGHT,1.37*(1.-roll))
		body._solve(body._legs[i],hip+Vector3.RIGHT*.092*side,Transform3D(boot,foot),Vector3(side*.18,1.,-.65),Vector3.RIGHT,tilt,body.LEG)
		var press=sin(sit*PI)+smoothstep(.02,.45,rise)*(1.-smoothstep(.65,1.5,rise))
		var palm=Vector3(.24*side,.47,-.13).lerp(Vector3(.152*side,.49,-.325),sit)
		palm=palm.lerp(Vector3(.27*side,.304,.045),press).lerp(Vector3(.26*side,.805,-.065),up)
		arm(i,Transform3D(Basis(Vector3.RIGHT,-up*1.43),palm),.19*(1.-press))
	var view=body._spine*Vector3(0,.533,-.125)
	cam.position=view.lerp(Vector3(0,1.60,0),up)
	var focus=sanctuary.to_global(Vector3(6.27,2.115,-1.46))
	var dir=cam.global_position.direction_to(focus)
	dir=Vector3(-.49,.83,.28).normalized().slerp(dir,eye)
	dir=dir.slerp(Vector3(-.625,.03,.78).normalized(),smoothstep(0.,1.,rise))
	cam.global_basis=Basis.looking_at(dir,Vector3.UP)*Basis.from_euler(Vector3(look.y,look.x,.105*(1.-sit))*(1.-up))
	cam.fov=lerpf(59.,normal_fov,up)
	if up>=1.:
		player.rotation.y=cam.global_rotation.y
		cam.rotation=Vector3(cam.global_rotation.x,0,0)

func reach(target:Vector3,weight:float,low:bool):
	cam.set_cull_mask_value(17,false)
	var base=player.to_local(target)
	var side=clampf(base.x,-.18,.18)
	var depth=clampf(-base.z-.43,.09,1.05)
	var level=clampf(base.y+.58,.65,1.18)
	var eye=Vector3(side,level,-depth)
	var hip=Vector3(side,.37 if low else .67,-depth*.52)
	# Stand upright and lean in for the higher courtyard wicks.
	var high=smoothstep(.48,1.55,base.y) if low else 0.
	eye.y=lerpf(eye.y,base.y+.115,high)
	hip.y=lerpf(hip.y,.967,high)
	hip.z-=depth*.21*high
	var h=start_hip.lerp(hip,weight)
	var bend=Basis(old_basis).slerp(Basis(Vector3.RIGHT,lerpf(-.99,-.31,high) if low else -.76),weight)
	_spine(h,Basis.IDENTITY,bend)
	for i in 2:
		var sign=i*2.-1.
		var ankle=Vector3(.115*sign,.086,.08)
		body._solve(body._legs[i],h+Vector3.RIGHT*.092*sign,Transform3D(Basis.IDENTITY,ankle),Vector3(.44*sign,.48,-1),Vector3.RIGHT,Basis.IDENTITY,body.LEG)
		arm(i,Transform3D(body.DOWN,body._spine*Vector3(.27*sign,-.20,-.12)),.18)
	var close=Transform3D(Basis.looking_at(eye.direction_to(base)),eye)
	cam.transform=(player.global_transform.affine_inverse()*start_cam).interpolate_with(close,weight)

func hand(i:int,goal:Transform3D,amount:float,curl:float):
	var local=player.global_transform.affine_inverse()*goal
	var rest=Transform3D(body.DOWN,body._spine*Vector3(.27*(i*2.-1.),-.20,-.12))
	arm(i,rest.interpolate_with(local,amount),curl)
	return player.global_transform*rig.get_bone_global_pose(body._arms[i]+2)

func restore_camera():
	cam.global_transform=start_cam
	unlock()
