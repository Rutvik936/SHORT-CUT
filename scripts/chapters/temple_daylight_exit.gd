extends Node3D

const Ghat := preload("res://scripts/chapters/ghat_terrain.gd")
const APPROACH := Vector2(-25.6, -1501.8)
const BEND := Vector2(-33.5, -1504.0)
# This plane is beyond Layout.EDGE. The road runs onward to the end of the apron.
const EXIT_X := -51.5
const EXIT_Z := -1504.0
const ROAD_END := -66.0
const HALF_WIDTH := 2.25

var ghat: Ghat
var visual: MeshInstance3D
var collision: CollisionShape3D
var night_mesh: ArrayMesh
var night_shape: Shape3D
var day_mesh: ArrayMesh
var day_shape: Shape3D
var apron: StaticBody3D
var signs: Node3D


func configure(terrain: Ghat) -> void:
	ghat = terrain
	visual = ghat.surface.get_child(0)
	collision = ghat.surface.get_child(1)
	night_mesh = visual.mesh
	night_shape = collision.shape


func set_open(value: bool) -> void:
	if value and day_mesh == null:
		_build()
	visual.mesh = day_mesh if value else night_mesh
	collision.set_deferred("shape", day_shape if value else night_shape)
	if apron != null:
		apron.visible = value
		apron.set_deferred("collision_layer", 1 if value else 0)
		signs.visible = value


func exit_position_rejection(at: Vector3) -> String:
	if at.x > EXIT_X:
		return "before the exit boundary"
	if at.x < ROAD_END:
		return "past the end of the runout"
	if absf(at.z - EXIT_Z) >= HALF_WIDTH:
		return "outside the Road B lane"
	if absf(at.y - _road_level(at.x)) >= 0.7:
		return "outside the road height tolerance"
	return ""


func _road_level(x: float) -> float:
	return 6.96 + clampf((APPROACH.x - x - 1.5) / 26.6, 0.0, 1.0) * 6.8


func _build() -> void:
	# Replace only the vertices in the daytime road cut. Retry restores the original mesh and shape.
	var arrays := night_mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var centerline_end := Vector2(ROAD_END, EXIT_Z)
	var dirt := Color(0.255, 0.232, 0.184)
	for i in vertices.size():
		var point := Vector2(vertices[i].x, vertices[i].z)
		if point.x >= APPROACH.x or absf(point.y - EXIT_Z) > 11.0:
			continue
		var distance := minf(point.distance_to(Geometry2D.get_closest_point_to_segment(point, APPROACH, BEND)),
			point.distance_to(Geometry2D.get_closest_point_to_segment(point, BEND, centerline_end)))
		var merge := smoothstep(0.0, 2.4, APPROACH.x - point.x)
		var weight := merge * (1.0 - smoothstep(HALF_WIDTH, HALF_WIDTH + 3.0, distance))
		vertices[i].y = lerpf(vertices[i].y, _road_level(point.x), weight)
		colors[i] = colors[i].lerp(dirt, merge * (1.0 - smoothstep(1.9, 2.6, distance)))
	for row in range(1, ghat.grid.y - 1):
		var z := Ghat.BOUNDS.position.y + row * Ghat.STEP
		if absf(z - EXIT_Z) > 11.5:
			continue
		for col in range(ghat.grid.x - 1):
			var i := row * ghat.grid.x + col
			if vertices[i].x > APPROACH.x + 0.5:
				break
			var west := maxi(0, col - 1)
			var dx := (vertices[i + 1].y - vertices[row * ghat.grid.x + west].y) / ((col + 1 - west) * Ghat.STEP)
			var dz := (vertices[i + ghat.grid.x].y - vertices[i - ghat.grid.x].y) / (2.0 * Ghat.STEP)
			normals[i] = Vector3(-dx, 1.0, -dz).normalized()
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_NORMAL] = normals
	day_mesh = ArrayMesh.new()
	day_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	day_mesh.surface_set_material(0, night_mesh.surface_get_material(0))
	day_shape = day_mesh.create_trimesh_shape()
	_build_apron(dirt)


func _build_apron(dirt: Color) -> void:
	apron = StaticBody3D.new()
	apron.name = "DaylightRoadBeyondJungle"
	ghat.add_child(apron)
	var edge := float(Ghat.BOUNDS.position.x)
	var east := Vector3(edge, _road_level(edge), EXIT_Z)
	var west := Vector3(ROAD_END, _road_level(ROAD_END), EXIT_Z)
	var offset := Vector3.BACK * HALF_WIDTH
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point in [west - offset, east - offset, west + offset, east - offset, east + offset, west + offset]:
		tool.add_vertex(point)
	tool.generate_normals()
	var ground := tool.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = dirt
	material.roughness = 0.85
	ground.surface_set_material(0, material)
	var mesh := MeshInstance3D.new()
	mesh.mesh = ground
	apron.add_child(mesh)
	var body := CollisionShape3D.new()
	body.shape = ground.create_trimesh_shape()
	apron.add_child(body)
	signs = Node3D.new()
	signs.name = "DaylightExitSigns"
	ghat.add_child(signs)
	_add_sign(Vector3(-9.3, 4.9, -1490.2), "Jungle exit\nBroken Tree Road")
	_add_sign(Vector3(-29.6, 9.4, -1502.2), "Jungle exit")


func _add_sign(at: Vector3, message: String) -> void:
	var signpost := Label3D.new()
	signpost.text = message
	signpost.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signpost.font_size = 36
	signpost.pixel_size = 0.009
	signpost.modulate = Color(1.0, 0.89, 0.65)
	signs.add_child(signpost)
	signpost.position = at
