extends Node3D

const Audio := preload("res://scripts/chapters/haveli_audio.gd")
const PHOTO := "res://assets/haveli/wallet_mother_placeholder.svg"
const KALAM := "res://assets/fonts/kalam/Kalam-Regular.ttf"

var host
var canvas: CanvasLayer
var shade: ColorRect
var subtitle: Label
var skip_prompt: Label
var wallet: Node3D
var actor: Node3D
var sound: AudioStreamPlayer3D
var near_sound: AudioStreamPlayer
var laughter: AudioStreamPlayer3D
var footsteps: AudioStreamPlayer3D
var memory: SubViewportContainer
var memory_camera: Camera3D
var hindi: Font
var clips: Dictionary = {}


func build(exploration) -> void:
	host = exploration
	hindi = load(KALAM)
	canvas = CanvasLayer.new()
	canvas.layer = 35
	add_child(canvas)
	shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eyelids := Shader.new()
	eyelids.code = """
shader_type canvas_item;
void fragment() {
	float closing = COLOR.a;
	float edge = abs(UV.y - 0.5) * 2.0;
	float lid = smoothstep(1.0 - closing, 1.21 - closing, edge);
	float opacity = mix(closing, 1.0, lid * closing);
	COLOR = vec4(COLOR.rgb, opacity);
}
"""
	var lid_material := ShaderMaterial.new()
	lid_material.shader = eyelids
	shade.material = lid_material
	canvas.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	subtitle = _label(27, Control.PRESET_CENTER_BOTTOM)
	subtitle.offset_top = -95
	subtitle.offset_bottom = -46
	subtitle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	skip_prompt = _label(17, Control.PRESET_TOP_RIGHT)
	skip_prompt.offset_right = -26
	skip_prompt.offset_top = 24
	skip_prompt.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	actor = host.events.silhouette.duplicate(0)
	actor.name = "CinematicBhakshi"
	add_child(actor)
	stage_actor(Vector3(8.44, 3.50, 10.05), Vector3(9.70, 3.50, 9.55))
	actor.hide()
	wallet = Node3D.new()
	wallet.name = "Wallet"
	add_child(wallet)
	var leather := Color(0.24, 0.105, 0.052)
	_box(wallet, Vector3(-0.074, 0, 0), Vector3(0.145, 0.025, 0.19), leather)
	_box(wallet, Vector3(0.072, -0.004, 0), Vector3(0.14, 0.025, 0.19), leather.lightened(0.17))
	var paper := _box(wallet, Vector3(0.069, 0.011, 0), Vector3(0.094, 0.002, 0.126), Color(0.94, 0.83, 0.67))
	var picture := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.085, 0.113)
	var material := StandardMaterial3D.new()
	material.albedo_texture = _portrait()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	picture.mesh = plane
	picture.material_override = material
	picture.position.y = 0.0018
	paper.add_child(picture)
	wallet.position = Vector3(1.67, 0.045, 6.15)
	wallet.rotation.y = -0.18
	wallet.hide()
	sound = AudioStreamPlayer3D.new()
	sound.max_distance = 18
	sound.volume_db = -8
	add_child(sound)
	near_sound = AudioStreamPlayer.new()
	near_sound.volume_db = -14
	add_child(near_sound)
	laughter = _actor_audio("BhakshiLaughter", 1.35, -8.0)
	footsteps = _actor_audio("BhakshiFootsteps", 0.12, -12.0)
	clips = {
		"anklet": Audio.cue(0.7, [0.02, 0.16, 0.34], 820, 31, 41),
		"breath": Audio.cue(1.05, [0.04], 74, 3, 43),
		"impact": Audio.cue(0.65, [0.015], 50, 9, 45),
		"ring": Audio.cue(1.95, [0.03], 575, 2.2, 47),
		"mother": Audio.cue(2.7, [0.08, 1.05, 1.80], 173, 3.2, 51),
		"bell": Audio.cue(1.9, [0.06, 0.67], 471, 6, 53),
		"gallery_laugh": Audio.cue(12.0,
			[0.11, 0.35, 0.67, 2.15, 2.43, 2.71, 2.90, 5.10, 5.46, 5.77, 8.44, 8.75, 10.04, 10.36], 136, 8.0, 57),
		"recovery_laugh": Audio.cue(6.8, [0.12, 0.32, 3.89, 4.13, 4.42, 5.40, 5.71],
			136, 8.0, 57),
		"hall_laugh": Audio.cue(7.75, [0.07, 0.31, 0.57, 0.76, 3.92, 4.27, 4.91, 5.45, 6.1, 6.79, 7.40],
			136, 8.0, 57),
		"stairs": Audio.cue(12.0, [0.32, 0.65, 0.97, 1.29, 1.62, 2.01, 2.43, 2.83, 3.14, 3.49, 3.87,
			4.30, 4.79, 5.22, 5.66, 6.06, 6.50, 6.96, 7.39, 7.84, 8.26, 8.71, 9.18, 9.68, 10.13, 10.55, 11.0, 11.46],
			67.0, 28.0, 12),
	}


func _actor_audio(label: String, height: float, volume: float) -> AudioStreamPlayer3D:
	var emitter := AudioStreamPlayer3D.new()
	emitter.name = label
	emitter.position.y = height
	emitter.unit_size = 6.0
	emitter.max_distance = 18.0
	emitter.volume_db = volume
	actor.add_child(emitter)
	return emitter


func play_laughter(cue: String) -> void:
	laughter.stream = clips[cue]
	laughter.play()


func play_footsteps() -> void:
	footsteps.stream = clips["stairs"]
	footsteps.play()


func stop_bhakshi_audio() -> void:
	laughter.stop()
	footsteps.stop()


func _portrait() -> Texture2D:
	if ResourceLoader.exists(PHOTO):
		return load(PHOTO)
	var portrait := Image.new()
	if portrait.load(ProjectSettings.globalize_path(PHOTO)) == OK:
		return ImageTexture.create_from_image(portrait)
	return null


func _label(font_size: int, align: Control.LayoutPreset) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 6)
	canvas.add_child(label)
	label.set_anchors_and_offsets_preset(align)
	return label


func line(text: String, prayer := false) -> void:
	if subtitle.text == text:
		return
	if prayer and hindi != null:
		subtitle.add_theme_font_override("font", hindi)
	else:
		subtitle.remove_theme_font_override("font")
	subtitle.text = text


func play(cue: String, where: Vector3 = Vector3.INF) -> void:
	if where.is_finite():
		sound.global_position = where
		sound.stream = clips[cue]
		sound.play()
	else:
		near_sound.stream = clips[cue]
		near_sound.play()


func stage_actor(at: Vector3, target: Vector3) -> void:
	actor.position = at
	actor.look_at(to_global(Vector3(target.x, at.y, target.z)), Vector3.UP)


func build_memory() -> void:
	memory = SubViewportContainer.new()
	memory.stretch = true
	memory.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(memory)
	memory.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.move_child(memory, 0)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	memory.add_child(viewport)
	var room := Node3D.new()
	viewport.add_child(room)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.93, 0.69, 0.41)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.99, 0.82, 0.65)
	environment.ambient_light_energy = 0.6
	world.environment = environment
	room.add_child(world)
	var plaster := Color(0.69, 0.51, 0.34)
	_box(room, Vector3(0, -0.12, 0), Vector3(6.6, 0.24, 7.5), Color(0.38, 0.25, 0.19))
	_box(room, Vector3(0, 1.6, -3.4), Vector3(6.6, 3.2, 0.18), plaster)
	_box(room, Vector3(-3.25, 1.6, 0), Vector3(0.18, 3.2, 7.0), plaster)
	_box(room, Vector3(3.23, 0.55, 0), Vector3(0.18, 1.1, 7.0), plaster)
	_box(room, Vector3(3.23, 2.65, 0), Vector3(0.18, 1.15, 7.0), plaster)
	_box(room, Vector3(0, 1.6, 3.42), Vector3(6.6, 3.2, 0.18), plaster)
	_box(room, Vector3(0, 3.13, 0), Vector3(6.6, 0.15, 7.0), plaster.darkened(0.23))
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1, 0.76, 0.48)
	sun.light_energy = 1.05
	sun.rotation_degrees = Vector3(-28, 69, 0)
	room.add_child(sun)
	_box(room, Vector3(0, 0.015, 1.22), Vector3(2.9, 0.04, 2.85), Color(0.47, 0.23, 0.18))
	_box(room, Vector3(-0.85, 0.28, -2.39), Vector3(1.64, 0.56, 0.74), Color(0.32, 0.16, 0.09))
	_box(room, Vector3(-0.85, 0.84, -2.59), Vector3(0.89, 0.65, 0.19), Color(0.50, 0.27, 0.13))
	_sphere(room, Vector3(-0.85, 0.81, -2.45), Vector3(0.20, 0.26, 0.12), Color(0.75, 0.27, 0.10))
	_sphere(room, Vector3(-0.85, 1.04, -2.44), Vector3(0.087, 0.09, 0.06), Color(0.87, 0.52, 0.14))
	for x in [-1.36, -0.34]:
		_sphere(room, Vector3(x, 0.59, -2.14), Vector3(0.11, 0.036, 0.09), Color(0.77, 0.52, 0.25))
		_sphere(room, Vector3(x, 0.65, -2.14), Vector3(0.025, 0.06, 0.025), Color(1, 0.72, 0.28), true)
	var sari := Color(0.56, 0.23, 0.17)
	var skin := Color(0.62, 0.37, 0.22)
	_sphere(room, Vector3(-0.34, 0.25, 1.15), Vector3(0.46, 0.24, 0.38), sari)
	_sphere(room, Vector3(-0.37, 0.66, 1.09), Vector3(0.28, 0.42, 0.18), sari)
	_sphere(room, Vector3(-0.39, 1.14, 1.075), Vector3(0.17, 0.23, 0.16), Color(0.13, 0.075, 0.051))
	_sphere(room, Vector3(-0.32, 1.11, 1.16), Vector3(0.135, 0.18, 0.13), skin)
	_sphere(room, Vector3(-0.27, 1.15, 1.279), Vector3(0.018, 0.018, 0.012), sari)
	_sphere(room, Vector3(-0.15, 0.44, 1.39), Vector3(0.16, 0.07, 0.09), skin)
	_sphere(room, Vector3(-0.48, 0.45, 1.37), Vector3(0.13, 0.07, 0.09), skin)
	memory_camera = Camera3D.new()
	memory_camera.position = Vector3(0.82, 1.10, 2.23)
	room.add_child(memory_camera)
	memory_camera.look_at(Vector3(-0.30, 1.02, 1.12))
	memory_camera.current = true


func release_memory() -> void:
	if is_instance_valid(memory):
		memory.hide()
		memory.queue_free()
	memory = null


func stop() -> void:
	stop_bhakshi_audio()
	sound.stop()
	near_sound.stop()
	canvas.hide()
	hide()
	release_memory()


func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	return host._mesh_box(parent, at, size, color)


func _sphere(parent: Node3D, at: Vector3, size: Vector3, color: Color, luminous := false) -> void:
	var visual := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radial_segments = 12
	mesh.rings = 8
	visual.mesh = mesh
	visual.position = at
	visual.scale = size * 2.0
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if luminous:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	visual.material_override = material
	parent.add_child(visual)
