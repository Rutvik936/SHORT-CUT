extends SceneTree
## Automated Stage B acceptance tests for moving Indian rush-hour traffic.

const REVIEW_SCENE := preload("res://scenes/tests/stage_b_traffic_review.tscn")
const TrafficControllerScript := preload("res://scripts/traffic/traffic_controller.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := REVIEW_SCENE.instantiate()
	root.add_child(scene)
	while not scene.environment.prepared or scene.traffic == null:
		await process_frame
	await physics_frame

	var bike: Node = scene.bike
	var traffic: TrafficControllerScript = scene.traffic
	var run_state: Node = bike.run_state

	_check(traffic.vehicles.size() == 15, "All rush-hour vehicle types spawned (%d)" % traffic.vehicles.size())
	_check(_has_kind(traffic, "bus") and _has_kind(traffic, "suv") and _has_kind(traffic, "auto")
		and _has_kind(traffic, "hatchback") and _has_kind(traffic, "sedan")
		and _has_kind(traffic, "scooter") and _has_kind(traffic, "delivery"),
		"Vehicle mix includes bus, SUV, auto, hatchback, sedan, scooter and delivery rider")

	# 1. Simulate multiple seeds for zero overlaps, brake lights, and no visible recycling.
	for s in [20261208, 991122, 445566]:
		traffic.reset_traffic(s)
		await physics_frame
		var overlap_ok := true
		var brake_seen := false
		var recycle_ok := true
		for _f in 120:
			await physics_frame
			if _any_overlap(traffic):
				overlap_ok = false
			for v in traffic.vehicles:
				if v.braking and (v.brake_mat as StandardMaterial3D).emission_energy_multiplier >= 2.0:
					brake_seen = true
				var d := absf((v.node as Node3D).global_position.x - bike.global_position.x)
				if d < 100.0 and ((v.dir < 0.0 and (v.node as Node3D).position.x < -364.0) or (v.dir > 0.0 and (v.node as Node3D).global_position.x > 16.0)):
					recycle_ok = false
		_check(overlap_ok, "Zero vehicle overlaps in seed %d" % s)
		_check(brake_seen, "Brake lights brighten on stop/deceleration in seed %d" % s)
		_check(recycle_ok, "No vehicle recycles inside visible range in seed %d" % s)

	# 2. Speed-scaled damage tiers & cooldown + zero karma penalty.
	_check(TrafficControllerScript._speed_scaled_damage(0.8) == 0.0, "Minor brushing deals 0 HP")
	_check(TrafficControllerScript._speed_scaled_damage(2.0) == 2.0, "Low-speed bump deals 1-3 HP")
	_check(TrafficControllerScript._speed_scaled_damage(4.2) == 5.0, "Moderate bump deals 4-7 HP")
	_check(TrafficControllerScript._speed_scaled_damage(6.5) == 10.0, "High-speed bump deals 8-15 HP")

	var start_hp: float = run_state.meter_value(&"health")
	var start_karma: int = run_state._karma
	traffic._last_bike_speed = 4.0
	traffic._on_bike_obstacle_hit(traffic.vehicles[0].node)
	traffic._on_bike_obstacle_hit(traffic.vehicles[0].node) # Immediate second hit blocked by cooldown
	_check(is_equal_approx(run_state.meter_value(&"health"), start_hp - 5.0),
		"Cooldown prevents duplicate damage from continuous contact")
	_check(run_state._karma == start_karma, "Accidental collision does not alter karma")

	# 3. Playable Bullet navigation, steering, stop/reverse, dismount & remount, checkpoint reset.
	var snap: Dictionary = bike.capture_checkpoint()
	bike._speed = 4.5
	for _f in 40:
		await physics_frame
	var moved_x: float = bike.global_position.x
	_check(moved_x < -98.0, "Playable Bullet rides forward into traffic (x=%.2f)" % moved_x)
	bike._speed = -0.8
	for _f in 15:
		await physics_frame
	_check(bike.global_position.x > moved_x, "Bullet reverses cleanly in traffic")
	bike._speed = 0.0
	bike._try_leave()
	_check(bike.mode == bike.Mode.PARKED, "Player can dismount in traffic")
	bike.restore_checkpoint(snap, scene.player.interaction)
	traffic.reset_traffic(20261208)
	await physics_frame
	_check(bike.mode == bike.Mode.RIDING and absf(bike.global_position.x - (-96.0)) < 0.2,
		"Checkpoint restoration restores mounted Bullet and resets traffic")

	print("STAGE_B_TRAFFIC: %d passed, %d failed" % [_passed, _failed])
	scene.queue_free()
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS %s" % label)
	else:
		_failed += 1
		printerr("FAIL %s" % label)


func _has_kind(traffic: TrafficControllerScript, kind: String) -> bool:
	for v in traffic.vehicles:
		if v.kind == kind:
			return true
	return false


func _any_overlap(traffic: TrafficControllerScript) -> bool:
	for i in traffic.vehicles.size():
		var a: Dictionary = traffic.vehicles[i]
		var pa: Vector3 = (a.node as Node3D).position
		for j in range(i + 1, traffic.vehicles.size()):
			var b: Dictionary = traffic.vehicles[j]
			var pb: Vector3 = (b.node as Node3D).position
			if absf(pa.x - pb.x) < (float(a.length) + float(b.length)) * 0.48 \
					and absf(pa.z - pb.z) < (float(a.width) + float(b.width)) * 0.48:
				return true
	return false
