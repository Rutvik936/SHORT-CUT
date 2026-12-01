extends RefCounted

const Carryable := preload("res://scripts/props/carryable_prop.gd")
const Path := preload("res://scripts/chapters/haveli_throw_path.gd")
const Hall := preload("res://scripts/chapters/haveli_hall_path.gd")
const PADDING := 0.045
const MAX_SPEED := 2.8
const MAX_ACCELERATION := 21.0
const SEARCH_ANGLES := [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0]
const SEARCH_DISTANCES := [0.94, 1.20, 1.50, 1.80]

var player: CharacterBody3D
var camera: Camera3D
var wada: Node3D
var props: Dictionary = {}
var exceptions: Dictionary = {}
var player_points := PackedVector3Array()
var eye_points := PackedVector3Array()
var actor_points := PackedVector3Array()
var stair_points := PackedVector3Array()
var eye_radius := 0.0
var unresolved: Dictionary = {}
var prepared := false
var refresh_left := 0.0


func prepare(room: Node3D, rutvik: CharacterBody3D, eye: Camera3D, feet: Vector3, descent: Callable) -> void:
	wada = room
	player = rutvik
	camera = eye
	eye_radius = Path.camera_envelope(camera).radius
	_pose(feet, Path.EYE_HEIGHT)
	for sample in Path.SAMPLES:
		_pose(wada.to_global(Path.feet_at(Path.DURATION * sample / (Path.SAMPLES - 1.0))), Path.EYE_HEIGHT)
	# The original impact lowers the eye here before the new Hall sequence.
	for sample in range(1, 20):
		_pose(wada.to_global(Path.LANDING), lerpf(Path.EYE_HEIGHT, Hall.FLOOR_EYE, sample / 19.0))
	for sample in roundi(Hall.STANDING_AT * 60.0) + 1:
		var pose := Hall.pose_at(sample / 60.0)
		_pose(wada.to_global(Vector3(pose.x, pose.y, pose.z)), pose.w)
	for sample in 721:
		var foot: Vector3 = descent.call(sample / 60.0)
		_actor_pose(foot)
		if sample <= 360:
			stair_points.append(wada.to_global(foot))
	var stairs_end: Vector3 = descent.call(12.0)
	for sample in roundi(Hall.PRAYER_AT * 60.0) + 1:
		_actor_pose(Hall.actor_at(sample / 60.0, stairs_end))
	prepared = true
	_refresh_bodies()
	refresh_left = 0.2


func _pose(feet: Vector3, eye_height: float) -> void:
	var center := feet + Vector3.UP * 0.90
	var eye := feet + Vector3.UP * eye_height
	if player_points.is_empty() or center != player_points[-1]:
		player_points.append(center)
	if eye_points.is_empty() or eye != eye_points[-1]:
		eye_points.append(eye)


func set_entry(feet: Vector3) -> void:
	player_points[0] = feet + Vector3.UP * 0.90
	eye_points[0] = feet + Vector3.UP * Path.EYE_HEIGHT


func _actor_pose(local: Vector3) -> void:
	var point := wada.to_global(local) + Vector3.UP * 1.06
	if actor_points.is_empty() or point != actor_points[-1]:
		actor_points.append(point)


func _refresh_bodies() -> void:
	for node in player.get_parent().find_children("*", "RigidBody3D", true, false):
		if not node is Carryable or node.is_queued_for_deletion() or props.has(node.get_rid()):
			continue
		var collision := node.get_node_or_null("Collision") as CollisionShape3D
		if collision == null or collision.shape == null:
			continue
		var bounds: AABB = collision.transform * collision.shape.get_debug_mesh().get_aabb()
		for visual: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			bounds = bounds.merge(node.global_transform.affine_inverse() * visual.global_transform * visual.get_aabb())
		props[node.get_rid()] = {
			"body": node, "shape": collision, "bounds_center": bounds.get_center(),
			"radius": bounds.size.length() * 0.5, "goal": Vector3.INF, "managed": false, "transit": false,
		}


func _loose(body) -> bool:
	return is_instance_valid(body) and not body.is_queued_for_deletion() and not body.is_carried and not body.freeze \
		and (body.collision_layer & player.collision_mask) != 0


func loose_rids() -> Array[RID]:
	var result: Array[RID] = []
	for rid: RID in props:
		if _loose(props[rid].body):
			result.append(rid)
	return result


func fixed_clear(shape: Shape3D, points: PackedVector3Array) -> bool:
	var space := wada.get_world_3d().direct_space_state
	if Path.sweep(space, Path.query_for(player, shape, loose_rids()), points).clear:
		return true
	# Discover a body that entered the scene between periodic discovery passes
	# before treating the hit as permanent.
	_refresh_bodies()
	return Path.sweep(space, Path.query_for(player, shape, loose_rids()), points).clear


func _center(record: Dictionary) -> Vector3:
	return record.body.to_global(record.bounds_center)


func _overlap(center: Vector3, radius: float, points: PackedVector3Array, half_spine: float) -> Vector3:
	var nearest := Vector3.INF
	var distance := radius * radius
	for point in points:
		var dx := point.x - center.x
		var dz := point.z - center.z
		var dy := maxf(absf(point.y - center.y) - half_spine, 0.0)
		var squared := dx * dx + dz * dz + dy * dy
		if squared < distance:
			nearest = point
			distance = squared
	return nearest


func _blocking(center: Vector3, radius: float) -> Vector3:
	var hit := _overlap(center, radius + 0.35, player_points, 0.55)
	if not hit.is_finite():
		hit = _overlap(center, radius + eye_radius, eye_points, 0.0)
	if not hit.is_finite():
		hit = _overlap(center, radius + 0.44, actor_points, 0.46)
	return hit


func camera_clear(from: Vector3, to: Vector3) -> bool:
	# Sweep actual collider separately. The visual envelope also covers ornaments
	# on a prop that reach slightly past its collision shape.
	var radius := Path.camera_envelope(camera).radius
	for record: Dictionary in props.values():
		if _loose(record.body):
			var center := _center(record)
			var nearest := from if from == to else Geometry3D.get_closest_point_to_segment(center, from, to)
			if center.distance_to(nearest) < radius + record.radius:
				return false
	return true


func tick(delta: float, playing: bool) -> bool:
	refresh_left -= delta
	if refresh_left <= 0.0:
		_refresh_bodies()
		refresh_left = 0.2
	var stable := true
	# Dictionary order is the authored node order, so multiple props plan in the same order on replay.
	for rid: RID in props.keys():
		var record: Dictionary = props[rid]
		if not is_instance_valid(record.body):
			props.erase(rid)
			exceptions.erase(rid)
			unresolved.erase(rid)
			continue
		if not _loose(record.body):
			record.goal = Vector3.INF
			unresolved.erase(rid)
			continue
		var body: RigidBody3D = record.body
		var center := _center(record)
		var local := wada.to_local(center)
		if local.y < -0.8 or local.y > 7.2 or absf(local.x) > 13.2 or local.z < -1.2 or local.z > 21.2:
			continue
		var hit := _blocking(center, record.radius + PADDING)
		var velocity := body.linear_velocity
		if not hit.is_finite() and velocity.length_squared() > 0.01:
			hit = _blocking(center + velocity * 0.22, record.radius + PADDING)
		var distance_to_goal := Vector2(center.x - record.goal.x, center.z - record.goal.z).length()
		if record.transit and distance_to_goal < 0.16:
			record.goal = Vector3.INF
			record.transit = false
		if not hit.is_finite() and not record.goal.is_finite():
			unresolved.erase(rid)
			if record.managed and not body.sleeping:
				stable = false
			continue
		if playing:
			_add_exception(rid, body)
		if hit.is_finite() and (not record.goal.is_finite() or not _reachable(record, record.goal)):
			record.goal = _goal(record, center, hit)
			record.transit = false
			if not record.goal.is_finite():
				record.goal = _stair_step(record, center)
				record.transit = record.goal.is_finite()
		if not record.goal.is_finite():
			stable = false
			if not unresolved.has(rid):
				unresolved[rid] = true
				push_warning("Haveli cinematic has no supported clearance path for %s at %s." % [body.name, center])
			continue
		unresolved.erase(rid)
		record.managed = true
		var offset: Vector3 = record.goal - center
		offset.y = 0.0
		var in_pocket := not hit.is_finite() and offset.length() < 0.18
		if in_pocket and body.sleeping:
			record.goal = Vector3.INF
			continue
		stable = false
		# Stop steering inside the verified pocket so friction can settle the
		# body. A sleeping pose is shared by the full and skipped handovers.
		if in_pocket:
			continue
		var wanted := offset.limit_length(MAX_SPEED / 6.0) * 6.0
		if not _reachable(record, center + wanted * delta):
			record.goal = Vector3.INF
			continue
		var change := wanted - Vector3(velocity.x, 0.0, velocity.z)
		if change.length_squared() > 0.0001:
			body.apply_central_impulse(change.limit_length(MAX_ACCELERATION * delta) * body.mass)
	return stable


func _goal(record: Dictionary, center: Vector3, hit: Vector3) -> Vector3:
	var away := center - hit
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 0.015 else -wada.global_basis.x
	for distance: float in SEARCH_DISTANCES:
		for degrees: float in SEARCH_ANGLES:
			var candidate := center + away.rotated(Vector3.UP, deg_to_rad(degrees)) * distance
			if _blocking(candidate, record.radius + 0.12).is_finite():
				continue
			if _goal_reserved(record, candidate) or not _reachable(record, candidate):
				continue
			return candidate
	return Vector3.INF


func _stair_step(record: Dictionary, center: Vector3) -> Vector3:
	# On a narrow flight, first move toward the existing landing, then retry
	# the side-pocket search. Each intermediate move has the same swept check.
	var foot := center - Vector3.UP * 0.22
	var nearest := -1
	var distance := 0.70 * 0.70
	for index in stair_points.size():
		var squared := stair_points[index].distance_squared_to(foot)
		if squared < distance:
			nearest = index
			distance = squared
	if nearest < 0:
		return Vector3.INF
	for stride: int in [48, 36, 24, 14]:
		var point := stair_points[mini(nearest + stride, stair_points.size() - 1)]
		var candidate := Vector3(point.x, center.y, point.z)
		if candidate.distance_to(center) > 0.23 and not _goal_reserved(record, candidate) and _reachable(record, candidate):
			return candidate
	return Vector3.INF


func _goal_reserved(record: Dictionary, candidate: Vector3) -> bool:
	for other: Dictionary in props.values():
		if not is_instance_valid(other.body) or other.body == record.body or not other.goal.is_finite():
			continue
		var offset: Vector3 = candidate - other.goal
		if offset.length() < record.radius + other.radius + PADDING:
			return true
	return false


func _reachable(record: Dictionary, destination: Vector3) -> bool:
	var body: RigidBody3D = record.body
	var collision: CollisionShape3D = record.shape
	var space := wada.get_world_3d().direct_space_state
	var center := _center(record)
	var motion := destination - center
	motion.y = 0.0
	if motion.length_squared() < 0.000001:
		return true
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collision.shape
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.transform = collision.global_transform.translated(Vector3.UP * 0.045)
	query.motion = motion
	if space.cast_motion(query)[0] < 0.999:
		return false
	if motion.length_squared() > 0.0324:
		query.transform.origin += motion
		query.motion = Vector3.ZERO
		if not space.intersect_shape(query, 1).is_empty():
			return false
	for part: float in [0.25, 0.5, 0.75, 1.0]:
		var point := center + motion * part
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			point + Vector3.UP * 0.04, point + Vector3.DOWN * 0.82,
			body.collision_mask, query.exclude))
		if floor_hit.is_empty() or not floor_hit.collider is StaticBody3D or floor_hit.normal.y < 0.8:
			return false
	return true


func _add_exception(rid: RID, body: RigidBody3D) -> void:
	if not exceptions.has(rid) and not player.get_collision_exceptions().has(body):
		player.add_collision_exception_with(body)
		exceptions[rid] = body


func activate() -> void:
	for rid: RID in props:
		var record: Dictionary = props[rid]
		if record.managed and _loose(record.body):
			_add_exception(rid, record.body)


func release_exceptions() -> void:
	if is_instance_valid(player):
		for body in exceptions.values():
			if is_instance_valid(body):
				player.remove_collision_exception_with(body)
	exceptions.clear()


func reset() -> void:
	release_exceptions()
	props.clear()
	unresolved.clear()
	player_points.clear()
	eye_points.clear()
	actor_points.clear()
	stair_points.clear()
	prepared = false
