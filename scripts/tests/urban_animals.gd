extends Node3D
## Lightweight ambient sleeping dogs (alley) and perched cats (parking patra & building).

var _breathing_dogs: Array[Node3D] = []
var _cat_tails: Array[Node3D] = []
var _anim_time := 0.0


func populate(parking_root: Node3D) -> void:
	name = "UrbanAnimals"
	_spawn_alley_dogs()
	_spawn_cats(parking_root)


func _process(delta: float) -> void:
	_anim_time += delta
	for i in _breathing_dogs.size():
		var body := _breathing_dogs[i]
		if is_instance_valid(body):
			var breath := 1.0 + sin(_anim_time * 1.4 + float(i) * 1.9) * 0.035
			body.scale = Vector3(1.0, breath, 1.0)
	for i in _cat_tails.size():
		var tail := _cat_tails[i]
		if is_instance_valid(tail):
			tail.rotation.z = sin(_anim_time * 1.6 + float(i) * 2.3) * 0.16


func _spawn_alley_dogs() -> void:
	var dog_specs := [
		{"pos": Vector3(-11.1, 0.02, -5.6), "yaw": 0.65, "coat": Color(0.62, 0.43, 0.24)},
		{"pos": Vector3(-8.9, 0.02, -8.4), "yaw": -2.1, "coat": Color(0.28, 0.23, 0.19)},
	]
	for i in dog_specs.size():
		var spec: Dictionary = dog_specs[i]
		var dog := _build_sleeping_dog(spec.coat)
		dog.name = "AlleyDog_%02d" % i
		dog.position = spec.pos
		dog.rotation.y = spec.yaw
		add_child(dog)


func _spawn_cats(parking_root: Node3D) -> void:
	# Cat 1: Perched on the parking patra (BikeCanopyRoof).
	var patra_pos := Vector3(-8.6, 2.75, 1.4)
	var roof := parking_root.find_child("BikeCanopyRoof", true, false) as MeshInstance3D
	if roof != null and roof.mesh != null:
		var aabb := roof.mesh.get_aabb()
		var top_world := roof.global_transform * Vector3(
			lerpf(aabb.position.x, aabb.end.x, 0.65),
			aabb.end.y,
			lerpf(aabb.position.z, aabb.end.z, 0.42)
		)
		patra_pos = top_world

	var patra_cat := _build_cat(Color(0.76, 0.48, 0.24))
	patra_cat.name = "PatraCat"
	patra_cat.position = patra_pos
	patra_cat.rotation.y = 1.25
	add_child(patra_cat)
	_snap_to_surface.call_deferred(patra_cat, patra_pos + Vector3(0.0, 2.0, 0.0), 4.0)

	# Cat 2: Perched on top of the parking front boundary wall (visible from street/parking).
	var wall_probe := Vector3(-7.2, 5.0, 10.45)
	var building_cat := _build_cat(Color(0.18, 0.19, 0.22))
	building_cat.name = "BuildingCat"
	building_cat.position = Vector3(-7.2, 2.1, 10.45)
	building_cat.rotation.y = 0.35
	add_child(building_cat)
	_snap_to_surface.call_deferred(building_cat, wall_probe, 5.5)


func _snap_to_surface(node: Node3D, from_pos: Vector3, max_drop: float) -> void:
	await get_tree().physics_frame
	if not is_instance_valid(node) or not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var query := PhysicsRayQueryParameters3D.create(from_pos, from_pos + Vector3.DOWN * max_drop)
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		node.global_position = hit.position


func _build_sleeping_dog(coat_color: Color) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = coat_color
	mat.roughness = 0.9

	var ear_mat := StandardMaterial3D.new()
	ear_mat.albedo_color = coat_color.darkened(0.28)
	ear_mat.roughness = 0.9

	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.16
	body_mesh.height = 0.56
	body_mesh.radial_segments = 10
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.material_override = mat
	body.position = Vector3(0.0, 0.13, 0.0)
	body.rotation = Vector3(0.0, 0.2, PI * 0.5)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	_breathing_dogs.append(body)

	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.115
	head_mesh.height = 0.21
	head_mesh.radial_segments = 10
	head_mesh.rings = 6
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.material_override = mat
	head.position = Vector3(0.26, 0.11, 0.10)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(head)

	var snout_mesh := CapsuleMesh.new()
	snout_mesh.radius = 0.055
	snout_mesh.height = 0.14
	var snout := MeshInstance3D.new()
	snout.mesh = snout_mesh
	snout.material_override = ear_mat
	snout.position = Vector3(0.34, 0.08, 0.16)
	snout.rotation = Vector3(PI * 0.5, 0.4, 0.0)
	snout.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(snout)

	var paw_mesh := CapsuleMesh.new()
	paw_mesh.radius = 0.045
	paw_mesh.height = 0.20
	for z_off in [0.18, 0.06]:
		var paw := MeshInstance3D.new()
		paw.mesh = paw_mesh
		paw.material_override = mat
		paw.position = Vector3(0.22, 0.045, z_off)
		paw.rotation = Vector3(0.0, 0.3, PI * 0.5)
		paw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(paw)

	return root


func _build_cat(coat_color: Color) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = coat_color
	mat.roughness = 0.85

	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.095
	body_mesh.height = 0.30
	body_mesh.radial_segments = 10
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.material_override = mat
	body.position = Vector3(0.0, 0.14, 0.0)
	body.rotation.x = 0.25
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)

	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.078
	head_mesh.height = 0.15
	head_mesh.radial_segments = 10
	head_mesh.rings = 6
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.material_override = mat
	head.position = Vector3(0.0, 0.30, 0.07)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(head)

	var ear_mesh := CylinderMesh.new()
	ear_mesh.top_radius = 0.0
	ear_mesh.bottom_radius = 0.028
	ear_mesh.height = 0.06
	ear_mesh.radial_segments = 4
	for x_sign in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		ear.mesh = ear_mesh
		ear.material_override = mat
		ear.position = Vector3(x_sign * 0.045, 0.37, 0.07)
		ear.rotation.z = -x_sign * 0.22
		ear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ear)

	var tail_pivot := Node3D.new()
	tail_pivot.position = Vector3(0.0, 0.08, -0.09)
	root.add_child(tail_pivot)
	var tail_mesh := CapsuleMesh.new()
	tail_mesh.radius = 0.022
	tail_mesh.height = 0.26
	var tail := MeshInstance3D.new()
	tail.mesh = tail_mesh
	tail.material_override = mat
	tail.position = Vector3(0.0, 0.08, -0.09)
	tail.rotation.x = -0.85
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail_pivot.add_child(tail)
	_cat_tails.append(tail_pivot)

	return root
