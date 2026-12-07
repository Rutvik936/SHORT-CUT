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
const COMIC_PATHS := [
	"res://assets/comic panels/Before chapter 1/Aaj_Ka_Kaam_Khatam_frames/Aaj_Ka_Kaam_Khatam_frame_001.png",
	"res://assets/comic panels/Before chapter 1/Aaj_Ka_Kaam_Khatam_frames/Aaj_Ka_Kaam_Khatam_frame_002.png",
	"res://assets/comic panels/Before chapter 1/Aaj_Ka_Kaam_Khatam_frames/Aaj_Ka_Kaam_Khatam_frame_003.png",
	"res://assets/comic panels/Before chapter 1/Aaj_Ka_Kaam_Khatam_frames/Aaj_Ka_Kaam_Khatam_frame_004.png",
	"res://assets/comic panels/Before chapter 1/Database_Mayhem_at_the_Office_frames/Database_Mayhem_at_the_Office_frame_001.png",
	"res://assets/comic panels/Before chapter 1/Database_Mayhem_at_the_Office_frames/Database_Mayhem_at_the_Office_frame_002.png",
	"res://assets/comic panels/Before chapter 1/Database_Mayhem_at_the_Office_frames/Database_Mayhem_at_the_Office_frame_003.png",
	"res://assets/comic panels/Before chapter 1/Database_Mayhem_at_the_Office_frames/Database_Mayhem_at_the_Office_frame_004.png",
	"res://assets/comic panels/Before chapter 1/Ladki se baat karna/ladki_001.png",
	"res://assets/comic panels/Before chapter 1/Ladki se baat karna/ladki_002.png",
	"res://assets/comic panels/Before chapter 1/Ladki se baat karna/ladki_003.png",
	"res://assets/comic panels/Before chapter 1/Ladki se baat karna/ladki_004.png",
	"res://assets/comic panels/Before chapter 1/Ladki se baat karna/ladki_005.png",
	"res://assets/comic panels/Before chapter 1/Ladki se baat karna/ladki_006.png",
	"res://assets/comic panels/Before chapter 1/Rutvik_s_Office_Mission_frames/Rutvik_s_Office_Mission_frame_001.png",
	"res://assets/comic panels/Before chapter 1/Rutvik_s_Office_Mission_frames/Rutvik_s_Office_Mission_frame_002.png",
	"res://assets/comic panels/Before chapter 1/Rutvik_s_Office_Mission_frames/Rutvik_s_Office_Mission_frame_003.png",
	"res://assets/comic panels/Before chapter 1/Rutvik_s_Office_Mission_frames/Rutvik_s_Office_Mission_frame_004.png",
	"res://assets/comic panels/Before chapter 1/Rutvik_s_Office_Mission_frames/Rutvik_s_Office_Mission_frame_005.png",
	"res://assets/comic panels/Before chapter 1/Rutvik_s_Office_Mission_frames/Rutvik_s_Office_Mission_frame_006.png",
	"res://assets/comic panels/Before chapter 1/Infotex_After-Work_Meltdown_frames/Infotex_After-Work_Meltdown_frame_001.png",
	"res://assets/comic panels/Before chapter 1/Infotex_After-Work_Meltdown_frames/Infotex_After-Work_Meltdown_frame_002.png",
	"res://assets/comic panels/Before chapter 1/Infotex_After-Work_Meltdown_frames/Infotex_After-Work_Meltdown_frame_003.png",
	"res://assets/comic panels/Before chapter 1/Infotex_After-Work_Meltdown_frames/Infotex_After-Work_Meltdown_frame_004.png",
	"res://assets/comic panels/Before chapter 1/Infotex_After-Work_Meltdown_frames/Infotex_After-Work_Meltdown_frame_005.png",
	"res://assets/comic panels/Before chapter 1/Infotex_After-Work_Meltdown_frames/Infotex_After-Work_Meltdown_frame_006.png",
	"res://assets/comic panels/Before chapter 1/Infotex_After-Work_Meltdown_frames/Infotex_After-Work_Meltdown_frame_007.png",
	"res://assets/comic panels/Before chapter 1/Infotex_After-Work_Meltdown_frames/Infotex_After-Work_Meltdown_frame_008.png",
]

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
var _comic: VBoxContainer
var _art: TextureRect
var _previous: Button
var _next: Button
var _skip: Button
var _counter: Label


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

	_comic = VBoxContainer.new()
	_comic.add_theme_constant_override("separation", 12)
	_content.add_child(_comic)
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_comic.add_child(_art)
	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 12)
	_comic.add_child(nav)
	_previous = _nav_button(nav, "Previous")
	_counter = Label.new()
	_counter.custom_minimum_size = Vector2(84, 44)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_counter.add_theme_color_override("font_color", Color.WHITE)
	nav.add_child(_counter)
	_next = _nav_button(nav, "Next")
	_skip = _nav_button(nav, "Skip Intro")
	_previous.pressed.connect(_go_previous)
	_next.pressed.connect(_go_next)
	_skip.pressed.connect(_skip_intro)


func _notice_label(size_px: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size_px)
	_notice_stack.add_child(label)
	return label


func _nav_button(parent: Control, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(120, 44)
	parent.add_child(button)
	return button


func _fit_notice() -> void:
	_notice_stack.custom_minimum_size.x = maxf(0.0, minf(TEXT_WIDTH, size.x - MARGIN * 2.0))


func _comic_last_page() -> int:
	return Page.COMIC_FIRST + COMIC_PATHS.size() - 1


func _show_page() -> void:
	_notice.visible = page < Page.COMIC_FIRST
	_comic.visible = not _notice.visible
	if _notice.visible:
		_heading.text = "CONTENT WARNING" if page == Page.WARNING else "DISCLAIMER"
		_heading.add_theme_color_override("font_color", Color("#b54a43") if page == Page.WARNING else Color.WHITE)
		_body.text = WARNING if page == Page.WARNING else DISCLAIMER
		_hint.modulate.a = 0.45
	else:
		_art.texture = ResourceLoader.load(COMIC_PATHS[page - Page.COMIC_FIRST], "", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
		_next.text = "Start Game" if page == _comic_last_page() else "Next"
		_counter.text = "%d / %d" % [page - Page.COMIC_FIRST + 1, COMIC_PATHS.size()]
		_skip.visible = _can_skip


func _reveal() -> void:
	_busy = false
	if page < Page.COMIC_FIRST:
		_deadline = Time.get_ticks_msec() + WARNING_MSEC
		set_process(true)
	else:
		_previous.disabled = page == Page.COMIC_FIRST
		_next.disabled = false
		_skip.disabled = not _can_skip
		_next.grab_focus()


func warning_ready() -> bool:
	return page < Page.COMIC_FIRST and not _busy and Time.get_ticks_msec() >= _deadline


func _process(_delta: float) -> void:
	if warning_ready():
		_hint.modulate.a = 1.0
		set_process(false)


func _input(event: InputEvent) -> void:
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
		if focus in [_previous, _next, _skip] and focus.is_visible_in_tree() and not focus.disabled:
			focus.pressed.emit()


func _change_page(target: Page) -> void:
	_lock_navigation()
	await _fade(0.0).finished
	page = target
	_show_page()
	await _fade(1.0).finished
	_reveal()


func _go_previous() -> void:
	if not _busy and page > Page.COMIC_FIRST:
		_change_page((page - 1) as Page)


func _go_next() -> void:
	if _busy:
		return
	if page < _comic_last_page():
		_change_page((page + 1) as Page)
	else:
		_finish(true)


func _skip_intro() -> void:
	if not _busy and _can_skip and page >= Page.COMIC_FIRST:
		_finish(false)


func _finish(viewed: bool) -> void:
	_lock_navigation()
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
	_previous.disabled = true
	_next.disabled = true
	_skip.disabled = true


func _fade(alpha: float) -> Tween:
	var fade := create_tween()
	fade.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(_content, "modulate:a", alpha, FADE_SECONDS)
	return fade
