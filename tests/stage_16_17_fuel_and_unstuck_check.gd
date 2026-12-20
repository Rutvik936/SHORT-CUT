extends SceneTree
## Section 18 acceptance tests: Story-based 100% fuel lock & Character/Motorcycle Unstuck system.

const PROD_SCENE := preload("res://scenes/chapters/production_parking.tscn")
const AccidentScript := preload("res://scripts/traffic/accident_event.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := PROD_SCENE.instantiate()
	root.add_child(scene)
	while not scene.environment.prepared or scene.recovery == null:
		await process_frame
	await physics_frame

	var player: Node = scene.player
	var bike: Node = scene.bike
	var run_state: Node = bike.run_state
	var rec: Node = scene.recovery
	var menu: Node = scene.pause_menu

	# 1. Story-based 100% petrol lock in urban sections.
	_check(not bike.fuel_consumption_enabled and is_equal_approx(bike.fuel, bike.fuel_capacity),
		"Bullet starts at 100% petrol with consumption disabled in urban sequence")

	# Complete phone call so gate opens and ride through urban/traffic.
	player.global_position = bike.global_position + Vector3(0.0, 0.0, 2.5)
	await physics_frame
	await process_frame
	await process_frame
	while scene.call_state != scene.CallState.DECISION: await process_frame
	scene.choose_call(true)
	await scene.conversation_finished

	if player.interaction.attach_vehicle(bike, true):
		bike.mode = bike.Mode.RIDING
		bike._operator = player.interaction
		bike.engine_running = true
		bike._sync_player()

	bike.global_position = Vector3(-160.0, 0.07, 17.85)
	bike.rotation.y = PI * 0.5
	for _f in 60:
		bike._speed = 6.0
		await physics_frame
	_check(is_equal_approx(bike.fuel, bike.fuel_capacity), "Petrol stays at 100% while riding and idling in urban traffic")

	# Checkpoint restore preserves fuel lock.
	scene._traffic_checkpoint_saved = true
	scene._traffic_checkpoint = {"bike": bike.capture_checkpoint(), "health": 100.0}
	scene.restore_traffic_checkpoint()
	_check(not bike.fuel_consumption_enabled and is_equal_approx(bike.fuel, bike.fuel_capacity),
		"Checkpoint restore preserves 100% fuel lock during urban sequence")

	# Re-enabling fuel at later story stage consumes fuel normally.
	scene.set_story_fuel_enabled(true)
	var before_fuel: float = bike.fuel
	for _f in 40:
		bike._update_riding(1.0, 0.0, 0.016)
	_check(bike.fuel < before_fuel, "Normal fuel consumption resumes when story stage enables it")
	scene.set_story_fuel_enabled(false)

	# 2. Pause Menu Recovery UI check.
	menu.open_menu()
	menu._buttons[2].pressed.emit()
	menu._settings._tabs[2].pressed.emit()
	var labels: Array = menu._settings._rows.find_children("*","Button",true,false).map(func(b):return b.text)
	_check(paused and "Unstuck Character" in labels and "Unstuck Motorcycle" in labels,
		"Both recovery commands are available from pause settings")
	menu._back()
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var dir := ProjectSettings.globalize_path("res://evidence/2026-12-08-stage-16-17")
		DirAccess.make_dir_recursive_absolute(dir)
		root.get_texture().get_image().save_png(dir.path_join("pause_menu_recovery.png"))
	menu.close_menu()

	# 3. Unstuck Motorcycle (mounted) from overlapping vehicle & tilted angle.
	var hp_before: float = run_state.meter_value(&"health")
	var karma_before: int = run_state._karma
	rec._last_recovery_usec = -100000000
	bike.global_position = (scene.traffic.vehicles[0].node as Node3D).global_position
	bike.rotation = Vector3(0.4, PI * 0.5, 0.7)
	var res_mounted: Dictionary = rec.recover_motorcycle()
	_check(res_mounted.get("ok", false) and is_zero_approx(bike.rotation.z) and bike.mode == bike.Mode.RIDING,
		"Unstuck Motorcycle recovers mounted bike upright to safe road")
	_check(is_equal_approx(run_state.meter_value(&"health"), hp_before)
		and run_state._karma == karma_before and is_equal_approx(bike.fuel, bike.fuel_capacity),
		"Recovery preserves health, karma and fuel without granting benefits")

	# Cooldown check.
	var res_cd: Dictionary = rec.recover_motorcycle()
	_check(not res_cd.get("ok", true) and res_cd.get("reason", "") == "cooldown",
		"Recovery cooldown prevents repeated abuse")

	# 4. Unstuck Motorcycle (dismounted) recovers only bike.
	# Dismount on the clear approach, before the relocated traffic queue.
	bike.global_position = Vector3(-92.5, 0.07, 16.1)
	await physics_frame
	bike._speed = 0.0
	bike._try_leave()
	await physics_frame
	var player_foot_pos: Vector3 = player.global_position
	rec._last_recovery_usec = -100000000
	bike.global_position = Vector3(-135.0, 0.07, 17.85)
	bike.rotation.z = 1.0
	await physics_frame
	var res_dismounted: Dictionary = rec.recover_motorcycle()
	_check(res_dismounted.get("ok", false) and is_zero_approx(bike.rotation.z)
		and bike.mode == bike.Mode.PARKED
		and player.global_position.distance_to(player_foot_pos) < 0.1,
		"Dismounted Unstuck Motorcycle recovers only the bike")

	# 5. Unstuck Character from wall overlap.
	rec._last_recovery_usec = -100000000
	player.global_position = Vector3(-135.0, 0.07, 12.6) # Into curb/wall
	player.velocity = Vector3(5.0, 2.0, -4.0)
	var res_char: Dictionary = rec.recover_character()
	_check(res_char.get("ok", false) and player.velocity == Vector3.ZERO,
		"Unstuck Character recovers player to clear ground and resets velocity")

	# 6. Anti-bypass: blocked during active scripted accident & cannot jump past uncompleted Stage C.
	rec._last_recovery_usec = -100000000
	scene.accident.state = AccidentScript.State.CHOICE_WAIT
	var res_cin: Dictionary = rec.recover_character()
	_check(not res_cin.get("ok", true) and res_cin.get("reason", "") == "blocked_cinematic",
		"Recovery is disabled during active scripted accident")
	scene.accident.state = AccidentScript.State.IDLE

	_check(not scene._is_recovery_boundary_valid(scene.accident.to_global(Vector3(-345.0, 0.0, 18.0)), &"motorcycle"),
		"Boundary check prevents bypassing uncompleted Stage C accident")

	# 7. World streaming unloaded-position fallback.
	rec._last_recovery_usec = -100000000
	player.global_position = Vector3(-999.0, 0.0, 18.0)
	rec._player_history.clear()
	var res_unloaded: Dictionary = rec.recover_character()
	_check(not res_unloaded.get("ok", true) and res_unloaded.get("offer_checkpoint", false),
		"Unloaded recovery area safely falls back to checkpoint restoration offer (%s)" % [res_unloaded])

	print("STAGE_16_17_CHECK: %d passed, %d failed" % [_passed, _failed])
	scene.queue_free()
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS %s" % label)
	else:
		_failed += 1
		printerr("FAIL %s" % label)