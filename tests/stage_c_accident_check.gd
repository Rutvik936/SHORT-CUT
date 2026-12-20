extends SceneTree
## Automated Stage C acceptance tests for scripted accident, Karma intro, Ignore and Confront.

const REVIEW_SCENE := preload("res://scenes/tests/stage_c_accident_review.tscn")
const AccidentScript := preload("res://scripts/traffic/accident_event.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_ignore_branch()
	await _test_confront_branch()
	await _test_fast_approach_and_right_overtake_blocked()
	print("STAGE_C_ACCIDENT: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_ignore_branch() -> void:
	var scene := REVIEW_SCENE.instantiate()
	root.add_child(scene)
	while not scene.environment.prepared or scene.accident == null:
		await process_frame
	await physics_frame

	var acc: AccidentScript = scene.accident
	var bike: Node = scene.bike
	var run_state: Node = bike.run_state

	_check(acc.state == AccidentScript.State.CRUISING, "Sedan begins cruising ahead with open left gap")
	_check(acc._junction_root != null and acc._shop_root != null, "Right-side junction and left-side shop entrance are present")
	_check(acc._oncoming_car != null and acc._oncoming_car.visible, "Oncoming car is active in right lane")
	_check(acc._right_ind_mat.emission_energy_multiplier > 1.0, "Right indicator is visibly blinking before accident")

	# Ride Bullet into left gap beside Faulty Sedan.
	for _f in 220:
		if acc.state != AccidentScript.State.CRUISING:
			break
		bike._speed = 5.5
		await physics_frame

	_check(acc.state == AccidentScript.State.TURNING_LEFT, "Entering left gap triggers unexpected left turn")
	_check(acc._front_wheels[0].rotation.y > 0.3, "Sedan front wheels steer left")
	_check(acc._right_ind_mat.emission_energy_multiplier > 1.0 or fmod(acc._blink_time, 0.5) >= 0.28,
		"Right indicator remains active during left turn")

	var saw_driver_line := false
	var saw_rutvik_line := false
	var sub_lbl: Label = scene._subtitle_node as Label
	# Advance through controlled impact -> dialogue -> karma intro -> choice wait.
	for _f in 750:
		if sub_lbl != null:
			if sub_lbl.text == "Abe! Dekh ke nahi chala sakta kya?":
				saw_driver_line = true
			elif sub_lbl.text == "Abe right ka indicator deke left le raha hai! Galti meri hai ya teri?":
				saw_rutvik_line = true
		if acc.state == AccidentScript.State.CHOICE_WAIT:
			break
		await physics_frame

	_check(saw_driver_line and saw_rutvik_line, "Approved Driver and Rutvik accident dialogue lines displayed")
	_check(acc.state == AccidentScript.State.CHOICE_WAIT, "Sequence reaches Karma choice wait")
	_check(acc._sedan.rotation.y > PI + 0.15, "Sedan curved naturally into left path")
	_check(acc._choice_box.get_child_count() == 2, "Exactly two Karma choices presented")

	var start_karma: int = run_state._karma
	acc.choose_option(true)
	_check(run_state._karma == start_karma + 1, "Choice 1 (Ignore) grants positive karma (+1)")
	_check(bike.mode == bike.Mode.RIDING, "Choice 1 keeps Rutvik mounted on Bullet")

	for _f in 200:
		if acc.completed:
			break
		await physics_frame
	_check(acc.completed and acc.chosen_branch == &"ignore", "Choice 1 completes accident and restores riding")
	_check(acc._sedan_departing and acc._sedan != null, "Sedan activates departure into left entrance while staying visible nearby")
	# Advance ~180 frames to confirm sedan drives into left-side entrance (z > 19.5) and parks cleanly.
	for _f in 180:
		if acc._sedan_parked_in_shop:
			break
		await physics_frame
	_check(acc._sedan != null and acc._sedan.position.z > 19.5, "Sedan drives into left-side entrance")

	scene.queue_free()
	await process_frame


func _test_confront_branch() -> void:
	var scene := REVIEW_SCENE.instantiate()
	root.add_child(scene)
	while not scene.environment.prepared or scene.accident == null:
		await process_frame
	await physics_frame

	var acc: AccidentScript = scene.accident
	var bike: Node = scene.bike
	var player: Node = scene.player
	var run_state: Node = bike.run_state

	for _f in 220:
		if acc.state != AccidentScript.State.CRUISING:
			break
		bike._speed = 5.5
		await physics_frame

	for _f in 750:
		if acc.state == AccidentScript.State.CHOICE_WAIT:
			break
		await physics_frame

	var start_karma: int = run_state._karma
	var start_hp: float = run_state.meter_value(&"health")
	acc.choose_option(false)
	await physics_frame

	_check(acc.state == AccidentScript.State.CONFRONT, "Choice 2 enters confrontation gameplay")
	_check(bike.mode == bike.Mode.PARKED, "Choice 2 dismounts Rutvik from Bullet")
	_check(run_state._karma == start_karma - 1, "Verbal confrontation applies mild ABUSE karma (-1)")

	# Let the driver step out, then aim from the open side of the car.
	for tick in 54: await physics_frame
	var toward := acc._sedan.global_basis.z
	player.global_position = acc._driver.global_position - toward * 1.1
	player.rotation.y = atan2(-toward.x,-toward.z)
	player.camera.rotation = Vector3.ZERO
	player.camera.rotation.x = -.38
	for tick in 4: await physics_frame
	for attempt in 3:
		acc.perform_punch()
		acc.perform_punch()
		_check(acc.punches_landed == attempt, "No damage before extension")
		for tick in 24: await physics_frame
		_check(acc.punches_landed == attempt + 1, "One contact per swing")
	acc.perform_punch()

	_check(acc.punches_landed == 3, "Maximum 3 manual punches enforced")
	_check(run_state._karma == start_karma - 3, "PUNCH karma applied once (-2, total -3 with ABUSE)")
	_check(is_equal_approx(run_state.meter_value(&"health"), start_hp), "No physical retaliation from driver")

	for _f in 90:
		if acc.completed:
			break
		await physics_frame
	_check(acc.completed and acc.chosen_branch == &"confront", "Confrontation completes cleanly")

	scene.queue_free()
	await process_frame


func _test_fast_approach_and_right_overtake_blocked() -> void:
	# 1. Fast motorcycle approach (11.5 m/s) still triggers left turn cleanly.
	var scene := REVIEW_SCENE.instantiate()
	root.add_child(scene)
	while not scene.environment.prepared or scene.accident == null:
		await process_frame
	await physics_frame

	var acc: AccidentScript = scene.accident
	var bike: Node = scene.bike
	for _f in 120:
		if acc.state != AccidentScript.State.CRUISING:
			break
		bike._speed = 11.5
		await physics_frame
	_check(acc.state == AccidentScript.State.TURNING_LEFT, "Fast motorcycle approach (11.5 m/s) triggers left turn cleanly")

	scene.queue_free()
	await process_frame

	# 2. Attempting right-side overtake (z = 14.35) is naturally blocked by oncoming car and does not trigger left-gap turn.
	var scene2 := REVIEW_SCENE.instantiate()
	root.add_child(scene2)
	while not scene2.environment.prepared or scene2.accident == null:
		await process_frame
	await physics_frame

	var acc2: AccidentScript = scene2.accident
	var bike2: Node = scene2.bike
	bike2.global_position = acc2.to_global(Vector3(-339.0, 0.05, 14.35))
	for _f in 90:
		bike2._speed = 5.0
		await physics_frame
	_check(acc2.state == AccidentScript.State.CRUISING, "Right-side overtake attempt does not trigger left-gap turn")
	_check(acc2._oncoming_car.position.x > -363.5, "Oncoming car advances in right lane to block right overtake")

	scene2.queue_free()
	await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS %s" % label)
	else:
		_failed += 1
		printerr("FAIL %s" % label)
