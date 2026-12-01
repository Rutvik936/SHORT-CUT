extends RefCounted

const DURATION := 2.2
const POINTS := [
	Vector3(9.70, 3.50, 9.55),
	Vector3(8.14, 3.52, 8.15),
	Vector3(7.00, 3.56, 8.15),
	Vector3(5.68, 4.755, 8.15),
	Vector3(4.52, 4.755, 8.15),
	Vector3(1.10, 0.00, 5.75),
]
const LAUNCH := POINTS[0]
const LANDING := POINTS[5]
const EYE_HEIGHT := 1.6
const SAMPLES := 265


static func feet_at(seconds: float) -> Vector3:
	var x := lerpf(LAUNCH.x, LANDING.x, clampf(seconds / DURATION, 0.0, 1.0))
	for i in range(1, POINTS.size()):
		var start: Vector3 = POINTS[i - 1]
		var finish: Vector3 = POINTS[i]
		if x >= finish.x:
			var part := inverse_lerp(start.x, finish.x, x)
			var eased := smoothstep(0.0, 1.0, part)
			var elevation := part * part if i == POINTS.size() - 1 else eased
			return Vector3(x, lerpf(start.y, finish.y, elevation), lerpf(start.z, finish.z, eased))
	return LANDING


static func camera_basis_at(seconds: float, reveal_basis: Basis) -> Basis:
	var t := clampf(seconds / DURATION, 0.0, 1.0)
	var look := Vector3(-1.0, lerpf(0.0, -0.63, smoothstep(0.60, 1.0, t)), -0.14)
	var forward := Basis.looking_at(look, Vector3.UP).rotated(look.normalized(), sin(t * PI) * 0.18)
	return reveal_basis.slerp(forward, smoothstep(0.0, 0.24, t))


## Sweeps the standing collision shape and a sphere enclosing the complete camera near plane.
static func verify(wada: Node3D, player: CharacterBody3D, camera: Camera3D,
		planned_door := RID(), loose: Array[RID] = []) -> Dictionary:
	var space := wada.get_world_3d().direct_space_state
	var body := query_for(player, player.standing_shape, loose)
	var envelope := camera_envelope(camera)
	if planned_door.is_valid():
		var excluded := body.exclude
		excluded.append(planned_door)
		body.exclude = excluded
	var eye := query_for(player, envelope, loose)
	eye.exclude = body.exclude
	var body_points := PackedVector3Array()
	var eye_points := PackedVector3Array()
	for i in SAMPLES:
		var world := wada.to_global(feet_at(DURATION * float(i) / float(SAMPLES - 1)))
		# Leave the same 5 mm for intentional floor contact as the original throw.
		body_points.append(world + Vector3.UP * (player.standing_collision_height + 0.005))
		eye_points.append(world + Vector3.UP * EYE_HEIGHT)
	var body_result := sweep(space, body, body_points)
	if not body_result.clear:
		return body_result
	var eye_result := sweep(space, eye, eye_points)
	if not eye_result.clear:
		return eye_result
	return {"clear": true, "samples": SAMPLES,
		"safe_fraction": minf(body_result.safe_fraction, eye_result.safe_fraction),
		"near_plane_radius": envelope.radius}


static func query_for(player: CharacterBody3D, shape: Shape3D,
		loose: Array[RID] = []) -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = player.collision_mask
	var excluded: Array[RID] = [player.get_rid()]
	excluded.append_array(loose)
	query.exclude = excluded
	return query


static func camera_envelope(camera: Camera3D) -> SphereShape3D:
	var radius := 0.0
	var viewport_size := camera.get_viewport().get_visible_rect().size
	for corner in [Vector2.ZERO, Vector2(viewport_size.x, 0), viewport_size, Vector2(0, viewport_size.y)]:
		var ray := camera.project_local_ray_normal(corner)
		radius = maxf(radius, camera.near / absf(ray.z))
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	return sphere


static func sweep(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D,
		points: PackedVector3Array) -> Dictionary:
	var previous := points[0]
	var minimum := 1.0
	for i in points.size():
		var point := points[i]
		query.transform.origin = point
		query.motion = Vector3.ZERO
		var hits := space.intersect_shape(query, 1)
		if not hits.is_empty():
			return {"clear": false, "sample": i, "collider": hits[0].collider.name, "position": point}
		var step := point - previous
		if not step.is_zero_approx():
			query.transform.origin = previous
			query.motion = step
			var motion := space.cast_motion(query)
			minimum = minf(minimum, motion[0])
			if motion[0] < 0.999:
				return {"clear": false, "sample": i, "fraction": motion[0], "position": point}
		previous = point
	return {"clear": true, "samples": points.size(), "safe_fraction": minimum}
