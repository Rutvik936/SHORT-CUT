extends SceneTree
## Captures connection screenshots and runs a 60-second 1280x720 Compatibility benchmark on production_parking.tscn.

const PROD_SCENE := preload("res://scenes/chapters/production_parking.tscn")
const OUT_DIR := "res://evidence/2026-12-08-production-integration"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := PROD_SCENE.instantiate()
	root.add_child(scene)
	while not scene.environment.prepared or scene.accident == null:
		await process_frame

	var player: Node = scene.player
	var bike: Node = scene.bike
	if player.interaction.attach_vehicle(bike, true):
		bike.mode = bike.Mode.RIDING
		bike._operator = player.interaction
		bike.engine_running = true
		bike.fuel_consumption_enabled = false
		bike._sync_player()

	# 1. Parking Exit
	bike.global_position = Vector3(0.0, 0.07, 10.5)
	bike.rotation.y = PI
	bike._sync_player()
	await _shot("01-parking-exit.png")

	# 2. Stage A -> Stage B Seam (-100, 0.07, 17.85)
	bike.global_position = Vector3(-94.0, 0.07, 17.85)
	bike.rotation.y = PI * 0.5
	bike._sync_player()
	await _shot("02-stage-a-seam.png")

	# 3. Stage B Moving Traffic (-185, 0.07, 17.85)
	bike.global_position = Vector3(-185.0, 0.07, 17.85)
	bike._sync_player()
	for _f in 20:
		await process_frame
	await _shot("03-stage-b-traffic.png")

	# 4. Stage C Accident Location (-334, 0.07, 18.25 -> FaultySedan @ -348)
	bike.global_position = Vector3(-334.0, 0.07, 18.25)
	bike._sync_player()
	for _f in 12:
		await process_frame
	await _shot("04-stage-c-accident.png")

	# 5. 60-second continuous moving traffic benchmark at 1280x720
	bike.global_position = Vector3(-175.0, 0.07, 17.85)
	bike._sync_player()
	var start_usec := Time.get_ticks_usec()
	var prev_usec := start_usec
	var frame_ms: Array[float] = []
	while Time.get_ticks_usec() - start_usec < 60000000:
		await process_frame
		var now_usec := Time.get_ticks_usec()
		frame_ms.append(float(now_usec - prev_usec) / 1000.0)
		prev_usec = now_usec

	var duration_s := float(Time.get_ticks_usec() - start_usec) / 1000000.0
	frame_ms.sort()
	var total := 0.0
	for s in frame_ms:
		total += s
	var avg := total / maxf(1.0, float(frame_ms.size()))
	var p95 := frame_ms[clampi(ceili(float(frame_ms.size()) * 0.95) - 1, 0, frame_ms.size() - 1)]
	var fps := float(frame_ms.size()) / maxf(0.001, duration_s)
	print("PROD_60S_PERF duration=%.2fs frames=%d fps=%.1f avg=%.2fms p95=%.2fms max=%.2fms" %
		[duration_s, frame_ms.size(), fps, avg, p95, frame_ms[-1]])
	scene.queue_free()
	quit(0)


func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var folder := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder.path_join(file_name))
