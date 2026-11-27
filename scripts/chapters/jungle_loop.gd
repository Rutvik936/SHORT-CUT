extends Node3D

const Safe := preload("res://scripts/chapters/safe_jungle.gd")
const Checkpoints := Safe.Checkpoints
const Ending := preload("res://scripts/chapters/jungle_loop_ending.gd")
const WRONG_ARM := Rect2(33, -1578, 10, 8)
const WRONG_SPAN := Rect2(12, -1578, 32, 8)
const SEAM_X := 25.0
const RETURN_OFFSET := Vector3(0, 0, 80)
const LANDMARK := Vector3(10.6, 0, -1488)
const ONWARD_END := Rect2(-32, -1557, 5, 6)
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
	var soil := road.terrain._material(Color(0.22, 0.19, 0.14))
	var bank := road.terrain._material(Color(0.14, 0.21, 0.15))
	var rock := road.terrain._material(Color(0.34, 0.31, 0.27))
	rock.emission_enabled = true
	rock.emission = Color(0.035, 0.032, 0.027)
	for area: Rect2 in [
		Rect2(14, -1498, 26, 8),
		Rect2(14, -1516, 22, 8), Rect2(14, -1537, 22, 8),
		Rect2(14, -1557, 10, 8), Rect2(24, -1563, 8, 14), Rect2(32, -1563, 4, 8),
		Rect2(36, -1578, 8, 70), Rect2(12, -1578, 24, 8),
		Rect2(-32, -1557, 24, 6),
	]:
		road.terrain._walkable.append(area)
		road.terrain._add_ground(area, soil)
	for edges: Array in [
		[Vector2(14, -1490), Vector2(40, -1490)], [Vector2(14, -1498), Vector2(40, -1498)],
		[Vector2(40, -1490), Vector2(40, -1498)],
		[Vector2(14, -1508), Vector2(44, -1508)], [Vector2(44, -1508), Vector2(44, -1578)],
		[Vector2(14, -1516), Vector2(36, -1516)], [Vector2(36, -1516), Vector2(36, -1529)],
		[Vector2(14, -1529), Vector2(36, -1529)], [Vector2(14, -1537), Vector2(36, -1537)],
		[Vector2(36, -1537), Vector2(36, -1555)],
		[Vector2(14, -1549), Vector2(32, -1549)], [Vector2(32, -1549), Vector2(32, -1555)],
		[Vector2(32, -1555), Vector2(36, -1555)],
		[Vector2(14, -1557), Vector2(24, -1557)], [Vector2(24, -1557), Vector2(24, -1563)],
		[Vector2(24, -1563), Vector2(36, -1563)], [Vector2(36, -1563), Vector2(36, -1570)],
		[Vector2(36, -1570), Vector2(12, -1570)], [Vector2(44, -1578), Vector2(12, -1578)],
		[Vector2(12, -1570), Vector2(12, -1578)],
		[Vector2(-8, -1551), Vector2(-32, -1551)], [Vector2(-8, -1557), Vector2(-32, -1557)],
		[Vector2(-32, -1551), Vector2(-32, -1557)],
	]:
		road.terrain._bank(edges[0], edges[1], bank)
	for depth: float in [-1494, -1574]:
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
	_add_branch_landmarks(rock, bank)

func _add_branch_landmarks(rock: StandardMaterial3D, leaves: StandardMaterial3D) -> void:
	# Pale rock clusters at the first fork, a broken trunk at the second, dense canopy at the bend.
	for point: Vector3 in [Vector3(16, 0.48, -1509), Vector3(19, 0.64, -1515), Vector3(21, 0.35, -1515.6)]:
		road.terrain._box(point, Vector3(1.4, point.y * 2, 1.0), rock)
	var bark := road.terrain._material(Color(0.32, 0.23, 0.14))
	road.terrain._box(Vector3(17.8, 0.85, -1530), Vector3(0.92, 1.7, 1), bark)
	road.terrain._box(Vector3(20.6, 0.22, -1530), Vector3(4.9, 0.44, 0.7), bark)
	for x: float in [18.0, 22.0, 25.5, 29.0, 33.0]:
		var depth := -1555.0 if x < 25.0 else -1560.0
		road.terrain._box(Vector3(x, 3.35, depth), Vector3(4.2, 0.6, 5.4), leaves, false)
		for side: float in [-1.0, 1.0]:
			road.terrain._box(Vector3(x, 2.1, depth + side * 3), Vector3(0.52, 4.2, 0.58), bark, false)
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var random := RandomNumberGenerator.new()
	random.seed = 943
	for depth: float in [-1520, -1525, -1542, -1546]:
		for x in range(16, 35, 4 if depth < -1530 else 7):
			road.terrain._tree(Vector3(x, 0, depth), random, trunks, crowns)
	for depth in range(-1512, -1570, -5):
		var x := random.randf_range(46.0, 49.0)
		road.terrain._tree(Vector3(x, 0, depth), random, trunks, crowns)
	road.terrain._batch(trunks, bark)
	road.terrain._batch(crowns, leaves)
