extends Node
## Animation method tracks and camera use the same (manual) physics clock.
const LINES={
	"whisper":["Kitna bhaagega tu...?",preload("res://assets/forest5/sanctuary/whisper.res")],
	"distract":["Isko dusri taraf bhejna padega...",preload("res://assets/forest5/sanctuary/distract.res")],
	"ruk":["RUK!",preload("res://assets/forest5/sanctuary/ruk.res")],
	"morya":["GANPATI BAPPA MORYA!",preload("res://assets/audio/chase/morya.res")],
	"last":["Bas... thoda aur!",preload("res://assets/forest5/sanctuary/last.res")],
	"finally":["Finally...",preload("res://assets/forest5/sanctuary/finally.res")],
	"hope":["Ab bas kuch bura na ho.",preload("res://assets/forest5/sanctuary/hope.res")],
	"sure":["Yahan toh... zaroor aayega.",preload("res://assets/forest5/sanctuary/sure.res")],
	"know":["Mujhe pata hai...",preload("res://assets/forest5/sanctuary/know.res")],
	"near":["Tu yahin kahin hai.",preload("res://assets/forest5/sanctuary/near.res")],
	"one":["Akkad bakkad...",preload("res://assets/forest5/sanctuary/one.res")],
	"two":["Bambe bo...",preload("res://assets/forest5/sanctuary/two.res")],
	"three":["Assi nabbe...",preload("res://assets/forest5/sanctuary/three.res")],
	"four":["Poore sau...",preload("res://assets/forest5/sanctuary/four.res")],
	"where":["Kahan gaya...?",preload("res://assets/forest5/sanctuary/where.res")],
	"lost":["Kahan chhupa hai tu?",preload("res://assets/forest5/sanctuary/lost.res")],
	"here":["Mujhe pata hai... tu yahin hai.",preload("res://assets/forest5/sanctuary/here.res")],
	"run":["Kab tak bhagega?",preload("res://assets/forest5/sanctuary/run.res")],
	"breath":["Teri saansein sun sakti hoon main...",preload("res://assets/forest5/sanctuary/breath.res")],
	"out":["Bahar aa...",preload("res://assets/forest5/sanctuary/out.res")],
	"laugh":["Hahahahaha...",preload("res://assets/audio/return/laugh.res")]
}
const MUSIC={
	"warm":preload("res://assets/forest5/sanctuary/warm.res"),
	"unease":preload("res://assets/forest5/sanctuary/unease.res"),
	"panic":preload("res://assets/forest5/sanctuary/panic.res"),
}
var game
var narrator=AudioStreamPlayer.new()
var voice=AudioStreamPlayer3D.new()
var music=AudioStreamPlayer.new()
var timer=0.
var timeline=AnimationPlayer.new()
var current=""
var actor_line=false
var cue=""
var library=AnimationLibrary.new()

func setup(host):
	game=host
	for a in [voice,narrator,music]:
		add_child(a)
		a.bus="ForestEnding"
	voice.unit_size=8.
	voice.max_distance=42.
	narrator.volume_db=-5.
	add_child(timeline)
	timeline.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	timeline.callback_mode_method=AnimationMixer.ANIMATION_CALLBACK_MODE_METHOD_IMMEDIATE
	timeline.add_animation_library("",library)
	_track("hope",13.,{8.35:"finally",10.05:"hope"})
	_track("arrival",7.,{.62:"sure",3.72:"laugh"})
	_track("turn",6.,{.65:"know",2.73:"near"})
	_track("search",8.5,{1.27:"one",4.87:"two"})
	_track("inspect",7.,{1.62:"three",3.66:"four"})

func _track(id,duration,events):
	var anim=Animation.new()
	anim.length=duration
	var idx=anim.add_track(Animation.TYPE_METHOD)
	anim.track_set_path(idx,NodePath("."))
	for time in events:
		anim.track_insert_key(idx,time,{"method":&"say","args":[events[time]]})
	library.add_animation(id,anim)

func play(id):
	timeline.play(id)
	timeline.advance(0.)

func say(id):
	current=id
	var clip=LINES[id]
	actor_line=id not in ["finally","hope","distract","morya","last"]
	var channel=voice if actor_line else narrator
	if actor_line:
		voice.global_position=game.actor.global_position+Vector3.UP*1.52
		voice.volume_db=-10. if id in ["where","breath","whisper"] else -1. if id=="ruk" else -5.
	else:narrator.volume_db=-10. if id=="distract" else -2. if id=="morya" else -5.
	channel.stream=clip[1]
	channel.play()
	timer=3.26 if id=="laugh" else channel.stream.get_length()+.29
	game.text.text=clip[0]

func cut():
	timeline.stop()
	narrator.stop()
	voice.stop()
	timer=0.
	current=""
	game.text.text=""

func bed(id,db=-30.):
	music.stop()
	cue=id
	if id=="" :return
	music.volume_db=db
	music.stream=MUSIC[id]
	music.play()

func tick(dt):
	timeline.advance(dt)
	if cue!="" and not music.playing:music.play()
	if timer>0.:
		timer-=dt
		if actor_line:voice.global_position=game.actor.global_position+Vector3.UP*1.55
		if current=="laugh":voice.volume_db=lerpf(-19.,-3.,smoothstep(0.,2.2,3.26-timer))
		if timer<=0.:
			if game.text.text==LINES[current][0]:game.text.text=""
			current=""
