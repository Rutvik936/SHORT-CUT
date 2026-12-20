extends "res://scripts/chapters/office_traffic.gd"

const Spectator := preload("res://scripts/systems/dev_spectator_camera.gd")
const RecoveryScript := preload("res://scripts/systems/unstuck_recovery.gd")
const PauseMenuScript := preload("res://scripts/ui/pause_menu.gd")
const ROAD_SAFE_HALF_WIDTH := 3.2
const ROAD_RECOVERY_START := -47.0
const ROAD_RECOVERY_END := -146.5

var passage_closed := false
var gate := StaticBody3D.new()
var fallen_trees: Array[MeshInstance3D] = []
var fall: Tween
var driving_seconds := 0.0
var forest_bark := AudioStreamPlayer3D.new()
var soundscape := preload("res://scripts/chapters/jungle_soundscape.gd").new()

@onready var tapri := $ShortcutTapri
@onready var steering_head := bike.find_child("Pivot_SteeringHead", true, false) as Node3D


func _ready() -> void:
	super()
	tapri.production_jungle_exit = true
	_clear_exit_verge()
	_build_return_gate()
	forest_bark.name = "ForestBark"
	forest_bark.stream = preload("res://assets/audio/jungle_bark.mp3")
	forest_bark.unit_size = 8.0
	forest_bark.max_distance = 44.0
	forest_bark.volume_db = -6.0
	forest_bark.max_db = -5.0
	$JungleEntry.add_child(forest_bark)
	$JungleEntry.add_child(soundscape)
	$JungleEntry.checkpoint_prepared.connect(_enter_jungle_lighting)
	if OS.is_debug_build():
		var spectator := Spectator.new()
		add_child(spectator)
		spectator.setup(player, bike)
	var road := $ShortcutTapri/Ground
	road.add_to_group(&"recovery_road")
	road.set_meta(&"recovery_axis", Vector3.FORWARD)
	var recovery := RecoveryScript.new()
	recovery.name = "UnstuckRecovery"
	add_child(recovery)
	recovery.setup(player, bike, self, {
		"can_recover": _can_recover_on_road,
		"boundary_valid": _is_safe_road_position,
	})
	var menu := PauseMenuScript.new()
	menu.name = "PauseMenu"
	add_child(menu)
	menu.gameplay_hud = [$HUD, player.interaction.get_node("HUD")]
	menu.setup(recovery, Callable(), $JungleEntry.retry_jungle,
		func() -> bool: return $JungleEntry.checkpoint != null and $JungleEntry.checkpoint.can_retry_latest(),
		func() -> String: return objective.text if not "prototype" in objective.text else "")


func _can_recover_on_road() -> bool:
	return not $JungleEntry/ReturnEncounter.locked and bike.is_physics_processing() and (
		(tapri.active and not tapri.finished) or $JungleEntry.cp1_active
	)


func _is_safe_road_position(at: Vector3, _kind: StringName) -> bool:
	if $JungleEntry.cp1_active:
		var terrain: Node3D = $JungleEntry/Terrain
		var local := terrain.to_local(at)
		var centre: Vector3 = terrain._centre(-local.z)
		var entry_limit := -5.0 if passage_closed else -1.0
		return local.z < entry_limit and local.z > terrain.stations[-1].z + 2.0 and absf(local.x - centre.x) <= ROAD_SAFE_HALF_WIDTH
	return absf(at.x) <= ROAD_SAFE_HALF_WIDTH and at.z >= ROAD_RECOVERY_END and at.z <= ROAD_RECOVERY_START

func _enter_jungle_lighting(_checkpoint: RefCounted) -> void:
	soundscape.start()
	_checkpoint.register_participant(&"jungle_gate", _capture_gate, _restore_gate)
	var world := $WorldEnvironment as WorldEnvironment
	world.environment = world.environment.duplicate()

func _clear_exit_verge() -> void:
	# Check authored instances in world space, including transforms on forest chunks.
	var corridor := AABB(Vector3(-4.1,-0.5,-161),Vector3(8.2,4.5,26))
	for batch: MultiMeshInstance3D in tapri.get_node("NightRoad/Forest").find_children("*", "MultiMeshInstance3D", true, false):
		var original := batch.multimesh
		if not original:
			continue
		var keep: Array[Transform3D] = []
		for index in original.instance_count:
			var pose := original.get_instance_transform(index)
			var bounds := (batch.global_transform * pose) * original.mesh.get_aabb()
			if not corridor.intersects(bounds):
				keep.append(pose)
		if keep.size() == original.instance_count:
			continue
		var copy := MultiMesh.new()
		copy.transform_format = MultiMesh.TRANSFORM_3D
		copy.mesh = original.mesh
		copy.instance_count = keep.size()
		for index in keep.size():
			copy.set_instance_transform(index, keep[index])
		batch.multimesh = copy


func _build_return_gate() -> void:
	gate.name = "ForestReturnBoundary"
	gate.position.z = -155.0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(14, 6, 1.1)
	shape.shape = box
	shape.position.y = 2.6
	gate.add_child(shape)
	gate.collision_layer = 0
	gate.collision_mask = 0
	add_child(gate)
	for side in [-1,1]:
		var tree := MeshInstance3D.new()
		var template := $JungleEntry/Terrain.find_child("Broadleaf * near*", true, false) as MultiMeshInstance3D
		if not template:
			continue
		tree.mesh = template.multimesh.mesh
		tree.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tree.scale = Vector3(1.15,1.35,1.15)
		tree.position = Vector3(side * 6.45,0,side * 0.48)
		gate.add_child(tree)
		fallen_trees.append(tree)


func _process(delta: float) -> void:
	super(delta)
	# Sample the animated steering pivot after the bike's physics tick.
	if steering_head and tapri.headlight.get_parent() == bike:
		tapri.headlight.rotation.y = steering_head.rotation.y


func _physics_process(delta: float) -> void:
	super(delta)
	if driving_seconds < 25.0 and $JungleEntry.stage == $JungleEntry.Stage.RIDING and not get_tree().paused:
		if bike.mode == bike.Mode.RIDING and bike.is_physics_processing() and absf(bike.get_position_delta().dot(bike.global_basis.z)) > 0.01 * delta:
			driving_seconds += delta
			if driving_seconds >= 20.0 and driving_seconds - delta < 20.0:
				var terrain := $JungleEntry/Terrain
				var centre: Vector3 = terrain._centre(-terrain.to_local(bike.global_position).z + 3.0)
				forest_bark.global_position = terrain.to_global(centre + Vector3(-8.5, 0.9, 0))
				forest_bark.play()
	if not passage_closed and tapri.finished and player.global_position.z < -160.0:
		_set_forest_gate(true, true)


func _capture_gate() -> Dictionary:
	return {"closed": passage_closed, "driving_seconds": driving_seconds}


func _restore_gate(state: Dictionary) -> void:
	soundscape.start()
	forest_bark.stop()
	driving_seconds = state.get("driving_seconds", 0.0)
	_set_forest_gate(state.get("closed",false), false)


func _set_forest_gate(closed: bool, animate: bool) -> void:
	passage_closed = closed
	gate.set_deferred("collision_layer", 1 if closed else 0)
	if fall:
		fall.kill()
	if animate:
		fall = create_tween().set_parallel()
	for tree in fallen_trees:
		var angle := signf(tree.position.x) * 1.40 if closed else 0.0
		if animate:
			fall.tween_property(tree,"rotation:z",angle,0.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		else:
			tree.rotation.z = angle



