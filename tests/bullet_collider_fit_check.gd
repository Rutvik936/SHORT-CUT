extends SceneTree
## Isolated comparison test: 2.0 m CylinderShape3D vs 0.74x1.98 m fitted compound Bullet collider.

const MOTORCYCLE_SCENE := preload("res://scenes/vehicles/motorcycle.tscn")
const RUN_STATE_SCRIPT := preload("res://scripts/state/run_state.gd")

class DummyOperator extends Node:
	func sync_vehicle_pose(_t: Transform3D) -> void:
		pass


var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_gap("Before (2.0m cylinder) blocked by 1.05m gap", false, 1.05, false)
	await _test_gap("After (0.74m fitted) passes 1.05m gap", true, 1.05, true)
	await _test_gap("After (0.74m fitted) blocked by 0.65m gap", true, 0.65, false)
	print("BULLET_COLLIDER_FIT: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_gap(label: String, use_fitted: bool, gap_width: float, expect_pass: bool) -> void:
	var arena := Node3D.new()
	root.add_child(arena)

	var floor_body := StaticBody3D.new()
	var floor_col := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(30.0, 0.4, 30.0)
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0.0, -0.2, 0.0)
	floor_body.add_child(floor_col)
	arena.add_child(floor_body)

	# Two stationary car-side obstacles separated by `gap_width` along X, centered at z = -6.0.
	for x_sign in [-1.0, 1.0]:
		var wall := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.0, 1.4, 3.0)
		col.shape = box
		col.position = Vector3(x_sign * (gap_width * 0.5 + 1.0), 0.7, -6.0)
		wall.add_child(col)
		arena.add_child(wall)

	var run_state := RUN_STATE_SCRIPT.new()
	arena.add_child(run_state)
	var bike := MOTORCYCLE_SCENE.instantiate()
	bike.run_state = run_state
	bike.position = Vector3(0.0, 0.0, 0.0)
	if use_fitted:
		_apply_fitted_collider(bike)
	arena.add_child(bike)

	var op := DummyOperator.new()
	arena.add_child(op)
	bike._operator = op
	await physics_frame
	bike.mode = bike.Mode.RIDING
	bike.engine_running = true
	var hit_count := 0
	bike.obstacle_hit.connect(func(_b: Object) -> void: hit_count += 1)

	for _f in 90:
		bike._speed = 6.0
		await physics_frame

	var cleared: bool = bike.position.z < -8.0 and hit_count == 0
	var ok: bool = cleared == expect_pass and bike.is_on_floor()
	if ok:
		_passed += 1
		print("PASS %s (z=%.2f, hits=%d, on_floor=%s)" % [label, bike.position.z, hit_count, bike.is_on_floor()])
	else:
		_failed += 1
		printerr("FAIL %s (z=%.2f, hits=%d, on_floor=%s)" % [label, bike.position.z, hit_count, bike.is_on_floor()])

	arena.queue_free()
	await process_frame


func _apply_fitted_collider(bike: Node) -> void:
	var main_col := bike.get_node("Collision") as CollisionShape3D
	var center_box := BoxShape3D.new()
	center_box.size = Vector3(0.74, 1.40, 1.24)
	main_col.shape = center_box
	main_col.position = Vector3(0.0, 0.70, 0.0)

	for spec in [
		{"name": "CollisionFront", "z": -0.62},
		{"name": "CollisionRear", "z": 0.62},
	]:
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.37
		cyl.height = 1.40
		var col := CollisionShape3D.new()
		col.name = spec.name
		col.shape = cyl
		col.position = Vector3(0.0, 0.70, spec.z)
		bike.add_child(col)
