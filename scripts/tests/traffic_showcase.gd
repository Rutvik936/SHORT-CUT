extends Node3D
## Standalone 3D Indian traffic vehicle showcase on a separate 2-lane road (untouched urban_street).

const NIGHT_ENV := preload("res://scenes/tests/urban_early_night.tres")

var _vehicles: Array[Dictionary] = []
var _cam_angle := 0.45
var _cam_pitch := 0.28
var _cam_dist := 18.0
var _camera: Camera3D


func _ready() -> void:
	_setup_environment()
	_build_separate_road()
	_spawn_traffic()
	_setup_camera()


func _process(delta: float) -> void:
	for entry in _vehicles:
		var node: Node3D = entry.node
		var dir: float = entry.dir
		var speed: float = entry.speed
		node.position.x += dir * speed * delta
		if dir > 0.0 and node.position.x > 46.0:
			node.position.x = -46.0
		elif dir < 0.0 and node.position.x < -46.0:
			node.position.x = 46.0
		for wheel: Node3D in entry.wheels:
			wheel.rotate_z(-dir * speed * delta * 2.6)

	var orbit := Input.get_axis("ui_left", "ui_right")
	_cam_angle += orbit * delta * 1.1
	var zoom := Input.get_axis("ui_up", "ui_down")
	_cam_dist = clampf(_cam_dist + zoom * delta * 10.0, 7.0, 32.0)
	_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_cam_angle -= event.relative.x * 0.006
		_cam_pitch = clampf(_cam_pitch + event.relative.y * 0.005, 0.08, 1.1)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_dist = maxf(7.0, _cam_dist - 1.2)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_dist = minf(32.0, _cam_dist + 1.2)


func _setup_environment() -> void:
	var world := WorldEnvironment.new()
	world.environment = NIGHT_ENV
	add_child(world)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30.0, -35.0, 0.0)
	key.light_color = Color(0.56, 0.69, 0.96)
	key.light_energy = 0.32
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 40.0
	add_child(key)

	for x in [-24.0, 0.0, 24.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(x, 5.2, 0.0)
		lamp.light_color = Color(1.0, 0.79, 0.48)
		lamp.light_energy = 2.6
		lamp.omni_range = 16.0
		lamp.shadow_enabled = false
		add_child(lamp)


func _build_separate_road() -> void:
	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color(0.11, 0.115, 0.125)
	road_mat.roughness = 0.88

	var curb_mat := StandardMaterial3D.new()
	curb_mat.albedo_color = Color(0.32, 0.33, 0.35)
	curb_mat.roughness = 0.92

	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.86, 0.86, 0.82)
	line_mat.roughness = 0.75

	var road := _box(Vector3(96.0, 0.2, 8.0), Vector3(0.0, -0.1, 0.0), road_mat)
	add_child(road)
	for z_sign in [-1.0, 1.0]:
		add_child(_box(Vector3(96.0, 0.24, 0.35), Vector3(0.0, 0.02, z_sign * 4.15), curb_mat))
		add_child(_box(Vector3(96.0, 0.22, 1.8), Vector3(0.0, -0.02, z_sign * 5.2), curb_mat))
	for x in range(-44, 46, 5):
		add_child(_box(Vector3(2.2, 0.015, 0.14), Vector3(float(x), 0.008, 0.0), line_mat))


func _spawn_traffic() -> void:
	var lane_east := [
		{"type": "auto", "x": -18.0, "speed": 6.5, "color": Color(0.14, 0.48, 0.24)},
		{"type": "hatchback", "x": 2.0, "speed": 8.0, "color": Color(0.76, 0.78, 0.82)},
		{"type": "scooter", "x": 22.0, "speed": 7.2, "color": Color(0.22, 0.32, 0.56)},
	]
	var lane_west := [
		{"type": "sedan", "x": 16.0, "speed": 8.5, "color": Color(0.18, 0.20, 0.25)},
		{"type": "auto", "x": -6.0, "speed": 6.2, "color": Color(0.12, 0.12, 0.13)},
		{"type": "hatchback", "x": -28.0, "speed": 7.8, "color": Color(0.64, 0.20, 0.18)},
	]
	for spec in lane_east:
		_add_vehicle(spec.type, Vector3(spec.x, 0.0, 1.85), 1.0, spec.speed, spec.color)
	for spec in lane_west:
		_add_vehicle(spec.type, Vector3(spec.x, 0.0, -1.85), -1.0, spec.speed, spec.color)


func _add_vehicle(kind: String, pos: Vector3, dir: float, speed: float, body_color: Color) -> void:
	var built: Dictionary
	match kind:
		"auto":
			built = _build_auto_rickshaw(body_color)
		"hatchback":
			built = _build_hatchback(body_color)
		"sedan":
			built = _build_sedan(body_color)
		_:
			built = _build_scooter(body_color)
	var root: Node3D = built.root
	root.position = pos
	root.rotation.y = 0.0 if dir > 0.0 else PI
	add_child(root)
	_vehicles.append({"node": root, "dir": dir, "speed": speed, "wheels": built.wheels})


func _build_auto_rickshaw(body_color: Color) -> Dictionary:
	var root := Node3D.new()
	var wheels: Array[Node3D] = []
	var body_mat := _mat(body_color, 0.45)
	var yellow_mat := _mat(Color(0.92, 0.74, 0.12), 0.45)
	var roof_mat := _mat(Color(0.14, 0.14, 0.15), 0.85)
	var glass_mat := _mat(Color(0.16, 0.22, 0.28), 0.18)
	var head_mat := _emissive_mat(Color(1.0, 0.90, 0.65), 1.8)
	var tail_mat := _emissive_mat(Color(0.95, 0.15, 0.12), 1.5)

	root.add_child(_box(Vector3(1.55, 0.55, 1.24), Vector3(-0.1, 0.46, 0.0), body_mat))
	root.add_child(_box(Vector3(0.85, 0.42, 1.18), Vector3(0.45, 0.40, 0.0), yellow_mat))
	root.add_child(_box(Vector3(0.14, 0.62, 1.12), Vector3(0.76, 1.02, 0.0), glass_mat))
	root.add_child(_box(Vector3(1.72, 0.14, 1.26), Vector3(-0.08, 1.54, 0.0), roof_mat))
	root.add_child(_box(Vector3(1.05, 0.72, 1.22), Vector3(-0.35, 1.12, 0.0), roof_mat))
	root.add_child(_box(Vector3(0.08, 0.14, 0.18), Vector3(0.90, 0.52, 0.0), head_mat))
	for z_sign in [-1.0, 1.0]:
		root.add_child(_box(Vector3(0.06, 0.12, 0.16), Vector3(-0.88, 0.46, z_sign * 0.44), tail_mat))
		wheels.append(_wheel(0.22, 0.14, Vector3(-0.58, 0.22, z_sign * 0.58), root))
	wheels.append(_wheel(0.22, 0.14, Vector3(0.68, 0.22, 0.0), root))
	return {"root": root, "wheels": wheels}


func _build_hatchback(body_color: Color) -> Dictionary:
	var root := Node3D.new()
	var wheels: Array[Node3D] = []
	var body_mat := _mat(body_color, 0.32, 0.25)
	var glass_mat := _mat(Color(0.12, 0.16, 0.22), 0.12)
	var head_mat := _emissive_mat(Color(1.0, 0.94, 0.80), 1.9)
	var tail_mat := _emissive_mat(Color(0.95, 0.14, 0.12), 1.5)

	root.add_child(_box(Vector3(3.45, 0.58, 1.62), Vector3(0.0, 0.56, 0.0), body_mat))
	root.add_child(_box(Vector3(1.85, 0.54, 1.42), Vector3(-0.28, 1.10, 0.0), body_mat))
	root.add_child(_box(Vector3(1.74, 0.44, 1.45), Vector3(-0.28, 1.10, 0.0), glass_mat))
	for z_sign in [-1.0, 1.0]:
		root.add_child(_box(Vector3(0.08, 0.16, 0.26), Vector3(1.72, 0.58, z_sign * 0.56), head_mat))
		root.add_child(_box(Vector3(0.08, 0.16, 0.24), Vector3(-1.72, 0.62, z_sign * 0.58), tail_mat))
		wheels.append(_wheel(0.30, 0.20, Vector3(1.05, 0.30, z_sign * 0.78), root))
		wheels.append(_wheel(0.30, 0.20, Vector3(-1.05, 0.30, z_sign * 0.78), root))
	return {"root": root, "wheels": wheels}


func _build_sedan(body_color: Color) -> Dictionary:
	var root := Node3D.new()
	var wheels: Array[Node3D] = []
	var body_mat := _mat(body_color, 0.28, 0.35)
	var glass_mat := _mat(Color(0.10, 0.14, 0.20), 0.12)
	var head_mat := _emissive_mat(Color(1.0, 0.94, 0.82), 1.9)
	var tail_mat := _emissive_mat(Color(0.95, 0.14, 0.12), 1.5)

	root.add_child(_box(Vector3(4.15, 0.56, 1.68), Vector3(0.0, 0.55, 0.0), body_mat))
	root.add_child(_box(Vector3(2.05, 0.52, 1.46), Vector3(-0.12, 1.08, 0.0), body_mat))
	root.add_child(_box(Vector3(1.92, 0.42, 1.49), Vector3(-0.12, 1.08, 0.0), glass_mat))
	for z_sign in [-1.0, 1.0]:
		root.add_child(_box(Vector3(0.08, 0.15, 0.28), Vector3(2.07, 0.58, z_sign * 0.58), head_mat))
		root.add_child(_box(Vector3(0.08, 0.15, 0.28), Vector3(-2.07, 0.60, z_sign * 0.58), tail_mat))
		wheels.append(_wheel(0.31, 0.20, Vector3(1.25, 0.31, z_sign * 0.82), root))
		wheels.append(_wheel(0.31, 0.20, Vector3(-1.25, 0.31, z_sign * 0.82), root))
	return {"root": root, "wheels": wheels}


func _build_scooter(body_color: Color) -> Dictionary:
	var root := Node3D.new()
	var wheels: Array[Node3D] = []
	var body_mat := _mat(body_color, 0.35, 0.2)
	var seat_mat := _mat(Color(0.14, 0.14, 0.16), 0.85)
	var head_mat := _emissive_mat(Color(1.0, 0.92, 0.72), 1.7)
	var tail_mat := _emissive_mat(Color(0.95, 0.15, 0.12), 1.4)

	root.add_child(_box(Vector3(1.25, 0.38, 0.42), Vector3(-0.1, 0.48, 0.0), body_mat))
	root.add_child(_box(Vector3(0.24, 0.68, 0.38), Vector3(0.45, 0.68, 0.0), body_mat))
	root.add_child(_box(Vector3(0.68, 0.12, 0.32), Vector3(-0.22, 0.72, 0.0), seat_mat))
	root.add_child(_box(Vector3(0.12, 0.10, 0.58), Vector3(0.46, 1.02, 0.0), seat_mat))
	root.add_child(_box(Vector3(0.08, 0.12, 0.14), Vector3(0.57, 0.94, 0.0), head_mat))
	root.add_child(_box(Vector3(0.06, 0.10, 0.14), Vector3(-0.72, 0.58, 0.0), tail_mat))
	wheels.append(_wheel(0.22, 0.12, Vector3(0.52, 0.22, 0.0), root))
	wheels.append(_wheel(0.22, 0.12, Vector3(-0.52, 0.22, 0.0), root))
	return {"root": root, "wheels": wheels}


func _wheel(radius: float, width: float, pos: Vector3, parent: Node3D) -> Node3D:
	var tire_mat := _mat(Color(0.08, 0.08, 0.09), 0.9)
	var rim_mat := _mat(Color(0.65, 0.67, 0.70), 0.35, 0.6)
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
	rim_cyl.top_radius = radius * 0.55
	rim_cyl.bottom_radius = radius * 0.55
	rim_cyl.height = width + 0.02
	rim_cyl.radial_segments = 10
	var rim := MeshInstance3D.new()
	rim.mesh = rim_cyl
	rim.material_override = rim_mat
	rim.rotation.x = PI * 0.5
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(rim)
	return pivot


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


func _mat(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _emissive_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _setup_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = 58.0
	add_child(_camera)
	_update_camera()


func _update_camera() -> void:
	if _camera == null:
		return
	var offset := Vector3(
		cos(_cam_angle) * cos(_cam_pitch),
		sin(_cam_pitch),
		sin(_cam_angle) * cos(_cam_pitch)
	) * _cam_dist
	_camera.position = offset + Vector3(0.0, 0.8, 0.0)
	_camera.look_at(Vector3(0.0, 0.8, 0.0), Vector3.UP)
