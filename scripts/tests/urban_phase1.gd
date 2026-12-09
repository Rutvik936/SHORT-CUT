extends "res://scripts/tests/parking_test.gd"

const UrbanAnimals := preload("res://scripts/tests/urban_animals.gd")

signal preparation_finished

## Render the first-use views on the gameplay viewport, with no second world or texture cache.
const WARMUP_VIEWS := [
	[Vector3(-9.8, 1.65, 2.2), Vector3(1, 1.4, 2.2)],
	[Vector3(-3.2, 1.65, 2.2), Vector3(0, 1.4, 8)],
	[Vector3(0, 1.65, 12.35), Vector3(0, 1.4, 20)],
	[Vector3(-2.95, 1.62, 17.82), Vector3(-12.95, -1.5, 18.62)],
	[Vector3(-4.71, 1.62, 17.92), Vector3(-14.71, -1.52, 17.78)],
	[Vector3(-5.65, 1.62, 17.88), Vector3(-15.65, 1.4, 17.60)],
	[Vector3(-26.61, 1.62, 17.85), Vector3(-36.61, -1.52, 17.85)],
	[Vector3(-32, 1.65, 17.85), Vector3(0, 1.4, 17.85)],
	[Vector3(-63, 1.65, 17.85), Vector3(-95, 1.4, 17.85)],
	[Vector3(-94, 1.65, 17.85), Vector3(-39, 1.4, 17.85)],
	[Vector3(-96.82, 1.62, 17.85), Vector3(-106.82, 0.37, 18.19)],
]

var prepared := false


func _ready() -> void:
	super._ready()
	$DuskKey.rotation_degrees = Vector3(-28, -35, 0)
	$DuskKey.light_color = Color(0.56, 0.69, 0.96)
	$DuskKey.light_energy = 0.28
	$DuskKey.directional_shadow_max_distance = 36.0
	$DuskKey.shadow_blur = 1.35
	$EntranceLight.light_color = Color(1.0, 0.78, 0.48)
	$EntranceLight.light_energy = 1.85
	$CanopyLight.light_color = Color(1.0, 0.82, 0.56)
	$CanopyLight.light_energy = 1.45
	$GateLight.light_color = Color(1.0, 0.8, 0.52)
	$GateLight.light_energy = 1.25
	var animals := UrbanAnimals.new()
	add_child(animals)
	animals.populate(self)
	if DisplayServer.get_name() == "headless":
		prepared = true
		return
	_prepare_route()


func _prepare_route() -> void:
	var player := $Player
	var camera: Camera3D = player.camera
	var bullet_visuals: Node3D = $Motorcycle/Visuals
	var parked_visual_pose := bullet_visuals.transform
	player.encounter_motion_locked = true
	player.set_process_unhandled_input(false)
	player.interaction.set_physics_process(false)
	$StatusHUD.set_process_unhandled_key_input(false)

	var cover := CanvasLayer.new()
	cover.layer = 100
	add_child(cover)
	var background := ColorRect.new()
	background.color = Color.BLACK
	cover.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var status := Label.new()
	status.text = "Preparing parking and road…"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	background.add_child(status)
	status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var preview := Camera3D.new()
	preview.fov = camera.fov
	preview.near = camera.near
	preview.far = camera.far
	preview.cull_mask = 0
	add_child(preview)
	preview.make_current()
	await RenderingServer.frame_post_draw
	preview.cull_mask = camera.cull_mask
	for view in WARMUP_VIEWS:
		preview.global_position = view[0]
		preview.look_at(view[1])
		# Include the original Bullet's materials under the streetlights without moving its body.
		var rider_basis := Basis(Vector3.UP, preview.global_rotation.y)
		var bike_position := preview.global_position - Vector3.UP * camera.position.y
		bullet_visuals.global_transform = Transform3D(rider_basis, bike_position) * parked_visual_pose
		await RenderingServer.frame_post_draw

	bullet_visuals.transform = parked_visual_pose
	camera.make_current()
	preview.queue_free()
	await RenderingServer.frame_post_draw
	cover.queue_free()
	player.encounter_motion_locked = false
	player.set_process_unhandled_input(true)
	player.interaction.set_physics_process(true)
	$StatusHUD.set_process_unhandled_key_input(true)
	prepared = true
	preparation_finished.emit()
