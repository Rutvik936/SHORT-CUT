extends Control

signal completed

const MotionComic := preload("res://scripts/chapters/sanctuary/history.gd")
const DIRECTION := preload("res://scenes/chapters/intro_direction.tres")
const SHEET := preload("res://assets/comic panels/Before chapter 1/office_intro_page.jpg")
# Keep gutters out of the texture sampler even at the widest framing.
const PANELS := [
	Rect2(0,0,1024,150), Rect2(1,162,370,174), Rect2(383,162,311,174),
	Rect2(707,162,317,174), Rect2(0,348,269,228), Rect2(283,348,260,228), Rect2(556,348,468,228)
]
# Panel, voice, caption, camera destination, reaction beat.
const CUES := [
	[0,"story","Yeh kahani hai ek aise ladke ki, jo har kaam badi mehnat aur imaandari se karta hai. Naam hai Rutvik.",Vector3(.49,.5,1.012),.32],
	[0,"finally","Finally...",Vector3(.91,.3,1.05),.5],
	[1,"home","Aaj ka kaam khatam! Main chala ghar.",Vector3(.62,.34,1.04),.44],
	[0,"twist","Lekin... koi is bechare ko aaram se ghar jaane de, tab na!",Vector3(.92,.23,1.16),.38],
	[2,"manager","Rutvik, manager bula rahe hain.",Vector3(.72,.15,1.06),.44],
	[3,"more","Shit! Ab aur kaam dega.",Vector3(.4,.21,1.08),.46],
	[4,"tired","Thak gaya hoon...",Vector3(.82,.04,1.09),.87],
	[5,"mahesh","Mahesh daleee!!!",Vector3(.52,.04,1.0),.63],
	[6,"","",Vector3(.94,.62,1.16),3.8]
]
var frame := Control.new()
var art := TextureRect.new()
var subtitle := Label.new()
var voice := AudioStreamPlayer.new()
var cue := -1
var elapsed := 0.0
var duration := 0.0
var origin := Vector3.ZERO
var cut := false

func _ready() -> void:
	set_process(false)
	frame.clip_contents = true
	add_child(frame)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	frame.add_child(art)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_color_override("font_color", Color("f7edda"))
	add_child(subtitle)
	voice.bus = &"Dialogue"
	add_child(voice)
	resized.connect(_layout)

func start() -> void:
	set_process(true)
	_advance()

func stop() -> void:
	set_process(false)
	voice.stop()

func _advance() -> void:
	cue += 1
	if cue == CUES.size():
		stop()
		completed.emit()
		return
	var line: Array = CUES[cue]
	cut = cue == 0 or line[0] != CUES[cue-1][0]
	if cut:
		var crop := AtlasTexture.new()
		crop.atlas = SHEET
		crop.region = PANELS[line[0]]
		crop.filter_clip = true
		art.texture = crop
		origin = Vector3(.49,.5,1) if line[0] == 0 else Vector3(.35,.12,1.13 if line[0] == 5 else 1.)
		_layout()
	else:
		origin = _destination(cue-1)
	elapsed = 0.
	duration = 0.
	if not line[1].is_empty():
		voice.stream = load("res://assets/parking_call/%s.res" % line[1])
		duration = voice.stream.get_length()
		voice.play()
	subtitle.text = line[2]
	subtitle.visible = get_node("/root/InterfaceSettings").values.subtitles
	_frame()

func _layout() -> void:
	if cue < 0 or cue >= CUES.size(): return
	var available := Vector2(size.x, maxf(1, size.y-86))
	var aspect := minf(2.32, art.texture.get_width()/float(art.texture.get_height()))
	frame.size = Vector2(aspect,1) * minf(available.x/aspect, available.y)
	frame.position = (available-frame.size)*.5
	subtitle.position = Vector2(size.x*.12,size.y-80)
	subtitle.size = Vector2(size.x*.76,78)
	subtitle.add_theme_font_size_override("font_size",clampi(int(size.x*.019),15,24))

func _process(delta: float) -> void:
	if voice.playing:
		elapsed = maxf(elapsed,voice.get_playback_position())
	else:
		elapsed = maxf(duration,elapsed)+delta
	_frame()
	if not voice.playing and elapsed >= duration + CUES[cue][4]:
		_advance()

func _destination(index: int) -> Vector3:
	if CUES[index][1] in ["story","twist"]:
		return Vector3(.49,.5,DIRECTION.building_zoom)
	return CUES[index][3]

func _frame() -> void:
	var end: float = duration + CUES[cue][4]
	var next_cut: bool = cue+1 == CUES.size() or CUES[cue+1][0] != CUES[cue][0]
	var camera := origin.lerp(_destination(cue),smoothstep(0.,end,elapsed))
	MotionComic.frame_art(art,frame.size,camera)
	frame.modulate.a = (smoothstep(0.,DIRECTION.office_fade,elapsed) if cut else 1.) * (1.-smoothstep(end-.27,end,elapsed) if next_cut else 1.)
	subtitle.modulate.a = smoothstep(0.,.11,elapsed)*(1.-smoothstep(duration,duration+.22,elapsed))