extends Node3D

const ROAD := Rect2(-6.25, -430.0, 12.5, 430.0)
const TRAIL_MOUTH := Rect2(-30.0, -410.0, 24.0, 8.0)
const TRAIL_BEND := Rect2(-30.0, -402.0, 6.0, 20.0)
const CLEARING := Rect2(-53.0, -382.0, 29.0, 8.0)
const WALKABLE := [ROAD, TRAIL_MOUTH, TRAIL_BEND, CLEARING]
const CHASE_SPUR := Rect2(-20, -454, 8, 44.2)
const CHASE_TURN := Rect2(-59, -461, 47, 8)
const CHASE_CLEARING := Rect2(-75, -470, 17.2, 21)

var _ground: Array[StaticBody3D] = []
var _recovery_points: Array[Vector3] = []
var _walkable: Array = WALKABLE.duplicate()
var extra_walkable: Callable
var _trail_south: StaticBody3D
var road_end: StaticBody3D


func _ready() -> void:
	var dirt := _material(Color(0.14, 0.13, 0.095))
	var trail := _material(Color(0.21, 0.17, 0.11))
	var leaves := _material(Color(0.095, 0.15, 0.105))
	var bark := _material(Color(0.17, 0.12, 0.085))
	for area: Rect2 in WALKABLE:
		_add_ground(area, dirt)
	_box(Vector3(0, 0.008, -217), Vector3(8.0, 0.013, 426.0), trail, false)
	_box(Vector3(-17, 0.008, -406), Vector3(22, 0.013, 3.6), trail, false)
	_box(Vector3(-27, 0.008, -393), Vector3(3.6, 0.013, 26), trail, false)
	_box(Vector3(-37, 0.008, -378), Vector3(22, 0.013, 3.6), trail, false)

	# These low forest banks match collision and outline the connected riding and walking surfaces.
	_bank(Vector2(6.4, -5), Vector2(6.4, -430), leaves)
	_bank(Vector2(-6.4, -5), Vector2(-6.4, -402), leaves)
	_bank(Vector2(-6.4, -410), Vector2(-6.4, -430), leaves)
	road_end = _bank(Vector2(-6.4, -430), Vector2(6.4, -430), leaves)
	_trail_south = _bank(Vector2(-30, -410), Vector2(-6.4, -410), leaves)
	_bank(Vector2(-24, -402), Vector2(-6.4, -402), leaves)
	_bank(Vector2(-30, -410), Vector2(-30, -382), leaves)
	_bank(Vector2(-24, -402), Vector2(-24, -374), leaves)
	_bank(Vector2(-53, -382), Vector2(-30, -382), leaves)
	_bank(Vector2(-53, -374), Vector2(-24, -374), leaves)
	_bank(Vector2(-53, -382), Vector2(-53, -374), leaves)
	_build_jeep(bark)
	_build_forest(bark, leaves)
	_build_trail_stones()


func extend_chase() -> void:
	var dirt := _material(Color(0.18, 0.15, 0.10))
	var leaves := _material(Color(0.10, 0.16, 0.10))
	_trail_south.queue_free()
	_walkable.append_array([CHASE_SPUR, CHASE_TURN, CHASE_CLEARING])
	for area: Rect2 in [CHASE_SPUR, CHASE_TURN, CHASE_CLEARING]:
		_add_ground(area, dirt)
	for edges: Array in [
		[Vector2(-30, -410), Vector2(-20, -410)], [Vector2(-12, -410), Vector2(-6.4, -410)],
		[Vector2(-20, -410), Vector2(-20, -453)], [Vector2(-12, -410), Vector2(-12, -461)],
		[Vector2(-58, -453), Vector2(-20, -453)], [Vector2(-58, -461), Vector2(-12, -461)],
		[Vector2(-75, -449), Vector2(-58, -449)], [Vector2(-58, -449), Vector2(-58, -453)],
		[Vector2(-75, -470), Vector2(-58, -470)], [Vector2(-58, -470), Vector2(-58, -461)],
		[Vector2(-75, -449), Vector2(-75, -470)]]:
		_bank(edges[0], edges[1], leaves)
	var stone := _material(Color(0.44, 0.39, 0.30))
	stone.emission_enabled = true
	stone.emission = Color(0.22, 0.19, 0.13)
	stone.emission_energy_multiplier = 0.55
	for z in range(-406, -462, -8):
		_box(Vector3(-16.8, 0.14, z), Vector3(0.46, 0.28, 0.52), stone, false)
	for x in range(-20, -68, -8):
		_box(Vector3(x, 0.14, -457), Vector3(0.46, 0.28, 0.52), stone, false)


func _add_ground(area: Rect2, material: StandardMaterial3D) -> void:
	var center := area.get_center()
	_ground.append(_box(Vector3(center.x, -0.2, center.y),
		Vector3(area.size.x, 0.4, area.size.y), material))
	for x in range(ceili(area.position.x + 1.0), floori(area.end.x), 2):
		for z in range(ceili(area.position.y + 1.0), floori(area.end.y), 2):
			_recovery_points.append(Vector3(x, 0, z))


func contains_ground(point: Vector3) -> bool:
	var position := to_local(point)
	for area: Rect2 in _walkable:
		if area.has_point(Vector2(position.x, position.z)):
			return true
	return extra_walkable.is_valid() and extra_walkable.call(Vector2(position.x, position.z))


func recovery_position(canister: RigidBody3D, shape: Shape3D, near := Vector3.INF) -> Vector3:
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [canister.get_rid()]
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.exclude = exclude
	query.margin = 0.016
	var nearest := Vector3.INF
	var distance := INF
	var candidates: Array[Vector3] = []
	var origin := near if near.is_finite() else canister.global_position
	var local_canister := to_local(origin)
	for area: Rect2 in _walkable:
		var walkable_margin := area.grow(-0.85)
		var projection := Vector2(local_canister.x, local_canister.z).clamp(walkable_margin.position, walkable_margin.end)
		candidates.append(Vector3(projection.x, 0, projection.y))
	candidates.append_array(_recovery_points)
	for local_point in candidates:
		var point := to_global(local_point)
		var candidate_distance := point.distance_squared_to(origin)
		if candidate_distance >= distance:
			continue
		# Reject the Jeep, motorcycle, walls and anything else covering the walking surface.
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 1.8, point - Vector3.UP * 0.15, 1, exclude)
		var ground := space.intersect_ray(ray)
		if ground.is_empty() or ground.collider not in _ground:
			continue
		query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.30)
		if not space.intersect_shape(query, 1).is_empty():
			continue
		nearest = query.transform.origin
		distance = candidate_distance
	return nearest


func _bank(start: Vector2, end: Vector2, material: StandardMaterial3D) -> StaticBody3D:
	var delta := (end - start).abs()
	var middle := (start + end) * 0.5
	return _box(Vector3(middle.x, 1.25, middle.y), Vector3(delta.x + 0.3, 2.5, delta.y + 0.3), material)


func _build_jeep(rust: StandardMaterial3D) -> void:
	var faded_paint := _material(Color(0.26, 0.18, 0.085))
	var rubber := _material(Color(0.064, 0.069, 0.063))
	var jeep := get_parent().get_node("Jeep") as Marker3D
	var origin := jeep.position
	_box(origin + Vector3(0, 0.61, 0), Vector3(3.65, 0.97, 1.65), faded_paint)
	_box(origin + Vector3(0.92, 1.15, 0), Vector3(1.34, 0.27, 1.56), rust, false)
	_box(origin + Vector3(-0.65, 1.52, 0), Vector3(1.85, 0.25, 1.54), rust)
	for x: float in [-1.25, 0.35]:
		_box(origin + Vector3(x, 1.22, 0), Vector3(0.12, 0.46, 1.5), rust)
		for z: float in [-0.82, 0.82]:
			_box(origin + Vector3(x if x < 0.0 else 1.23, 0.34, z),
				Vector3(0.66, 0.65, 0.26), rubber, false)
	for z: float in [-0.52, 0.52]:
		_box(origin + Vector3(1.85, 0.87, z), Vector3(0.07, 0.25, 0.25), _material(Color(0.38, 0.33, 0.18)), false)


func _build_forest(bark: StandardMaterial3D, leaves: StandardMaterial3D) -> void:
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var bushes: Array[Transform3D] = []
	var random := RandomNumberGenerator.new()
	random.seed = 682
	for z in range(0, -430, -4):
		for side in [-1.0, 1.0]:
			var count := 1 if z > -58 else (2 if z > -180 else 3)
			for index in count:
				var x: float = side * (7.0 + index * 4.5 + random.randf_range(0.0, 2.5))
				var point := Vector3(x, 0, z + random.randf_range(-1.5, 1.5))
				if side < 0.0 and z < -367:
					continue
				_tree(point, random, trunks, crowns)
				bushes.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.7, 0.8, 1.1)), point + Vector3.UP * 0.35))
	for x in range(-54, -7, 3):
		for z in range(-419, -368, 4):
			if x > -22 and x < -10 and z < -409:
				continue
			var point := Vector3(x, 0, z)
			var clear := true
			for area: Rect2 in WALKABLE:
				if area.grow(1.7).has_point(Vector2(x, z)):
					clear = false
					break
			if clear:
				_tree(point, random, trunks, crowns)
	_batch(trunks, bark)
	_batch(crowns, leaves)
	_batch(bushes, leaves)


func _tree(point: Vector3, random: RandomNumberGenerator,
		trunks: Array[Transform3D], crowns: Array[Transform3D]) -> void:
	var height := random.randf_range(3.0, 5.0)
	var width := random.randf_range(1.6, 2.6)
	trunks.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.36, height, 0.40)), point + Vector3.UP * height * 0.5))
	crowns.append(Transform3D(Basis.from_euler(Vector3(0, random.randf() * TAU, 0)).scaled(
		Vector3(width, height * 0.7, width)), point + Vector3.UP * height * 0.94))


func _build_trail_stones() -> void:
	var stone := _material(Color(0.40, 0.36, 0.27))
	stone.emission_enabled = true
	stone.emission = Color(0.18, 0.16, 0.10)
	stone.emission_energy_multiplier = 0.30
	for point: Vector3 in [Vector3(-5.6, 0.3, -405), Vector3(-11, 0.19, -404.4),
		Vector3(-19, 0.19, -404.4), Vector3(-26, 0.19, -401.5), Vector3(-26, 0.19, -392),
		Vector3(-26, 0.19, -383), Vector3(-32, 0.19, -379.7), Vector3(-40, 0.19, -379.7)]:
		_box(point, Vector3(0.42, 0.35, 0.48), stone, false)


func _batch(transforms: Array[Transform3D], material: StandardMaterial3D) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	mesh.material = material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = transforms.size()
	for index in transforms.size():
		instances.set_instance_transform(index, transforms[index])
	var visual := MultiMeshInstance3D.new()
	visual.multimesh = instances
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)


func _box(center: Vector3, size: Vector3, material: StandardMaterial3D, solid := true) -> StaticBody3D:
	var model := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	model.mesh = mesh
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not solid:
		model.position = center
		add_child(model)
		return null
	var body := StaticBody3D.new()
	body.position = center
	body.add_child(model)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material
