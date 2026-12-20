extends Node3D
## One metre-scale skin. Only the player's eye camera filters the head and
## (while the original punch viewmodel owns the frame) the two arm surfaces.
enum State { IDLE, WALK, RUN, MOUNT, RIDE, ROCK, DISMOUNT, PUNCH }
const DOWN := Basis(Vector3.RIGHT, -PI / 2.0)
const ARM := Vector2(0.30, 0.256)
const LEG := Vector2(0.431, 0.418)
const BODY_SURFACE := preload("res://scripts/vehicles/rider_surface.gdshader")

@onready var rig: Skeleton3D = $Skeleton3D
@onready var player = get_parent()
@onready var camera: Camera3D = $"../Camera3D"
@onready var punch: Node3D = $"../Camera3D/Hands"
@onready var interact = $"../Interaction"
@onready var hold = $Hold
var state := State.IDLE
var blend := 0.0
var gait := 0.0
var phase := 0.0
var breath := 0.0
var feet_up := 0.0
var _rider
var look_back := 0.0
var panic_lean := 0.0
var _on_bike := false
var _materials: Array[ShaderMaterial] = []
var _last_light := -1.0
var _seat_offset := Vector3.ZERO
var _standing := Vector3.ZERO
var _pelvis := Vector3.ZERO
var _spine := Transform3D.IDENTITY
var _tilt := Basis.IDENTITY
var _release := 0.0
var _legs: Array[int] = []
var encounter
var _reaction
var _arms: Array[int] = []

func _ready() -> void:
	process_priority = 40
	camera.set_cull_mask_value(19, false)
	for suffix in ["L","R"]:
		_legs.append(rig.find_bone("Thigh" + suffix))
		_arms.append(rig.find_bone("UpperArm" + suffix))
	var shared := {}
	for part: MeshInstance3D in rig.get_children():
		if part.name == "HeadAndNeck":
			continue
		for index in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(index) as StandardMaterial3D
			if not source.albedo_texture:
				continue
			var key := source.albedo_texture
			if not shared.has(key):
				var mat := ShaderMaterial.new()
				mat.shader = BODY_SURFACE
				mat.set_shader_parameter("fabric_or_skin", key)
				mat.set_shader_parameter("matte", source.roughness)
				_materials.append(mat)
				shared[key] = mat
			part.set_surface_override_material(index, shared[key])

func _process(delta: float) -> void:
	var bike = interact.vehicle
	var seated: bool = is_instance_valid(bike) and bike.mode == bike.Mode.RIDING and not bike.fallen
	if seated:
		_rider = bike.get_node("Rider")
		_seat_offset = to_local(_rider.seat.global_position)
		_release = _rider.release
		# The cinematic moves the rider away on a swept path after releasing.
		var step := smoothstep(0.0, 0.95, bike.ride_pose.position.length())
		blend = minf(1.0 - step, blend + delta * 3.1)
		feet_up = move_toward(feet_up, smoothstep(.10, 1.45, absf(bike._speed)), 3.7 * delta)
	elif _on_bike:
		_release = 1.0
		feet_up = 0.0
		_seat_offset = Vector3(0, .798, .13)
	if not seated:
		blend = maxf(0.0, blend - delta * 4.5)
	_on_bike = seated
	var speed := Vector2(player.velocity.x, player.velocity.z).length() if not seated else 0.0
	gait = move_toward(gait, clampf(speed / 3.5, 0.0, 1.0), 6.0 * delta)
	phase = fmod(phase + delta * (7.3 + speed * 1.16) * gait, TAU)
	breath = fmod(breath + 1.85 * delta, TAU)
	state = State.IDLE
	if gait > .05:
		state = State.RUN if speed > 4.0 else State.WALK
	if punch.visible:
		state = State.PUNCH
	if blend > 0.0:
		state = State.RIDE if blend == 1.0 else State.MOUNT
		if seated and bike.petrol_check and absf(bike.get_node("Visuals").rotation.z) > .001:
			state = State.ROCK
		if not seated or _release > 0.0:
			state = State.DISMOUNT
	camera.set_cull_mask_value(18, not punch.visible)
	# Looking back over the shoulder must not expose the neck opening.
	camera.set_cull_mask_value(17, not seated or absf(wrapf(camera.rotation.y,-PI,PI)) < 1.82)
	_reaction = hold.sequence.get_parent() if hold.sequence and not seated else null
	visible = not player.is_hiding() and (camera.position.y > 0.8 or _reaction != null)
	if not visible:
		return
	var lamp := bike.get_node_or_null("Headlight") as SpotLight3D if seated else null
	var light := clampf(lamp.light_energy / 6.4,0,1) if lamp and lamp.visible else 0.0
	if light != _last_light:
		for mat in _materials:
			mat.set_shader_parameter("road_bounce",light)
		_last_light = light
	var weight := smoothstep(0.,1.,blend)
	var roll: float = _rider.visuals.rotation.z + _rider.visuals.get_node("Lean").rotation.z if seated else 0.0
	_tilt = Basis(Vector3.BACK,roll * weight)
	var crouch := 0.0 if seated or _reaction != null else maxf(0.,1.60 - camera.position.y + hold.eye_shift.y)
	_standing = Vector3(.014 * sin(phase) * gait, .928 - crouch * .74 - gait * (.037 + .014*cos(2.*phase)), .162 + .025 * gait)
	var seated_hip := _seat_offset + _tilt * Vector3(0,.085,.028)
	var reach: float = hold.bend
	_standing += Vector3(.045*reach,-.365*reach,-.175*reach)
	# Counterbalance the tank rock across the saddle. With feet planted,
	# don't take the higher knee to full extension or pull its boot up.
	seated_hip += Vector3(.41 * roll, -.092 * absf(roll), 0.) * (1. - feet_up)
	if _reaction and _reaction.fall > 0.:
		_standing = _reaction.hip_position()
	_pelvis = _standing.lerp(seated_hip, weight)
	if encounter:
		_pelvis.x+=.143*encounter.stance + .018*encounter.strain
		_pelvis.y-=.056*encounter.spread
		_pelvis.z-=.094*encounter.foot_contact
		_pelvis.y+=.097*sin(PI*encounter.swing)-.056*encounter.stroke
		_pelvis=_pelvis.lerp(Vector3(0,.883,.158),encounter.settle)
	rig.set_bone_pose_position(0, _pelvis)
	rig.set_bone_pose_rotation(0,_tilt.get_rotation_quaternion())
	var look := clampf(wrapf(camera.rotation.y,-PI,PI),-1.4,1.4)
	var forward := lerpf(-.021 - .045 * gait - crouch * .53, -.31, weight)
	forward -= 1.13*reach + .174*hold.weight*(1.-reach)
	if _reaction: forward += _reaction.lean
	var yaw := .078 * sin(phase) * gait
	if seated:
		yaw += _rider.visuals.steering.rotation.y * .55 + look * .095 * _release
		yaw -= .53 * look_back
		forward += .16 * look_back - .135 * panic_lean
		if bike.petrol_check:
			forward -= clampf(.029-camera.position.z,0,.11) * 1.2
	if encounter:
		forward=-.05-encounter.bend+.15*encounter.recoil
		yaw-=.17*encounter.recoil
	var back := Basis.from_euler(Vector3(forward + sin(breath)*.011,yaw,-.29*encounter.stance if encounter else 0.))
	_spine = Transform3D(_tilt * back,_pelvis + _tilt * Vector3.UP * .14)
	rig.set_bone_pose_rotation(1,back.get_rotation_quaternion())
	rig.set_bone_pose_rotation(2,Quaternion.from_euler(Vector3(clampf(.63*camera.rotation.x-forward,-.37,.44),look*.6-1.39*look_back,-.14*look_back)))
	for i in 2:
		var side := 2.0 * i - 1.0
		_leg(i,side,weight)
		_arm(i,side,weight)

# The law of cosines fixes the joint on the pole side of the reach circle.
# Each limb keeps its bind lengths. The end effector rotates independently.
func _aim(direction: Vector3, lateral: Vector3) -> Basis:
	var z := -direction.normalized()
	var x := lateral.slide(z).normalized()
	return Basis(x,z.cross(x),z)

func _solve(first: int, start: Vector3, goal: Transform3D, pole: Vector3, axis: Vector3, parent_basis: Basis, lengths: Vector2) -> void:
	var line := goal.origin - start
	var length := clampf(line.length(),absf(lengths.x-lengths.y)+.001,lengths.x+lengths.y-.0001)
	var dir := line.normalized()
	var along := (length*length + lengths.x*lengths.x - lengths.y*lengths.y)/(2.*length)
	var radius := sqrt(maxf(0.,lengths.x*lengths.x-along*along))
	var bend := dir * along + pole.slide(dir).normalized() * radius
	var upper := _aim(bend,axis)
	var lower := _aim(dir*length-bend,axis)
	rig.set_bone_pose_rotation(first,(parent_basis.transposed()*upper).get_rotation_quaternion())
	rig.set_bone_pose_rotation(first+1,(upper.transposed()*lower).get_rotation_quaternion())
	rig.set_bone_pose_rotation(first+2,(lower.transposed()*goal.basis).get_rotation_quaternion())

func _leg(i: int, side: float, weight: float) -> void:
	var hip := _pelvis + _tilt.x * (.092 * side)
	var stride := gait * side
	var walk: Vector3 = global_basis.transposed() * player.velocity
	walk.y = 0.0
	var foot := Vector3(.112*side,.086,.094)
	foot += walk.normalized() * (.226 * stride * sin(phase))
	foot.y += maxf(0.,cos(phase)*stride)*.124
	var pad := Vector3(.301*side,.086,.182)
	if _on_bike:
		var peg: Node3D = _rider.foot_l if side < 0 else _rider.foot_r
		var rest := to_local(peg.global_position) + _tilt * Vector3(-side*.026,.101,.045)
		pad = pad.lerp(rest, feet_up)
	var boot := Basis(Vector3.UP,-side*lerpf(.1,.05,weight))
	boot = Basis.IDENTITY.slerp(_tilt,weight*feet_up)*boot
	if _reaction and _reaction.legs > 0.:
		# One heel skids farther. Both soles roll upward as the hips land.
		var slide: float = _reaction.legs
		var kick: float = _reaction.kick * (.12 if i == 0 else .06)
		foot = foot.lerp(Vector3(.203*side,.112+kick,-.538-side*.057),slide)
		boot = Basis(Vector3.UP,-.23*side*slide)*Basis(Vector3.RIGHT,slide*1.25)
	var goal := Transform3D(boot,foot.lerp(pad,weight))
	var pole := Vector3(side*lerpf(.07,.49,weight),0,-1)
	if _reaction:
		# Keep both knees up and slightly apart as the heels slide forward.
		pole = pole.lerp(Vector3(.34*side,1.,-.3),smoothstep(0.,.68,_reaction.legs))
	if encounter:
		goal=encounter.foot_goal(side,goal)
		pole.x+=side*(.65*encounter.swing+1.65*encounter.spread)+.39*encounter.strain
		if side>0.:pole.x-=.74*encounter.foot_contact
	_solve(_legs[i],hip,goal,pole,Vector3.RIGHT,_tilt,LEG)

func _arm(i: int,side: float,weight: float) -> void:
	var bone := _arms[i]
	var offset := rig.get_bone_rest(bone).origin
	var shoulder := _spine * offset
	var swing := sin(phase)*gait*side
	# Palm faces the thigh and the thumbs face forward at rest.
	var loose := DOWN * Basis(Vector3.FORWARD,side*1.33) * Basis(Vector3.RIGHT,.13)
	var neutral := shoulder + Vector3(side*.072,-.535+.067*absf(swing),-.074+.18*swing)
	var goal := Transform3D(loose, neutral)
	var lever := 0.0
	var press := 0.0
	var contact := 0.0
	if i == 0 and hold.defense > 0. and not _on_bike:
		var guard := Transform3D(Basis.from_euler(Vector3(1.36,-.28,-.37)),Vector3(-.227,1.466,-.292))
		goal = goal.interpolate_with(guard,hold.defense)
	if i == 1 and hold.weight > 0.0 and not _on_bike:
		goal = goal.interpolate_with(hold.hand, hold.weight)
		contact = hold.curl
	if _reaction and _reaction.brace > 0.:
		# Open palms move out to catch the body, then push against the ground.
		var support := Vector3(side*.34,.053,.36+.045*side)
		var splay := Basis(Vector3.UP,-side*1.91)
		goal = goal.interpolate_with(Transform3D(splay,support),_reaction.brace)
	if _on_bike:
		var target: Transform3D = global_transform.affine_inverse() * _rider.wrist_goal(side)
		var lift := smoothstep(0.,.46,_release)
		var withdrawal := smoothstep(.30,1.,_release)
		target.origin += Vector3(.045*side*withdrawal,.071*lift,.025*lift)
		goal = goal.interpolate_with(target,weight*(1.-withdrawal))
		contact = weight*(1.-lift)
		lever = _rider._squeeze if i == 0 else _rider._brake
		press = _rider.start_press if i == 1 else 0.
	if encounter:
		if side<0. and encounter.left_grip>0.:
			goal=goal.interpolate_with(encounter.left_hand,encounter.left_grip)
			contact=.63*encounter.left_grip
		if encounter.grasp>0.:
			goal=goal.interpolate_with(encounter.wrist_goal(side),encounter.grasp)
			contact=encounter.grasp
	# Allow shoulder girdle travel before the elbow straightens on a full lock.
	var reach := goal.origin - shoulder
	var shift := reach.normalized() * clampf(reach.length()-.535,0.,.059)
	rig.set_bone_pose_position(bone,offset + _spine.basis.transposed()*shift)
	shoulder += shift
	_solve(bone,shoulder,goal,Vector3(.56*side,-1.,.56),Vector3.RIGHT,_spine.basis,ARM)
	_fingers(bone+3,side,contact,lever,press)

func _fingers(first: int, side: float, grasp: float, lever: float, press: float) -> void:
	for finger in 4:
		var reach := lever if finger < 2 else 0.0
		for joint in 3:
			var angle := lerpf([1.13,1.22,.72][joint],[.19,.55,.84][joint],reach)
			angle = lerpf([.18,.28,.13][joint]+finger*.034,angle,grasp)
			var fan := 0.
			if side < 0. and hold.defense > 0.:
				angle = lerpf(angle,.075,hold.defense)
				if joint == 0: fan = (finger-1.5)*.155*hold.defense
			if _reaction: angle = lerpf(angle,.04,_reaction.brace)
			rig.set_bone_pose_rotation(first+finger*3+joint,Quaternion(Vector3.UP,fan)*Quaternion(Vector3.RIGHT,-angle))
	for joint in 3:
		var yaw := lerpf([.47,.64,.4][joint],[-.45,.34,.24][joint],press)
		var bend := lerpf([-1.14,.27,.64][joint],[-.12,-.15,-.32][joint],press)
		var thumb := Quaternion(Vector3.UP,-side*yaw*grasp) * Quaternion(Vector3.RIGHT,lerpf(-.19,bend,grasp))
		rig.set_bone_pose_rotation(first+12+joint,thumb)


