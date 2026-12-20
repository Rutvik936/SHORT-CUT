extends SceneTree
## Automated Stage D acceptance tests: seamless extension, Indian highway sign,
## heavy Main Road jam + distant illusion, traffic-free Alternate Route, and U-turn loop.

const REVIEW_SCENE := preload("res://scenes/tests/stage_d_junction_review.tscn")
const StageDScript := preload("res://scripts/traffic/stage_d_junction.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := REVIEW_SCENE.instantiate()
	root.add_child(scene)
	while not scene.environment.prepared or scene.stage_d == null:
		await process_frame
	await physics_frame

	var sd: StageDScript = scene.stage_d
	var bike: Node = scene.bike
	var sub_lbl: Label = scene._subtitle_node as Label

	_check(sd.sign_node != null, "Indian highway road sign exists at junction approach")
	_check(sd.jam_vehicles.size() >= 20, "Main Road has dense bumper-to-bumper traffic jam (%d vehicles)" % sd.jam_vehicles.size())
	_check(sd.distant_jam_count >= 25, "Distant traffic jam illusion extends queue (%d silhouettes)" % sd.distant_jam_count)

	# Verify Alternate Route has zero jam vehicles.
	var alt_blocked := false
	for v in sd.jam_vehicles:
		var p: Vector3 = (v.node as Node3D).position
		if p.z < 10.0:
			alt_blocked = true
			break
	_check(not alt_blocked, "Alternate Route is completely free of traffic")

	# Ride past the relocated seam into junction approach and verify dialogue + floor continuity.
	for _f in 300:
		bike._speed = 5.0
		await physics_frame
	_check(sd.to_local(bike.global_position).x < -442.0 and bike.global_position.y >= -0.2,
		"Bullet rides seamlessly across the relocated road seam without falling")
	_check(sd._jam_dialogue_shown, "Approaching jam triggers Rutvik urgency dialogue")
	_check(sub_lbl != null and not sub_lbl.text.is_empty(), "Subtitle displays during junction approach")

	# Verify jam vehicles creep slowly while maintaining brake lights.
	var first_jam_node: Node3D = sd.jam_vehicles[0].node
	var jam_start_pos := first_jam_node.position
	for _f in 40:
		await physics_frame
	_check(jam_start_pos.distance_to(first_jam_node.position) < 1.5, "Jam vehicles creep slowly in bumper-to-bumper gridlock")

	# Test optional U-turn loop detection: enter Main Road jam then return to junction.
	bike.global_position = sd.to_global(Vector3(-495.0, 0.05, 32.0))
	await physics_frame
	_check(sd._entered_main_jam, "Entering Main Road jam is tracked naturally")
	bike.global_position = sd.to_global(Vector3(-458.0, 0.05, 20.0))
	await physics_frame
	_check(sd._loop_dialogue_shown, "Returning from Main Road jam triggers frustrated Alternate Route line")

	# Test Alternate Route endpoint completion.
	bike.global_position = sd.to_global(Vector3(-612.0, 0.05, -8.0))
	await physics_frame
	_check(sd.shortcut_reached, "Reaching Alternate Route endpoint completes Stage D cleanly")

	scene.queue_free()
	await process_frame
	print("STAGE_D_JUNCTION: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS %s" % label)
	else:
		_failed += 1
		printerr("FAIL %s" % label)
