extends RefCounted

const ROOM := preload("res://scenes/prototypes/movement_room.tscn")
const SPAWN := Vector3(0.0, 0.15, 0.0)

var room: Node3D
var player: CharacterBody3D
var _tree: SceneTree
var _scene: PackedScene
var _previous_mouse_mode: Input.MouseMode


func _init(tree: SceneTree, scene: PackedScene = ROOM) -> void:
	_tree = tree
	_scene = scene


func setup() -> void:
	_reset_input()
	_previous_mouse_mode = Input.mouse_mode
	room = _scene.instantiate()
	_tree.root.add_child(room)
	player = room.get_node("Player")


func cleanup() -> void:
	room.queue_free()
	while is_instance_valid(room):
		await _tree.process_frame
	room = null
	player = null
	_reset_input()
	Input.mouse_mode = _previous_mouse_mode


func advance(ticks: int = 4) -> void:
	for tick in range(ticks):
		await _tree.physics_frame


func place_player(position: Vector3) -> void:
	player.global_position = position
	player.velocity = Vector3.ZERO


func _reset_input() -> void:
	Input.flush_buffered_events()
	for action in InputMap.get_actions():
		Input.action_release(action)
