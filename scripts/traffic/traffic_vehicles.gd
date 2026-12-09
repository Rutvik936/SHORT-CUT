class_name TrafficVehicles
extends RefCounted
## Replaceable low-poly Indian rush-hour vehicle builders with lights, mirrors, plates and colliders.

static func create_vehicle(kind: String, body_color: Color) -> Dictionary:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	var visual := Node3D.new()
	visual.name = "Visuals"
	body.add_child(visual)

	var brake_mat := _emissive_mat(Color(0.85, 0.08, 0.08), 0.35)
	var left_ind_mat := _emissive_mat(Color(1.0, 0.62, 0.05), 0.0)
	var right_ind_mat := _emissive_mat(Color(1.0, 0.62, 0.05), 0.0)
	var head_mat := _emissive_mat(Color(1.0, 0.94, 0.78), 1.9)
	var glass_mat := _mat(Color(0.10, 0.14, 0.20), 0.14, 0.2)
	var trim_mat := _mat(Color(0.11, 0.12, 0.13), 0.85)
	var plate_mat := _mat(Color(0.92, 0.92, 0.88), 0.5)
	var comm_plate_mat := _mat(Color(0.95, 0.78, 0.16), 0.5)
	var paint_mat := _mat(body_color, 0.30, 0.25)

	var wheels: Array[Node3D] = []
	var length := 3.45
	var width := 1.62
	var height := 1.48

	match kind:
		"bus":
			length = 9.00
			width = 2.38
			height = 2.85
			_build_bus(visual, wheels, paint_mat, trim_mat, glass_mat, comm_plate_mat, head_mat, brake_mat, left_ind_mat, right_ind_mat)
		"suv":
			length = 4.40
			width = 1.82
			height = 1.72
			_build_suv(visual, wheels, paint_mat, trim_mat, glass_mat, plate_mat, head_mat, brake_mat, left_ind_mat, right_ind_mat)
		"sedan":
			length = 4.15
			width = 1.68
			height = 1.44
			_build_sedan(visual, wheels, paint_mat, trim_mat, glass_mat, plate_mat, head_mat, brake_mat, left_ind_mat, right_ind_mat)
		"hatchback":
			length = 3.45
			width = 1.62
			height = 1.46
			_build_hatchback(visual, wheels, paint_mat, trim_mat, glass_mat, plate_mat, head_mat, brake_mat, left_ind_mat, right_ind_mat)
		"auto":
			length = 2.50
			width = 1.24
			height = 1.72
			_build_auto(visual, wheels, paint_mat, trim_mat, glass_mat, comm_plate_mat, head_mat, brake_mat, left_ind_mat, right_ind_mat)
		"delivery", "motorcycle":
			length = 1.95
			width = 0.68
			height = 1.42
			_build_two_wheeler(visual, wheels, paint_mat, trim_mat, head_mat, brake_mat, kind == "delivery", false)
		_:
			length = 1.75
			width = 0.58
			height = 1.38
			_build_two_wheeler(visual, wheels, paint_mat, trim_mat, head_mat, brake_mat, false, true)

	var col := CollisionShape3D.new()
	col.name = "Collision"
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, height, width)
	col.shape = shape
	col.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(col)

	return {
		"node": body,
		"kind": kind,
		"length": length,
		"width": width,
		"wheels": wheels,
		"brake_mat": brake_mat,
		"left_ind_mat": left_ind_mat,
		"right_ind_mat": right_ind_mat,
	}


static func _build_hatchback(root: Node3D, wheels: Array[Node3D], paint: Material, trim: Material,
		glass: Material, plate: Material, head: Material, brake: Material,
		ind_l: Material, ind_r: Material) -> void:
	root.add_child(_box(Vector3(3.38, 0.52, 1.58), Vector3(0.0, 0.52, 0.0), paint))
	root.add_child(_box(Vector3(3.45, 0.16, 1.62), Vector3(0.0, 0.30, 0.0), trim))
	# Cabin + sloped windshield/rear hatch
	root.add_child(_box(Vector3(1.65, 0.52, 1.38), Vector3(-0.22, 1.02, 0.0), paint))
	var f_glass := _box(Vector3(0.68, 0.46, 1.34), Vector3(0.70, 0.96, 0.0), glass)
	f_glass.rotation.z = -0.58
	root.add_child(f_glass)
	var r_glass := _box(Vector3(0.56, 0.46, 1.34), Vector3(-1.10, 0.96, 0.0), glass)
	r_glass.rotation.z = 0.48
	root.add_child(r_glass)
	root.add_child(_box(Vector3(1.50, 0.38, 1.40), Vector3(-0.22, 1.02, 0.0), glass))
	# Plates & side mirrors
	root.add_child(_box(Vector3(0.03, 0.12, 0.42), Vector3(1.73, 0.36, 0.0), plate))
	root.add_child(_box(Vector3(0.03, 0.12, 0.42), Vector3(-1.73, 0.40, 0.0), plate))
	for z_s in [-1.0, 1.0]:
		root.add_child(_box(Vector3(0.14, 0.10, 0.18), Vector3(0.52, 0.84, z_s * 0.84), trim))
		root.add_child(_box(Vector3(0.06, 0.14, 0.24), Vector3(1.70, 0.56, z_s * 0.54), head))
		root.add_child(_box(Vector3(0.06, 0.14, 0.22), Vector3(-1.70, 0.60, z_s * 0.56), brake))
		var ind_mat := ind_l if z_s < 0.0 else ind_r
		root.add_child(_box(Vector3(0.06, 0.08, 0.10), Vector3(-1.70, 0.60, z_s * 0.72), ind_mat))
		root.add_child(_box(Vector3(0.06, 0.08, 0.10), Vector3(1.70, 0.56, z_s * 0.72), ind_mat))
		wheels.append(_wheel(0.29, 0.19, Vector3(1.04, 0.29, z_s * 0.75), root))
		wheels.append(_wheel(0.29, 0.19, Vector3(-1.04, 0.29, z_s * 0.75), root))


static func _build_sedan(root: Node3D, wheels: Array[Node3D], paint: Material, trim: Material,
		glass: Material, plate: Material, head: Material, brake: Material,
		ind_l: Material, ind_r: Material) -> void:
	root.add_child(_box(Vector3(4.06, 0.50, 1.64), Vector3(0.0, 0.50, 0.0), paint))
	root.add_child(_box(Vector3(4.15, 0.16, 1.68), Vector3(0.0, 0.29, 0.0), trim))
	root.add_child(_box(Vector3(1.85, 0.50, 1.42), Vector3(-0.08, 0.98, 0.0), paint))
	var f_glass := _box(Vector3(0.68, 0.44, 1.38), Vector3(0.92, 0.92, 0.0), glass)
	f_glass.rotation.z = -0.62
	root.add_child(f_glass)
	var r_glass := _box(Vector3(0.64, 0.44, 1.38), Vector3(-1.05, 0.92, 0.0), glass)
	r_glass.rotation.z = 0.58
	root.add_child(r_glass)
	root.add_child(_box(Vector3(1.66, 0.36, 1.44), Vector3(-0.08, 0.98, 0.0), glass))
	root.add_child(_box(Vector3(0.03, 0.12, 0.44), Vector3(2.08, 0.34, 0.0), plate))
	root.add_child(_box(Vector3(0.03, 0.12, 0.44), Vector3(-2.08, 0.38, 0.0), plate))
	for z_s in [-1.0, 1.0]:
		root.add_child(_box(Vector3(0.14, 0.10, 0.18), Vector3(0.65, 0.82, z_s * 0.86), trim))
		root.add_child(_box(Vector3(0.06, 0.14, 0.26), Vector3(2.04, 0.55, z_s * 0.56), head))
		root.add_child(_box(Vector3(0.06, 0.14, 0.26), Vector3(-2.04, 0.58, z_s * 0.56), brake))
		var ind_mat := ind_l if z_s < 0.0 else ind_r
		root.add_child(_box(Vector3(0.06, 0.08, 0.10), Vector3(-2.04, 0.58, z_s * 0.74), ind_mat))
		root.add_child(_box(Vector3(0.06, 0.08, 0.10), Vector3(2.04, 0.55, z_s * 0.74), ind_mat))
		wheels.append(_wheel(0.30, 0.20, Vector3(1.26, 0.30, z_s * 0.78), root))
		wheels.append(_wheel(0.30, 0.20, Vector3(-1.26, 0.30, z_s * 0.78), root))


static func _build_suv(root: Node3D, wheels: Array[Node3D], paint: Material, trim: Material,
		glass: Material, plate: Material, head: Material, brake: Material,
		ind_l: Material, ind_r: Material) -> void:
	root.add_child(_box(Vector3(4.32, 0.62, 1.78), Vector3(0.0, 0.64, 0.0), paint))
	root.add_child(_box(Vector3(4.40, 0.20, 1.82), Vector3(0.0, 0.36, 0.0), trim))
	root.add_child(_box(Vector3(2.55, 0.62, 1.60), Vector3(-0.55, 1.24, 0.0), paint))
	root.add_child(_box(Vector3(2.35, 0.44, 1.63), Vector3(-0.55, 1.24, 0.0), glass))
	var f_glass := _box(Vector3(0.62, 0.54, 1.56), Vector3(0.84, 1.18, 0.0), glass)
	f_glass.rotation.z = -0.45
	root.add_child(f_glass)
	# Roof rails
	for z_s in [-1.0, 1.0]:
		root.add_child(_box(Vector3(2.2, 0.06, 0.07), Vector3(-0.55, 1.58, z_s * 0.62), trim))
		root.add_child(_box(Vector3(0.16, 0.12, 0.20), Vector3(0.74, 1.02, z_s * 0.94), trim))
		root.add_child(_box(Vector3(0.06, 0.16, 0.28), Vector3(2.17, 0.72, z_s * 0.62), head))
		root.add_child(_box(Vector3(0.06, 0.18, 0.26), Vector3(-2.17, 0.76, z_s * 0.64), brake))
		var ind_mat := ind_l if z_s < 0.0 else ind_r
		root.add_child(_box(Vector3(0.06, 0.09, 0.11), Vector3(-2.17, 0.76, z_s * 0.80), ind_mat))
		root.add_child(_box(Vector3(0.06, 0.09, 0.11), Vector3(2.17, 0.72, z_s * 0.80), ind_mat))
		wheels.append(_wheel(0.36, 0.23, Vector3(1.32, 0.36, z_s * 0.84), root))
		wheels.append(_wheel(0.36, 0.23, Vector3(-1.32, 0.36, z_s * 0.84), root))
	root.add_child(_box(Vector3(0.04, 0.14, 0.46), Vector3(2.21, 0.42, 0.0), plate))
	root.add_child(_box(Vector3(0.04, 0.14, 0.46), Vector3(-2.21, 0.46, 0.0), plate))


static func _build_bus(root: Node3D, wheels: Array[Node3D], paint: Material, trim: Material,
		glass: Material, plate: Material, head: Material, brake: Material,
		ind_l: Material, ind_r: Material) -> void:
	var cream := _mat(Color(0.88, 0.86, 0.78), 0.5)
	var board := _emissive_mat(Color(1.0, 0.68, 0.18), 0.8)
	root.add_child(_box(Vector3(8.92, 1.05, 2.34), Vector3(0.0, 0.92, 0.0), paint))
	root.add_child(_box(Vector3(8.92, 1.15, 2.32), Vector3(0.0, 2.02, 0.0), cream))
	root.add_child(_box(Vector3(9.00, 0.22, 2.38), Vector3(0.0, 0.38, 0.0), trim))
	root.add_child(_box(Vector3(0.08, 0.95, 2.12), Vector3(4.44, 1.88, 0.0), glass))
	root.add_child(_box(Vector3(0.08, 0.24, 1.35), Vector3(4.45, 2.52, 0.0), board))
	root.add_child(_box(Vector3(8.10, 0.78, 2.34), Vector3(-0.20, 1.98, 0.0), glass))
	root.add_child(_box(Vector3(0.04, 0.16, 0.52), Vector3(4.51, 0.48, 0.0), plate))
	root.add_child(_box(Vector3(0.04, 0.16, 0.52), Vector3(-4.51, 0.52, 0.0), plate))
	for z_s in [-1.0, 1.0]:
		root.add_child(_box(Vector3(0.24, 0.28, 0.18), Vector3(4.45, 1.65, z_s * 1.24), trim))
		root.add_child(_box(Vector3(0.06, 0.18, 0.34), Vector3(4.47, 0.68, z_s * 0.86), head))
		root.add_child(_box(Vector3(0.06, 0.22, 0.32), Vector3(-4.47, 0.78, z_s * 0.86), brake))
		var ind_mat := ind_l if z_s < 0.0 else ind_r
		root.add_child(_box(Vector3(0.06, 0.12, 0.14), Vector3(-4.47, 0.78, z_s * 1.06), ind_mat))
		root.add_child(_box(Vector3(0.06, 0.12, 0.14), Vector3(4.47, 0.68, z_s * 1.06), ind_mat))
		wheels.append(_wheel(0.46, 0.26, Vector3(2.65, 0.46, z_s * 1.05), root))
		wheels.append(_wheel(0.46, 0.26, Vector3(-2.35, 0.46, z_s * 1.05), root))


static func _build_auto(root: Node3D, wheels: Array[Node3D], paint: Material, trim: Material,
		glass: Material, plate: Material, head: Material, brake: Material,
		ind_l: Material, ind_r: Material) -> void:
	var yellow := _mat(Color(0.92, 0.74, 0.12), 0.42)
	var canopy := _mat(Color(0.14, 0.15, 0.16), 0.88)
	root.add_child(_box(Vector3(1.65, 0.54, 1.20), Vector3(-0.18, 0.46, 0.0), paint))
	root.add_child(_box(Vector3(0.85, 0.46, 1.12), Vector3(0.55, 0.44, 0.0), yellow))
	root.add_child(_box(Vector3(0.12, 0.60, 1.04), Vector3(0.82, 1.04, 0.0), glass))
	root.add_child(_box(Vector3(1.78, 0.14, 1.22), Vector3(-0.14, 1.56, 0.0), canopy))
	root.add_child(_box(Vector3(1.02, 0.76, 1.18), Vector3(-0.46, 1.12, 0.0), canopy))
	root.add_child(_box(Vector3(0.08, 0.14, 0.18), Vector3(0.98, 0.56, 0.0), head))
	root.add_child(_box(Vector3(0.03, 0.12, 0.34), Vector3(1.00, 0.30, 0.0), plate))
	root.add_child(_box(Vector3(0.03, 0.12, 0.34), Vector3(-1.02, 0.34, 0.0), plate))
	for z_s in [-1.0, 1.0]:
		root.add_child(_box(Vector3(0.10, 0.08, 0.14), Vector3(0.75, 0.92, z_s * 0.62), trim))
		root.add_child(_box(Vector3(0.06, 0.12, 0.16), Vector3(-1.00, 0.48, z_s * 0.42), brake))
		var ind_mat := ind_l if z_s < 0.0 else ind_r
		root.add_child(_box(Vector3(0.06, 0.08, 0.08), Vector3(-1.00, 0.48, z_s * 0.54), ind_mat))
		wheels.append(_wheel(0.21, 0.13, Vector3(-0.68, 0.21, z_s * 0.54), root))
	wheels.append(_wheel(0.21, 0.13, Vector3(0.78, 0.21, 0.0), root))


static func _build_two_wheeler(root: Node3D, wheels: Array[Node3D], paint: Material, trim: Material,
		head: Material, brake: Material, with_delivery_box: bool, is_scooter: bool) -> void:
	var skin := _mat(Color(0.55, 0.38, 0.28), 0.85)
	var helmet := _mat(Color(0.16, 0.18, 0.22), 0.35)
	var jacket := _mat(Color(0.18, 0.26, 0.38), 0.8)
	root.add_child(_box(Vector3(1.18 if is_scooter else 1.32, 0.34, 0.36), Vector3(-0.08, 0.46, 0.0), paint))
	root.add_child(_box(Vector3(0.22, 0.64, 0.34), Vector3(0.42, 0.64, 0.0), paint))
	root.add_child(_box(Vector3(0.64, 0.11, 0.30), Vector3(-0.20, 0.70, 0.0), trim))
	root.add_child(_box(Vector3(0.10, 0.08, 0.54), Vector3(0.44, 0.98, 0.0), trim))
	root.add_child(_box(Vector3(0.07, 0.12, 0.14), Vector3(0.55, 0.90, 0.0), head))
	root.add_child(_box(Vector3(0.06, 0.10, 0.14), Vector3(-0.70, 0.58, 0.0), brake))
	wheels.append(_wheel(0.22, 0.11, Vector3(0.54, 0.22, 0.0), root))
	wheels.append(_wheel(0.22, 0.11, Vector3(-0.54, 0.22, 0.0), root))
	# Rider + helmet
	root.add_child(_box(Vector3(0.28, 0.46, 0.34), Vector3(-0.14, 0.98, 0.0), jacket))
	var head_sphere := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.12
	sp.height = 0.24
	head_sphere.mesh = sp
	head_sphere.material_override = helmet
	head_sphere.position = Vector3(-0.10, 1.34, 0.0)
	head_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(head_sphere)
	var neck := _box(Vector3(0.10, 0.08, 0.10), Vector3(-0.12, 1.22, 0.0), skin)
	root.add_child(neck)
	if with_delivery_box:
		var bag := _mat(Color(0.88, 0.30, 0.10), 0.6)
		root.add_child(_box(Vector3(0.38, 0.40, 0.38), Vector3(-0.50, 0.96, 0.0), bag))


static func _wheel(radius: float, width: float, pos: Vector3, parent: Node3D) -> Node3D:
	var tire_mat := _mat(Color(0.07, 0.07, 0.08), 0.9)
	var rim_mat := _mat(Color(0.68, 0.70, 0.74), 0.32, 0.65)
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)

	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = width
	cyl.radial_segments = 14
	var tire := MeshInstance3D.new()
	tire.mesh = cyl
	tire.material_override = tire_mat
	tire.rotation.x = PI * 0.5
	tire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(tire)

	var rim_cyl := CylinderMesh.new()
	rim_cyl.top_radius = radius * 0.56
	rim_cyl.bottom_radius = radius * 0.56
	rim_cyl.height = width + 0.02
	rim_cyl.radial_segments = 10
	var rim := MeshInstance3D.new()
	rim.mesh = rim_cyl
	rim.material_override = rim_mat
	rim.rotation.x = PI * 0.5
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(rim)
	return pivot


static func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


static func _mat(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


static func _emissive_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
