extends Node3D

const Safe := preload("res://scripts/chapters/safe_jungle.gd")
const Checkpoints := Safe.Checkpoints
const Ending := preload("res://scripts/chapters/jungle_loop_ending.gd")
const GhatTerrain := preload("res://scripts/chapters/ghat_terrain.gd")
const WRONG_ARM := Rect2(33, -1578, 10, 8)
const WRONG_SPAN := Rect2(12, -1578, 32, 8)
const SEAM_X := 25.0
const RETURN_OFFSET := Vector3(0, 0, 80)
const LANDMARK := Vector3(10.6, 0, -1488)
const ONWARD_END := Rect2(-37, -1556, 4.5, 5)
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
var armed := false
var westbound := false
var ghat: GhatTerrain

func _ready() -> void:
	safe.jungle.checkpoint_prepared.connect(_register)
	player.sprint_drain_policy = _sprint_drain
	_build_route()

func _sprint_drain() -> float:
	var safe_start := safe.finale.origin + safe.finale.clearing_distance
	return safe_sprint_drain if safe.active and -road.to_local(player.global_position).z >= safe_start else -1.0

func _register(store: Checkpoints) -> void:
	store.register_participant(&"jungle_loop", _capture, _restore)

func _capture() -> Dictionary:
	return {"completed_loops": completed_loops, "onward_seen": onward_seen}

func _restore(saved: Dictionary) -> void:
	completed_loops = saved.completed_loops
	onward_seen = saved.onward_seen
	armed = false
	westbound = false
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
	if WRONG_ARM.has_point(point):
		armed = true
		westbound = false
	elif not WRONG_SPAN.has_point(point):
		armed = false
		westbound = false
	if not armed or point.x > SEAM_X:
		return
	# Keep an armed crossing pending while a parked bike or loose object blocks the return lane.
	westbound = westbound or traveller.velocity.x < -0.05
	if not westbound or not _translation_clear(traveller, on_bike):
		return
	_cross(on_bike)

func _translation_clear(traveller: CharacterBody3D, on_bike: bool) -> bool:
	var shape: CollisionShape3D = traveller.get_node("Collision")
	var pose := shape.global_transform
	pose.origin += RETURN_OFFSET + Vector3.UP * 0.065
	var exclude: Array[RID] = [traveller.get_rid(), player.get_rid()]
	var query: PhysicsShapeQueryParameters3D = safe.interaction._shape_query(shape.shape, pose, traveller.collision_mask, exclude)
	var space := traveller.get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	if on_bike:
		var player_shape: CollisionShape3D = safe.interaction.player_collision
		pose = player_shape.global_transform
		pose.origin += RETURN_OFFSET + Vector3.UP * 0.065
		query = safe.interaction._shape_query(player_shape.shape, pose, traveller.collision_mask, exclude)
		return space.intersect_shape(query, 1).is_empty()
	return true

func _cross(on_bike: bool) -> void:
	armed = false
	westbound = false
	if on_bike:
		bike.global_position += RETURN_OFFSET
		bike.reset_physics_interpolation()
		bike._sync_player()
	else:
		player.global_position += RETURN_OFFSET
	player.reset_physics_interpolation()
	var prop = safe.interaction.carried_prop
	if is_instance_valid(prop):
		safe.interaction._update_carry_pose()
		prop.reset_physics_interpolation()
	completed_loops += 1
	if completed_loops <= LINES.size():
		safe.pending_lines.append(LINES[completed_loops - 1])
	else:
		ending.begin(safe, road.to_global(LANDMARK))

func _build_route() -> void:
	ghat = GhatTerrain.new()
	ghat.name = "SafeGhat"
	ghat.build(road.terrain)
