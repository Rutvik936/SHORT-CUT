extends RefCounted
## Short first-person lean. The animal meshes stay decorative and need no colliders.
const DURATION := 1.94
var world
var active := false
var age := 0.
var rest: Transform3D
var aim: Transform3D
var previous_look:Callable

func bind(road):
	world = road

func target():
	var safe = world.safe
	var player = safe.player
	var io = safe.interaction
	var cam = world.cam
	if active or not safe.active or not world.open or world.loop.ending.running or not cam.current:
		return null
	if not player.is_on_floor() or player.encounter_motion_locked or safe.relief_active or io.has_vehicle() or io.is_hiding() or is_instance_valid(io.carried_prop):
		return null
	if cam.get_node("Hands").visible:
		return null
	var sites = world.loop.ghat.rites
	for pos in [sites.DOE, sites.RACK]:
		var point:Vector3 = world.to_global(world.loop.ghat.standing_position(pos) + Vector3.UP*.16)
		if player.global_position.distance_squared_to(point)>2.65*2.65:continue
		var ray = point - cam.global_position
		if -cam.global_basis.z.dot(ray.normalized()) < .946:continue
		var query = PhysicsRayQueryParameters3D.create(cam.global_position,point,player.collision_mask,[player.get_rid()])
		if player.get_world_3d().direct_space_state.intersect_ray(query).is_empty():return point
	return null

func begin() -> bool:
	var point = target()
	if point == null:return false
	var player = world.safe.player
	var local: Vector3 = player.to_local(point)
	rest = world.cam.transform
	var margin = smoothstep(1.1,2.4,local.slide(Vector3.UP).length())
	var origin = rest.origin + Vector3(0,-.21,-.13)*margin
	var dir = local - origin
	# Avoid singular pitch at the feet, and keep the complete animal in frame.
	if dir.length()<1.78 or dir.slide(Vector3.UP).length()<.45:
		origin=rest.origin
		dir=local-origin
	var view = Basis.looking_at(dir.normalized(),Vector3.UP) if dir.slide(Vector3.UP).length()>.45 else rest.basis
	aim = Transform3D(view,origin)
	age=0.
	previous_look=player.encounter_look
	player.encounter_look=_steady
	active=true
	player.encounter_motion_locked=true
	return true

func _steady(_motion):pass

func tick(delta):
	if not active:return
	if not world.cam.current or not world.safe.active or world.loop.ending.running:
		finish()
		return
	age+=delta
	var weight=smoothstep(0.,.58,age)*(1.-smoothstep(1.27,DURATION,age))
	world.cam.transform=rest.interpolate_with(aim,weight)
	world.cam.position.y+=.007*sin(age*4.)*weight
	if age>=DURATION:finish()

func finish():
	if not active:return
	world.cam.transform=rest
	world.safe.player.encounter_look=previous_look
	world.safe.player.encounter_motion_locked=false
	active=false
