extends Node3D
## Playable Stage D Main Traffic Jam & Alternate Route review scene.

const StageDJunctionScript := preload("res://scripts/traffic/stage_d_junction.gd")
const DevSpectatorScript := preload("res://scripts/systems/dev_spectator_camera.gd")

@onready var environment = $ApprovedParkingAndUrban
@onready var player: CharacterBody3D = $ApprovedParkingAndUrban/Player
@onready var bike: CharacterBody3D = $ApprovedParkingAndUrban/Motorcycle

var stage_d: StageDJunctionScript
var _subtitle_node: Node
var _perf_frames := 0
var _perf_elapsed := 0.0
var last_measured_fps := 0.0


func _ready() -> void:
	while not environment.prepared:
		await get_tree().process_frame
	var debug_coordinates := player.get_node_or_null("Interaction/HUD/DebugCoordinates")
	if debug_coordinates is CanvasItem:
		debug_coordinates.hide()
	var status_hud: CanvasLayer = $ApprovedParkingAndUrban/StatusHUD
	status_hud.set_process_unhandled_key_input(false)
	_subtitle_node = status_hud.get_node_or_null("OptionalSubtitle")

	stage_d = StageDJunctionScript.new()
	stage_d.name = "StageDJunction"
	add_child(stage_d)
	stage_d.setup(bike, player, _show_line)
	if OS.is_debug_build() and not OS.has_feature("release"):
		var spec := DevSpectatorScript.new()
		spec.name = "DevSpectatorCamera"
		add_child(spec)
		spec.setup(player, bike)

	# Place Bullet right after the Stage C accident location facing West (-X).
	bike.global_position = Vector3(-432.0, 0.07, 17.90)
	bike.rotation.y = PI * 0.5
	bike.fuel_consumption_enabled = false
	if player.interaction.attach_vehicle(bike, true):
		bike.mode = bike.Mode.RIDING
		bike._operator = player.interaction
		bike.engine_running = true
		bike._sync_player()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	_perf_frames += 1
	_perf_elapsed += delta
	if _perf_elapsed >= 1.0:
		last_measured_fps = float(_perf_frames) / _perf_elapsed
		_perf_frames = 0
		_perf_elapsed = 0.0


func _show_line(text: String) -> void:
	if _subtitle_node != null:
		if text.is_empty():
			_subtitle_node.clear()
		else:
			_subtitle_node.show_line(text)
