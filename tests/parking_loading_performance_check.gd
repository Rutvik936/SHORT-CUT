extends SceneTree
"""Compares direct parking entry with the loading-screen handoff on the local renderer."""

const PARKING_SCENE := "res://scenes/chapters/production_parking.tscn"
const LoadingScreen := preload("res://scripts/ui/parking_loading_screen.gd")

class FrameProbe extends Node:
	var frame_ms: Array[float] = []

	func _process(delta: float) -> void:
		frame_ms.append(delta * 1000.0)


var _probe: FrameProbe
var _loader_finished := false
var _loader_failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_probe = FrameProbe.new()
	_probe.name = "ParkingFrameProbe"
	root.add_child(_probe)
	var use_loading_screen := "--direct" not in OS.get_cmdline_user_args()
	var started_usec := Time.get_ticks_usec()
	if use_loading_screen:
		var loader := LoadingScreen.new()
		loader.name = "ParkingLoadingScreen"
		loader.finished.connect(_on_loader_finished, CONNECT_ONE_SHOT)
		loader.failed.connect(_on_loader_failed, CONNECT_ONE_SHOT)
		root.add_child(loader)
		loader.begin(PARKING_SCENE)
		while not _loader_finished and not _loader_failed:
			if Time.get_ticks_usec() - started_usec > 120000000:
				_loader_failed = true
				break
			await process_frame
		if _loader_failed:
			printerr("PARKING_STARTUP_PERF failed to prepare loading-screen route")
			quit(1)
			return
	else:
		var error_code := change_scene_to_file(PARKING_SCENE)
		if error_code != OK:
			printerr("PARKING_STARTUP_PERF direct scene load failed: %s" % error_string(error_code))
			quit(1)
			return
		while current_scene == null or current_scene.scene_file_path != PARKING_SCENE:
			await process_frame
		var environment: Node = current_scene.get_node("ApprovedParkingAndUrban")
		while not bool(environment.get("prepared")):
			if Time.get_ticks_usec() - started_usec > 120000000:
				printerr("PARKING_STARTUP_PERF direct route preparation timed out")
				quit(1)
				return
			await process_frame
	var preparation_seconds := float(Time.get_ticks_usec() - started_usec) / 1000000.0
	var first_visible_frame := _probe.frame_ms.size()
	for _frame in 120:
		await process_frame
	var visible_samples: Array[float] = _probe.frame_ms.slice(first_visible_frame)
	visible_samples.sort()
	var total := 0.0
	var maximum := 0.0
	for sample in visible_samples:
		total += sample
		maximum = maxf(maximum, sample)
	var average := total / maxf(1.0, float(visible_samples.size()))
	var p95_index := clampi(ceili(float(visible_samples.size()) * 0.95) - 1, 0, visible_samples.size() - 1)
	var p95 := visible_samples[p95_index] if not visible_samples.is_empty() else 0.0
	print("PARKING_STARTUP_PERF mode=%s prep=%.3fs visible_frames=%d avg=%.2fms p95=%.2fms max=%.2fms" %
		["loading_screen" if use_loading_screen else "direct", preparation_seconds,
		visible_samples.size(), average, p95, maximum])
	quit(0)


func _on_loader_finished() -> void:
	_loader_finished = true


func _on_loader_failed(_message: String) -> void:
	_loader_failed = true
