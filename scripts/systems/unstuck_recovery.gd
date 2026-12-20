class_name UnstuckRecovery
extends Node
## Reusable safe-position history and physics-validated Character/Motorcycle unstuck recovery.

const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

const HISTORY_LIMIT := 24
const SAMPLE_INTERVAL := 0.45

@export var cooldown_seconds := 5.0

var player: CharacterBody3D
var bike: Motorcycle
var world_node: Node3D
var can_recover_cb: Callable
var streaming_ensure_cb: Callable
var boundary_valid_cb: Callable
var checkpoint_fallback_cb: Callable
var notify_cb: Callable

var _player_history: Array[Vector3] = []
var _bike_history: Array[Vector3] = []
var _sample_timer := 0.0
var _last_recovery_usec := -100000000
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect


func setup(target_player: CharacterBody3D, target_bike: Motorcycle, target_world: Node3D,
		callbacks: Dictionary = {}) -> void:
	player = target_player
	bike = target_bike
	world_node = target_world
	can_recover_cb = callbacks.get("can_recover", Callable())
	streaming_ensure_cb = callbacks.get("ensure_loaded", Callable())
	boundary_valid_cb = callbacks.get("boundary_valid", Callable())
	checkpoint_fallback_cb = callbacks.get("checkpoint_fallback", Callable())
	notify_cb = callbacks.get("notify", Callable())
	_build_fade_overlay()
	record_safe_positions()


func _physics_process(delta: float) -> void:
	_sample_timer += delta
	if _sample_timer >= SAMPLE_INTERVAL:
		_sample_timer = 0.0
		record_safe_positions()


func record_safe_positions() -> void:
	if world_node == null or not world_node.is_inside_tree():
		return
	var space := world_node.get_world_3d().direct_space_state
	if space == null:
		return
	if player != null and player.is_on_floor() and player.collision_layer != 0:
		var p_pos := player.global_position
		if not _road_hit(space, p_pos, player.get_rid()).is_empty() and _is_character_pos_valid(space, p_pos):
			_push_player_history(p_pos)
	if bike != null and bike.is_on_floor():
		var b_pos := bike.global_position
		var hit := _road_hit(space, b_pos, bike.get_rid())
		if not hit.is_empty() and _is_bike_pos_valid(space, hit.position, _road_yaw(hit)):
			_push_bike_history(b_pos)


func is_recovery_allowed() -> bool:
	if can_recover_cb.is_valid() and not bool(can_recover_cb.call()):
		return false
	return true


func cooldown_remaining() -> float:
	var elapsed := float(Time.get_ticks_usec() - _last_recovery_usec) / 1000000.0
	return maxf(0.0, cooldown_seconds - elapsed)


func recover_character() -> Dictionary:
	if not is_recovery_allowed():
		return {"ok": false, "reason": "blocked_cinematic", "message": "Recovery unavailable during active scene."}
	var rem := cooldown_remaining()
	if rem > 0.0:
		return {"ok": false, "reason": "cooldown", "message": "Recovery ready in %.1fs." % rem}
	if player == null:
		return {"ok": false, "reason": "missing_player", "message": "Player unavailable."}
	if bike != null and bike.mode != bike.Mode.PARKED:
		return recover_motorcycle()

	var space := world_node.get_world_3d().direct_space_state
	var candidates := _build_radial_candidates(player.global_position, [1.1, 1.9, 2.8, 4.0, 5.5, 7.0])
	for i in range(_player_history.size() - 1, -1, -1):
		candidates.append(_player_history[i])

	for cand in candidates:
		if streaming_ensure_cb.is_valid() and not bool(streaming_ensure_cb.call(cand)):
			continue
		var hit := _road_hit(space, cand, player.get_rid())
		if hit.is_empty():
			continue
		var ground_pos: Vector3 = hit.position
		if boundary_valid_cb.is_valid() and not bool(boundary_valid_cb.call(ground_pos, &"character")):
			continue
		if _is_character_pos_valid(space, ground_pos):
			_last_recovery_usec = Time.get_ticks_usec()
			var dist := player.global_position.distance_to(ground_pos)
			player.velocity = Vector3.ZERO
			player.global_position = ground_pos
			player.reset_physics_interpolation()
			if dist > 2.0:
				_flash_fade()
			_notify("Character recovered to nearby safe ground.")
			return {"ok": true, "position": ground_pos}

	return {"ok": false, "reason": "no_safe_position", "offer_checkpoint": checkpoint_fallback_cb.is_valid(),
		"message": "No nearby safe spot found. Restore last checkpoint?"}


func recover_motorcycle() -> Dictionary:
	if not is_recovery_allowed():
		return {"ok": false, "reason": "blocked_cinematic", "message": "Recovery unavailable during active scene."}
	var rem := cooldown_remaining()
	if rem > 0.0:
		return {"ok": false, "reason": "cooldown", "message": "Recovery ready in %.1fs." % rem}
	if bike == null:
		return {"ok": false, "reason": "missing_bike", "message": "Motorcycle unavailable."}

	var space := world_node.get_world_3d().direct_space_state
	var candidates := _build_radial_candidates(bike.global_position, [1.2, 2.2, 3.4, 4.8, 6.0, 8.0])
	for i in range(_bike_history.size() - 1, -1, -1):
		candidates.append(_bike_history[i])

	for cand in candidates:
		if streaming_ensure_cb.is_valid() and not bool(streaming_ensure_cb.call(cand)):
			continue
		var hit := _road_hit(space, cand, bike.get_rid())
		if hit.is_empty():
			continue
		var ground_pos: Vector3 = hit.position
		if boundary_valid_cb.is_valid() and not bool(boundary_valid_cb.call(ground_pos, &"motorcycle")):
			continue
		var yaw := _road_yaw(hit)
		if _is_bike_pos_valid(space, ground_pos, yaw):
			_last_recovery_usec = Time.get_ticks_usec()
			var dist := bike.global_position.distance_to(ground_pos)
			bike._speed = 0.0
			bike.velocity = Vector3.ZERO
			bike.fallen = false
			var visuals := bike.get_node_or_null("Visuals") as Node3D
			if visuals != null:
				visuals.rotation.z = 0.0
			bike.global_position = ground_pos + Vector3(0.0, 0.05, 0.0)
			bike.global_rotation = Vector3(0.0, yaw, 0.0)
			bike.reset_physics_interpolation()
			if bike.mode != bike.Mode.PARKED:
				bike._sync_player()
			if dist > 2.0:
				_flash_fade()
			_notify("Motorcycle recovered to nearby safe road.")
			return {"ok": true, "position": bike.global_position, "mounted": bike.mode != bike.Mode.PARKED}

	return {"ok": false, "reason": "no_safe_position", "offer_checkpoint": checkpoint_fallback_cb.is_valid(),
		"message": "No safe road spot found. Restore last checkpoint?"}


func _build_radial_candidates(origin: Vector3, radii: Array[float]) -> Array[Vector3]:
	var list: Array[Vector3] = []
	for r in radii:
		for step in 8:
			var ang := float(step) * PI * 0.25
			list.append(origin + Vector3(cos(ang) * r, 0.0, sin(ang) * r))
	return list


func _road_hit(space: PhysicsDirectSpaceState3D, pos: Vector3, mover: RID) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.8, pos + Vector3.DOWN * 3.0)
	query.exclude = [mover]
	var hit := space.intersect_ray(query)
	if hit.is_empty() or (hit.normal as Vector3).dot(Vector3.UP) < 0.7:
		return {}
	var surface := hit.collider as StaticBody3D
	if surface == null or not surface.is_in_group(&"recovery_road"):
		return {}
	return hit


func _road_yaw(hit: Dictionary) -> float:
	var road := hit.collider as StaticBody3D
	var axis: Vector3 = road.global_basis * road.get_meta(&"recovery_axis", Vector3.LEFT)
	var path := road.get_node_or_null("RecoveryCenterline") as Path3D
	if path != null:
		var curve := path.curve
		var offset := curve.get_closest_offset(path.to_local(hit.position))
		var before := curve.sample_baked(maxf(0.0, offset - 0.9))
		var after := curve.sample_baked(minf(curve.get_baked_length(), offset + 0.9))
		axis = path.global_basis * (after - before)
	var forward := -Basis(Vector3.UP, bike.global_rotation.y).z
	if forward.dot(axis) < 0.0:
		axis = -axis
	return atan2(-axis.x, -axis.z)


func _is_character_pos_valid(space: PhysicsDirectSpaceState3D, ground_pos: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.68
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, ground_pos + Vector3(0.0, 0.94, 0.0))
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	if not space.intersect_shape(query, 1).is_empty():
		return false
	for direction in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if _road_hit(space, ground_pos + direction * 0.34, player.get_rid()).is_empty():
			return false
	return true


func _is_bike_pos_valid(space: PhysicsDirectSpaceState3D, ground_pos: Vector3, yaw: float) -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.76, 1.70, 1.98)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	var heading := Basis(Vector3.UP, yaw)
	query.transform = Transform3D(heading, ground_pos + Vector3(0.0, 0.96, 0.0))
	query.collision_mask = bike.collision_mask
	query.exclude = [bike.get_rid()]
	if not space.intersect_shape(query, 1).is_empty():
		return false
	for corner in [Vector3(-0.38, 0, -0.99), Vector3(0.38, 0, -0.99),
			Vector3(-0.38, 0, 0.99), Vector3(0.38, 0, 0.99)]:
		if _road_hit(space, ground_pos + heading * corner, bike.get_rid()).is_empty():
			return false
	return true


func _push_player_history(pos: Vector3) -> void:
	if _player_history.is_empty() or _player_history[-1].distance_to(pos) >= 1.5:
		_player_history.append(pos)
		if _player_history.size() > HISTORY_LIMIT:
			_player_history.remove_at(0)


func _push_bike_history(pos: Vector3) -> void:
	if _bike_history.is_empty() or _bike_history[-1].distance_to(pos) >= 1.5:
		_bike_history.append(pos)
		if _bike_history.size() > HISTORY_LIMIT:
			_bike_history.remove_at(0)


func _notify(text: String) -> void:
	if notify_cb.is_valid():
		notify_cb.call(text)


func _build_fade_overlay() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "RecoveryFade"
	_fade_layer.layer = 90
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade_rect.modulate.a = 0.0
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)


func _flash_fade() -> void:
	if _fade_rect == null:
		return
	_fade_rect.modulate.a = 0.75
	var tw := create_tween()
	tw.tween_property(_fade_rect, "modulate:a", 0.0, 0.22)
