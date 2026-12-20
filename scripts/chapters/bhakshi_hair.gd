extends Skeleton3D
## A small independent skin for the long locks. The actor's original skeleton
## and animated curtain bones stay intact. Coordinates are in rig rest space.
const PIVOTS = [
	Vector3(-.094,1.465,.115), Vector3(.094,1.465,.115),
	Vector3(-.09,1.465,-.056), Vector3(0.,1.465,-.064), Vector3(.09,1.465,-.056)
]
const SEGMENTS = 3
var source: Skeleton3D
var head: int
var spine: int
var panel: MeshInstance3D
var guard:=ShaderMaterial.new()
var tilt := PackedVector2Array()
var rate := PackedVector2Array()
var previous: Transform3D
var speed := Vector3.ZERO
var elapsed := 0.
var reset_pending := true

func attach(rig:Skeleton3D, mesh:MeshInstance3D):
	source=rig
	head=source.find_bone("head")
	spine=source.find_bone("spine_03")
	panel=mesh
	guard.shader=preload("res://scripts/chapters/intro_mantle.gdshader")
	guard.set_shader_parameter("fabric",panel.get_active_material(0).albedo_texture)
	name="HairSprings"
	rig.add_child(self)
	process_physics_priority=90
	var bindings:=Skin.new()
	_joint(bindings,"Anchor",-1,source.get_bone_global_rest(head).origin)
	for group in PIVOTS.size():
		var parent:=0
		var p:Vector3=PIVOTS[group]
		for segment in SEGMENTS:
			parent=_joint(bindings,"Lock_%d_%d"%[group,segment],parent,p)
			p+=Vector3(0.,-.155,.035 if group<2 else -.042)
	tilt.resize(get_bone_count())
	rate.resize(get_bone_count())
	mesh.skeleton=mesh.get_path_to(self)
	mesh.skin=bindings
	visibility_changed.connect(_invalidate)
	_anchor(source.get_bone_global_pose(head))

func _joint(bindings:Skin,label:String,parent:int,p:Vector3)->int:
	var i=add_bone(label)
	var local=p
	if parent>=0:
		set_bone_parent(i,parent)
		local-=get_bone_global_rest(parent).origin
	set_bone_rest(i,Transform3D(Basis.IDENTITY,local))
	reset_bone_pose(i)
	bindings.add_bind(i,Transform3D(Basis.IDENTITY,-p))
	return i

func _invalidate():
	reset_pending=true

func _anchor(pose:Transform3D):
	set_bone_pose_position(0,pose.origin)
	set_bone_pose_rotation(0,pose.basis.orthonormalized().get_rotation_quaternion())

func _physics_process(delta:float):
	if not is_visible_in_tree() or delta<=0.:return
	# Run after body animation/IK, using scaled time during QTEs.
	var pose:=source.get_bone_global_pose(head)
	_anchor(pose)
	var now:=source.global_transform*pose
	var step:=now.origin-previous.origin
	var reset:=reset_pending or delta>.08 or step.length()>maxf(.72,32.*delta) or now.basis.z.dot(previous.basis.z)<.35
	var dt:=minf(.033,delta)
	var turn:=0.
	var acceleration:=Vector3.ZERO
	if reset:
		dt=0. # Hold rest for the blink frame before sampling the new velocity.
		speed=Vector3.ZERO
		rate.fill(Vector2.ZERO)
		tilt.fill(Vector2.ZERO)
		reset_pending=false
	else:
		var change:=(step/delta-speed).limit_length(22.)
		var blend:=1.-exp(-16.*dt)
		speed+=change*blend
		acceleration=change*(blend/dt)
		turn=clampf(previous.basis.z.dot(now.basis.x)/delta,-7.,7.)
	previous=now
	elapsed+=dt
	var breeze:=Vector3(sin(1.61*elapsed)+.48*sin(3.27*elapsed),0.,.69*cos(2.13*elapsed+.4))
	var gravity:=Vector3.DOWN*9.81
	var force:=now.basis.inverse()*(gravity+.36*breeze-.64*speed-.088*acceleration)
	var chest:=source.get_bone_global_pose(spine)
	if panel.material_override==guard:
		guard.set_shader_parameter("torso",chest.basis)
		guard.set_shader_parameter("collar",chest.origin)
	var lean:=pose.basis.inverse()*chest.basis
	var follow:=clampf(atan2(lean.y.z,lean.y.y),-.35,1.1)
	var drive:=Vector2(-force.z,force.x)/maxf(8.,-force.y)
	drive=drive.limit_length(.86)
	for group in PIVOTS.size():
		var front:=group<2
		var offset:=sin(elapsed*2.39+group*2.2)*.016
		var pitch:=drive.x+offset
		# Rear locks bank away from the spine. Front locks can swing forward
		# on braking but cannot fold back into the collar.
		if front:pitch=clampf(pitch,-.48,.045)
		else:pitch=clampf(pitch+follow,.0,.98)
		var lateral:=clampf(drive.y+.029*turn+offset,-.39,.39)
		var parent_tilt:=Vector2.ZERO
		for j in SEGMENTS:
			var i:=1+group*SEGMENTS+j
			var target:=Vector2(pitch,lateral)*(.48+.26*j)
			if j>0:target=target.lerp(parent_tilt,.32)
			var omega:=16.-3.*j+.43*group
			rate[i]+=((target-tilt[i])*omega*omega-rate[i]*1.47*omega)*dt
			tilt[i]+=rate[i]*dt
			var local:=tilt[i]-parent_tilt
			set_bone_pose_rotation(i,Quaternion.from_euler(Vector3(local.x,0.,local.y)))
			parent_tilt=tilt[i]
	if reset:reset_physics_interpolation()

