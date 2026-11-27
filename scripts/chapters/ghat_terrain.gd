extends Node3D
## One local-height surface supplies both the visible ground and collision.

const MAIN := [Vector2(0, -1440), Vector2(0, -1500), Vector2(0, -1537), Vector2(2, -1547),
	Vector2(6, -1554), Vector2(13, -1559), Vector2(22, -1562), Vector2(33, -1563), Vector2(39.5, -1561)]
const TIMBER := [Vector2(10, -1533), Vector2(18, -1532), Vector2(26, -1535),
	Vector2(33, -1533), Vector2(39.5, -1530)]
const VALLEY := [Vector2(10, -1512), Vector2(18, -1512), Vector2(26, -1509),
	Vector2(33, -1509), Vector2(39.5, -1515)]
const OUTER := [Vector2(39.5, -1515), Vector2(39.5, -1575)]
const FOOTPATH := [Vector2(-4, -1543), Vector2(-11, -1543), Vector2(-16, -1546), Vector2(-21, -1552),
	Vector2(-28, -1556), Vector2(-36, -1553)]
const ROADS := [MAIN, TIMBER, VALLEY, OUTER, FOOTPATH]
const RADII := [4.65, 3.95, 4.1, 4.4, 1.8]
const RETURN_CUT := Rect2(12, -1498, 29, 8)
const SOURCE_CUT := Rect2(12, -1578, 32, 8)
const FLAT_ROAD := Rect2(-8, -1547, 16, 107)
const SHOULDER := Rect2(7, -1561, 7.0, 112)
const RELIEF_TURNOUT := Rect2(3, -1561, 12, 13)
const CLEARINGS := [Vector2(23, -1526), Vector2(30, -1503)]
const BOUNDS := Rect2i(-56, -1600, 116, 160)

var terrain: Node3D
var surface: StaticBody3D

func build(owner_terrain: Node3D) -> void:
	terrain = owner_terrain
	terrain.add_child(self)
	_build_surface()
	_build_rocks_and_landmarks()
	_build_forest()
	_build_mountains()

func walkable(point: Vector2) -> bool:
	return BOUNDS.has_point(Vector2i(floori(point.x), floori(point.y))) and _clearance(point) >= 0

func _clearance(point: Vector2) -> float:
	var inside := -INF
	for area: Rect2 in [FLAT_ROAD, SHOULDER, RELIEF_TURNOUT, RETURN_CUT, SOURCE_CUT]:
		var bounds := (point - area.get_center()).abs() - area.size * 0.5
		inside = maxf(inside, -maxf(bounds.x, bounds.y))
	for index in ROADS.size():
		inside = maxf(inside, RADII[index] - _road_distance(point, ROADS[index]))
	for clearing: Vector2 in CLEARINGS:
		inside = maxf(inside, 5.7 - point.distance_to(clearing))
	# Match the immediate sidewalls of both cuts as well as the centre of the road.
	if point.x >= 17.0 and point.x <= 36.0 and _cut_distance(point) < 9.0:
		inside = 4.0 - _cut_distance(point)
	return inside

func _road_distance(point: Vector2, line: Array) -> float:
	var nearest := INF
	for i in range(1, line.size()):
		var closest := Geometry2D.get_closest_point_to_segment(point, line[i - 1], line[i])
		nearest = minf(nearest, point.distance_squared_to(closest))
	return sqrt(nearest)

func _cut_distance(point: Vector2) -> float:
	return minf(absf(point.y + 1494), absf(point.y + 1574))

func _bump(point: Vector2, center: Vector2, radius: float) -> float:
	return 1.0 - smoothstep(0.0, radius, point.distance_to(center))

func grade(point: Vector2) -> float:
	if point.x >= 12 and point.x <= 44 and _cut_distance(point) <= 6:
		return 0.0
	var hillward := smoothstep(14.0, 20.0, point.x)
	var slopes := -1.85 * _bump(point, Vector2(29, -1510), 19)
	slopes += 1.35 * _bump(point, Vector2(25, -1535), 16)
	slopes += 1.8 * _bump(point, Vector2(23, -1562), 17)
	var trail_rise := 3.55 * smoothstep(8.0, 37.0, -point.x) * _bump(point, Vector2(-31, -1554), 27)
	return hillward * slopes + trail_rise

func height_at(point: Vector2) -> float:
	var rise := maxf(0, -_clearance(point))
	var form := 10.0 + 4.7 * sin(point.x * 0.14 + point.y * 0.037) * cos(point.y * 0.089)
	if point.x >= 43 and absf(point.y + 1513) < 13:
		form = minf(form, 4.2 + absf(point.y + 1513) * 0.28)
	if point.x >= 16 and point.x <= 37 and _cut_distance(point) <= 9:
		form = 8.8
	return grade(point) + minf(form, rise * 1.95)

func _build_surface() -> void:
	var size := BOUNDS.size + Vector2i.ONE
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for row in size.y:
		for column in size.x:
			var point := Vector2(BOUNDS.position + Vector2i(column, row))
			var height := height_at(point)
			vertices.append(Vector3(point.x, height, point.y))
			colors.append(_ground_color(point, height))
	for row in size.y:
		for column in size.x:
			var left := maxi(0, column - 1)
			var right := mini(size.x - 1, column + 1)
			var near := maxi(0, row - 1)
			var far := mini(size.y - 1, row + 1)
			var dx := (vertices[row * size.x + right].y - vertices[row * size.x + left].y) / (right - left)
			var dz := (vertices[far * size.x + column].y - vertices[near * size.x + column].y) / (far - near)
			normals.append(Vector3(-dx, 1.0, -dz).normalized())
	for row in BOUNDS.size.y:
		for column in BOUNDS.size.x:
			var start := row * size.x + column
			indices.append_array([start, start + 1, start + size.x, start + 1, start + size.x + 1, start + size.x])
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
	material.roughness = 0.57
	material.emission_enabled = true
	material.emission = Color(0.033, 0.041, 0.041)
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
	for line: Array in ROADS:
		for point: Vector2 in line:
			terrain._recovery_points.append(Vector3(point.x, grade(point), point.y))

func _ground_color(point: Vector2, height: float) -> Color:
	var crisp := 0.5 + 0.5 * sin(point.x * 2.3 + point.y * 1.5) * cos(point.y * 1.9)
	if point.x >= 12 and _cut_distance(point) < 8:
		crisp = 0.5 + 0.5 * sin(point.x * 2.3 + _cut_distance(point) * 1.5)
	var margin := _clearance(point)
	if margin < -0.35:
		return Color(0.095, 0.13, 0.115).lerp(Color(0.21, 0.227, 0.22), clampf(crisp * 0.68 + height * 0.025, 0, 1))
	var distance := _cut_distance(point) if point.x >= 12 and _cut_distance(point) < 4 else INF
	for index in ROADS.size():
		distance = minf(distance, _road_distance(point, ROADS[index]) / RADII[index] * 4)
	var dirt := Color(0.205, 0.224, 0.232).lerp(Color(0.15, 0.171, 0.147), smoothstep(2.8, 4.3, distance))
	return dirt * (0.9 + 0.18 * crisp)

func _build_rocks_and_landmarks() -> void:
	var stone: StandardMaterial3D = terrain._material(Color(0.36, 0.42, 0.45))
	stone.emission_enabled = true
	stone.emission = Color(0.031, 0.041, 0.049)
	var basalt: StandardMaterial3D = terrain._material(Color(0.19, 0.24, 0.215))
	var moss: StandardMaterial3D = terrain._material(Color(0.15, 0.245, 0.17))
	var bark: StandardMaterial3D = terrain._material(Color(0.24, 0.18, 0.13))
	for depth: float in [-1494, -1574]:
		_cut_arch(depth, basalt, stone)
	_rock(Vector2(10.6, -1488), Vector3(2.5, 1.45, 1.5), 0.18, stone)
	_rock(Vector2(12.15, -1488.9), Vector3(1.05, 0.7, 0.9), 0.55, moss)
	_rock(Vector2(9.10, -1487.15), Vector3(0.85, 0.6, 0.76), -0.4, stone)
	# Rocks screen the uphill path to the west. The paving line continues around the main bend.
	_rock(Vector2(-6.7, -1538.8), Vector3(3.5, 3.15, 3.8), -0.32, basalt)
	_rock(Vector2(-9.0, -1546.9), Vector3(3.3, 2.2, 2.7), 0.39, moss)
	_rock(Vector2(14, -1554.6), Vector3(3.7, 3.1, 2.7), 0.22, stone)
	_rock(Vector2(20, -1557.8), Vector3(2.4, 2.65, 2.3), -0.3, basalt)
	_rock(Vector2(24, -1566.3), Vector3(3.2, 3.5, 3.15), 0.31, moss)
	_box_at(Vector2(16.5, -1556.25), Vector3(0.65, 1.1, 0.48), stone, 0.12)
	_box_at(Vector2(17, -1530), Vector3(0.86, 2.6, 0.7), bark, -0.12)
	_box_at(Vector2(20, -1530), Vector3(5.2, 0.58, 0.63), bark, 0.2)
	_box_at(Vector2(18, -1528.35), Vector3(1.85, 0.33, 0.41), bark, -0.41)
	_box_at(Vector2(23.6, -1524), Vector3(1.08, 0.66, 0.74), stone, 0.25)
	_box_at(Vector2(26.8, -1505.45), Vector3(0.28, 4.8, 0.28), bark, 0.14)
	terrain._box(Vector3(26.8, _mesh_height(Vector2(26.8, -1505.45)) + 4.43, -1505.45),
		Vector3(1.85, 0.16, 0.21), bark, false)

func _cut_arch(depth: float, basalt: StandardMaterial3D, stone: StandardMaterial3D) -> void:
	# Both sections use the same local rocks, roof and texture phase and fit the same player and bike volumes.
	for x: float in [14, 19, 24, 29, 34, 38]:
		var roof: StaticBody3D = terrain._box(Vector3(x, 3.94, depth), Vector3(5.8, 1.45, 8.8), basalt)
		roof.rotation.y = 0.055 * sin(x)
	_box_at(Vector2(19, depth - 3.25), Vector3(3.3, 2.1, 1.9), stone, 0)
	_box_at(Vector2(31, depth + 3.25), Vector3(3.3, 2.1, 1.9), stone, 0)
	_box_at(Vector2(16.4, depth - 1.3), Vector3(0.92, 3.25, 5.45), basalt, 0)
	_box_at(Vector2(12.9, depth + 2.2), Vector3(0.92, 3.22, 3.65), basalt, 0)
	_box_at(Vector2(36.7, depth + 1.45), Vector3(0.9, 3.21, 5.15), basalt, 0)
	# Vertical stone skirts close views above the banks without adding invisible collision.
	for side: float in [-1, 1]:
		terrain._box(Vector3(25.5, 2.06, depth + side * 4.15), Vector3(24, 4.12, 0.54), basalt)

func _box_at(point: Vector2, size: Vector3, material: StandardMaterial3D, yaw: float) -> StaticBody3D:
	var base := grade(point) if _cut_distance(point) <= 6.0 and point.x >= 12.0 else _mesh_height(point)
	var body: StaticBody3D = terrain._box(Vector3(point.x, base + size.y * 0.5 - 0.06, point.y), size, material)
	body.rotation.y = yaw
	return body

func _rock(point: Vector2, size: Vector3, yaw: float, material: StandardMaterial3D) -> void:
	var geometry := SphereMesh.new()
	geometry.radial_segments = 7
	geometry.rings = 3
	geometry.material = material
	var rock := StaticBody3D.new()
	rock.position = Vector3(point.x, _mesh_height(point) + size.y * 0.33, point.y)
	add_child(rock)
	rock.rotation.y = yaw
	var visual := MeshInstance3D.new()
	visual.mesh = geometry
	visual.scale = size
	rock.add_child(visual)
	var collision := CollisionShape3D.new()
	var hull := geometry.create_convex_shape()
	var points := hull.points
	for index in points.size():
		points[index] *= size
	hull.points = points
	collision.shape = hull
	rock.add_child(collision)

func _mesh_height(point: Vector2) -> float:
	# Use the same diagonal interpolation as the ground triangles for prop placement.
	var corner := point.floor()
	var fraction := point - corner
	var east := height_at(corner + Vector2.RIGHT)
	var south := height_at(corner + Vector2.DOWN)
	if fraction.x + fraction.y <= 1.0:
		var base := height_at(corner)
		return base + (east - base) * fraction.x + (south - base) * fraction.y
	var far := height_at(corner + Vector2.ONE)
	return far + (south - far) * (1.0 - fraction.x) + (east - far) * (1.0 - fraction.y)

func _build_forest() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 944
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	for index in 360:
		var point := Vector2(random.randf_range(-50, 55), random.randf_range(-1589, -1443))
		var margin := _clearance(point)
		if margin > -0.6 or (_cut_distance(point) < 9 and point.x > 11 and point.x < 45):
			continue
		var base := Vector3(point.x, _mesh_height(point) - 0.18, point.y)
		terrain._tree(base, random, trunks, crowns)
		if index % 3 == 0:
			var adjacent := point + Vector2(0.38, 0.48)
			terrain._tree(Vector3(adjacent.x, _mesh_height(adjacent) - 0.18, adjacent.y), random, trunks, crowns)
	terrain._batch(trunks, terrain._material(Color(0.185, 0.155, 0.13)))
	var foliage := SphereMesh.new()
	foliage.radial_segments = 7
	foliage.rings = 3
	var leaves: StandardMaterial3D = terrain._material(Color(0.12, 0.22, 0.153))
	leaves.emission_enabled = true
	leaves.emission = Color(0.012, 0.024, 0.016)
	foliage.material = leaves
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = foliage
	batch.instance_count = crowns.size()
	for index in crowns.size():
		batch.set_instance_transform(index, crowns[index])
	var canopy := MultiMeshInstance3D.new()
	canopy.multimesh = batch
	canopy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(canopy)

func _build_mountains() -> void:
	var colors := [Color(0.086, 0.105, 0.141), Color(0.067, 0.086, 0.119)]
	for index in 12:
		var peak := PrismMesh.new()
		peak.size = Vector3(53 + 23 * sin(index * 2.3), 23 + 13 * cos(index * 1.7), 35)
		var slate: StandardMaterial3D = terrain._material(colors[index % colors.size()])
		slate.emission_enabled = true
		slate.emission = colors[index % colors.size()] * 0.38
		peak.material = slate
		var ridge := MeshInstance3D.new()
		ridge.mesh = peak
		ridge.position = Vector3(-137 + 28 * index, 7, -1647 - 23 * (index % 3))
		ridge.rotation.y = -0.32 + index * 0.058
		ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ridge)
		if index < 7:
			var valley_ridge := ridge.duplicate() as MeshInstance3D
			valley_ridge.position = Vector3(116 + 14 * (index % 2), 9, -1420 - 30 * index)
			valley_ridge.rotation.y += PI / 2
			add_child(valley_ridge)
