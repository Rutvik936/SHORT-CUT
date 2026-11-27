extends Node3D

const Safe := preload("res://scripts/chapters/safe_jungle.gd")
const Checkpoints := Safe.Checkpoints
const Ending := preload("res://scripts/chapters/jungle_loop_ending.gd")
const WRONG_ARM := Rect2(33, -1628, 10, 8)
const WRONG_SPAN := Rect2(12, -1628, 32, 8)
const SEAM_X := 25.0
const RETURN_OFFSET := Vector3(0, 0, 130)
const LANDMARK := Vector3(10.6, 0, -1488)
const ONWARD_END := Rect2(-32, -1557, 5, 6)
const LINES := [
	"Arey? Ye jagah toh dekhi hui lag rahi hai...",
	"Ek minute... main wapas yahin kaise aa gaya?",
	"Kuch toh gadbad hai. Is raaste se bahar nahi nikal paunga. Dusra raasta dhundhna padega.",
	"Yaar, mujhe ghar jaana hai... ye kya ho raha hai mere saath?",
]

signal onward_reached

@onready var safe: Safe = $"../SafeJungle"
@onready var road := safe.road
@onready var bike := safe.bike
@onready var player := safe.player
@onready var ending: Ending = $Ending

var completed_loops := 0
var onward_seen := false
var armed := false
var westbound := false

func _ready() -> void:
	safe.jungle.checkpoint_prepared.connect(_register)
	_build_route()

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
	var soil := road.terrain._material(Color(0.22, 0.19, 0.14))
	var bank := road.terrain._material(Color(0.14, 0.21, 0.15))
	var rock := road.terrain._material(Color(0.34, 0.31, 0.27))
	rock.emission_enabled = true
	rock.emission = Color(0.035, 0.032, 0.027)
	for area: Rect2 in [
		Rect2(14, -1498, 26, 8), Rect2(14, -1578, 30, 8),
		Rect2(36, -1628, 8, 50), Rect2(12, -1628, 24, 8),
		Rect2(-32, -1557, 24, 6),
	]:
		road.terrain._walkable.append(area)
		road.terrain._add_ground(area, soil)
	for edges: Array in [
		[Vector2(14, -1490), Vector2(40, -1490)], [Vector2(14, -1498), Vector2(40, -1498)],
		[Vector2(40, -1490), Vector2(40, -1498)],
		[Vector2(14, -1570), Vector2(44, -1570)], [Vector2(44, -1570), Vector2(44, -1628)],
		[Vector2(14, -1578), Vector2(36, -1578)], [Vector2(36, -1578), Vector2(36, -1620)],
		[Vector2(36, -1620), Vector2(12, -1620)], [Vector2(44, -1628), Vector2(12, -1628)],
		[Vector2(12, -1620), Vector2(12, -1628)],
		[Vector2(-8, -1551), Vector2(-32, -1551)], [Vector2(-8, -1557), Vector2(-32, -1557)],
		[Vector2(-32, -1551), Vector2(-32, -1557)],
	]:
		road.terrain._bank(edges[0], edges[1], bank)
	for depth: float in [-1494, -1624]:
		# Repeat the same floor edges, canopy and rock silhouettes around the crossing.
		road.terrain._box(Vector3(25, 3.45, depth), Vector3(22, 0.55, 8.2), bank, false)
		for block: Vector2 in [Vector2(19, -3.25), Vector2(31, 3.25)]:
			road.terrain._box(Vector3(block.x, 1.05, depth + block.y), Vector3(3.3, 2.1, 1.9), rock)
		# The same staggered ends hide distant scenery before and after the translation.
		road.terrain._box(Vector3(16.4, 1.48, depth - 1.3), Vector3(0.8, 2.96, 5.45), rock)
		road.terrain._box(Vector3(12.9, 1.48, depth + 2.2), Vector3(0.8, 2.96, 3.65), rock)
		road.terrain._box(Vector3(36.7, 1.48, depth + 1.45), Vector3(0.8, 2.96, 5.15), rock)
	road.terrain._box(LANDMARK + Vector3.UP * 0.62, Vector3(2.35, 1.25, 1.55), rock)
	for offset: Vector3 in [Vector3(1.65, 0.24, -0.6), Vector3(-1.6, 0.33, 0.75)]:
		road.terrain._box(LANDMARK + offset, Vector3(0.78, 0.65, 0.72), rock)
