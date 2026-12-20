extends Node

const WIND_RIDING_DB := -29.0
const WIND_STOPPED_DB := -24.0

const GROUPS = {
	"owl":["owl0","hoot"], "leaves":["leaves0","leaves1"],
	"twig":["twig0","twig1"], "bush":["bush0","bush1"],
	"bird":["bird0","bird1"], "dog":["dog0","dog1"], "howl":["howl0"]
}
var clips := {}
var rng := RandomNumberGenerator.new()
var wind := AudioStreamPlayer.new()
var effect := AudioStreamPlayer3D.new()
var step := AudioStreamPlayer3D.new()
var handling := AudioStreamPlayer3D.new()
var quiet := false
var first_at := 0.0
var next_at := 25.0
var last := ""
var last_step := -1
var stride := 0.0
var previous := Vector3.ZERO
var fade: Tween
var walking := false
var near_jeep := false
var calls := 0
var steps := 0
var bike_sequence := false
@onready var jungle = get_parent()
@onready var game = jungle.get_parent()
@onready var rabbit = jungle.get_node("RabbitRun")

func _ready():
	rng.randomize()
	first_at = rng.randf_range(10, 17.6)
	var names = ["step0","step1","step2","step3","can0","can1","night0","wind0"]
	for group in GROUPS.values():
		names.append_array(group)
	for key in names:
		clips[key] = load("res://assets/audio/forest/"+key+".ogg")
	add_child(wind)
	for voice in [effect,step,handling]:
		add_child(voice)
		voice.unit_size = 3.0
		voice.max_distance = 42.0
		voice.max_db = -7.0
	jungle.canister.collected.connect(_pickup)
	rabbit.setup(self)

func start():
	rabbit.reset()
	if fade: fade.kill()
	quiet = false
	walking = false
	near_jeep = false
	last = ""
	first_at = rng.randf_range(10,17.6)
	next_at = 25.0
	effect.stop()
	for voice in [jungle.ambience,wind]:
		voice.stream = clips["wind0" if voice == wind else "night0"].duplicate()
		voice.stream.loop = true
		voice.volume_db = WIND_RIDING_DB if voice == wind else -19
		voice.play()

func handle_canister():
	handling.global_position = jungle.canister.global_position
	handling.stream = clips["can"+str(rng.randi_range(0,1))]
	handling.volume_db = -13
	handling.play()

func _pickup():
	if quiet:
		if rabbit.triggered and not rabbit.running:
			game.objective.text = "Return to the motorcycle."
		handle_canister()
		return
	quiet = true
	rabbit.arm()
	effect.stop()
	game.forest_bark.stop()
	fade = create_tween().set_parallel()
	for voice in [jungle.ambience,wind]:
		fade.tween_property(voice,"volume_db",-75.0,0.26)
	fade.chain().tween_callback(jungle.ambience.stop)
	fade.parallel().tween_callback(wind.stop)

func _cue(options: Array, close: bool):
	var choices = options.duplicate()
	choices.erase(last)
	last = choices[rng.randi_range(0,choices.size()-1)]
	var bank = GROUPS[last]
	effect.stream = clips[bank[rng.randi_range(0,bank.size()-1)]]
	var distance = rng.randf_range(3,6) if close else rng.randf_range(10,19)
	var angle = rng.randf_range(-0.75,0.75) + (PI if rng.randf()<0.5 else 0.0)
	effect.global_position = game.player.global_position + Vector3(distance,0.65 if close else 3.0,0).rotated(Vector3.UP,angle)
	effect.pitch_scale = rng.randf_range(0.92,1.06)
	effect.volume_db = rng.randf_range(-15,-11) if close else rng.randf_range(-8,-4)
	effect.play()
	calls += 1

func _physics_process(delta):
	if jungle.stage == jungle.Stage.WAITING: return
	var p: Vector3 = game.player.global_position
	var moved := p.distance_to(previous)
	previous = p
	if not bike_sequence and game.bike.mode == 0 and game.player.is_on_floor() and moved < 0.4:
		stride += moved
		if stride >= 0.82:
			stride = 0
			last_step = (last_step+rng.randi_range(1,3))%4
			step.global_position = p
			step.stream = clips["step"+str(last_step)]
			step.volume_db = rng.randf_range(-17,-13)
			step.pitch_scale = rng.randf_range(0.92,1.08)
			step.play()
			steps += 1
	if quiet: return
	var stopped: bool = game.bike.is_stopped() or game.bike.mode == 0
	wind.volume_db = move_toward(wind.volume_db,WIND_STOPPED_DB if stopped else WIND_RIDING_DB,delta*4)
	jungle.ambience.volume_db = move_toward(jungle.ambience.volume_db,-14 if stopped else -19,delta*4)
	var elapsed: float = game.driving_seconds
	if not walking and jungle.stage == jungle.Stage.RIDING:
		if elapsed >= first_at and elapsed < 18 and last.is_empty():
			_cue(["owl","leaves"],false)
		if elapsed >= 19.7 and elapsed < 25:
			effect.stop()
			return
		if elapsed < 25: return
		walking = true
		next_at = 0
	elif not walking:
		walking = true
		next_at = rng.randf_range(8,15)
	var close := p.distance_to(jungle.jeep.global_position)<10
	if close and not near_jeep: next_at = minf(next_at,rng.randf_range(1.0,3.0))
	near_jeep = close
	next_at -= delta
	if next_at<=0 and not effect.playing and not game.forest_bark.playing:
		_cue(["bush","leaves","twig"] if close else GROUPS.keys(),close)
		next_at = rng.randf_range(8,25)
