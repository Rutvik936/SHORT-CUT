extends Node3D

const Safe := preload("res://scripts/chapters/safe_jungle.gd")
const Checkpoints := Safe.Checkpoints
const Ending := preload("res://scripts/chapters/jungle_loop_ending.gd")
const GhatTerrain := preload("res://scripts/chapters/ghat_terrain.gd")
const Layout := GhatTerrain.Layout
const ONWARD_END := Rect2(-10.6, -1579.1, 3.2, 2.6)
const LINES := [
	"Arey? Ye jagah toh dekhi hui lag rahi hai...",
	"Ek minute... main wapas yahin kaise aa gaya?",
	"Kuch toh gadbad hai. Is raaste se bahar nahi nikal paunga. Dusra raasta dhundhna padega.",
	"Yaar, mujhe ghar jaana hai... ye kya ho raha hai mere saath?",
]

signal onward_reached

@export var safe_sprint_drain := 10.0

@onready var safe: Safe = $"../SafeJungle"
@onready var road := safe.road
@onready var bike := safe.bike
@onready var player := safe.player
@onready var ending: Ending = $Ending

var completed_loops := 0
var onward_seen := false
var armed_port := -1
var northbound := false
var ghat: GhatTerrain

func _ready() -> void:
	safe.jungle.checkpoint_prepared.connect(_register)
	player.sprint_drain_policy = _sprint_drain
	_build_route()

func _sprint_drain() -> float:
	var safe_start := safe.finale.origin + safe.finale.clearing_distance if safe.finale else 1440.0
	return safe_sprint_drain if safe.active and -road.to_local(player.global_position).z >= safe_start else -1.0

func _register(store: Checkpoints) -> void:
	store.register_participant(&"jungle_loop", _capture, _restore)

func _capture() -> Dictionary:
	return {"completed_loops": completed_loops, "onward_seen": onward_seen}

func _restore(saved: Dictionary) -> void:
	completed_loops = saved.completed_loops
	onward_seen = saved.onward_seen
	armed_port = -1
	northbound = false
	ending.reset()

func _physics_process(_delta: float) -> void:
	if not safe.active or ending.running:
		return
	if safe.state.meter_value(&"health") <= safe.state.meter_bounds(&"health").x:
		return
	var on_bike: bool = safe.interaction.vehicle == bike
	var traveller: CharacterBody3D = bike if on_bike else player
	var local := road.to_local(traveller.global_position)
	var point := Vector2(local.x, local.z)
	if not onward_seen and ONWARD_END.has_point(point) and not on_bike:
		onward_seen = true
		onward_reached.emit()
	var port_index := _active_port(local)
	if port_index != armed_port:
		armed_port = -1
		northbound = false
	if port_index < 0:
		return
	var port: Vector3 = Layout.PORTS[port_index]
	var along := (road.global_basis.inverse() * traveller.velocity).z
	var from_seam := local.z - port.z
	if from_seam >= 2.5 and along < -0.05:
		armed_port = port_index
		northbound = false
	if armed_port < 0 or from_seam > 0:
		return
	if along > 0.05:
		northbound = false
		return
	# Keep an armed crossing pending while a parked bike or loose object blocks the return lane.
	northbound = northbound or along < -0.05
	var translation := road.global_basis * (Layout.PORTS[3] - port)
	if not northbound or not _translation_clear(traveller, on_bike, translation):
		return
	_cross(on_bike, translation)

func _active_port(local: Vector3) -> int:
	for index in 3:
		var delta: Vector3 = local - Layout.PORTS[index]
		if delta.z < -2.5 or delta.z > 8.0 or delta.y < -0.5 or delta.y > 2.8:
			continue
		var section := ghat._cut_center(delta.z)
		if absf(delta.x - section.x) < Layout.SEAM_WIDTH * 0.5 - 0.05:
			return index
	return -1

func _translation_clear(traveller: CharacterBody3D, on_bike: bool, translation: Vector3) -> bool:
	var shape: CollisionShape3D = traveller.get_node("Collision")
	var pose := shape.global_transform
	pose.origin += translation + Vector3.UP * 0.065
	var exclude: Array[RID] = [traveller.get_rid(), player.get_rid()]
	var query: PhysicsShapeQueryParameters3D = safe.interaction._shape_query(shape.shape, pose, traveller.collision_mask, exclude)
	var space := traveller.get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	if on_bike:
		var player_shape: CollisionShape3D = safe.interaction.player_collision
		pose = player_shape.global_transform
		pose.origin += translation + Vector3.UP * 0.065
		query = safe.interaction._shape_query(player_shape.shape, pose, traveller.collision_mask, exclude)
		return space.intersect_shape(query, 1).is_empty()
	return true

func _cross(on_bike: bool, translation: Vector3) -> void:
	armed_port = -1
	northbound = false
	if on_bike:
		bike.global_position += translation
		bike.reset_physics_interpolation()
		bike._sync_player()
	else:
		player.global_position += translation
	player.reset_physics_interpolation()
	var prop = safe.interaction.carried_prop
	if is_instance_valid(prop):
		safe.interaction._update_carry_pose()
		prop.reset_physics_interpolation()
	completed_loops += 1
	if completed_loops <= LINES.size():
		safe.pending_lines.append(LINES[completed_loops - 1])
	else:
		ending.begin(safe, road.to_global(ghat.standing_position(Layout.LANDMARK)), ghat)

func _build_route() -> void:
	ghat = GhatTerrain.new()
	ghat.name = "SafeGhat"
	ghat.build(road.terrain)
	safe.parking_area = ghat.PARKING
	safe.relief_areas = ghat.relief_areas
