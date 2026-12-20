extends CanvasLayer
"""Shared, responsive loading handoff for New Game comic completion and skip."""

signal failed(message: String)
signal finished

const ART_PATH := "res://assets/ui/loading/parking_loading.png"
const PARKING_SCENE := "res://scenes/chapters/production_parking.tscn"
const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const FADE_SECONDS := 0.4
const PREPARATION_TIMEOUT_SECONDS := 120.0
const RESOURCES := [
	PARKING_SCENE,
	"res://assets/audio/phone_ringtone.wav",
	"res://assets/audio/phone_notification.wav",
	ART_PATH,
]

var loading_finished := false
var loading_stage := "waiting"
var displayed_progress := 0.0
var _scene_changed := false
var _elapsed := 0.0
var _indicator: Label
var _progress: ProgressBar
var _cover: ColorRect
var _art: TextureRect
var _root_control: Control
var _scene_path := PARKING_SCENE
var _art_path := ART_PATH
var _prepare_scene: Callable
var _started := false


func _ready() -> void:
	add_to_group(&"chapter_loading")
	layer = 1000
	_build_interface()
	set_process(true)


func begin(scene_path: String, prepare_scene := Callable(), art_path := ART_PATH) -> void:
	# Both comic completion and Skip arrive through this single shared callback.
	if _started:
		return
	_started = true
	_scene_path = scene_path
	_art_path = art_path
	_prepare_scene = prepare_scene
	_run_loading.call_deferred()


func _process(delta: float) -> void:
	_elapsed += delta
	var dots := int(floor(_elapsed / 0.45)) % 4
	_indicator.text = "Loading" + ".".repeat(dots)


func _build_interface() -> void:
	_root_control = Control.new()
	_root_control.name = "FullViewport"
	_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_control)
	_root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color.BLACK
	_root_control.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_art = TextureRect.new()
	_art.name = "ParkingArtwork"
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_art)
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var indicator := VBoxContainer.new()
	indicator.name = "LoadingIndicator"
	indicator.alignment = BoxContainer.ALIGNMENT_END
	indicator.add_theme_constant_override("separation", 7)
	_root_control.add_child(indicator)
	indicator.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	indicator.offset_left = -280.0
	indicator.offset_top = -78.0
	indicator.offset_right = -32.0
	indicator.offset_bottom = -32.0

	_indicator = Label.new()
	_indicator.name = "LoadingText"
	_indicator.text = "Loading"
	_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_indicator.add_theme_font_size_override("font_size", 18)
	_indicator.add_theme_color_override("font_color", Color.WHITE)
	_indicator.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	indicator.add_child(_indicator)

	_progress = ProgressBar.new()
	_progress.name = "ResourceProgress"
	_progress.custom_minimum_size = Vector2(220.0, 3.0)
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress.show_percentage = false
	_progress.indeterminate = true
	_progress.add_theme_stylebox_override("background", _progress_style(Color(1, 1, 1, 0.28)))
	_progress.add_theme_stylebox_override("fill", _progress_style(Color(1, 1, 1, 0.92)))
	indicator.add_child(_progress)

	_cover = ColorRect.new()
	_cover.name = "TransitionFade"
	_cover.color = Color.BLACK
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_cover)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.modulate.a = 1.0


func _progress_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(1)
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


func _run_loading() -> void:
	loading_stage = "requesting resources"
	var resources: Array = RESOURCES if _scene_path == PARKING_SCENE else [_scene_path, _art_path]
	for path: String in resources:
		# Keep dependency loads on Godot's standard threaded path. Parallel
		# subthreads can deserialize duplicate imported GLB subresources.
		var request_error := ResourceLoader.load_threaded_request(path)
		if request_error != OK:
			await _fail("Resource request failed for %s: %s" % [path, error_string(request_error)])
			return

	loading_stage = "showing loading artwork"
	await _fade_cover(0.0)
	loading_stage = "loading resources"
	var loaded: Dictionary = {}
	while loaded.size() < resources.size():
		var total_progress := 0.0
		var request_count := 0
		for path: String in resources:
			if loaded.has(path):
				total_progress += 1.0
				request_count += 1
				continue
			var progress_values: Array = []
			var status := ResourceLoader.load_threaded_get_status(path, progress_values)
			if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				await _fail("Resource loading failed for %s" % path)
				return
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				loaded[path] = ResourceLoader.load_threaded_get(path)
				if path == _art_path:
					_art.texture = loaded[path] as Texture2D
				total_progress += 1.0
			else:
				total_progress += float(progress_values[0]) if not progress_values.is_empty() else 0.0
			request_count += 1
		displayed_progress = total_progress / maxf(1.0, float(request_count))
		_progress.indeterminate = false
		_progress.value = displayed_progress * 100.0
		await get_tree().process_frame

	# Scene dependency loading is complete. The environment's rendered warmup now
	# runs under an indeterminate bar, without inventing a percentage.
	_progress.indeterminate = true
	var packed_scene := loaded[_scene_path] as PackedScene
	if packed_scene == null:
		await _fail("The requested chapter did not load as a PackedScene")
		return
	var tree := get_tree()
	loading_stage = "switching scenes"
	var change_error := tree.change_scene_to_packed(packed_scene)
	if change_error != OK:
		await _fail("Scene transition failed: %s" % error_string(change_error))
		return
	_scene_changed = true
	var scene_deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < scene_deadline:
		var current := tree.current_scene
		if current != null and current.scene_file_path == _scene_path:
			break
		await tree.process_frame
	if tree.current_scene == null or tree.current_scene.scene_file_path != _scene_path:
		await _fail("The requested chapter did not become active")
		return
	if _prepare_scene.is_valid():
		_prepare_scene.call(tree.current_scene)
	if _scene_path == PARKING_SCENE:
		var deadline := Time.get_ticks_msec() + int(PREPARATION_TIMEOUT_SECONDS * 1000.0)
		loading_stage = "preparing parking and road"
		var environment: Node = null
		while Time.get_ticks_msec() < deadline:
			var production := tree.current_scene
			if production != null:
				environment = production.get_node_or_null("ApprovedParkingAndUrban")
				if environment != null and bool(environment.get("prepared")):
					break
			await tree.process_frame
		if environment == null or not bool(environment.get("prepared")):
			await _fail("The production parking environment did not finish its preparation phase")
			return

	loading_stage = "revealing chapter"
	await _wait_for_rendered_frame()
	await _fade_cover(1.0)
	# This is the single point where the prepared scene is revealed to the player.
	await _wait_for_rendered_frame()
	await _fade_cover(0.0)
	loading_finished = true
	loading_stage = "complete"
	finished.emit()
	queue_free()


func _fade_cover(alpha: float) -> void:
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_cover, "modulate:a", alpha, FADE_SECONDS)
	await tween.finished


func _wait_for_rendered_frame() -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw


func _fail(message: String) -> void:
	push_error(message)
	if _scene_changed:
		# The menu instance has already been replaced; recover to the real menu.
		_cover.modulate.a = 1.0
		var tree := get_tree()
		if tree.change_scene_to_file(MAIN_MENU) == OK:
			while tree.current_scene == null or tree.current_scene.scene_file_path != MAIN_MENU:
				await tree.process_frame
			await _wait_for_rendered_frame()
			await _fade_cover(0.0)
		failed.emit(message)
		queue_free()
	else:
		failed.emit(message)
		queue_free()
