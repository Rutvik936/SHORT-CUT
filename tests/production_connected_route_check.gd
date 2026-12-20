extends SceneTree
## Production connected route test: Parking -> Phone -> Urban Road -> Stage B -> Stage C -> Continuation.

const PROD_SCENE := preload("res://scenes/chapters/production_parking.tscn")
const AccidentScript := preload("res://scripts/traffic/accident_event.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := PROD_SCENE.instantiate()
	root.add_child(scene)
	while not scene.environment.prepared or scene.accident == null:
		await process_frame
	await physics_frame

	var player: Node = scene.player
	var bike: Node = scene.bike
	var run_state: Node = bike.run_state
	var acc: AccidentScript = scene.accident

	_check(scene.traffic != null and scene.traffic.vehicles.size() == 15, "Production scene has Stage B traffic")
	_check(acc != null and acc.state == AccidentScript.State.IDLE, "Stage C accident starts IDLE in parking")

	# 1. Trigger and answer sister's phone call.
	player.global_position = bike.global_position + Vector3(0.0, 0.0, 2.5)
	await physics_frame
	await process_frame
	await process_frame
	while scene.call_state == scene.CallState.WAITING: await process_frame
	_check(scene.call_state == scene.CallState.RINGING, "Control handoff starts incoming call")
	while scene.call_state != scene.CallState.DECISION: await process_frame
	scene.choose_call(true)
	await scene.conversation_timer.timeout # Calling -> Connected
	await scene.conversation_finished
	_check(scene.call_state == scene.CallState.COMPLETE, "Phone conversation completes and opens gate")

	# 2. Mount Bullet and verify Stage C stays IDLE at parking exit and Stage A/B.
	if player.interaction.attach_vehicle(bike, true):
		bike.mode = bike.Mode.RIDING
		bike._operator = player.interaction
		bike.engine_running = true
		bike._sync_player()

	bike.global_position = Vector3(-95.0, 0.07, 17.85)
	bike.rotation.y = PI * 0.5
	await physics_frame
	_check(acc.state == AccidentScript.State.IDLE and not scene._traffic_checkpoint_saved,
		"Before the relocated traffic entry, traffic checkpoint not yet saved and Stage C is IDLE")

	bike.global_position = Vector3(-102.0, 0.07, 17.85)
	await process_frame
	await process_frame
	_check(scene._traffic_checkpoint_saved and acc.state == AccidentScript.State.IDLE,
		"Crossing the relocated traffic entry saves traffic checkpoint while Stage C stays IDLE")

	bike.global_position = acc.to_global(Vector3(-250.0, 0.05, 18.25))
	await process_frame
	_check(acc.state == AccidentScript.State.IDLE, "Stage C cannot trigger inside Stage B traffic")

	# 3. Cross the relocated Stage B exit -> Stage C activates.
	bike.global_position = acc.to_global(Vector3(-334.0, 0.05, 18.25))
	await process_frame
	_check(acc.state == AccidentScript.State.CRUISING, "Crossing the relocated Stage B exit activates Stage C Faulty Sedan")

	# Approach the Faulty Sedan and enter the left gap.
	for _f in 260:
		if acc.state != AccidentScript.State.CRUISING:
			break
		bike._speed = 5.5
		await physics_frame
	_check(acc.state == AccidentScript.State.TURNING_LEFT, "Entering left gap triggers scripted left turn")

	for _f in 750:
		if acc.state == AccidentScript.State.CHOICE_WAIT:
			break
		await physics_frame
	_check(acc.state == AccidentScript.State.CHOICE_WAIT, "Accident cinematic reaches Karma choice wait")

	var start_karma: int = run_state._karma
	acc.choose_option(true)
	for _f in 200:
		if acc.completed:
			break
		await physics_frame
	_check(scene._accident_completed and run_state._karma == start_karma + 1,
		"Accident completes once and applies +1 Karma")

	# 4. Verify backtracking / checkpoint restore cannot duplicate accident or karma.
	bike.global_position = acc.to_global(Vector3(-310.0, 0.05, 18.25))
	await process_frame
	bike.global_position = acc.to_global(Vector3(-334.0, 0.05, 18.25))
	await process_frame
	_check(acc.state == AccidentScript.State.COMPLETE and run_state._karma == start_karma + 1,
		"Backtracking across the Stage B exit does not re-trigger accident or duplicate karma")

	# 5. Verify road continues into the relocated Stage D approach.
	bike.global_position = scene.stage_d.to_global(Vector3(-451.0, 0.05, 17.85))
	await physics_frame
	_check(bike.is_on_floor(), "Continuous road floor supports Bullet in the relocated Stage D approach")

	var junction = scene.stage_d
	bike.global_position = junction.to_global(Vector3(-435.0, 0.05, 16.0))
	bike.rotation.y = PI * 0.5
	bike._speed = 0.0
	await physics_frame
	var stayed_level := true
	Input.action_press("move_forward")
	for _frame in 210:
		await physics_frame
		stayed_level = stayed_level and bike.global_position.y >= 0.015
	Input.action_release("move_forward")
	_check(stayed_level and bike.is_on_floor() and junction.to_local(bike.global_position).x < -443.0,
		"Bullet drives across the production junction seam under throttle")

	bike.global_position = junction.to_global(Vector3(-609.0, 0.05, -8.0))
	await physics_frame
	await physics_frame
	_check(not junction.shortcut_reached, "Alternate endpoint stays clear of an early trigger")
	bike.global_position = junction.to_global(Vector3(-612.0, 0.05, -8.0))
	await physics_frame
	await physics_frame
	_check(junction.shortcut_reached and bike.is_on_floor(), "Production route reaches the relocated alternate endpoint")

	print("PROD_CONNECTED_ROUTE: %d passed, %d failed" % [_passed, _failed])
	scene.queue_free()
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS %s" % label)
	else:
		_failed += 1
		printerr("FAIL %s" % label)