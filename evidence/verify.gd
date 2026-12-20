extends SceneTree

const Menu := preload("res://scripts/ui/main_menu.gd")


const Intro := preload("res://scripts/ui/startup_introduction.gd")


static func until(tree: SceneTree, predicate: Callable, timeout_msec := 8000) -> bool:
	var limit := Time.get_ticks_msec() + timeout_msec
	while not predicate.call():
		if Time.get_ticks_msec() >= limit:
			return false
		if DisplayServer.get_name() == "headless":
			# Give wall-clock gates time even in existing fixed-FPS fixtures.
			OS.delay_msec(12)
		await tree.process_frame
	return true


static func send_key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


static func tap_enter() -> void:
	send_key(KEY_ENTER, true)
	send_key(KEY_ENTER, false)


static func start_through_introduction(tree: SceneTree, menu: Node) -> bool:
	var menu_id := menu.get_instance_id()
	menu.get_node("Center/Menu/Start").pressed.emit()
	var intro := menu.get_node_or_null("StartupIntroduction") as Intro
	if intro == null:
		return false
	for page in [Intro.Page.WARNING, Intro.Page.DISCLAIMER]:
		if not await until(tree, func(): return intro.page == page and intro.warning_ready()):
			return false
		tap_enter()
	if not await until(tree, func(): return intro.page == Intro.Page.COMIC_FIRST and not intro._busy):
		return false
	return await until(tree, func():
		return is_instance_valid(tree.current_scene) and tree.current_scene.get_instance_id() != menu_id, 120000)
const REVIEW_CAPTURE_DIR := "user://release"

var _passed := 0
var _failed := 0
var _loader_finished := false
var _control_time := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var replay := "--replay" in OS.get_cmdline_user_args()
	var skip_comics := "--skip-comics" in OS.get_cmdline_user_args()
	var force_first_view := "--first-view" in OS.get_cmdline_user_args()
	var config := ConfigFile.new()
	var persisted: bool = config.load(Intro.PREFERENCES) == OK and config.get_value("introduction", "completed", false) == true
	if not force_first_view:
		_check(persisted == replay, "Expected first-view/replay preference state")
	_check(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "Production menu loads")
	await scene_changed
	var menu := current_scene as Menu
	var menu_id := menu.get_instance_id()
	menu.get_node("Center/Menu/Start").pressed.emit()
	var intro := menu.get_node_or_null("StartupIntroduction") as Intro
	if force_first_view and intro != null:
		intro._can_skip = false
	_check(intro != null and intro.page == Intro.Page.WARNING, "New Game opens existing warning flow")
	for notice in [[Intro.Page.WARNING, "CONTENT WARNING", Intro.WARNING, Color("#b54a43")],
		[Intro.Page.DISCLAIMER, "DISCLAIMER", Intro.DISCLAIMER, Color.WHITE]]:
		var id: int = notice[0]
		_check(await _until(func(): return intro.page == id and not intro._busy), str(notice[1]) + " is shown")
		send_key(KEY_ENTER, true)
		send_key(KEY_ENTER, false)
		_check(await _until(func(): return intro.page == id and intro.warning_ready()), str(notice[1]) + " confirmation gate")
		tap_enter()
		_check(await _until(func(): return intro.page == id + 1 and not intro._busy), str(notice[1]) + " advances")
	_check(intro._skip.visible == replay and intro._skip.disabled != replay, "Skip follows previous viewing")
	if not replay:
		intro._skip.pressed.emit()
		_check(not intro._busy, "First viewing cannot skip")
	if replay and skip_comics:
		intro._skip.pressed.emit()
	else:
		var movie := intro._comic
		for i in movie.CUES.size():
			if not _check(await _until(func(): return movie.cue == i, 15000), "Reached cue %d" % i):
				_finish()
				return
			await create_timer(.48).timeout
			var line: Array = movie.CUES[i]
			_check(movie.art.texture.region == movie.PANELS[line[0]] and movie.frame.clip_contents and movie.subtitle.text == line[2], "Isolated panel and caption %d" % i)
			_check(movie.voice.playing == (i < 8), "Playback at cue %d" % i)
			print("CUE ", i, " ", Time.get_ticks_msec(), " duration ", movie.duration)
			if "--capture-review" in OS.get_cmdline_user_args():
				await _capture_review("office-%d.png" % i)
	if not await _until(func(): return is_instance_valid(current_scene) and current_scene.get_instance_id() != menu_id,120000):
		_check(false, "Comic hands off to gameplay")
		_finish()
		return
	var office = current_scene
	_check(office.scene_file_path == Menu.CHAPTER and office.name == "ProductionParking"
		and office.get_node("ApprovedParkingAndUrban") != null
		and office.call_state == office.CallState.WAITING,
		"Comic introduction opens the production approved-parking flow before the Sister call")
	var loader := root.get_node_or_null("ParkingLoadingScreen")
	_check(loader != null and loader._art.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		and loader._art.texture != null and loader._indicator.text.begins_with("Loading"),
		"The shared parking loading screen uses the supplied aspect-preserving artwork and animated label")
	if loader != null:
		loader.finished.connect(_mark_loader_finished, CONNECT_ONE_SHOT)
		var capture_review := "--capture-review" in OS.get_cmdline_user_args()
		var route_tag := "skip" if skip_comics else "complete"
		if capture_review:
			await _capture_review("%s-loading.png" % route_tag)
		var duplicate_loaders := root.get_children().filter(func(child): return child.name == "ParkingLoadingScreen")
		_check(duplicate_loaders.size() == 1, "Exactly one parking loading screen owns the handoff")
		var indicator := loader.get_node("FullViewport/LoadingIndicator")
		for resolution in [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080)]:
			loader._root_control.size = Vector2(resolution)
			await process_frame
			var indicator_rect: Rect2 = indicator.get_global_rect()
			_check(absf(indicator_rect.end.x - (resolution.x - 32.0)) < 1.0
				and absf(indicator_rect.end.y - (resolution.y - 32.0)) < 1.0,
				"Loading indicator keeps 32 px margins at %s (rect %s)" % [resolution, indicator_rect])
		loader._root_control.size = root.size
		await process_frame
		var label_before: String = loader._indicator.text
		await create_timer(0.5).timeout
		_check(is_instance_valid(loader) and loader._indicator.text != label_before
			and not loader._progress.show_percentage,
			"Loading dots animate without a fake percentage")
		var loading_completed := await _until(func(): return _loader_finished, 120000)
		var loading_stage: String = loader.loading_stage if is_instance_valid(loader) else "freed"
		_check(loading_completed,
			"Parking preparation and loading transition finish without getting stuck (stage: %s)" % loading_stage)
		_check(root.get_node_or_null("ParkingLoadingScreen") == null,
			"Loading screen is removed after the prepared parking gameplay is revealed")
		if capture_review:
			await _capture_review("%s-parking.png" % route_tag)
	if "--phone-follow" in OS.get_cmdline_user_args():
		await office.incoming_started
		var delay := Time.get_ticks_msec() - _control_time
		_check(abs(delay - 2000) < 250 and office.ring.playing,"Incoming call two seconds after control (%d ms)" % delay)
		await office.phone.motion.finished
		await create_timer(.34).timeout
		await _capture_review("incoming.png")
		while office.call_state != office.CallState.DECISION: await process_frame
		var decision := Time.get_ticks_msec()
		await create_timer(1.5).timeout
		await _capture_review("decision.png")
		await office.phase_timer.timeout
		print("DECISION duration ",Time.get_ticks_msec()-decision)
		while office.call_state != office.CallState.CALLBACK: await process_frame
		await _capture_review("messages.png")
		send_key(KEY_P,true)
		send_key(KEY_P,false)
		await office.conversation_finished
		_check(office.call_state == office.CallState.COMPLETE, "Timeout and callback finish")
	_check(config.load(Intro.PREFERENCES) == OK and config.get_value("introduction", "completed", false), "Viewing preference is persisted")
	current_scene.queue_free()
	await process_frame
	await process_frame
	_finish()

func _mark_loader_finished() -> void:
	_control_time = Time.get_ticks_msec()
	_loader_finished = true


func _capture_review(file_name: String) -> void:
	var absolute_dir := ProjectSettings.globalize_path(REVIEW_CAPTURE_DIR)
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	if DisplayServer.get_name() == "headless":
		await process_frame
	else:
		await RenderingServer.frame_post_draw
	var screenshot := root.get_texture().get_image()
	var output_path := absolute_dir.path_join(file_name)
	var error_code := screenshot.save_png(output_path)
	_check(error_code == OK, "Rendered review screenshot saved: %s" % output_path)

func _until(predicate: Callable, timeout_msec := 8000) -> bool:
	var timeout := timeout_msec
	if DisplayServer.get_name() != "headless" and timeout_msec == 8000:
		timeout = 120000
	return await until(self, predicate, timeout)

func _finish() -> void:
	print("STARTUP_INTRO_COMPLETED passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _check(condition: bool, message: String) -> bool:
	print("PASS " if condition else "FAIL ", message)
	if condition:
		_passed += 1
	else:
		_failed += 1
	return condition