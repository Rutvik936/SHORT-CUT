extends Node3D

const Safe := preload("res://scripts/chapters/safe_jungle.gd")
const TITLE := "LOST IN THE LOOP"
const DESCRIPTION := "He took a shortcut home. He never found his way back."
const REALIZATION := "Phir wahi jagah... nahi yaar... ab aur nahi."
const FAILED_CALL := "Maa... main ghar kaise aaun?"
const KEEP_WALKING := "Nahi... mujhe ghar jaana hi hoga."
const DURATION := 28.0
const STAGES := [4.5, 9.5, 14.0, 23.0]

var safe: Safe
var running := false
var elapsed := 0.0
var stage := 0
var near_motorcycle := false
var anchor := Vector3.ZERO
var previous_mouse_mode := Input.MOUSE_MODE_CAPTURED
var next_step := 0.0
var hud_was_visible := false
var reticle_was_visible := false
var ghat: Node3D

var camera: Camera3D
var figure: Node3D
var step_audio: AudioStreamPlayer
var curtain: ColorRect
var phone: Label
var card: VBoxContainer
var retry_button: Button
var canvas: CanvasLayer

func _ready() -> void:
	_build_presentation()
	canvas.hide()

func begin(chapter: Safe, landmark: Vector3, landscape: Node3D) -> void:
	if running:
		return
	safe = chapter
	ghat = landscape
	running = true
	elapsed = 0
	stage = 0
	previous_mouse_mode = Input.mouse_mode
	near_motorcycle = safe.bike.mode == Safe.Bike.Mode.PARKED and safe.bike.is_stopped() \
		and safe.bike.global_position.distance_to(landmark) <= 12.0
	# The cinematic uses a placeholder silhouette. Existing physics actors stay at their actual positions.
	anchor = landmark + Vector3(0, 0, 2.0)
	if near_motorcycle:
		anchor = safe.bike.global_position
		anchor.x += -1.6 if anchor.x > 0 else 1.6
	var local := safe.road.to_local(anchor)
	anchor.y = safe.road.to_global(ghat.standing_position(Vector2(local.x, local.z))).y
	safe.relief_active = false
	safe.pending_lines.clear()
	safe.player.set_physics_process(false)
	safe.player.set_process_unhandled_input(false)
	safe.bike.set_physics_process(false)
	safe.interaction.set_physics_process(false)
	safe.set_physics_process(false)
	safe.jungle.combat_item_input = _consume_gameplay_key
	if safe.finale:
		safe.finale.ghost.sound.stop()
	else:
		safe.road.silence()
	safe.jungle.opening.objective.text = ""
	safe.interaction.prompt.text = ""
	var hud: Control = safe.jungle.tapri.gameplay_hud
	var reticle: CanvasLayer = safe.interaction.get_node("HUD")
	hud_was_visible = hud.visible
	reticle_was_visible = reticle.visible
	hud.hide()
	reticle.hide()
	canvas.show()
	figure.show()
	_show_line(REALIZATION)
	camera.make_current()
	_pose()

func _consume_gameplay_key(event: InputEventKey) -> bool:
	return event.physical_keycode != KEY_K

func _physics_process(delta: float) -> void:
	if not running or stage == 5:
		return
	elapsed = minf(DURATION, elapsed + delta)
	while stage < STAGES.size() and elapsed >= STAGES[stage]:
		stage += 1
		match stage:
			1:
				phone.text = "Calling sister…"
				phone.show()
			2:
				phone.text = "No Signal"
				_show_line(FAILED_CALL)
			3:
				phone.hide()
				_show_line(KEEP_WALKING)
				next_step = elapsed
			4:
				safe.subtitle.clear()
	_pose()
	if stage >= 3 and elapsed >= next_step and elapsed < 26.7:
		if step_audio.stream != null:
			step_audio.play()
		next_step += 0.55
	curtain.color.a = smoothstep(21.0, 24.5, elapsed)
	if elapsed >= DURATION:
		stage = 5
		card.show()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		retry_button.grab_focus()

func _pose() -> void:
	var feet := anchor
	var lift := smoothstep(14.0, 15.75, elapsed)
	if stage >= 3:
		var local := safe.road.to_local(anchor)
		var origin := ghat.Layout.JUNCTIONS[0] as Vector2
		var walk := origin.lerp(Vector2(4, -1494.1), smoothstep(15.5, 24.5, elapsed))
		var position := Vector2(local.x, local.z).lerp(walk, smoothstep(15.5, 19.5, elapsed))
		feet = safe.road.to_global(ghat.standing_position(position))
	figure.global_position = feet
	var sit := smoothstep(0.4, 3.9, elapsed) * (1.0 - lift)
	figure.scale.y = lerpf(1.0, 0.55, sit)
	var pull := smoothstep(16.0, 25.0, elapsed)
	camera.global_position = feet + Vector3(lerpf(2.05, 3.2, pull), lerpf(1.65 - sit * 0.4, 5.5, pull),
		lerpf(3.7, 15.0, pull))
	camera.look_at(feet + Vector3.UP * (1.1 - sit * 0.3))

func _show_line(line: String) -> void:
	safe.jungle._subtitle(line)

# The roadside capture uses the chapter's existing card and CP5 button.
# It does not play the lost-loop story or change the loop counter.
func show_capture(chapter: Safe) -> void:
	safe = chapter
	previous_mouse_mode = Input.mouse_mode
	hud_was_visible = safe.jungle.tapri.gameplay_hud.visible
	reticle_was_visible = safe.interaction.get_node("HUD").visible
	safe.jungle.tapri.gameplay_hud.hide()
	safe.interaction.get_node("HUD").hide()
	safe.player.set_physics_process(false)
	safe.player.set_process_unhandled_input(false)
	safe.interaction.set_physics_process(false)
	safe.set_physics_process(false)
	running = true
	stage = 5
	curtain.color.a = 1.0
	card.get_child(0).text = "YOU DIED"
	card.get_child(1).hide()
	canvas.show()
	card.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	retry_button.grab_focus()

func _retry() -> void:
	if running and stage == 5:
		safe.jungle.checkpoint.retry(Safe.Checkpoints.CP5)

func reset() -> void:
	if running:
		safe.player.set_physics_process(true)
		safe.player.set_process_unhandled_input(true)
		safe.bike.set_physics_process(true)
		safe.interaction.set_physics_process(true)
		safe.set_physics_process(true)
		safe.jungle.tapri.gameplay_hud.visible = hud_was_visible
		safe.interaction.get_node("HUD").visible = reticle_was_visible
		safe.player.camera.make_current()
		Input.mouse_mode = previous_mouse_mode
	running = false
	elapsed = 0
	stage = 0
	near_motorcycle = false
	canvas.hide()
	card.get_child(0).text = TITLE
	card.get_child(1).show()
	card.hide()
	phone.hide()
	figure.hide()
	curtain.color.a = 0
	step_audio.stop()

func _build_presentation() -> void:
	camera = Camera3D.new()
	add_child(camera)
	figure = Node3D.new()
	add_child(figure)
	for section: Array in [
		[Vector3(0, 1.14, 0), Vector3(0.42, 0.66, 0.26)],
		[Vector3(0, 1.64, 0), Vector3(0.27, 0.28, 0.26)],
		[Vector3(-0.13, 0.43, 0), Vector3(0.16, 0.82, 0.17)],
		[Vector3(0.13, 0.43, 0), Vector3(0.16, 0.82, 0.17)],
	]:
		var mesh := BoxMesh.new()
		mesh.size = section[1]
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.18, 0.16, 0.135)
		material.emission_enabled = true
		material.emission = Color(0.055, 0.047, 0.035)
		mesh.material = material
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.position = section[0]
		figure.add_child(instance)
	figure.hide()
	step_audio = AudioStreamPlayer.new()
	step_audio.volume_db = -19
	add_child(step_audio)
	if DisplayServer.get_name() != "headless":
		step_audio.stream = _step_clip()
	canvas = CanvasLayer.new()
	canvas.layer = 15
	add_child(canvas)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root)
	curtain = ColorRect.new()
	curtain.color = Color(0, 0, 0, 0)
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(curtain)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	phone = _label("Calling sister\nNo Signal", 27)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.07, 0.08, 0.09, 0.94)
	panel.set_content_margin_all(22)
	phone.add_theme_stylebox_override("normal", panel)
	phone.hide()
	center.add_child(phone)
	card = VBoxContainer.new()
	card.add_theme_constant_override("separation", 18)
	center.add_child(card)
	card.add_child(_label(TITLE, 42))
	card.add_child(_label(DESCRIPTION, 20))
	retry_button = Button.new()
	retry_button.text = "Retry"
	retry_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	retry_button.custom_minimum_size = Vector2(130, 42)
	retry_button.pressed.connect(_retry)
	card.add_child(retry_button)
	card.hide()

func _label(value: String, size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_constant_override("outline_size", 5)
	return label

func _step_clip() -> AudioStreamWAV:
	const RATE := 11025
	const COUNT := 1800
	var wave := AudioStreamWAV.new()
	wave.mix_rate = RATE
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedByteArray()
	samples.resize(COUNT * 2)
	var random := RandomNumberGenerator.new()
	random.seed = 920
	for index in COUNT:
		var t := float(index) / RATE
		var crunch := random.randf_range(-0.65, 0.65) + 0.35 * sin(TAU * 74 * t)
		samples.encode_s16(index * 2, roundi(14500 * crunch * exp(-24 * t)))
	wave.data = samples
	return wave
