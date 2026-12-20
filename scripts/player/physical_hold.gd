extends Node3D
## Props opt in with a Grip marker. Its X axis runs along the handle.
## The original rigid body remains authoritative for identity and drop physics.
const REACH := .26
const LIFT := .63
const PALM := Vector3(0, .036, .064)
@onready var body = get_parent()
@onready var player = $"../.."
@onready var camera: Camera3D = $"../../Camera3D"
@onready var interaction = $"../../Interaction"
var item: RigidBody3D
var grip := Transform3D.IDENTITY
var origin := Transform3D.IDENTITY
var hand := Transform3D.IDENTITY
var weight := 0.0
var curl := 0.0
var bend := 0.0
var sequence: AnimationPlayer
var pouring := false
var defense := 0.
var age := 0.0
var _release := 0.0
var _last_frame := -1
var _clear := false
var _use: Node3D
var _use_time := 0.0
var _sway := Vector3.ZERO
var eye_shift := Vector3.ZERO
var _preview := preload("res://scenes/player/pocket_items.tscn").instantiate()

func _ready() -> void:
	add_child(_preview)
	if player.run_state:
		player.run_state.item_used.connect(equip)
		player.run_state.run_started.connect(reset)

func equip(kind: StringName) -> void:
	if interaction.carried_prop or interaction.has_vehicle() or player.is_hiding() or $"../../Camera3D/Hands".visible:
		return
	var mesh := _preview.get_node_or_null(NodePath(String(kind))) as Node3D
	if not mesh: return
	reset()
	_use = mesh
	_use_time = .91

func take(prop: RigidBody3D) -> void:
	reset()
	item = prop
	grip = prop.get_node("Grip").transform
	# Both sides of a carrying bar are usable. Choose the nearer approach so
	# collecting from the opposite side doesn't twist the arm through 180°.
	if (prop.global_basis*grip.basis).x.dot(player.global_basis.x) < 0.:
		grip.basis = grip.basis * Basis(Vector3.UP,PI)
	origin = prop.global_transform
	age = 0.0
	_last_frame = -1

func reset() -> void:
	pouring = false
	sequence = null
	defense = 0.
	_follow_reach(0.)
	item = null
	if _use: _use.hide()
	_use = null
	_release = 0.
	_use_time = 0.
	bend = 0.
	weight = 0.
	curl = 0.
	_sway = Vector3.ZERO

func release() -> void:
	item = null
	_release = .24

func _follow_reach(amount: float) -> void:
	if amount == 0. and eye_shift.is_zero_approx(): return
	camera.position -= eye_shift
	eye_shift = Vector3(.035,-.68,-.524)*amount
	if amount > 0.:
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position,camera.global_position+player.global_basis*eye_shift,player.collision_mask,[player.get_rid()])
		var obstacle := get_world_3d().direct_space_state.intersect_ray(ray)
		if not obstacle.is_empty():
			eye_shift *= maxf(0.,obstacle.position.distance_to(camera.global_position)-.07)/eye_shift.length()
	camera.position += eye_shift

func _physics_process(delta: float) -> void:
	# The left hand keeps lowering after the right hand drops the canister.
	defense = sequence.get_parent().guard if sequence else 0.0
	if is_instance_valid(item):
		if not sequence: age += delta
		var stride: float = body.phase
		var speed := clampf(player.velocity.length() / 6., 0., 1.)
		var movement := Vector3(.023*cos(stride),.021*sin(stride*2.),.043*sin(stride)) * speed
		_sway = _sway.lerp(movement,1. - exp(-9.*delta))
	elif _release > 0.:
		_release = maxf(0.,_release-delta)
		weight = smoothstep(0.,.24,_release)
		curl = smoothstep(.17,.24,_release)
		bend *= weight
		_follow_reach(bend)
		hand.origin.y -= .65*delta
	elif _use:
		_use_time -= delta
		if _use_time <= 0. or interaction.has_vehicle() or interaction.carried_prop or player.is_hiding():
			reset()
			return
		weight = smoothstep(0.,.19,minf(_use_time,.91-_use_time))
		curl = weight
		var wrist := Transform3D(Basis(Vector3.FORWARD,1.35), Vector3(.235,1.10+.32*weight-.19*smoothstep(0.,1.,-camera.rotation.x),-.368))
		hand = wrist
		var space = get_world_3d().direct_space_state
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position,player.to_global(wrist.origin+Vector3(0,0,-.22)),player.collision_mask,[player.get_rid()])
		_use.visible = weight > .24 and space.intersect_ray(ray).is_empty()
		if not _use.visible: weight = 0.
		_use.transform = wrist.translated_local(-PALM)
		_use.rotate_object_local(Vector3.FORWARD,PI)

func update_item() -> bool:
	if pouring: return false
	var frame := Engine.get_physics_frames()
	if frame == _last_frame: return _clear
	_last_frame = frame
	var lift := smoothstep(REACH,LIFT,age)
	if sequence:
		var cue = sequence.get_parent()
		weight = cue.reach
		lift = cue.lift
		curl = cue.grasp
		bend = cue.bend
	else:
		weight = smoothstep(0.,REACH,age)
		curl = smoothstep(.18,.32,age)
		bend = weight*(1.-lift)
	_follow_reach(bend)
	var down := smoothstep(.03,1.34,-camera.rotation.x)
	var handle := Vector3(.355,1.378-.295*down,-.508+.018*down) + _sway
	handle.y -= maxf(0.,1.6-camera.position.y+eye_shift.y)*.66
	if body.encounter and body.encounter.shoulder_load>0.:
		handle=handle.lerp(Vector3(.461,.979,-.199),body.encounter.shoulder_load)
	if body.encounter and body.encounter.spread>0.:
		# Brace the load outside the knees during the rear ankle grab.
		handle+=Vector3(.231,-.048,.281)*body.encounter.spread
	if sequence:
		handle += Vector3(-.085,-.47,-.06)*bend
	var tilt := Basis.from_euler(Vector3(-_sway.z*1.35,-.14+_sway.x,.034+_sway.x))
	var desired: Transform3D = player.global_transform * Transform3D(tilt,handle) * grip.affine_inverse()
	# The player can continue walking and looking around during the lift.
	# Ease a distant pickup into reach without scaling any arm bones.
	var gathering := smoothstep(.09,REACH,age)
	var close: Vector3 = player.to_global(Vector3(.25,.255,-.72))
	var near_pose := origin
	near_pose.basis = origin.basis.orthonormalized().slerp(desired.basis.orthonormalized(),gathering*.35)
	if origin.origin.distance_to(close) > .10:
		near_pose.origin = origin.origin.lerp(close,gathering)
	if sequence: near_pose = origin
	desired.basis = desired.basis.orthonormalized()
	var wanted := near_pose.interpolate_with(desired,lift)
	# Leave tolerance for the shape margin as the handle turns off the floor.
	wanted.origin.y = maxf(wanted.origin.y,player.global_position.y+.256)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = item.get_node("Collision").shape
	query.exclude = [item.get_rid(),player.get_rid()]
	query.collision_mask = item.saved_mask
	query.margin = .004
	var space := get_world_3d().direct_space_state
	var start: Vector3 = player.to_global(Vector3(0,maxf(.32,player.to_local(wanted.origin).y),0))
	query.transform = Transform3D(wanted.basis,start)
	query.motion = wanted.origin-start
	var safe := space.cast_motion(query)[0]
	if safe < 1.:
		wanted.origin = start + query.motion * maxf(0.,safe-.025)
	query.motion = Vector3.ZERO
	query.transform = wanted
	# Tuck beside the free hip at a wall. Never release inside a collider.
	var world_clear := space.intersect_shape(query,1).is_empty()
	if not world_clear or safe < 1.:
		world_clear = false
		# Sweep every alternative as well. A clear endpoint on the far
		# side of a thin trail boundary must never be a valid drop.
		for offset in [Vector3(.17,0,-.521),Vector3(.055,0,-.505),Vector3(.515,0,-.14),Vector3(.34,0,-.16)]:
			var yaw := 1.42 if offset.x > .3 else .0
			var tucked := Transform3D(player.global_basis*Basis(Vector3.UP,yaw)*grip.basis.inverse(),start + player.global_basis*offset)
			query.transform = Transform3D(tucked.basis,start)
			query.motion = tucked.origin-start
			if space.cast_motion(query)[0] < 1.: continue
			query.motion = Vector3.ZERO
			query.transform = tucked
			if space.intersect_shape(query,1).is_empty():
				wanted = tucked
				world_clear = true
				break
	item.visible = world_clear and not interaction.is_hiding()
	if item.visible:
		item.global_transform = wanted
		var target: Transform3D = player.global_transform.affine_inverse() * wanted * grip
		hand = target.translated_local(PALM)
	else:
		weight = 0.
	query.exclude = [item.get_rid()]
	query.collision_mask |= player.collision_layer
	_clear = item.visible and space.intersect_shape(query,1).is_empty()
	return _clear


