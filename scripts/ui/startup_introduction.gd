extends Control

signal completed
signal opened

enum Page { WARNING, DISCLAIMER, COMIC_FIRST }

const PREFERENCES := "user://startup_introduction.cfg"
const WARNING_MSEC := 5000
const FADE_SECONDS := 0.16
const MARGIN := 36.0
const TEXT_WIDTH := 760.0
const ENTER_HINT := "PRESS ENTER TO CONTINUE"
const WARNING := "This game contains psychological horror, disturbing imagery, violence, strong language, jumpscares, sudden loud sounds and flashing lights.\n\nFlashing lights may trigger seizures in individuals with photosensitive epilepsy.\n\nPlayer discretion is advised. If you experience discomfort, stop playing."
const DISCLAIMER := "SHORT CUT is a fictional work created for entertainment purposes.\n\nThe story, characters and supernatural events are fictional or fictionalized.\n\nThe game draws inspiration from Indian folklore and cultural traditions. It is not intended to offend or disrespect any religion, faith, community or cultural belief."
const OfficeComic := preload("res://scripts/ui/office_comic.gd")

var page := Page.WARNING
var _busy := true
var _can_skip := false
var _enter_down: Dictionary = {}
var _deadline := 0
var _backdrop: ColorRect
var _content: MarginContainer
var _notice: CenterContainer
var _notice_stack: VBoxContainer
var _heading: Label
var _body: Label
var _hint: Label
var _comic: OfficeComic
var _skip: Button


func _ready() -> void:
	for key in [KEY_ENTER, KEY_KP_ENTER]:
		if Input.is_physical_key_pressed(key):
			_enter_down[key] = true
	var config := ConfigFile.new()
	_can_skip = config.load(PREFERENCES) == OK and config.get_value("introduction", "completed", false) == true
	_build()
	_show_page()
	_content.modulate.a = 0.0
	_backdrop.modulate.a = 0.0
	var entry_fade := _fade(1.0)
	entry_fade.parallel().tween_property(_backdrop, "modulate:a", 1.0, FADE_SECONDS)
	await entry_fade.finished
	opened.emit()
	_reveal()


func _build() -> void:
	_backdrop = ColorRect.new()
	_backdrop.color = Color.BLACK
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content = MarginContainer.new()
	add_child(_content)
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		_content.add_theme_constant_override("margin_" + edge, int(MARGIN))
	_notice = CenterContainer.new()
	_content.add_child(_notice)
	_notice_stack = VBoxContainer.new()
	_notice_stack.add_theme_constant_override("separation", 18)
	_notice.add_child(_notice_stack)
	_heading = _notice_label(37)
	_body = _notice_label(20)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_constant_override("line_spacing", 5)
	_hint = _notice_label(20)
	_hint.text = ENTER_HINT
	resized.connect(_fit_notice)
	_fit_notice()

	_comic = OfficeComic.new()
	_content.add_child(_comic)
	_comic.completed.connect(_finish.bind(true))
	_skip = Button.new()
	_skip.text = "Skip Intro"
	_skip.flat = true
	_skip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip.offset_left = -125
	_skip.offset_top = -42
	_comic.add_child(_skip)
	_skip.pressed.connect(_skip_intro)


func _notice_label(size_px: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size_px)
	_notice_stack.add_child(label)
	return label


func _fit_notice() -> void:
	_notice_stack.custom_minimum_size.x = maxf(0.0, minf(TEXT_WIDTH, size.x - MARGIN * 2.0))


func _show_page() -> void:
	_notice.visible = page < Page.COMIC_FIRST
	_comic.visible = not _notice.visible
	if _notice.visible:
		_heading.text = "CONTENT WARNING" if page == Page.WARNING else "DISCLAIMER"
		_heading.add_theme_color_override("font_color", Color("#b54a43") if page == Page.WARNING else Color.WHITE)
		_body.text = WARNING if page == Page.WARNING else DISCLAIMER
		_hint.modulate.a = 0.45
	else:
		_skip.visible = _can_skip


func _reveal() -> void:
	_busy = false
	if page < Page.COMIC_FIRST:
		_deadline = Time.get_ticks_msec() + WARNING_MSEC
		set_process(true)
	else:
		_skip.disabled = not _can_skip
		_comic.start()


func warning_ready() -> bool:
	return page < Page.COMIC_FIRST and not _busy and Time.get_ticks_msec() >= _deadline


func _process(_delta: float) -> void:
	if warning_ready():
		_hint.modulate.a = 1.0
		set_process(false)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _busy and page < Page.COMIC_FIRST and warning_ready():
			get_viewport().set_input_as_handled()
			_change_page((page + 1) as Page)
		return
	if not event is InputEventKey:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if key not in [KEY_ENTER, KEY_KP_ENTER]:
		return
	get_viewport().set_input_as_handled()
	if not event.pressed:
		_enter_down.erase(key)
		return
	var fresh: bool = _enter_down.is_empty() and not event.echo
	_enter_down[key] = true
	if not fresh or _busy:
		return
	if page < Page.COMIC_FIRST:
		if warning_ready():
			_change_page((page + 1) as Page)
	else:
		var focus := get_viewport().gui_get_focus_owner() as Button
		if focus == _skip and focus.is_visible_in_tree() and not focus.disabled:
			focus.pressed.emit()


func _change_page(target: Page) -> void:
	_lock_navigation()
	await _fade(0.0).finished
	page = target
	_show_page()
	await _fade(1.0).finished
	_reveal()


func _skip_intro() -> void:
	if not _busy and _can_skip and page >= Page.COMIC_FIRST:
		_finish(false)


func _finish(viewed: bool) -> void:
	_lock_navigation()
	_comic.stop()
	await _fade(0.0).finished
	if viewed and not _can_skip:
		var config := ConfigFile.new()
		config.set_value("introduction", "completed", true)
		var result := config.save(PREFERENCES)
		if result != OK:
			push_warning("Could not save startup introduction completion: %s" % error_string(result))
	completed.emit()


func _lock_navigation() -> void:
	_busy = true
	set_process(false)
	_skip.disabled = true


func _fade(alpha: float) -> Tween:
	var fade := create_tween()
	fade.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(_content, "modulate:a", alpha, FADE_SECONDS)
	return fade
