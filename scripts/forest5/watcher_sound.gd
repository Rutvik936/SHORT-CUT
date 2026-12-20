extends Node3D
## Sound sources follow the watcher. The cracks use short, pitched wood transients.
const TWIG=preload("res://assets/audio/forest/twig0.ogg")
const SNAP=preload("res://assets/audio/forest/twig1.ogg")
const LAUGH=preload("res://assets/audio/return/laugh.res")
const HUSH=preload("res://assets/audio/return/teleport.res")
const STEPS=[preload("res://assets/audio/forest/step0.ogg"),preload("res://assets/audio/forest/step1.ogg"),preload("res://assets/audio/forest/step2.ogg"),preload("res://assets/audio/forest/step3.ogg")]
const AIR=[preload("res://assets/audio/breathing/strain1.res"),preload("res://assets/audio/breathing/strain2.res"),preload("res://assets/audio/jumpscares/rabbit/breath.res")]
var neck=AudioStreamPlayer3D.new()
var foot=AudioStreamPlayer3D.new()
var mouth=AudioStreamPlayer3D.new()
var air=AudioStreamPlayer3D.new()
var last_step=-1

func _ready():
	for player in [neck,foot,mouth,air]:
		add_child(player)
		player.bus=&"Sound Effects"
		player.unit_size=7.
		player.max_distance=32.
		player.max_db=-6.
	neck.position.y=1.45
	mouth.position.y=1.56
	air.position.y=1.4

func _play(player,clip,pitch,db):
	player.stream=clip
	player.pitch_scale=pitch
	player.volume_db=db
	player.play()

func rise(t):
	if t<0.:return
	if not mouth.playing and t<.1:_play(mouth,HUSH,.24,-42.)
	mouth.volume_db=lerpf(-42.,-11.,smoothstep(0.,1.72,t))-36.*smoothstep(2.23,3.,t)
	if t>=3.:mouth.stop()

func twist(prev,t):
	for i in 3:
		var at=[2.16,3.64,5.22][i]
		if prev<at and t>=at:_play(neck,[SNAP,TWIG,SNAP][i],[.68,.84,.98][i],-14.+i)
	if prev<3.39 and t>=3.39:_play(mouth,LAUGH,.55,-24.)
	if t>=3.39:
		mouth.pitch_scale=.55+.32*smoothstep(3.39,6.28,t)
		mouth.volume_db=-24.+17.*smoothstep(3.39,5.47,t)-38.*smoothstep(6.36,7.86,t)
	if t>=7.86:mouth.stop()

func step(index):
	if index==last_step:return
	last_step=index
	_play(foot,STEPS[index%4],.8+.04*(index%3),-11.)

func breathe(index):
	if not air.playing:_play(air,AIR[index%3],.78,-12.)

func stop():
	for p in [neck,foot,mouth,air]:p.stop()
	last_step=-1
