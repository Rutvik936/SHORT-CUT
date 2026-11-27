extends Node3D
## The approved landforms and road formations share one rendered and collidable mesh.

const Layout := preload("res://scripts/chapters/ghat_layout.gd")
const BOUNDS := Layout.BOUNDS
const STEP := 0.5
const PORTS := Layout.PORTS
const PARKING := Layout.PARKING
const ROAD_KEYS := ["Arrival", "A", "B", "C", "Footpath"]

var terrain: Node3D
var surface: StaticBody3D
var roads: Array[PackedVector3Array] = []
var relief_areas: Array[Rect2] = []
var heights := PackedFloat32Array()
var margins := PackedFloat32Array()
var road_levels := PackedFloat32Array()
var road_types := PackedInt32Array()
var grid := Vector2i(233, 321)
var edge := PackedVector2Array()
var rock_mesh := SphereMesh.new()
var rock_shape: ConvexPolygonShape3D

func build(owner_terrain: Node3D) -> void:
	terrain = owner_terrain
	terrain.add_child(self)
	edge = _rounded_edge()
	for knots: Array in Layout.ROADS:
		roads.append(_spline(knots))
	_build_surface()
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 3
	rock_shape = rock_mesh.create_convex_shape()
	_build_landmarks()
	_build_forest()
	_build_ridges()

func _spline(knots: Array) -> PackedVector3Array:
	var t: Array[float] = [0.0]
	var plan := PackedVector3Array()
	for knot: Vector3 in knots:
		plan.append(Vector3(knot.x, 0, knot.z))
	for index in range(1, plan.size()):
		t.append(t[-1] + plan[index - 1].distance_to(plan[index]))
	var forward := PackedVector3Array()
	for index in range(1, knots.size()):
		forward.append((knots[index] - knots[index - 1]) / (t[index] - t[index - 1]))
	var slopes := PackedVector3Array()
	for index in knots.size():
		var tangent := Vector3.ZERO
		for axis in [0, 2]:
			if index == 0:
				tangent[axis] = _end_slope(t[1] - t[0], t[2] - t[1], forward[0][axis], forward[1][axis])
			elif index == knots.size() - 1:
				tangent[axis] = _end_slope(t[-1] - t[-2], t[-2] - t[-3], forward[-1][axis], forward[-2][axis])
			elif forward[index - 1][axis] * forward[index][axis] > 0:
				var a := t[index] - t[index - 1]
				var b := t[index + 1] - t[index]
				var w1 := 2.0 * b + a
				var w2 := b + 2.0 * a
				tangent[axis] = (w1 + w2) / (w1 / forward[index - 1][axis] + w2 / forward[index][axis])
		slopes.append(tangent)
	var result := PackedVector3Array()
	var marks: Array[int] = []
	for index in forward.size():
		marks.append(result.size())
		var span := t[index + 1] - t[index]
		var count := ceili(span / 0.24)
		for step in count:
			var u := float(step) / count
			var u2 := u * u
			var u3 := u2 * u
			result.append(knots[index] * (2.0 * u3 - 3.0 * u2 + 1.0) + slopes[index] * span * (u3 - 2.0 * u2 + u)
				+ knots[index + 1] * (3.0 * u2 - 2.0 * u3) + slopes[index + 1] * span * (u3 - u2))
	result.append(knots[-1])
	marks.append(result.size() - 1)
	_apply_formation_levels(result, knots, marks)
	return result

func _apply_formation_levels(path: PackedVector3Array, knots: Array, marks: Array[int]) -> void:
	var lengths: Array[float] = [0.0]
	for index in range(1, path.size()):
		lengths.append(lengths[-1] + Vector2(path[index].x - path[index - 1].x, path[index].z - path[index - 1].z).length())
	var grades: Array[float] = []
	for index in knots.size() - 1:
		grades.append((knots[index + 1].y - knots[index].y) / (lengths[marks[index + 1]] - lengths[marks[index]]))
	var tangents: Array[float] = []
	for index in knots.size():
		var tangent := 0.0
		if index == 0:
			tangent = _end_slope(lengths[marks[1]], lengths[marks[2]] - lengths[marks[1]], grades[0], grades[1])
		elif index == knots.size() - 1:
			tangent = _end_slope(lengths[marks[-1]] - lengths[marks[-2]], lengths[marks[-2]] - lengths[marks[-3]], grades[-1], grades[-2])
		elif grades[index - 1] * grades[index] > 0:
			var a := lengths[marks[index]] - lengths[marks[index - 1]]
			var b := lengths[marks[index + 1]] - lengths[marks[index]]
			tangent = 3.0 * (a + b) / ((2.0 * b + a) / grades[index - 1] + (b + 2.0 * a) / grades[index])
		tangents.append(tangent)
	for index in grades.size():
		var start := lengths[marks[index]]
		var span := lengths[marks[index + 1]] - start
		for n in range(marks[index], marks[index + 1]):
			var u := (lengths[n] - start) / span
			var u2 := u * u
			var u3 := u2 * u
			var sample := path[n]
			sample.y = (knots[index].y * (2.0 * u3 - 3.0 * u2 + 1.0) + tangents[index] * span * (u3 - 2.0 * u2 + u)
				+ knots[index + 1].y * (3.0 * u2 - 2.0 * u3) + tangents[index + 1] * span * (u3 - u2))
			path[n] = sample

func _end_slope(a: float, b: float, first: float, second: float) -> float:
	var guess := ((2.0 * a + b) * first - a * second) / (a + b)
	if signf(guess) != signf(first):
		return 0.0
	if signf(first) != signf(second) and absf(guess) > absf(3.0 * first):
		return 3.0 * first
	return guess

func _cell(point: Vector2) -> Vector2:
	return (point - Vector2(BOUNDS.position)) / STEP

func _coordinate(x: int, z: int) -> Vector2:
	return Vector2(BOUNDS.position) + Vector2(x, z) * STEP

func _flat_index(x: int, z: int) -> int:
	return z * grid.x + x

func _draw_formation(center: Vector3, radius: float, type: int) -> void:
	var point := Vector2(center.x, center.z)
	var local := _cell(point)
	var reach := ceili(radius / STEP)
	for z in range(maxi(0, floori(local.y) - reach), mini(grid.y, ceili(local.y) + reach + 1)):
		for x in range(maxi(0, floori(local.x) - reach), mini(grid.x, ceili(local.x) + reach + 1)):
			var margin := radius - _coordinate(x, z).distance_to(point)
			var index := _flat_index(x, z)
			if margin > margins[index]:
				margins[index] = margin
				road_levels[index] = center.y
				road_types[index] = type

func _sample_road(point: Vector2, route: int) -> Vector3:
	var distance := INF
	var nearest := Vector3.ZERO
	for candidate: Vector3 in roads[route]:
		var change := point.distance_squared_to(Vector2(candidate.x, candidate.z))
		if change < distance:
			nearest = candidate
			distance = change
	return nearest

func _prepare_formations() -> void:
	var count := grid.x * grid.y
	margins.resize(count)
	margins.fill(-INF)
	road_levels.resize(count)
	road_types.resize(count)
	for route in roads.size():
		for spot: Vector3 in roads[route]:
			var radius := float(Layout.WIDTHS[route]) / 2.0
			_draw_formation(spot, radius + 4.4, route + 1)
			if fmod(absf(spot.z) * 4.0, 6.0) < 0.9:
				terrain._recovery_points.append(spot)
	var shoulder := PARKING.get_center()
	var parking_grade := _sample_road(shoulder, 0)
	_draw_pocket(shoulder, PARKING.size, parking_grade.y, 0)
	_join_pocket(shoulder, parking_grade, parking_grade.y)
	for index in Layout.CLEARINGS.size():
		var pocket: Array = Layout.CLEARINGS[index]
		var foot: Vector3 = _sample_road(pocket[0], index + 2)
		var floor := foot.y
		_draw_pocket(pocket[0], pocket[1] * 2.0, floor, pocket[2])
		_join_pocket(pocket[0], foot, floor)
	for index in Layout.RELIEF.size():
		var pocket: Array = Layout.RELIEF[index]
		var foot: Vector3 = _sample_road(pocket[0], 2 if index == 0 else 4)
		var floor := foot.y
		relief_areas.append(Rect2(Vector2(pocket[0]) - Vector2(pocket[1]) * 0.5, pocket[1]))
		_draw_pocket(pocket[0], pocket[1], floor, pocket[2])
		_join_pocket(pocket[0], foot, floor)

func _draw_pocket(center: Vector2, size: Vector2, level: float, angle: float) -> void:
	var radius := size * 0.5
	var box := ceili((maxf(radius.x, radius.y) + 4.4) / STEP)
	var local := _cell(center)
	for z in range(maxi(0, floori(local.y) - box), mini(grid.y, ceili(local.y) + box + 1)):
		for x in range(maxi(0, floori(local.x) - box), mini(grid.x, ceili(local.x) + box + 1)):
			var offset := (_coordinate(x, z) - center).rotated(deg_to_rad(angle))
			var margin := (1.0 - (offset / radius).length()) * minf(radius.x, radius.y) + 4.4
			var index := _flat_index(x, z)
			if margin > margins[index]:
				margins[index] = margin
				road_levels[index] = level
				road_types[index] = 6

func _join_pocket(center: Vector2, closest: Vector3, level: float) -> void:
	var start := Vector3(center.x, level, center.y)
	var steps := maxi(1, ceili(start.distance_to(closest) / 0.24))
	for index in steps:
		_draw_formation(start.lerp(closest, float(index) / steps), 5.75, 6)

func _landforms(point: Vector2) -> float:
	var depth := -point.y
	var height := 0.038 * (depth - 1464.0) + 0.45 * sin((point.x + 8.0) * 0.075) * sin((depth - 1450.0) * 0.075)
	for hills: Array in [Layout.HILLS, Layout.GULLIES]:
		for spec: Array in hills:
			var relative := (point - Vector2(spec[0])).rotated(deg_to_rad(spec[3])) / Vector2(spec[2])
			height += float(spec[1]) * exp(-0.5 * relative.length_squared())
	return height

func _seam_local(point: Vector2) -> Vector3:
	for port: Vector3 in PORTS:
		if absf(point.x - port.x) < 12 and absf(point.y - port.z) < 17:
			return port
	return Vector3.INF

func _local_cut_height(port: Vector3, point: Vector2, height: float) -> float:
	var delta := point - Vector2(port.x, port.z)
	var radius := Vector2((delta.x + 0.65) / 7.9, delta.y / 12.5).length()
	var center: Vector3 = _cut_center(delta.y)
	var bank := 2.1 * smoothstep(2.8, 7.2, absf(delta.x - center.x))
	return lerpf(height, port.y + center.y + bank, 1.0 - smoothstep(0.70, 1.30, radius))

func _cut_center(z: float) -> Vector3:
	# All terminals and the receiving cut share the same horizontal section near the seam.
	var points := Layout.CUT
	var x := float(points[0].x)
	for index in range(1, points.size()):
		if z >= points[index].y:
			x = lerpf(points[index - 1].x, points[index].x,
				clampf(inverse_lerp(points[index - 1].y, points[index].y, z), 0.0, 1.0))
			break
		x = points[index].x
	return Vector3(x, -0.018 * z, z)

func _outer_bank(point: Vector2) -> float:
	if point.y > -1444 and point.x > -14 and point.x < 11:
		return 0.0
	if Geometry2D.is_point_in_polygon(point, edge):
		return 0.0
	var minimum := INF
	for index in edge.size():
		var closest := Geometry2D.get_closest_point_to_segment(point, edge[index], edge[(index + 1) % edge.size()])
		minimum = minf(minimum, point.distance_squared_to(closest))
	var distance := sqrt(minimum)
	var local_relief := 6.2 + 1.45 * sin(point.x * 0.10 + point.y * 0.084)
	return local_relief * smoothstep(0.0, 6.4, distance)

func _rounded_edge() -> PackedVector2Array:
	var rounded := PackedVector2Array()
	for index in Layout.EDGE.size():
		var start: Vector2 = Layout.EDGE[index]
		var next: Vector2 = Layout.EDGE[(index + 1) % Layout.EDGE.size()]
		rounded.append(start.lerp(next, 0.19))
		rounded.append(start.lerp(next, 0.81))
	return rounded

func _vertex_height(point: Vector2, index: int) -> float:
	var height := _landforms(point) + _outer_bank(point)
	var port := _seam_local(point)
	if port != Vector3.INF:
		height = _local_cut_height(port, point, height)
	var blend := smoothstep(0.0, 4.4, margins[index])
	height = lerpf(height, road_levels[index], blend)
	if port != Vector3.INF:
		var section := _cut_center(point.y - port.z)
		var across := absf(point.x - port.x - section.x)
		var lock := (1.0 - smoothstep(7.0, 9.0, absf(section.z))) * (1.0 - smoothstep(4.8, 7.0, across))
		height = lerpf(height, port.y + section.y + 2.1 * smoothstep(Layout.SEAM_WIDTH * 0.5, 5.65, across), lock)
	if point.y > -1442.5 and point.x > -8.1 and point.x < 8.1:
		height *= smoothstep(-1440.0, -1442.5, point.y)
	return height

func walkable(point: Vector2) -> bool:
	var sample := Vector2i(_cell(point).round())
	return Rect2i(Vector2i.ZERO, grid).has_point(sample) and margins[_flat_index(sample.x, sample.y)] >= 3.9

func grade(point: Vector2) -> float:
	var local := _cell(point).clamp(Vector2.ZERO, Vector2(grid) - Vector2(1.001, 1.001))
	var corner := Vector2i(local.floor())
	var part := local - Vector2(corner)
	var index := _flat_index(corner.x, corner.y)
	var east := heights[index + 1]
	var south := heights[index + grid.x]
	if part.x + part.y <= 1.0:
		var base := heights[index]
		return base + (east - base) * part.x + (south - base) * part.y
	var far := heights[index + grid.x + 1]
	return far + (south - far) * (1.0 - part.x) + (east - far) * (1.0 - part.y)

func _ground_color(point: Vector2, index: int, steepness: float) -> Color:
	var color := Color(0.125, 0.168, 0.131).lerp(Color(0.237, 0.237, 0.214), smoothstep(0.35, 1.05, steepness))
	var port := _seam_local(point)
	var color_point := point
	if port != Vector3.INF and absf(point.y - port.z) < 7.75:
		color_point -= Vector2(port.x, port.z)
		color = Color(0.167, 0.196, 0.168)
	var road_color := Color(0.24, 0.253, 0.263)
	if road_types[index] >= 5:
		road_color = Color(0.26, 0.226, 0.16)
	color = color.lerp(road_color, smoothstep(3.65, 4.65, margins[index]))
	var grain := sin(color_point.x * 2.57 + color_point.y * 1.31) * cos(color_point.y * 2.19)
	return color * (1.0 + grain * 0.095)

func _build_surface() -> void:
	_prepare_formations()
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for z in grid.y:
		for x in grid.x:
			var point := _coordinate(x, z)
			var height := _vertex_height(point, _flat_index(x, z))
			heights.append(height)
			vertices.append(Vector3(point.x, height, point.y))
	for z in grid.y:
		for x in grid.x:
			var lo := Vector2i(maxi(0, x - 1), maxi(0, z - 1))
			var hi := Vector2i(mini(grid.x - 1, x + 1), mini(grid.y - 1, z + 1))
			var dx := (heights[_flat_index(hi.x, z)] - heights[_flat_index(lo.x, z)]) / ((hi.x - lo.x) * STEP)
			var dz := (heights[_flat_index(x, hi.y)] - heights[_flat_index(x, lo.y)]) / ((hi.y - lo.y) * STEP)
			normals.append(Vector3(-dx, 1.0, -dz).normalized())
			colors.append(_ground_color(_coordinate(x, z), _flat_index(x, z), Vector2(dx, dz).length()))
	for z in grid.y - 1:
		for x in grid.x - 1:
			var index := _flat_index(x, z)
			indices.append_array([index, index + 1, index + grid.x, index + 1, index + grid.x + 1, index + grid.x])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.65
	material.emission_enabled = true
	material.emission = Color(0.04, 0.044, 0.041)
	mesh.surface_set_material(0, material)
	surface = StaticBody3D.new()
	surface.name = "GhatSurface"
	add_child(surface)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	surface.add_child(collision)
	terrain._ground.append(surface)
	terrain.extra_walkable = walkable

func standing_position(point: Vector2) -> Vector3:
	return Vector3(point.x, grade(point), point.y)

func _rock(point: Vector2, size: Vector3, yaw: float, material: StandardMaterial3D, y := INF) -> void:
	var rock := StaticBody3D.new()
	rock.position = Vector3(point.x, grade(point) + size.y * 0.28 if is_inf(y) else y, point.y)
	add_child(rock)
	rock.rotation.y = yaw
	var visual := MeshInstance3D.new()
	visual.mesh = rock_mesh
	visual.material_override = material
	visual.scale = size
	rock.add_child(visual)
	var hull := rock_shape.duplicate() as ConvexPolygonShape3D
	var points := hull.points
	for index in points.size():
		points[index] *= size
	hull.points = points
	var collision := CollisionShape3D.new()
	collision.shape = hull
	rock.add_child(collision)

func _build_landmarks() -> void:
	var stone: StandardMaterial3D = terrain._material(Color(0.40, 0.44, 0.43))
	stone.emission_enabled = true
	stone.emission = Color(0.047, 0.050, 0.046)
	var basalt: StandardMaterial3D = terrain._material(Color(0.23, 0.25, 0.225))
	basalt.emission_enabled = true
	basalt.emission = Color(0.035, 0.043, 0.038)
	var wood: StandardMaterial3D = terrain._material(Color(0.28, 0.19, 0.105))
	for port: Vector3 in PORTS:
		for rock: Array in [
			[Vector3(-4.6, 1.90, -2.8), Vector3(4.0, 6.1, 6.1), 0.25],
			[Vector3(4.2, 1.96, 0.2), Vector3(3.7, 6.3, 6.2), -0.20],
			[Vector3(-6.2, 1.67, 5.0), Vector3(4.6, 5.2, 6.7), 0.36],
			[Vector3(3.36, 1.32, -6.2), Vector3(3.9, 4.2, 6.3), -0.60],
			[Vector3(-7.2, 1.20, -8.6), Vector3(4.2, 4.1, 5.4), 0.20],
			[Vector3(-0.70, 3.32, -9.5), Vector3(4.5, 8.9, 4.7), 0.34],
			[Vector3(-0.72, 3.16, 9.5), Vector3(5.0, 8.5, 4.9), -0.35],
			[Vector3(-5.85, 2.30, 1.0), Vector3(3.5, 5.8, 5.0), 0.21],
			[Vector3(6.5, 3.67, -6.8), Vector3(6.8, 9.6, 7.2), -0.19],
			[Vector3(-9.0, 2.82, 8.3), Vector3(5.2, 7.7, 5.9), 0.27],
		]:
			var p: Vector3 = port + Vector3(rock[0])
			_rock(Vector2(p.x, p.z), rock[1], rock[2], basalt, p.y)
	for point: Vector2 in [Layout.LANDMARK + Vector2(0.58, -1.45), Layout.LANDMARK + Vector2(1.65, -2.45)]:
		_rock(point, Vector3(2.7, 1.65, 2.25), 0.38, stone)
	_rock(Layout.BLUFF, Vector3(6.0, 4.7, 6.0), 0.31, basalt)
	# Organic outcrops on the inside of the bend screen the next junction.
	_rock(Vector2(23.7, -1527.5), Vector3(6.4, 5.2, 7.0), -0.22, basalt)
	_rock(Vector2(24.2, -1534.0), Vector3(4.1, 5.3, 5.1), 0.31, basalt)
	_rock(Vector2(10.8, -1502.0), Vector3(4.0, 4.5, 5.2), 0.42, basalt)
	_rock(Vector2(25.9, -1547.2), Vector3(3.5, 3.8, 4.6), 0.58, basalt)
	_rock(Vector2(12.8, -1551.0), Vector3(3.0, 3.6, 4.4), 0.41, basalt)
	_rock(Vector2(13.9, -1554.6), Vector3(4.3, 7.8, 4.2), -0.23, basalt)
	for index in 3:
		var tip := Layout.ROADS[index + 1][-1] as Vector3
		var point := Vector2(tip.x - 0.7, tip.z - 1.8)
		_rock(point, Vector3(6.1, 4.65, 2.85), 0.35, basalt)
	_rock(Layout.ONWARD + Vector2(0.0, -2.25), Vector3(4.8, 3.3, 2.7), 0.17, basalt)
	var tree := standing_position(Layout.TIMBER_MARKER)
	terrain._box(tree + Vector3.UP, Vector3(0.67, 2.0, 0.71), wood)
	var limb: StaticBody3D = terrain._box(tree + Vector3(1.65, 0.45, -0.7), Vector3(3.9, 0.52, 0.61), wood)
	limb.rotation.y = 0.44
	var pole := standing_position(Layout.POLE + Vector2(-1.4, 0.0))
	terrain._box(pole + Vector3.UP * 1.9, Vector3(0.25, 3.8, 0.25), wood)
	terrain._box(pole + Vector3.UP * 3.45, Vector3(1.32, 0.17, 0.21), wood, false)

func _build_forest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4509
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	for port: Vector3 in PORTS:
		rng.seed = 4651
		for local: Vector3 in [Vector3(-4.8, 0.55, -5.0), Vector3(4.25, 0.62, -2.65),
				Vector3(-6.1, 0.60, 2.1), Vector3(2.5, 0.54, 6.45)]:
			terrain._tree(port + local, rng, trunks, crowns)
	for patch: Array in Layout.FORESTS:
		for index in 67:
			var center: Vector2 = patch[0]
			var radius: Vector2 = patch[1]
			var point := center + radius * Vector2(rng.randfn(0, 0.49), rng.randfn(0, 0.49))
			if not Rect2(BOUNDS).grow(-1.5).has_point(point) or walkable(point) or _seam_local(point) != Vector3.INF:
				continue
			var base := standing_position(point) - Vector3.UP * 0.14
			terrain._tree(base, rng, trunks, crowns)
			if index % 3 == 0:
				shrubs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.95, 1.1, 1.55)), base + Vector3.UP * 0.40))
	terrain._batch(trunks, terrain._material(Color(0.19, 0.145, 0.10)))
	_foliage(crowns, Color(0.138, 0.239, 0.158))
	_foliage(shrubs, Color(0.11, 0.194, 0.117))

func _foliage(poses: Array[Transform3D], color: Color) -> void:
	var leaves := SphereMesh.new()
	leaves.radial_segments = 6
	leaves.rings = 3
	leaves.material = terrain._material(color)
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = leaves
	instances.instance_count = poses.size()
	for index in poses.size():
		instances.set_instance_transform(index, poses[index])
	var visual := MultiMeshInstance3D.new()
	visual.multimesh = instances
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)

func _build_ridges() -> void:
	for layer in 3:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var material: StandardMaterial3D = terrain._material(Color(0.128, 0.174, 0.181).lightened(layer * 0.027))
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		tool.set_material(material)
		var previous := Vector3.ZERO
		for index in 54:
			var angle := lerpf(-0.92, 2.76, index / 53.0)
			var span := 110.0 + layer * 43.0
			var ridge := Vector3(cos(angle) * span,
				14.0 + 6.2 * sin(angle * 9.5 + layer) + 3.7 * sin(angle * 17.0 - layer),
				-1510.0 - sin(angle) * span)
			if index > 0:
				for vertex: Vector3 in [previous, ridge, ridge - Vector3.UP * 40.0,
						previous, ridge - Vector3.UP * 40.0, previous - Vector3.UP * 40.0]:
					tool.add_vertex(vertex)
			previous = ridge
		tool.generate_normals()
		var visual := MeshInstance3D.new()
		visual.mesh = tool.commit()
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(visual)
