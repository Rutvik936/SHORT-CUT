extends Node3D
## Separate reviewable Stage B scene: spawns Rutvik on the Bullet near FutureTrafficSeam.

const TrafficControllerScript := preload("res://scripts/traffic/traffic_controller.gd")

@onready var environment = $ApprovedParkingAndUrban
@onready var player: CharacterBody3D = $ApprovedParkingAndUrban/Player
@onready var bike: CharacterBody3D = $ApprovedParkingAndUrban/Motorcycle

var traffic: TrafficControllerScript


func _ready() -> void:
	while not environment.prepared:
		await get_tree().process_frame
	var debug_coordinates := player.get_node_or_null("Interaction/HUD/DebugCoordinates")
	if debug_coordinates is CanvasItem:
		debug_coordinates.hide()
	var status_hud: CanvasLayer = $ApprovedParkingAndUrban/StatusHUD
	status_hud.set_process_unhandled_key_input(false)
	var active_run_state = bike.run_state
	var subtitle: Node = status_hud.get_node_or_null("OptionalSubtitle")
	if subtitle != null and active_run_state != null and not active_run_state.dialogue_requested.is_connected(subtitle.show_line):
		active_run_state.dialogue_requested.connect(subtitle.show_line)

	traffic = TrafficControllerScript.new()
	traffic.name = "StageBTraffic"
	add_child(traffic)
	traffic.setup(bike, active_run_state, -1, true)

	# Place Bullet at FutureTrafficSeam (-96, 0.07, 17.85) facing West (-X) with engine on.
	bike.global_position = Vector3(-96.0, 0.07, 17.85)
	bike.rotation.y = PI * 0.5
	bike.fuel_consumption_enabled = false
	if player.interaction.attach_vehicle(bike, true):
		bike.mode = bike.Mode.RIDING
		bike._operator = player.interaction
		bike.engine_running = true
		bike._sync_player()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if "--benchmark-stage-b" in OS.get_cmdline_user_args():
		_run_benchmark()


func _run_benchmark() -> void:
	await RenderingServer.frame_post_draw
	_save_frame("01-traffic-entry.png")
	var frame_ms: Array[float] = []
	var prev_usec := Time.get_ticks_usec()
	for i in 120:
		if i < 65:
			bike._speed = 4.2
		else:
			bike._speed = 0.0
		await get_tree().process_frame
		var now_usec := Time.get_ticks_usec()
		frame_ms.append(float(now_usec - prev_usec) / 1000.0)
		prev_usec = now_usec
		if i == 70:
			await RenderingServer.frame_post_draw
			_save_frame("02-filtering-traffic.png")
	frame_ms.sort()
	var total := 0.0
	for s in frame_ms:
		total += s
	var avg := total / float(frame_ms.size())
	var p95 := frame_ms[clampi(ceili(float(frame_ms.size()) * 0.95) - 1, 0, frame_ms.size() - 1)]
	print("STAGE_B_PERF frames=%d avg=%.2fms p95=%.2fms max=%.2fms" % [frame_ms.size(), avg, p95, frame_ms[-1]])
	get_tree().quit()


func _save_frame(file_name: String) -> void:
	var dir := ProjectSettings.globalize_path("res://evidence/2026-12-08-stage-b-review")
	DirAccess.make_dir_recursive_absolute(dir)
	var image := get_viewport().get_texture().get_image()
	image.save_png(dir.path_join(file_name))
