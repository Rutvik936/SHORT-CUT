extends Control
## Both panels and the caption track follow the same audio clock.
const Motion := preload("res://scripts/chapters/sanctuary/history.gd")
const HOSPITAL := preload("res://assets/parking_call/01_sister_hospital.png")
const PARKING := preload("res://assets/parking_call/02_rutvik_parking.png")
const DIALOGUE := preload("res://assets/parking_call/sister_dialogue.res")
const AMBIENCE := preload("res://assets/parking_call/sister_ambience.res")
const CUT := 19.8
const LINES := [
	[.26,1.245,"Rutvik","Haan, bol."],
	[1.45,7.315,"Sister","Bhai... mummy ki achanak tabiyat kharab ho gayi. Abhi ICU mein hain."],
	[7.44,9.883,"Rutvik","Kya?! Arey, hua kya mummy ko?"],
	[10.,15.173,"Sister","Pata nahi yaar... Doctor bol rahe hain abhi kuch nahi bata sakte."],
	[15.29,19.70,"Sister","Tu jaldi aa ja na, please... Mujhe bahot darr lag raha hai."],
	[19.88,23.667,"Rutvik","Achha, sun... Tu ghabra mat. Main abhi nikal raha hoon."],
	[23.83,28.232,"Rutvik","Bees hazaar bhej raha hoon. Aur paise lage toh mujhe bata dena."],
	[28.35,30.177,"Sister","Hmm... tu sambhal ke aana."],
	[30.31,32.625,"Rutvik","Haan. Tu bas mummy ke paas rehna."],
	[34.58,35.542,"Rutvik","Shit, yaar..."]
]
const HOSPITAL_START := .23
const HANG_UP := 34.06
const REACTION := 34.56
var black := ColorRect.new()
var offset := 0.
const Direction := preload("res://scripts/ui/intro_direction.gd")
var timing: Direction
var voice := AudioStreamPlayer.new()
var ambience := AudioStreamPlayer.new()
var frame := Control.new()
var hospital := TextureRect.new()
var parking := TextureRect.new()
var caption := Label.new()
var clock := 0.
var line := 0
var settings: Node

func _ready() -> void:
	set_process(false)
	settings = get_node("/root/InterfaceSettings")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(frame)
	frame.clip_contents = true
	hospital.texture = HOSPITAL
	parking.texture = PARKING
	var detail := ShaderMaterial.new()
	detail.shader = preload("res://scripts/ui/parking_panel.gdshader")
	hospital.material = detail
	parking.material = detail
	for image in [hospital,parking]:
		image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.add_child(image)
	frame.add_child(caption)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	caption.add_theme_constant_override("outline_size",6)
	caption.add_theme_color_override("font_outline_color", Color(0,0,0,.87))
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_left = 62
	caption.offset_right = -62
	caption.offset_top = -132
	caption.offset_bottom = -32
	caption.hide()
	parking.hide()
	voice.bus = &"Dialogue"
	ambience.stream = AMBIENCE
	ambience.bus = &"Ambient"
	add_child(voice)
	add_child(ambience)
	settings.changed.connect(_layout)
	resized.connect(_layout)
	_layout()
	modulate.a = 0.

func _layout() -> void:
	# Fit to the original aspect ratio in the full-resolution CanvasLayer.
	var native := HOSPITAL.get_size()
	frame.size = native * minf(size.x/native.x,size.y/native.y)
	frame.position = (size-frame.size)*.5
	caption.add_theme_font_size_override("font_size",int(20*settings.values.subtitle_scale))
	if timing: _frame_panels()

func play(direction: Direction) -> void:
	timing = direction
	_frame_panels()
	ambience.play()
	await create_tween().tween_property(self,"modulate:a",1.,timing.fade_in).finished
	await get_tree().create_timer(timing.establish, false).timeout
	ambience.seek(HOSPITAL_START)
	await _play_lines(HOSPITAL_START, CUT)
	await get_tree().create_timer(timing.hospital_hold, false).timeout
	parking.modulate.a = 0.
	parking.show()
	await create_tween().tween_property(parking,"modulate:a",1.,timing.crossfade).finished
	hospital.hide()
	ambience.seek(CUT)
	await _play_lines(CUT, HANG_UP)
	var close := create_tween().set_parallel()
	close.tween_property(parking,"modulate:a",0.,timing.close_phone)
	close.tween_property(black,"modulate:a",0.,timing.close_phone)
	await close.finished
	await _play_lines(REACTION, minf(DIALOGUE.get_length(),LINES.back()[1]+.03))
	ambience.stop()
	await get_tree().create_timer(timing.reaction_pause, false).timeout

func _play_lines(start: float, end: float) -> void:
	# Edit points in the original 16-bit PCM master. Keep its cue timebase.
	var clip := AudioStreamWAV.new()
	clip.format = DIALOGUE.format
	clip.mix_rate = DIALOGUE.mix_rate
	clip.stereo = DIALOGUE.stereo
	var stride := 4 if clip.stereo else 2
	clip.data = DIALOGUE.data.slice(roundi(start*clip.mix_rate)*stride,roundi(end*clip.mix_rate)*stride)
	offset = start
	voice.stream = clip
	voice.play()
	set_process(true)
	await voice.finished
	set_process(false)
	caption.hide()

func _frame_panels() -> void:
	if hospital.visible:
		var zoom := lerpf(1., timing.hospital_zoom, smoothstep(HOSPITAL_START,CUT,clock))
		Motion.frame_art(hospital,frame.size,Vector3(.32,.12,zoom))
	var push := lerpf(1.,timing.parking_zoom,smoothstep(CUT,HANG_UP,clock))
	Motion.frame_art(parking,frame.size,Vector3(.61,.13,push))

func _process(_delta: float) -> void:
	var fraction := clampf(AudioServer.get_time_since_last_mix(),0.,.025)
	clock = maxf(clock,offset+voice.get_playback_position()+fraction)
	_frame_panels()
	while line < LINES.size() and clock >= LINES[line][1]:
		line += 1
	caption.visible = line < LINES.size() and clock >= LINES[line][0] and settings.values.subtitles
	if caption.visible:
		var cue: Array = LINES[line]
		caption.text = cue[2] + ": " + cue[3]
		caption.modulate.a = smoothstep(cue[0],cue[0]+.07,clock)*(1.-smoothstep(cue[1]-.09,cue[1],clock))
