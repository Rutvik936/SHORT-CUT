extends Node3D

const Forest := preload("res://scripts/ui/menu_forest.gd")
const Bullet := preload("res://scenes/vehicles/motorcycle.tscn")
const Preferences := preload("res://scripts/ui/interface_settings.gd")
const BulletFinish := preload("res://scripts/ui/menu_bullet_finish.gd")
const MIST := preload("res://assets/ui/menu/light_mist.gdshader")
const OPTICS := preload("res://assets/ui/menu/headlight_optics.gdshader")
const FOREST_AUDIO := preload("res://assets/ui/menu/night_forest.wav")
const STEADY_ENERGY := 6.0

@onready var _settings: Preferences = get_node("/root/InterfaceSettings")
@onready var _environment: Environment = $Environment.environment
var _random := RandomNumberGenerator.new()
var _mist: Array[MeshInstance3D] = []
var _beam: Array[ShaderMaterial] = []
var _forest: Forest
var _lamp: SpotLight3D
var _lens: ShaderMaterial
var _lens_bounce: OmniLight3D
var _flicker_clock: Timer
var _flicker: Tween
var _lamp_fraction := 1.0
var _flicker_enabled := true


func _ready() -> void:
	_random.randomize()
	_forest = Forest.new()
	_forest.name = "NightForest"
	add_child(_forest)
	_forest.build()
	var source := Bullet.instantiate()
	var bike := source.get_node("Visuals") as Node3D
	source.remove_child(bike)
	source.free()
	bike.name = "BulletVisuals"
	add_child(bike)
	bike.position = Vector3(1.05, 0.0, 0.22)
	bike.rotation.y = deg_to_rad(125.0)
	$Camera3D.look_at(Vector3(0.79, 0.84, -8.0))
	BulletFinish.apply(bike, _environment)
	_add_headlight(bike)
	_add_moon()
	_add_ground_mist(Vector3(-0.15, 0.23, -8.0), Vector2(11.0, 0.75), 0.11)
	_add_ground_mist(Vector3(-1.25, 0.56, -16.0), Vector2(16.0, 1.4), 0.13)
	_add_ground_mist(Vector3(-2.10, 0.79, -25.0), Vector2(21.0, 2.2), 0.16)
	_flicker_clock = Timer.new()
	_flicker_clock.one_shot = true
	_flicker_clock.timeout.connect(_begin_flicker)
	add_child(_flicker_clock)
	_settings.changed.connect(_apply_preferences)
	_apply_preferences()
	if _flicker_enabled:
		_schedule_flicker()
	_add_ambience()


func _apply_preferences() -> void:
	_environment.fog_enabled = _settings.values.fog
	for layer in _mist:
		layer.visible = _settings.values.fog
	if _flicker_enabled == _settings.values.menu_flicker:
		return
	_flicker_enabled = _settings.values.menu_flicker
	if _flicker_enabled:
		_schedule_flicker()
	else:
		_flicker_clock.stop()
		if _flicker != null:
			_flicker.kill()
		_set_lamp(1.0)


func _add_headlight(bike: Node3D) -> void:
	var marker := bike.find_child("MARK_Headlight", true, false) as Node3D
	var lens_mesh := bike.find_child("Round headlamp shell and optical fluting", true, false) as MeshInstance3D
	for index in lens_mesh.mesh.get_surface_count():
		var material := lens_mesh.get_active_material(index) as StandardMaterial3D
		if material.resource_name.contains("Headlamp optical face"):
			_lens = ShaderMaterial.new()
			_lens.shader = OPTICS
			lens_mesh.set_surface_override_material(index, _lens)
			break
	_lamp = SpotLight3D.new()
	_lamp.name = "IntermittentHeadlight"
	# The marker is just above the optical centre. This is the centre of the fluted lens.
	_lamp.position = bike.to_local(marker.global_position) + Vector3(0, -0.006, -0.002)
	_lamp.rotation_degrees.x = -6.5
	_lamp.light_color = Color("#ffcf99")
	_lamp.spot_range = 10.0
	_lamp.spot_angle = 33.0
	_lamp.spot_attenuation = 0.72
	_lamp.light_specular = 0.70
	bike.add_child(_lamp)
	if _lens != null:
		_lens.set_shader_parameter("optical_center", _lamp.global_position)
		_lens.set_shader_parameter("optical_right", bike.global_basis.x)
		_lens.set_shader_parameter("optical_up", bike.global_basis.y)
	# Subtle, bike-only bounce from the lamp area. This adds no light to the forest.
	for part: MeshInstance3D in bike.find_children("*", "MeshInstance3D", true, false):
		part.set_layer_mask_value(2, true)
	_lens_bounce = OmniLight3D.new()
	_lens_bounce.name = "Warm local bounce"
	_lens_bounce.position = Vector3(0.35, 0.56, -0.79)
	_lens_bounce.light_cull_mask = 2
	_lens_bounce.light_color = Color("#f3bc86")
	_lens_bounce.omni_range = 1.79
	_lens_bounce.omni_attenuation = 0.79
	bike.add_child(_lens_bounce)
	_forest.road_finish.set_shader_parameter("lamp_position", _lamp.global_position)
	var direction := -_lamp.global_basis.z
	_forest.road_finish.set_shader_parameter("lamp_forward", direction)
	var view: Vector3 = $Camera3D.global_position - _lamp.global_position
	var ribbon_plane: Vector3 = direction.cross(view).normalized()
	for angle in [-0.34, 0.19]:
		var beam := _mist_card("Expanding headlight haze", Vector2.ONE, Color(1.0, 0.71, 0.43, 0.44), true)
		beam.mesh = _beam_mesh(direction, ribbon_plane.rotated(direction, angle))
		beam.position = _lamp.global_position + direction * 0.016
		_beam.append(beam.material_override)
	var glow := _mist_card("Warm lens scatter", Vector2(0.55, 0.55), Color(1.0, 0.70, 0.40, 0.52), false)
	glow.position = _lamp.global_position + direction * 0.027
	glow.look_at($Camera3D.global_position, Vector3.UP, true)
	glow.material_override.set_shader_parameter("halo", true)
	_beam.append(glow.material_override)
	_set_lamp(1.0)


func _beam_mesh(direction: Vector3, cross_axis: Vector3) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var near_low := cross_axis * -0.071
	var near_high := cross_axis * 0.071
	var far_low := direction * 5.8 - cross_axis * 1.70
	var far_high := direction * 5.8 + cross_axis * 1.70
	var vertices := [near_low, near_high, far_low, far_low, near_high, far_high]
	var uv := [Vector2(0, 1), Vector2(0, 0), Vector2(1, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 0)]
	for index in vertices.size():
		surface.set_uv(uv[index])
		surface.add_vertex(vertices[index])
	return surface.commit()


func _set_lamp(value: float) -> void:
	_lamp_fraction = value
	_lamp.light_energy = STEADY_ENERGY * value
	if _lens != null:
		_lens.set_shader_parameter("gain", value)
	_lens_bounce.light_energy = 0.9 * value
	for haze in _beam:
		haze.set_shader_parameter("gain", value)
	_forest.road_finish.set_shader_parameter("lamp_level", value)


func _schedule_flicker() -> void:
	_flicker_clock.start(_random.randf_range(5.0, 10.0))


func _begin_flicker() -> void:
	if not _flicker_enabled:
		return
	_schedule_flicker()
	var duration := _random.randf_range(0.33, 0.66)
	var dips := 1 if _random.randf() < 0.45 else 2
	var first := _random.randf_range(0.26, 0.48)
	_flicker = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_flicker.tween_method(_set_lamp, 1.0, first, duration * 0.32)
	if dips == 2:
		var second := _random.randf_range(0.42, 0.63)
		_flicker.tween_method(_set_lamp, first, 0.84, duration * 0.20)
		_flicker.tween_method(_set_lamp, 0.84, second, duration * 0.17)
		_flicker.tween_method(_set_lamp, second, 1.0, duration * 0.31)
	else:
		_flicker.tween_interval(duration * 0.19)
		_flicker.tween_method(_set_lamp, first, 1.0, duration * 0.49)


func _add_moon() -> void:
	var disc := SphereMesh.new()
	disc.radius = 0.63
	disc.height = 1.26
	disc.radial_segments = 24
	disc.rings = 12
	var cold := StandardMaterial3D.new()
	cold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cold.albedo_color = Color("#bbced6")
	cold.disable_fog = true
	disc.material = cold
	var node := MeshInstance3D.new()
	node.name = "Moon behind canopy"
	node.mesh = disc
	node.position = Vector3(2.5, 9.2, -55.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var glow := _mist_card("Cold lunar scatter", Vector2(16.0, 16.0), Color(0.25, 0.42, 0.60, 0.19), false)
	glow.position = node.position + Vector3(0, 0, 0.35)
	glow.material_override.set_shader_parameter("halo", true)


func _add_ground_mist(center: Vector3, dimensions: Vector2, opacity: float) -> void:
	var mist := _mist_card("MovingFog", dimensions, Color(0.36, 0.49, 0.51, opacity), false)
	mist.position = center
	mist.rotation_degrees.y = 6.0
	var drift := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	drift.tween_property(mist, "position:x", center.x + 1.8, 24.0)
	drift.tween_property(mist, "position:x", center.x, 24.0)


func _mist_card(title: String, dimensions: Vector2, tint: Color, beam: bool) -> MeshInstance3D:
	var finish := ShaderMaterial.new()
	finish.shader = MIST
	finish.set_shader_parameter("tint", tint)
	finish.set_shader_parameter("beam", beam)
	var quad := QuadMesh.new()
	quad.size = dimensions
	var layer := MeshInstance3D.new()
	layer.name = title
	layer.mesh = quad
	layer.material_override = finish
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(layer, true)
	_mist.append(layer)
	return layer


func _add_ambience() -> void:
	var player := AudioStreamPlayer.new()
	player.name = "NightForestAmbience"
	var loop := FOREST_AUDIO.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	player.stream = loop
	player.bus = &"Ambient"
	player.volume_db = -13.0
	add_child(player)
	player.play()
