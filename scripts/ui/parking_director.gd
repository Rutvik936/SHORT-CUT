extends Node

const Direction := preload("res://scripts/ui/intro_direction.gd")
const CAP := preload("res://assets/street/keycap.svg")
const LESSONS := {
	"Move": ["move_forward", "move_left", "move_back", "move_right"],
	"Mount": ["interact"], "Start engine": ["bike_engine"],
	"Accelerate": ["move_forward"], "Steer": ["move_left", "move_right"],
	"Brake": ["move_back"], "Dismount": ["interact"]
}
@export var timing: Direction = preload("res://scenes/chapters/intro_direction.tres")
var bike
var player
var settings
var strip: HBoxContainer
var cards := {}
var done := {}
var mounted := false
var engine := false
var riding_time := 0.
var engine_time := 0.
var moved := false
var rolling := false
var move_time := 0.
var prompt_visible := true

func _ready() -> void:
	set_physics_process(false)
	get_parent().conversation_finished.connect(_begin, CONNECT_ONE_SHOT)

func _begin() -> void:
	var parking = get_parent()
	bike = parking.bike
	player = parking.player
	settings = get_node("/root/InterfaceSettings")
	prompt_visible = player.interaction.prompt.visible
	player.interaction.get_node("HUD/RideHUD").tutorial = self
	strip = HBoxContainer.new()
	strip.name = "RidingTutorial"
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", 26)
	parking.hud_root.add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = -116
	strip.offset_bottom = -70
	settings.changed.connect(_refresh)
	_refresh()
	set_physics_process(true)

func _refresh() -> void:
	for name in cards:
		for key in cards[name].get_children():
			if key is TextureRect:
				var label: Label = key.get_child(0)
				label.text = settings.key_label(key.get_meta("action"))
				key.custom_minimum_size.x = maxf(37., label.get_minimum_size().x + 16.)

func _card(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = title
	row.add_theme_constant_override("separation", 5)
	row.modulate.a = 0.
	strip.add_child(row)
	for action in LESSONS[title]:
		var key := TextureRect.new()
		key.set_meta("action", action)
		key.texture = CAP
		key.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		key.custom_minimum_size = Vector2(37,37)
		key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(key)
		var glyph := Label.new()
		key.add_child(glyph)
		glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glyph.offset_top = -4
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.add_theme_font_size_override("font_size", 17)
		glyph.add_theme_color_override("font_color",Color("282522"))
	var label := Label.new()
	label.text = " " + title
	label.add_theme_font_size_override("font_size",19)
	label.add_theme_color_override("font_color",Color("f2eee4"))
	label.add_theme_constant_override("outline_size",5)
	label.add_theme_color_override("font_outline_color",Color(0,0,0,.73))
	row.add_child(label)
	cards[title] = row
	_refresh()
	return row

func _show_lesson(title: String, wanted: bool, delta: float, immediate := false) -> void:
	wanted = wanted and not done.has(title)
	if not wanted and not cards.has(title): return
	var row: HBoxContainer = cards[title] if cards.has(title) else _card(title)
	var a := move_toward(row.modulate.a, 1. if wanted else 0., delta / timing.tutorial_fade)
	row.modulate.a = 0. if immediate and not wanted else a
	row.visible = row.modulate.a > 0.

func finish() -> void:
	set_physics_process(false)
	if strip: strip.hide()
	if player: player.interaction.prompt.visible = prompt_visible

func _physics_process(delta: float) -> void:
	var parking = get_parent()
	if parking._traffic_checkpoint_saved or parking._tapri_loading:
		finish()
		return
	var io = player.interaction
	var riding: bool = bike.mode == bike.Mode.RIDING
	var parked: bool = bike.mode == bike.Mode.PARKED
	var target: bool = parked and not bike.fallen and not io.prompt.text.is_empty() and io.prompt.text == bike.interaction_prompt()
	var moving: bool = riding and bike.speed() > .15
	if mounted and not riding: done["Dismount"] = true
	if riding:
		done["Mount"] = true
		riding_time += delta
	else:
		riding_time = 0.
	mounted = riding
	engine = riding and bike.engine_running
	engine_time = engine_time + delta if engine else 0.
	if engine: done["Start engine"] = true
	if not parked or target: done["Move"] = true
	if player.get_real_velocity().slide(Vector3.UP).length() > .2: moved = true
	if moved:
		move_time += delta
		if move_time >= timing.movement_hold: done["Move"] = true
	if moving and engine and Input.is_action_pressed("move_forward"):
		rolling = true
		done["Accelerate"] = true
	if moving and absf(Input.get_axis("move_left","move_right")) > .1: done["Steer"] = true
	if moving and Input.is_action_pressed("move_back"): done["Brake"] = true
	_show_lesson("Move", parked and not target, delta)
	_show_lesson("Mount", target, delta, not parked)
	_show_lesson("Start engine", riding and not engine and riding_time >= timing.starter_delay, delta)
	_show_lesson("Accelerate", engine and engine_time >= timing.throttle_delay, delta)
	_show_lesson("Steer", moving and rolling, delta)
	_show_lesson("Brake", moving and rolling, delta)
	_show_lesson("Dismount", riding and rolling and bike.is_stopped(), delta)
	var normal_hint: bool = io.prompt.text.begins_with("Exit blocked") or io.prompt.text.begins_with("Release S") or bike.fallen or bike.mode == bike.Mode.PUSHING
	io.prompt.visible = prompt_visible and (normal_hint or (not riding and not target) or (target and done.has("Mount")) or (riding and rolling))
	strip.visible = not parking.subtitle_panel.visible and settings.values.hud != settings.Hud.COMPLETELY_HIDDEN
	if done.size() == LESSONS.size() and (not cards.has("Dismount") or not cards["Dismount"].visible): finish()
