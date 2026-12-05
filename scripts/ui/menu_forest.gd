extends Node3D
## Menu-only environment, assembled from the CC0 source assets documented with this stage.

const ROAD := preload("res://assets/ui/menu/wet_road.gdshader")
const FOLIAGE := preload("res://assets/ui/menu/licensed_foliage.gdshader")
const TREES := preload("res://assets/ui/menu/environment/island_tree_01_menu.gltf")
const FERNS := preload("res://assets/ui/menu/environment/fern_02_menu.gltf")
const SHRUBS := preload("res://assets/ui/menu/environment/shrub_01_menu.gltf")
const ASPHALT := preload("res://assets/ui/menu/environment/textures/asphalt_track_diff_1k.jpg")
const ASPHALT_NORMAL := preload("res://assets/ui/menu/environment/textures/asphalt_track_nor_gl_1k.jpg")
const ASPHALT_ARM := preload("res://assets/ui/menu/environment/textures/asphalt_track_arm_1k.jpg")
const FLOOR := preload("res://assets/ui/menu/environment/textures/forest_floor_diff_1k.jpg")
const FLOOR_NORMAL := preload("res://assets/ui/menu/environment/textures/forest_floor_nor_gl_1k.jpg")
const FLOOR_ARM := preload("res://assets/ui/menu/environment/textures/forest_floor_arm_1k.jpg")

var _random := RandomNumberGenerator.new()
var road_finish := ShaderMaterial.new()


func build() -> void:
	_random.seed = 246318
	_add_road()
	_add_trees()
	_add_undergrowth()
	_add_stones()
	_add_road_markers()


func road_center(z: float) -> float:
	var distance := maxf(-z - 1.5, 0.0)
	return -0.62 - sin(distance * 0.085) * 4.52


func _add_road() -> void:
	var soil := PlaneMesh.new()
	soil.size = Vector2(94, 103)
	var dirt := StandardMaterial3D.new()
	dirt.albedo_color = Color(0.50, 0.55, 0.44)
	dirt.albedo_texture = FLOOR
	dirt.normal_enabled = true
	dirt.normal_texture = FLOOR_NORMAL
	dirt.roughness_texture = FLOOR_ARM
	dirt.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	dirt.ao_enabled = true
	dirt.ao_texture = FLOOR_ARM
	dirt.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	dirt.uv1_scale = Vector3(44, 49, 1)
	soil.material = dirt
	_mesh("Scanned forest floor", soil, Vector3(0, -0.07, -39.5))

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	road_finish.shader = ROAD
	road_finish.set_shader_parameter("asphalt_color", ASPHALT)
	road_finish.set_shader_parameter("asphalt_normal", ASPHALT_NORMAL)
	road_finish.set_shader_parameter("asphalt_arm", ASPHALT_ARM)
	surface.set_material(road_finish)
	for row in 100:
		var a := 8.0 - 0.9 * row
		var b := a - 0.9
		var left := Vector3(road_center(a) - 2.85, -0.012, a)
		var right := left + Vector3.RIGHT * 5.70
		var far_left := Vector3(road_center(b) - 2.85, -0.012, b)
		var far_right := far_left + Vector3.RIGHT * 5.70
		for vertex in [left, far_left, right, right, far_left, far_right]:
			surface.set_normal(Vector3.UP)
			surface.set_uv(Vector2(vertex.x, -vertex.z) * 0.58)
			surface.add_vertex(vertex)
	surface.generate_tangents()
	_mesh("Curving wet forest road", surface.commit(), Vector3.ZERO)


func _add_trees() -> void:
	var source := TREES.instantiate()
	var variants := [
		_variant(source, "BroadleafNear", 28, true),
		_variant(source, "BroadleafMid", 65, false),
		_variant(source, "BroadleafFar", 65, false),
	]
	var roots: Array[Vector3] = []
	for attempt in 278:
		if roots.size() >= 65:
			break
		var z := _random.randf_range(-53.0, -1.6)
		var side := -1.0 if _random.randf() < 0.51 else 1.0
		var x := road_center(z) + side * _random.randf_range(4.5, 9.4)
		var base := Vector3(x, -0.16, z)
		if roots.any(func(other: Vector3): return other.distance_squared_to(base) < 3.4):
			continue
		roots.append(base)
		var lod := 0 if z > -10.0 else (1 if z > -26.0 else 2)
		var stretch := _random.randf_range(0.78, 1.48)
		_place(variants[lod], base, Vector3(stretch, stretch * _random.randf_range(1.05, 1.54), stretch))
	# Frame the top and the roadside. These share the foreground variant and its textures.
	_place(variants[0], Vector3(-3.77, -0.22, -1.28), Vector3(1.06, 1.12, 1.0), -0.55)
	_place(variants[0], Vector3(4.40, -0.12, -3.2), Vector3(1.02, 1.42, 1.14), 1.8)
	_place(variants[0], Vector3(-4.3, -0.20, -8.0), Vector3(1.03, 1.38, 1.16), -1.95)
	var litter := _variant(source, "RoadLeaf", 144, false)
	for index in 144:
		var z := _random.randf_range(-18.0, 2.4)
		var side := -1.0 if index % 2 == 0 else 1.0
		var x := road_center(z) + side * _random.randf_range(1.80, 2.77)
		var size := _random.randf_range(0.35, 0.85)
		var pose := Transform3D(Basis(Vector3.UP, _random.randf_range(-PI, PI)).scaled_local(Vector3.ONE * size),
			Vector3(x, 0.004, z))
		_append(litter, pose, Color(0.97, _random.randf_range(0.45, 0.69), 0.24))
	source.free()


func _add_undergrowth() -> void:
	var fern := FERNS.instantiate()
	var shrub := SHRUBS.instantiate()
	var ferns := [
		_variant(fern, "Fern0", 18, false), _variant(fern, "Fern1", 18, false),
		_variant(fern, "Fern2", 28, false), _variant(fern, "Fern3", 28, false),
	]
	var bushes := _variant(shrub, "BroadleafShrub", 77, false)
	for index in 54:
		var z := _random.randf_range(-31.0, 1.8)
		var side := -1.0 if index % 2 == 0 else 1.0
		var x := road_center(z) + side * _random.randf_range(2.92, 3.88)
		var size := _random.randf_range(0.73, 1.84)
		var variant := index % 4 if z > -11.0 else 2 + index % 2
		_place(ferns[variant], Vector3(x, -0.035, z), Vector3.ONE * size)
	for index in 50:
		var z := _random.randf_range(-36.0, 1.4)
		var side := -1.0 if index % 2 == 0 else 1.0
		var base := Vector3(road_center(z) + side * _random.randf_range(3.0, 5.0), -0.025, z)
		var size := _random.randf_range(0.45, 1.38)
		_place(bushes, base, Vector3(size, size * 1.7, size))
	fern.free()
	shrub.free()


func _variant(scene: Node, title: String, capacity: int, shadow: bool) -> MultiMesh:
	var source := scene.find_child(title, true, false) as MeshInstance3D
	var mesh := source.mesh.duplicate() as ArrayMesh
	for index in mesh.get_surface_count():
		var material := mesh.surface_get_material(index) as StandardMaterial3D
		if material == null or material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var leaf := ShaderMaterial.new()
		leaf.shader = FOLIAGE
		leaf.set_shader_parameter("atlas", material.albedo_texture)
		leaf.set_shader_parameter("normal_atlas", material.normal_texture)
		leaf.set_shader_parameter("arm_atlas", material.roughness_texture)
		mesh.surface_set_material(index, leaf)
	return _batch(mesh, capacity, title, shadow)


func _place(batch: MultiMesh, base: Vector3, size: Vector3, fixed_yaw := INF) -> void:
	var yaw := _random.randf_range(-PI, PI) if is_inf(fixed_yaw) else fixed_yaw
	var tone := _random.randf_range(0.78, 1.0)
	_append(batch, Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), base), Color(tone, tone, tone))



func _add_stones() -> void:
	var stone := SphereMesh.new()
	stone.radial_segments = 7
	stone.rings = 3
	var mineral := StandardMaterial3D.new()
	mineral.albedo_color = Color("#494840")
	mineral.roughness = 0.72
	mineral.vertex_color_use_as_albedo = true
	stone.material = mineral
	var stones := _batch(stone, 88, "Roadside stones", true)
	for index in 88:
		var z := _random.randf_range(-47.0, 4.0)
		var x := road_center(z) + (-1.0 if index % 2 == 0 else 1.0) * _random.randf_range(2.74, 4.12)
		var size := _random.randf_range(0.14, 0.61)
		var basis := Basis(Vector3.UP, _random.randf_range(-PI, PI)).scaled_local(Vector3(size, size * 0.51, size * 0.82))
		var tint := _random.randf_range(0.42, 1.0)
		_append(stones, Transform3D(basis, Vector3(x, -0.065, z)), Color(tint, tint, tint * 0.85))


func _add_road_markers() -> void:
	var post := PrismMesh.new()
	post.size = Vector3(0.16, 0.68, 0.17)
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/ui/menu/roadside_stone.gdshader")
	post.material = material
	var markers := _batch(post, 8, "Weathered stone verge markers", true)
	for index in 8:
		var z := -2.1 - index * 4.35 + _random.randf_range(-0.38, 0.38)
		var base := Vector3(road_center(z) - 2.87, 0.26, z)
		var twist := Vector3(_random.randf_range(-0.13, 0.13), _random.randf_range(-0.3, 0.3), _random.randf_range(-0.11, 0.11))
		_append(markers, Transform3D(Basis.from_euler(twist), base), Color.WHITE)


func _batch(mesh: Mesh, capacity: int, title: String, shadows: bool) -> MultiMesh:
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.use_colors = true
	data.mesh = mesh
	data.instance_count = capacity
	data.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.name = title
	instance.multimesh = data
	if not shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return data


func _append(batch: MultiMesh, pose: Transform3D, tint: Color) -> void:
	var index := batch.visible_instance_count
	batch.set_instance_transform(index, pose)
	batch.set_instance_color(index, tint)
	batch.visible_instance_count = index + 1


func _mesh(title: String, mesh: Mesh, location: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	node.position = location
	add_child(node)
	return node
