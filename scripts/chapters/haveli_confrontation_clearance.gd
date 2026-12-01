extends RefCounted

const Path := preload("res://scripts/chapters/haveli_throw_path.gd")
const Hall := preload("res://scripts/chapters/haveli_hall_path.gd")


static func verify(wada: Node3D, player: CharacterBody3D, camera: Camera3D, entry: Vector3,
		planned_door: RID, descent_at: Callable, loose: Array[RID] = []) -> Dictionary:
	# Only the scripted Locked Room leaf is omitted from the preview of the first throw.
	# The leaf still opens on its existing cue, after the rest of the route has passed.
	var original_throw := Path.verify(wada, player, camera, planned_door, loose)
	if not original_throw.clear:
		original_throw.section = "first_floor_throw"
		return original_throw
	var space := wada.get_world_3d().direct_space_state
	var body := Path.query_for(player, player.standing_shape, loose)
	var eye := Path.query_for(player, Path.camera_envelope(camera), loose)
	var body_offset: float = player.standing_collision_height + 0.005
	var launch := wada.to_global(Path.LAUNCH)
	var entry_result := _pair(space, body, eye,
		PackedVector3Array([entry + Vector3.UP * body_offset, launch + Vector3.UP * body_offset]),
		PackedVector3Array([entry + Vector3.UP * Path.EYE_HEIGHT, launch + Vector3.UP * Path.EYE_HEIGHT]))
	if not entry_result.clear:
		entry_result.section = "entry"
		return entry_result

	var body_points := PackedVector3Array()
	var eye_points := PackedVector3Array()
	var first_landing := wada.to_global(Path.LANDING)
	eye_points.append(first_landing + Vector3.UP * Path.EYE_HEIGHT)
	for step in roundi(Hall.STANDING_AT * 120.0) + 1:
		var pose := Hall.pose_at(step / 120.0)
		var feet := wada.to_global(Vector3(pose.x, pose.y, pose.z))
		var capsule := feet + Vector3.UP * body_offset
		var camera_eye := feet + Vector3.UP * pose.w
		if body_points.is_empty() or capsule != body_points[-1]:
			body_points.append(capsule)
		if camera_eye != eye_points[-1]:
			eye_points.append(camera_eye)
	var hall_result := _pair(space, body, eye, body_points, eye_points)
	if not hall_result.clear:
		hall_result.section = "hall"
		return hall_result

	var actor := actor_query(player, loose)
	var actor_points := PackedVector3Array()
	for step in 721:
		var local: Vector3 = descent_at.call(step / 60.0)
		actor_points.append(wada.to_global(local) + Vector3.UP * 1.06)
	var stairs_end: Vector3 = descent_at.call(12.0)
	for step in roundi(Hall.PRAYER_AT * 60.0) + 1:
		var at := wada.to_global(Hall.actor_at(step / 60.0, stairs_end)) + Vector3.UP * 1.06
		if at != actor_points[-1]:
			actor_points.append(at)
	var actor_result := Path.sweep(space, actor, actor_points)
	if not actor_result.clear:
		actor_result.section = "bhakshi"
		return actor_result

	for local: Vector3 in [Path.LANDING, Hall.LANDING]:
		var floor_point := wada.to_global(local)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			floor_point + Vector3.UP * 0.08, floor_point + Vector3.DOWN * 0.12,
			player.collision_mask, body.exclude))
		if hit.is_empty() or absf(hit.position.y - floor_point.y) > 0.015 or hit.normal.dot(Vector3.UP) < 0.99:
			return {"clear": false, "section": "landing_floor", "position": floor_point}
	return {"clear": true, "first_throw": original_throw}


static func actor_query(player: CharacterBody3D, loose: Array[RID] = []) -> PhysicsShapeQueryParameters3D:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.44
	capsule.height = 1.80
	return Path.query_for(player, capsule, loose)


static func _pair(space: PhysicsDirectSpaceState3D, body: PhysicsShapeQueryParameters3D,
		eye: PhysicsShapeQueryParameters3D, body_points: PackedVector3Array, eye_points: PackedVector3Array) -> Dictionary:
	var body_result := Path.sweep(space, body, body_points)
	if not body_result.clear:
		body_result.part = "capsule"
		return body_result
	var eye_result := Path.sweep(space, eye, eye_points)
	if not eye_result.clear:
		eye_result.part = "camera"
	return eye_result
