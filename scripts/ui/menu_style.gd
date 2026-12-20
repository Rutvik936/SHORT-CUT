extends RefCounted
## Shared pause and settings presentation. No gameplay state lives here.
const INK := Color("#191915")
const IVORY := Color("#eee9dc")
const PAPER := Color("#e8e2d4")
const RED := Color("#a24840")
const MUTED := Color("#bbb7ac")
const HOVER := preload("res://assets/temple/voices/tap.res")
const CLICK := preload("res://assets/temple/voices/click.res")
static var shared: Theme
static var wordmark: Texture2D

static func serif() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif"])
	return font

static func box(color: Color, horizontal := 12, vertical := 6) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.content_margin_left = horizontal
	style.content_margin_right = horizontal
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	return style

static func theme() -> Theme:
	if shared:
		return shared
	shared = Theme.new()
	shared.default_font_size = 17
	shared.set_font("font", "Button", serif())
	shared.set_font_size("font_size", "Button", 19)
	shared.set_font("font","OptionButton",ThemeDB.fallback_font)
	shared.set_font("font","CheckButton",ThemeDB.fallback_font)
	for type in ["Label", "Button", "OptionButton", "CheckBox", "CheckButton", "PopupMenu"]:
		shared.set_color("font_color", type, IVORY)
		shared.set_color("font_disabled_color", type, Color("#817f79"))
		shared.set_color("font_hover_color", type, Color.WHITE)
		shared.set_color("font_pressed_color", type, IVORY)
		shared.set_color("font_focus_color", type, IVORY)
	var focus := box(Color.TRANSPARENT, 0, 0)
	focus.draw_center = false
	focus.border_width_left = 3
	focus.border_color = RED
	for type in ["Button","OptionButton","CheckBox","CheckButton","HSlider"]:
		shared.set_stylebox("focus", type, focus)
		if type == "HSlider":
			continue
		shared.set_stylebox("normal", type, box(Color("ffffff0c")))
		shared.set_stylebox("disabled", type, box(Color.TRANSPARENT))
		for state in ["hover","pressed","hover_pressed"]:
			shared.set_stylebox(state, type, box(Color("e4dece26")))
	shared.set_stylebox("panel", "PopupMenu", box(Color("151715")))
	shared.set_stylebox("hover", "PopupMenu", box(Color("46463f")))
	shared.set_stylebox("slider", "HSlider", box(Color("45463f"),0,2))
	for state in ["grabber_area", "grabber_area_highlight"]:
		shared.set_stylebox(state, "HSlider", box(PAPER,0,2))
	shared.set_stylebox("scroll", "VScrollBar", box(Color("ffffff0a"),2,0))
	for state in ["grabber","grabber_highlight","grabber_pressed"]:
		shared.set_stylebox(state, "VScrollBar", box(MUTED,2,0))
	return shared

static func shade(parent: Control) -> void:
	var fade := GradientTexture2D.new()
	fade.width = 256
	fade.height = 2
	fade.gradient = Gradient.new()
	fade.gradient.offsets = PackedFloat32Array([0., .27, .67, 1.])
	fade.gradient.colors = PackedColorArray([Color(0,0,0,.94), Color(0,0,0,.81),
		Color(0,0,0,.31), Color(0,0,0,.17)])
	fade.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	var veil := TextureRect.new()
	veil.texture = fade
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

static func sound(parent: Node, stream: AudioStream, db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"Sound Effects"
	player.volume_db = db
	parent.add_child(player)
	return player

static func logo(parent: Control) -> void:
	var mark := TextureRect.new()
	if not wordmark:
		var image := preload("res://assets/ui/menu/short_cut_logo.png").get_image()
		image.resize(312,104,Image.INTERPOLATE_LANCZOS)
		image.generate_mipmaps()
		wordmark = ImageTexture.create_from_image(image)
	mark.texture = wordmark
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(104,35)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(mark)

static func label(parent: Control, caption: String, pixels: int, display := false) -> Label:
	var line := Label.new()
	line.text = caption
	line.add_theme_font_size_override("font_size", pixels)
	if display:
		line.add_theme_font_override("font", serif())
	parent.add_child(line)
	return line

static func back_hint(parent: Control) -> Button:
	var back := Button.new()
	back.text = "ESC   —   Back"
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back.custom_minimum_size = Vector2(145,38)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.add_theme_color_override("font_color", MUTED)
	back.add_theme_font_size_override("font_size", 16)
	for state in ["normal","hover","pressed"]:
		back.add_theme_stylebox_override(state, box(Color.TRANSPARENT,6,0))
	parent.add_child(back)
	return back

static func action(parent: Control, caption: String, height: int, pixels: int,
		hover: AudioStreamPlayer, click: AudioStreamPlayer) -> Button:
	var button := Button.new()
	button.text = caption
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = height
	button.add_theme_font_size_override("font_size", pixels)
	var fill := box(Color.TRANSPARENT, 21, 0)
	fill.border_width_left = 3
	fill.border_color = Color.TRANSPARENT
	var down := fill.duplicate() as StyleBoxFlat
	down.bg_color = Color("c7c1b4")
	down.border_color = RED
	for state in ["normal","hover","disabled"]:
		button.add_theme_stylebox_override(state, fill)
	for state in ["pressed","hover_pressed"]:
		button.add_theme_stylebox_override(state, down)
		button.add_theme_color_override("font_"+state+"_color", INK)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("disabled", box(Color.TRANSPARENT,21,0))
	parent.add_child(button)
	var transition := [null]
	var paint := func(amount: float):
		fill.bg_color = Color(PAPER,amount)
		fill.border_color = Color(RED,amount)
		for state in ["font_color","font_hover_color","font_focus_color"]:
			button.add_theme_color_override(state, IVORY.lerp(INK,amount))
	var select := func(on: bool):
		if transition[0] and transition[0].is_valid():
			transition[0].kill()
		var tween := button.create_tween().set_ignore_time_scale(true)
		transition[0] = tween
		tween.tween_method(paint,fill.bg_color.a,1. if on else 0.,.15)
	paint.call(false)
	button.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseMotion and not button.disabled and not button.has_focus():
			button.grab_focus())
	button.focus_entered.connect(func():
		select.call(true)
		if button.is_visible_in_tree(): hover.play())
	button.focus_exited.connect(func(): select.call(false))
	button.pressed.connect(click.play.bind(0.))
	return button
