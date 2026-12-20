extends "res://scripts/tests/parking_golden_hour.gd"
## The forecourt is authored in the editor. Only the guard, wind and local
## transition need updates. Leave the shared city environment untouched.
@onready var _bike := get_node_or_null("../Motorcycle") as Node3D
@onready var _contact := get_node_or_null("BulletContact") as MeshInstance3D
var _night: Environment
var _outside: Environment
var _last_weight := -1.

func _ready() -> void:
	var guard := get_node_or_null("Gate/GateWatch/guard")
	if guard:
		var body: MeshInstance3D = guard.find_children("*","MeshInstance3D",true,false)[0]
		idle = ShaderMaterial.new()
		idle.shader = preload("res://assets/street/guard_idle.gdshader")
		idle.set_shader_parameter("uniform_map",body.get_active_material(0).albedo_texture)
		body.material_override = idle
	for plant in $Gate.get_children():
		if plant.name.begins_with("Shrub"): shrubs.append(plant)
	for vehicle in $Vehicles.get_children():
		if not vehicle.has_meta("paint"): continue
		for mesh: MeshInstance3D in vehicle.find_children("*","MeshInstance3D",true,false):
			if mesh.name == "Contact": continue
			mesh.visibility_range_end = 65.
			mesh.lod_bias = .72
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var paint := mesh.get_active_material(0).duplicate() as StandardMaterial3D
			paint.albedo_color = vehicle.get_meta("paint")
			paint.roughness = .44
			paint.metallic = .11
			paint.metallic_specular = .56
			mesh.material_override = paint
	# Tone down the waxy sheen of the broad leaves under the parking tubes.
	var border := get_node_or_null("Gate/BorderLeaves22") as MultiMeshInstance3D
	if border and border.multimesh:
		var leaves := border.multimesh.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		leaves.albedo_color *= Color(.58,.71,.55)
		leaves.roughness = .92
		border.material_override = leaves
	var world := get_parent().get_node_or_null("Evening") as WorldEnvironment
	if world and world.environment:
		_outside = world.environment
		_night = _outside.duplicate()
		world.environment = _night

func _process(delta: float) -> void:
	super._process(delta)
	# The Bullet moves independently. Only project its contact on the flat forecourt.
	if is_instance_valid(_bike) and _contact:
		var bike_position := to_local(_bike.global_position)
		_contact.visible = absf(bike_position.x) < 11.2 and bike_position.z > -2. and bike_position.z < 10.5 and absf(bike_position.y) < .18
		if _contact.visible:
			_contact.position = Vector3(bike_position.x,.031,bike_position.z)
			_contact.rotation.y = _bike.rotation.y
	if not _night: return
	var camera := get_viewport().get_camera_3d()
	if not camera: return
	var p := to_local(camera.global_position)
	var weight := (1.-smoothstep(7.5,15.0,p.z))*(1.-smoothstep(12.,16.,absf(p.x)))
	if is_equal_approx(weight,_last_weight): return
	_last_weight = weight
	_night.ambient_light_color = _outside.ambient_light_color.lerp(Color("#b0bed2"),weight)
	_night.ambient_light_energy = lerpf(_outside.ambient_light_energy,.235,weight)
	_night.background_energy_multiplier = lerpf(_outside.background_energy_multiplier,1.55,weight)
	_night.adjustment_saturation = lerpf(_outside.adjustment_saturation,.91,weight)
	_night.adjustment_contrast = lerpf(_outside.adjustment_contrast,1.01,weight)
