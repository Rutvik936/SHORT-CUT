extends Node3D
## Separate playable Stage C accident & Karma review scene.

const TrafficControllerScript := preload("res://scripts/traffic/traffic_controller.gd")
const AccidentEventScript := preload("res://scripts/traffic/accident_event.gd")

@onready var environment = $ApprovedParkingAndUrban
@onready var player: CharacterBody3D = $ApprovedParkingAndUrban/Player
@onready var bike: CharacterBody3D = $ApprovedParkingAndUrban/Motorcycle

var traffic: TrafficControllerScript
var accident: AccidentEventScript
var _subtitle_node: Node


func _ready() -> void:
	while not environment.prepared:
		await get_tree().process_frame
	var debug_coordinates := player.get_node_or_null("Interaction/HUD/DebugCoordinates")
	if debug_coordinates is CanvasItem:
		debug_coordinates.hide()
	var status_hud: CanvasLayer = $ApprovedParkingAndUrban/StatusHUD
	status_hud.set_process_unhandled_key_input(false)
	_subtitle_node = status_hud.get_node_or_null("OptionalSubtitle")

	traffic = TrafficControllerScript.new()
	traffic.name = "StageBTraffic"
	add_child(traffic)
	traffic.setup(bike, bike.run_state, -1, true)

	accident = AccidentEventScript.new()
	accident.name = "StageCAccident"
	accident.position = traffic.position
	add_child(accident)
	accident.setup(bike, player, bike.run_state, traffic, _show_line)

	# Place Bullet right before Stage C accident zone facing West (-X).
	bike.global_position = accident.to_global(Vector3(-338.0, 0.05, 18.25))
	bike.rotation.y = PI * 0.5
	bike.fuel_consumption_enabled = false
	if player.interaction.attach_vehicle(bike, true):
		bike.mode = bike.Mode.RIDING
		bike._operator = player.interaction
		bike.engine_running = true
		bike._sync_player()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _show_line(text: String) -> void:
	if _subtitle_node != null:
		if text.is_empty():
			_subtitle_node.clear()
		else:
			_subtitle_node.show_line(text)
