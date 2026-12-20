extends Control
## A static closing illustration after the last first-person shot.
signal menu_requested
signal fade_finished
var fade_seconds:=.65
var heading=Label.new()
var line=Label.new()
var button=Button.new()
var title_font=FontVariation.new()
var small_font=FontVariation.new()

func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var art=TextureRect.new()
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.texture=preload("res://assets/temple/sanctuary/survived.res")
	art.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.material=ShaderMaterial.new()
	art.material.shader=preload("res://scripts/chapters/sanctuary/survived.gdshader")
	add_child(art)
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	art.mouse_filter=MOUSE_FILTER_IGNORE
	var serif=SystemFont.new()
	serif.font_names=PackedStringArray(["Georgia","Times New Roman","DejaVu Serif"])
	title_font.base_font=serif
	small_font.base_font=get_theme_default_font()
	heading.text="SURVIVED"
	heading.add_theme_font_override("font",title_font)
	heading.modulate=Color("#fff1d3")
	line.text="You survived the night."
	line.uppercase=true
	line.add_theme_font_override("font",small_font)
	line.modulate=Color("#ece4d1")
	for label in [heading,line]:
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter=MOUSE_FILTER_IGNORE
		add_child(label)
	button.text="RETURN TO MAIN MENU"
	button.flat=true
	button.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	button.add_theme_color_override("font_color",Color("#d3c5a9"))
	button.add_theme_color_override("font_focus_color",Color("#ffebc1"))
	button.add_theme_color_override("font_hover_color",Color.WHITE)
	var focus=StyleBoxFlat.new()
	focus.draw_center=false
	focus.border_width_bottom=1
	focus.border_color=Color("#cfad70")
	button.add_theme_stylebox_override("focus",focus)
	button.pressed.connect(func():menu_requested.emit())
	add_child(button)
	resized.connect(layout)
	layout()
	button.grab_focus()
	modulate.a=0.
	var fade=create_tween()
	fade.tween_property(self,"modulate:a",1.,fade_seconds)
	fade.finished.connect(func():fade_finished.emit())

func layout():
	var unit=minf(size.y,size.x*1.25)
	title_font.spacing_glyph=roundi(.017*unit)
	small_font.spacing_glyph=roundi(.003*unit)
	place(heading,.755,.109,.084,unit)
	place(line,.836,.052,.024,unit)
	place(button,.922,.061,.021,unit)

func place(item,y,h,fs,unit):
	item.add_theme_font_size_override("font_size",maxi(12,roundi(fs*unit)))
	item.size=Vector2(unit*.30 if item==button else size.x,unit*h)
	item.position=Vector2((size.x-item.size.x)*.5,size.y*y-item.size.y*.5)
