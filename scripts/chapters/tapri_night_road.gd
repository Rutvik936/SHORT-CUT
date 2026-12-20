extends Node3D

const BHAKSHI := preload("res://assets/characters/tapri_bhakshi_flying.glb")
const Audio := preload("res://scripts/chapters/haveli_audio.gd")
const RIDE_IN_TIME := 2.0
const FLIGHT_TIME := 0.46 / 0.85
const BREAK_START := RIDE_IN_TIME + FLIGHT_TIME + 1.0
const RESTORE_TIME := BREAK_START + 1.0
const SMOKE_SHADER := preload("res://assets/environments/tapri_shadow_smoke.gdshader")

var started := false
var sequence_active := false
var elapsed := 0.0
var broken_count := 0
var _bike: CharacterBody3D
var _player: CharacterBody3D
var _camera: Camera3D
var _interaction: Node
var _shadow: Node3D
var _whoosh: AudioStreamPlayer3D
var _glass: AudioStreamWAV
var _smoke: Array[MeshInstance3D] = []
var _eyes: Array[MeshInstance3D] = []
var _hair := ImmediateMesh.new()
var _camera_entry: Vector3
var _entry_yaw := 0.0
var _entry_speed := 0.0
var _crossing_z := 0.0
var _shard_mesh: QuadMesh
var _spark_mesh: BoxMesh


func start(bike: CharacterBody3D, player: CharacterBody3D, interaction: Node) -> void:
	if started:
		return
	started = true
	sequence_active = true
	_bike = bike
	_player = player
	_camera = player.camera
	_interaction = interaction
	_camera_entry = _camera.rotation
	_entry_yaw = bike.rotation.y
	_entry_speed = clampf(bike._speed, 0.0, bike.max_speed)
	bike.set_physics_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	interaction.set_physics_process(false)
	interaction._pending_actions.clear()
	_glass = Audio.cue(0.43, [0.0, 0.025, 0.069, 0.115], 2830.0, 38.0, 26)
	_shard_mesh = QuadMesh.new()
	_shard_mesh.size = Vector2(0.065, 0.1)
	_shard_mesh.material = _flash_material(Color(0.56, 0.72, 0.83))
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(0.022, 0.088, 0.022)
	_spark_mesh.material = _flash_material(Color(1.0, 0.67, 0.19))


func advance(delta: float) -> void:
	elapsed = minf(elapsed + delta, RESTORE_TIME)
	var cruise := minf(_bike.max_speed, 2.6)
	var settle := smoothstep(0.0, 0.65, elapsed)
	var release := smoothstep(RESTORE_TIME - 0.65, RESTORE_TIME, elapsed)
	var speed := lerpf(lerpf(_entry_speed, cruise, settle), _entry_speed, release)
	_bike.rotation.y = lerp_angle(_entry_yaw, 0.0, settle)
	var correction := clampf(-_bike.global_position.x, -0.55, 0.55) * settle
	_bike.velocity = Vector3(correction, -0.8, -speed)
	_bike.move_and_slide()
	_bike._sync_player()
	var flight_elapsed := elapsed - RIDE_IN_TIME
	var jerk := sin(PI * smoothstep(0.095, 0.38, flight_elapsed))
	_camera.rotation = _camera_entry.lerp(Vector3.ZERO, smoothstep(0.0, 0.18, elapsed))
	_camera.rotation += Vector3(-0.047, 0.036, -0.039) * jerk

	if flight_elapsed >= -0.00001:
		if _shadow == null:
			_crossing_z = _bike.global_position.z - 4.2
			_make_shadow()
			_whoosh = _play_at(_shadow.global_position,
				Audio.cue(FLIGHT_TIME, [0.0, 0.065], 94.0, 12.0, 22), -4.0)
		if flight_elapsed < FLIGHT_TIME:
			var progress := clampf(flight_elapsed / FLIGHT_TIME, 0.0, 1.0)
			_shadow.global_position = _flight_position(progress)
			for eye in _eyes:
				eye.visible = progress > 0.27 and progress < 0.70
			_update_hair(progress)
			_update_smoke(progress)
			if is_instance_valid(_whoosh):
				_whoosh.global_position = _shadow.global_position
		else:
			_shadow.hide()
			for puff in _smoke:
				puff.hide()

	if broken_count == 0 and elapsed + 0.00001 >= BREAK_START:
		for lamp: Node3D in $Streetlights.get_children():
			_break_light(lamp)
			broken_count += 1

	if elapsed >= RESTORE_TIME:
		sequence_active = false
		_bike._speed = speed
		_bike.set_physics_process(true)
		_player.set_physics_process(true)
		_player.set_process_unhandled_input(true)
		_interaction.set_physics_process(true)


func _flight_position(progress: float) -> Vector3:
	return Vector3(lerpf(-8.7, 8.7, progress),
		1.02 + 0.44 * sin(progress * PI), _crossing_z - progress * 1.6)


func _make_shadow() -> void:
	_shadow = BHAKSHI.instantiate()
	add_child(_shadow)
	_shadow.rotation = Vector3(-0.04, PI + 0.12, 0.09)
	var material := _flash_material(Color(0.012, 0.014, 0.020))
	if _shadow is MeshInstance3D:
		_shadow.material_override = material
		_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mesh: MeshInstance3D in _shadow.find_children("*", "MeshInstance3D"):
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_shadow_details(material)
	_shadow.global_position = _flight_position(0.0)
	_shadow.show()


func _add_shadow_details(shadow_material: Material) -> void:
	# The flying GLB was reduced to one surface. Place the two pinpoints at the source eyes.
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.015
	eye_mesh.height = 0.030
	eye_mesh.radial_segments = 6
	eye_mesh.rings = 3
	var eye_material := _flash_material(Color(1.0, 0.73, 0.035))
	# Keep pinpoints readable over the simplified face only while the model is over the road.
	eye_material.no_depth_test = true
	eye_material.render_priority = 2
	eye_mesh.material = eye_material
	for at in [Vector3(-0.710, -0.010, -0.133), Vector3(-0.678, 0.042, -0.134)]:
		var eye := MeshInstance3D.new()
		eye.mesh = eye_mesh
		eye.position = at
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shadow.add_child(eye)
		_eyes.append(eye)
	var strands := MeshInstance3D.new()
	strands.mesh = _hair
	strands.material_override = shadow_material
	strands.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.add_child(strands)
	var smoke_quad := QuadMesh.new()
	smoke_quad.size = Vector2(1.7, 0.85)
	for i in 7:
		var puff := MeshInstance3D.new()
		var material := ShaderMaterial.new()
		material.shader = SMOKE_SHADER
		material.set_shader_parameter(&"phase", float(i) * 2.3)
		puff.mesh = smoke_quad
		puff.material_override = material
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(puff)
		_smoke.append(puff)


func _update_hair(progress: float) -> void:
	_hair.clear_surfaces()
	for strand in 5:
		_hair.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for segment in 12:
			var t := float(segment) / 11.0
			var wave := sin(t * 7.1 - progress * 11.0 + strand * 0.75) * t
			var point := Vector3(-0.61 + t * (1.42 + strand * 0.065),
				0.04 + strand * 0.031 + (wave * 0.092 + 0.12) * t,
				-0.17 - strand * 0.021 + wave * 0.105)
			var half_width := 0.017 * (1.0 - t) + 0.001
			_hair.surface_add_vertex(point - Vector3.UP * half_width)
			_hair.surface_add_vertex(point + Vector3.UP * half_width)
		_hair.surface_end()


func _update_smoke(progress: float) -> void:
	for i in _smoke.size():
		var lag := 0.042 + i * 0.024
		var trail_at := progress - lag
		var opacity := smoothstep(0.0, 0.11, trail_at)
		opacity *= (1.0 - smoothstep(0.74, 1.0, progress)) * (0.60 - i * 0.075)
		var puff := _smoke[i]
		puff.visible = opacity > 0.005
		if puff.visible:
			puff.global_position = _flight_position(trail_at) + Vector3(0.0, -0.05 + i * 0.02, 0.14)
			puff.look_at(_camera.global_position, Vector3.UP)
			puff.material_override.set_shader_parameter(&"opacity", opacity)


func _break_light(lamp: Node3D) -> void:
	var light: SpotLight3D = lamp.get_node("RoadLight")
	light.hide()
	lamp.get_node("StreetlightModel/WarmLEDLens").hide()
	var origin := light.global_position
	_play_at(origin, _glass, -11.0)
	if DisplayServer.get_name() != "headless":
		_emit(origin, _shard_mesh, 14, 0.52, 1.8)
		_emit(origin, _spark_mesh, 12, 0.22, 3.8)


func _play_at(origin: Vector3, stream: AudioStreamWAV, gain: float) -> AudioStreamPlayer3D:
	if DisplayServer.get_name() == "headless":
		return null
	var sound := AudioStreamPlayer3D.new()
	add_child(sound)
	sound.global_position = origin
	sound.stream = stream
	sound.volume_db = gain
	sound.unit_size = 6.0
	sound.max_distance = 43.0
	sound.finished.connect(sound.queue_free)
	sound.play()
	return sound


func _emit(origin: Vector3, mesh: Mesh, amount: int, lifetime: float, speed: float) -> void:
	var burst := CPUParticles3D.new()
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.amount = amount
	burst.lifetime = lifetime
	burst.mesh = mesh
	burst.direction = Vector3.DOWN
	burst.spread = 72.0
	burst.initial_velocity_min = speed * 0.35
	burst.initial_velocity_max = speed
	burst.gravity = Vector3.DOWN * 9.8
	burst.angular_velocity_min = -180.0
	burst.angular_velocity_max = 180.0
	add_child(burst)
	burst.global_position = origin
	burst.finished.connect(burst.queue_free)
	burst.emitting = true


func _flash_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	return material
