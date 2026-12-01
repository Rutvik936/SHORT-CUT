extends Node3D

const Subtitle := preload("res://scenes/prototypes/optional_subtitle.tscn")
const LINES: Array[String] = [
	"Later that morning...",
	"Rutvik: Maa...",
	"Mother: Rutvik? Kahan tha tu? Kitni chinta ho rahi thi.",
	"Rutvik: Sorry maa... aane mein thodi der ho gayi.",
	"Mother: Ab aa gaya na? Bas, mere paas baith.",
	"Rutvik: Haan maa.",
]
const DURATIONS := [2.5, 2.0, 3.5, 3.1, 3.0, 1.9]
const TITLE := "SURVIVED"
const DESCRIPTION := "You survived the night.\nBut the curse still lives on."

var safe
var curtain: ColorRect
var subtitles: Label
var card: CenterContainer
var camera: Camera3D
var timeline: Tween
var locked := false
var states: Dictionary[Node, bool] = {}
var player_input := false
var was_hud_visible := false
var was_reticle_visible := false


func begin(chapter) -> void:
	safe = chapter
	locked = true
	for node: Node in [safe.player, safe.bike, safe.interaction, safe]:
		states[node] = node.is_physics_processing()
		node.set_physics_process(false)
	player_input = safe.player.is_processing_unhandled_input()
	safe.player.set_process_unhandled_input(false)
	safe.subtitle.clear()
	safe.pending_lines.clear()
	var hud: CanvasLayer = safe.jungle.opening.get_node("HUD")
	var reticle: CanvasLayer = safe.interaction.get_node("HUD")
	was_hud_visible = hud.visible
	was_reticle_visible = reticle.visible
	hud.hide()
	reticle.hide()
	_build_room()
	_build_presentation()
	timeline = create_tween()
	timeline.tween_property(curtain, "color:a", 1.0, 1.0)
	timeline.tween_callback(camera.make_current)
	timeline.tween_callback(_line.bind(0))
	timeline.tween_property(curtain, "color:a", 0.0, 1.0)
	timeline.tween_interval(float(DURATIONS[0]) - 1.0)
	for index in range(1, LINES.size()):
		timeline.tween_callback(_line.bind(index))
		timeline.tween_interval(DURATIONS[index])
	timeline.tween_property(curtain, "color:a", 1.0, 1.0)
	timeline.tween_callback(_show_ending)


func _line(index: int) -> void:
	subtitles.duration = DURATIONS[index]
	subtitles.show_line(LINES[index])


func _show_ending() -> void:
	subtitles.clear()
	card.show()


func restore_controls() -> void:
	if not locked:
		return
	locked = false
	timeline.kill()
	for node in states:
		node.set_physics_process(states[node])
	safe.player.set_process_unhandled_input(player_input)
	safe.jungle.opening.get_node("HUD").visible = was_hud_visible
	safe.interaction.get_node("HUD").visible = was_reticle_visible
	safe.player.camera.make_current()
	hide()
	card.get_parent().hide()


func _build_presentation() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 15
	add_child(canvas)
	curtain = ColorRect.new()
	curtain.color = Color(0, 0, 0, 0)
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(curtain)
	subtitles = Subtitle.instantiate()
	canvas.add_child(subtitles)
	card = CenterContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 18)
	card.add_child(stack)
	for entry in [[TITLE, 44, Color(0.88, 0.81, 0.66)], [DESCRIPTION, 22, Color(0.91, 0.92, 0.87)]]:
		var label := Label.new()
		label.text = entry[0]
		label.add_theme_font_size_override("font_size", entry[1])
		label.add_theme_color_override("font_color", entry[2])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stack.add_child(label)
	card.hide()


func _build_room() -> void:
	# Place the cinematic set clear of the game world. The actual player and bike stay at the exit.
	position = Vector3(0, 140, 0)
	var wall := Color(0.72, 0.77, 0.75)
	var metal := Color(0.59, 0.64, 0.65)
	var linen := Color(0.85, 0.89, 0.88)
	var blanket := Color(0.42, 0.56, 0.65)
	_box(Vector3(0, -0.11, 0), Vector3(6.6, 0.22, 5.5), Color(0.66, 0.66, 0.61))
	_box(Vector3(0, 1.45, -2.35), Vector3(6.6, 3.0, 0.15), wall)
	_box(Vector3(-3.22, 1.45, 0), Vector3(0.16, 3.0, 5.5), wall)
	_box(Vector3(3.22, 1.45, 0), Vector3(0.16, 3.0, 5.5), wall)
	_box(Vector3(-1.55, 1.95, -2.25), Vector3(1.7, 1.05, 0.05), Color(0.72, 0.83, 0.87))
	_box(Vector3(-1.55, 1.95, -2.21), Vector3(0.055, 1.05, 0.055), linen)
	_box(Vector3(-1.55, 1.42, -2.2), Vector3(1.86, 0.06, 0.26), linen)
	_box(Vector3(0.5, 0.52, -0.6), Vector3(1.08, 0.16, 2.45), metal)
	_box(Vector3(0.5, 0.67, -0.6), Vector3(1.05, 0.17, 2.38), linen)
	_box(Vector3(0.5, 0.82, -1.37), Vector3(0.64, 0.13, 0.47), linen)
	_box(Vector3(0.5, 0.90, -0.30), Vector3(0.88, 0.29, 1.5), blanket)
	for at: Vector3 in [Vector3(0.08, 0.25, -1.5), Vector3(0.92, 0.25, -1.5),
			Vector3(0.08, 0.25, 0.4), Vector3(0.92, 0.25, 0.4)]:
		_box(at, Vector3(0.075, 0.52, 0.075), metal)
	_oval(Vector3(0.5, 0.99, -0.92), Vector3(0.55, 0.34, 0.62), Color(0.52, 0.68, 0.71))
	_oval(Vector3(0.5, 1.07, -1.26), Vector3(0.30, 0.32, 0.36), Color(0.47, 0.32, 0.23))
	_oval(Vector3(0.51, 1.13, -1.37), Vector3(0.32, 0.25, 0.28), Color(0.12, 0.105, 0.09))
	_oval(Vector3(0.78, 1.06, -0.66), Vector3(0.18, 0.11, 0.32), Color(0.47, 0.32, 0.23))
	_box(Vector3(1.47, 0.37, -1.22), Vector3(0.55, 0.74, 0.56), Color(0.48, 0.53, 0.49))
	_box(Vector3(1.47, 0.78, -1.22), Vector3(0.56, 0.08, 0.57), linen)
	_box(Vector3(-0.75, 0.44, -0.12), Vector3(0.44, 0.09, 0.46), Color(0.30, 0.42, 0.43))
	_box(Vector3(-0.95, 0.67, -0.12), Vector3(0.08, 0.50, 0.46), Color(0.30, 0.42, 0.43))
	var lamp := OmniLight3D.new()
	lamp.light_energy = 1.3
	lamp.omni_range = 9.0
	lamp.light_color = Color(1.0, 0.95, 0.86)
	add_child(lamp)
	lamp.position = Vector3(-1.0, 2.65, 0.65)
	camera = Camera3D.new()
	camera.fov = 49.0
	add_child(camera)
	camera.position = Vector3(-2.45, 1.50, 1.8)
	camera.look_at(to_global(Vector3(0.42, 0.95, -0.88)))


func _box(at: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh(at, mesh, color)


func _oval(at: Vector3, size: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 12
	mesh.rings = 6
	_mesh(at, mesh, color).scale = size


func _mesh(at: Vector3, mesh: PrimitiveMesh, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	add_child(node)
	node.position = at
	return node
