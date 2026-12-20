extends Node3D
## Physical connecting galleries in Ghat-local coordinates, installed after CP7.

const WADA := preload("res://scenes/chapters/haveli_wada.tscn")
const Ghat := preload("res://scripts/chapters/ghat_terrain.gd")
const WADA_ORIGIN := Vector3(18.0, 11.75, -1577.0)
const WADA_YAW := -PI / 2.0
const HALF_WIDTH := 1.05
const DECK_DEPTH := 0.18
const GUARD_HEIGHT := 1.22
const MAIN_PATH := [
	Vector3(24.38, 0.0, -1544.0),
	Vector3(25.45, 7.94, -1544.0),
	Vector3(27.05, 9.00, -1542.0),
	Vector3(26.80, 9.72, -1539.80),
	Vector3(23.90, 10.75, -1539.30),
	Vector3(21.80, 11.65, -1541.35),
	Vector3(19.95, 12.20, -1554.00),
	Vector3(20.50, 11.75, -1570.50),
	Vector3(17.76, 11.75, -1570.50),
]
const TOILET_PATH := [
	Vector3(24.75, 0.0, -1545.55),
	Vector3(24.75, 0.0, -1544.35),
	Vector3(24.75, 9.95, -1541.60),
	Vector3(23.85, 11.20, -1538.35),
	Vector3(20.95, 12.35, -1539.60),
	Vector3(18.00, 12.20, -1557.85),
	Vector3(9.80, 11.75, -1562.80),
	Vector3(9.80, 11.75, -1565.24),
]

var course := PackedVector3Array()
var wada: Node3D
var main_guard_opening: Node3D


func build(toilet: bool, arrival_floor: float, ghat: Ghat) -> void:
	course = PackedVector3Array(TOILET_PATH if toilet else MAIN_PATH)
	course[0].y = arrival_floor
	if toilet:
		course[1].y = arrival_floor
	wada = WADA.instantiate()
	wada.position = WADA_ORIGIN
	wada.rotation.y = WADA_YAW
	add_child(wada)

	var layout := Node3D.new()
	layout.name = "ToiletConnectingGallery" if toilet else "MainConnectingGallery"
	add_child(layout)
	var deck := SurfaceTool.new()
	var stone := SurfaceTool.new()
	var rails := SurfaceTool.new()
	for surface in [deck, stone, rails]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i in course.size():
		var before := _side(i - 1) if i > 0 else _side(i)
		var after := _side(i) if i < course.size() - 1 else before
		var miter := (before + after) * HALF_WIDTH / (1.0 + before.dot(after))
		left.append(course[i] + miter)
		right.append(course[i] - miter)

	var bottom := Vector3.DOWN * DECK_DEPTH
	var guard := Vector3.UP * GUARD_HEIGHT
	for i in course.size() - 1:
		_quad(deck, left[i], left[i + 1], right[i + 1], right[i])
		_quad(stone, left[i] + bottom, left[i + 1] + bottom, left[i + 1], left[i])
		_quad(stone, right[i + 1] + bottom, right[i] + bottom, right[i], right[i + 1])
		_quad(stone, right[i] + bottom, right[i + 1] + bottom, left[i + 1] + bottom, left[i] + bottom)
		# The original arrival room encloses the first flat toilet section.
		if not toilet or i > 0:
			_quad(rails, left[i], left[i + 1], left[i + 1] + guard, left[i] + guard)
			_quad(rails, right[i + 1], right[i], right[i] + guard, right[i + 1] + guard)
	_surface(layout, "WalkingDeck", deck, Color(0.37, 0.29, 0.22), true)
	_surface(layout, "BasaltFascia", stone, Color(0.27, 0.23, 0.19), false)
	_surface(layout, "TimberGuards", rails, Color(0.26, 0.15, 0.09), true)
	_supports(layout, ghat)
	_lamps(layout)


func set_perfect_guard(open: bool) -> void:
	var layout := get_node_or_null("MainConnectingGallery")
	if layout == null or (not open and not is_instance_valid(main_guard_opening)):
		return
	var original: StaticBody3D = layout.get_node("TimberGuardsBody")
	var visual: MeshInstance3D = layout.get_node("TimberGuards")
	original.collision_layer = 0 if open else 1
	visual.visible = not open
	if not is_instance_valid(main_guard_opening):
		main_guard_opening = Node3D.new()
		main_guard_opening.name = "PerfectGuardOpening"
		layout.add_child(main_guard_opening)
		var left := PackedVector3Array()
		var right := PackedVector3Array()
		for i in course.size():
			var before := _side(i - 1) if i > 0 else _side(i)
			var after := _side(i) if i < course.size() - 1 else before
			var miter := (before + after) * HALF_WIDTH / (1.0 + before.dot(after))
			left.append(course[i] + miter)
			right.append(course[i] - miter)
		var rails := SurfaceTool.new()
		rails.begin(Mesh.PRIMITIVE_TRIANGLES)
		var height := Vector3.UP * GUARD_HEIGHT
		for i in course.size() - 1:
			var a := left[i]
			var b := left[i + 1]
			if i == 6:
				var first := a.lerp(b, (-1671.93 - to_global(a).z) / (to_global(b).z - to_global(a).z))
				var second := a.lerp(b, (-1674.22 - to_global(a).z) / (to_global(b).z - to_global(a).z))
				_quad(rails, a, first, first + height, a + height)
				_quad(rails, second, b, b + height, second + height)
			else:
				_quad(rails, a, b, b + height, a + height)
			_quad(rails, right[i + 1], right[i], right[i] + height, right[i + 1] + height)
		_surface(main_guard_opening, "TimberGuards", rails, Color(0.26, 0.15, 0.09), true)
	main_guard_opening.visible = open
	main_guard_opening.get_node("TimberGuardsBody").collision_layer = 1 if open else 0


func _side(segment: int) -> Vector3:
	var along := course[segment + 1] - course[segment]
	return Vector3(-along.z, 0, along.x).normalized()


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex in [a, b, c, a, c, d]:
		surface.add_vertex(vertex)


func _surface(parent: Node3D, label: String, surface: SurfaceTool, color: Color, solid: bool) -> void:
	surface.generate_normals()
	var mesh := surface.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.94
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var visual := MeshInstance3D.new()
	visual.name = label
	visual.mesh = mesh
	visual.material_override = material
	parent.add_child(visual)
	if solid:
		var body := StaticBody3D.new()
		body.name = label + "Body"
		parent.add_child(body)
		var collider := CollisionShape3D.new()
		var shape := mesh.create_trimesh_shape()
		shape.backface_collision = true
		collider.shape = shape
		body.add_child(collider)


func _supports(parent: Node3D, ghat: Ghat) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.24, 0.21, 0.18)
	for i in range(3, course.size() - 1):
		var span := course[i].distance_to(course[i + 1])
		for index in range(1, ceili(span / 6.0)):
			var top := course[i].lerp(course[i + 1], index * 6.0 / span)
			var center := Vector2(top.x, top.z)
			if _near_road(center, ghat):
				continue
			var base: float = ghat.grade(center) - 0.25
			var height := top.y - DECK_DEPTH - base
			if height < 0.5:
				continue
			var pier := StaticBody3D.new()
			pier.name = "BasaltPier_%d_%d" % [i, index]
			pier.position = Vector3(top.x, base + height * 0.5, top.z)
			parent.add_child(pier)
			var size := Vector3(0.85, height, 0.85)
			var mesh := BoxMesh.new()
			mesh.size = size
			mesh.material = material
			var visual := MeshInstance3D.new()
			visual.mesh = mesh
			pier.add_child(visual)
			var shape := BoxShape3D.new()
			shape.size = size
			var collider := CollisionShape3D.new()
			collider.shape = shape
			pier.add_child(collider)


func _near_road(center: Vector2, ghat: Ghat) -> bool:
	for i in ghat.roads.size():
		var limit := float(Ghat.Layout.WIDTHS[i]) * 0.5 + 1.0
		for point: Vector3 in ghat.roads[i]:
			if center.distance_squared_to(Vector2(point.x, point.z)) < limit * limit:
				return true
	return false


func _lamps(parent: Node3D) -> void:
	for i in range(1, course.size() - 1):
		var lamp := OmniLight3D.new()
		lamp.name = "WalkwayLamp_%d" % i
		lamp.position = course[i] + Vector3.UP * 1.6
		lamp.light_color = Color(0.91, 0.73, 0.53)
		lamp.light_energy = 0.34
		lamp.omni_range = 5.7
		parent.add_child(lamp)
