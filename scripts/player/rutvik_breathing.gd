extends AudioStreamPlayer
## One breath at a time. Silence is scheduled from the end of each recording.
const SOFT = [
	preload("res://assets/audio/breathing/soft1.res"),
	preload("res://assets/audio/breathing/soft2.res"),
	preload("res://assets/audio/breathing/soft3.res"),
	preload("res://assets/audio/breathing/soft4.res"),
]
const STRAIN = [
	preload("res://assets/audio/breathing/strain1.res"),
	preload("res://assets/audio/breathing/strain2.res"),
]
const PANT = [
	preload("res://assets/audio/breathing/pant1.res"),
	preload("res://assets/audio/breathing/pant2.res"),
	preload("res://assets/audio/breathing/pant3.res"),
]
const GASP = preload("res://assets/audio/jumpscares/rabbit/gasp.res")

var rng := RandomNumberGenerator.new()
var game
var encounter
var chase
var intro
var rabbit
var strain := 0.
var rest := 0.
var cooldown := 0.
var panic := 0
var pending := false
var previous_scare := -100.
var last_call := false
var last_shadow := false
var last_intro := false
var bursts := 0
var level := -30.
var safe := false
var hush := false
var attenuation := 0.

func _ready():
	bus = &"Sound Effects"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	rng.randomize()
	if get_parent().has_node("StageCAccident"):
		game = get_parent()
	else:
		encounter = get_parent()
		var jungle = encounter.get_parent()
		game = jungle.get_parent()
		chase = jungle.get_node("MountainChase")
		intro = jungle.get_node("ChaseIntro")
		rabbit = jungle.get_node("RabbitRun")
		chase.attack_resolved.connect(_resolved)
	reset_breath()

func reset_breath():
	pending = false
	panic = 0
	bursts = 0
	cooldown = 0.
	strain = 0.
	rest = rng.randf_range(3., 6.)
	previous_scare = -100.
	last_call = false
	last_shadow = false
	last_intro = false
	if playing: level = -70.

func startle():
	if pending: return
	if cooldown > 0.:
		# Another scare during the refractory interval can quicken the next
		# exhalation, but never double the gasp or restart a full burst.
		rest = minf(rest,.23)
		panic = maxi(panic,1)
		return
	pending = true
	cooldown = rng.randf_range(6., 9.)
	panic = rng.randi_range(2, 3)
	rest = 0.

func _resolved(pattern: String, success: bool):
	if not success or pattern in chase.GESTURES: return
	if pattern in chase.COMBOS or pattern in chase.DIRECT or pattern in ["B01","T01","S03"] or chase.crouch > .61:
		startle()

func _context() -> float:
	# The accident and rabbit have their own frame-synced gasp and breathing.
	# Yield the channel for those shots, including their lead-in.
	if not encounter:
		safe = not game.accident.started
		hush = game.accident.cinematic_active or game._tapri_loading or game.call_state == game.CallState.CONVERSATION
		return 0.
	var road = game.tapri.night_road
	var shadow: bool = road.sequence_active and road.elapsed >= road.RIDE_IN_TIME
	if shadow and not last_shadow: startle()
	last_shadow = shadow
	var bark: bool = game.forest_bark.playing
	if bark and not last_call: startle()
	last_call = bark
	safe = game.tapri.active and not game.tapri.finished and not game.tapri.shop_closed and game.player.global_position.distance_squared_to(game.tapri.seller.global_position) < 49.
	hush = rabbit.running or game.tapri.seller_menu or (not game.tapri.active and not encounter.jungle.cp1_active and not chase.active)
	if chase.active and not chase.finished:
		var scare: float = chase.hunter.scare_at
		if scare > previous_scare and chase.clock >= scare:
			previous_scare = scare
			startle()
		attenuation = 7.*smoothstep(0.,.32,chase.storm.duck_mix) + chase.reaction.focus*14.
		var pursuit: float = .58 + .18*clampf(chase.speed/intro.escape_speed,0.,1.)
		if chase.t >= 111. and chase.t < 145.: pursuit = .39
		if chase.t >= 270.: pursuit = .33
		if (chase.warned and chase.kind != "END") or chase.q_stage or chase.fall >= 0.: pursuit = .96
		return pursuit
	var evade: bool = intro.phase == intro.Phase.REVEAL and intro.elapsed >= intro.evade_at
	if evade and not last_intro: startle()
	last_intro = evade
	if intro.get_node("Speech").playing: attenuation = 9.
	if intro.phase == intro.Phase.REVEAL: return .67 if intro.elapsed >= intro.scream_at else .28
	var e = encounter
	if e.get_node("Voice").playing or e.get_node("RunChant").playing: attenuation = 6.
	if e.state == e.Phase.SHOULDER_JUMPSCARE:
		hush = (e.elapsed >= 6.88 and e.elapsed < 9.7) or (e.elapsed >= e.CHANT_START-.08 and e.elapsed < 11.31)
		return .44 + .33*smoothstep(4.,6.8,e.elapsed)
	if e.state == e.Phase.SHADOW_CINEMATIC or e.state == e.Phase.TWIG_CINEMATIC: return .42
	if e.state == e.Phase.SIDE_PASSAGE_ESCAPE: return .86
	if e.state == e.Phase.LEG_GRAB_CINEMATIC:
		hush = e.elapsed >= 2.95 and e.elapsed < 7.47
		return .78
	if e.state == e.Phase.BHAKSHI_CHALLENGE: return .46
	if e.state >= e.Phase.COUNTDOWN_ESCAPE and e.state <= e.Phase.IGNITION_ATTEMPTS:
		if e.awaiting_bees or e.attempts == 5: attenuation = 9.
		return .68 + .29*e.urgency
	if e.state == e.Phase.MOUNTING: return .71
	return 0.

func _process(delta: float):
	if not game.bike.run_state: return
	attenuation = 0.
	hush = false
	var pressure := _context()
	var state = game.bike.run_state
	var fear := clampf(state.meter_value(&"fear")*.01,0.,1.)
	var fatigue := 1.-clampf(state.meter_value(&"stamina")*.01,0.,1.)
	var exertion := 0.
	if game.bike.mode != game.bike.Mode.RIDING:
		var v: Vector3 = game.player.velocity
		exertion = smoothstep(.4,game.player.sprint_speed,Vector2(v.x,v.z).length())
	var target := maxf(pressure, maxf(.52*fear, .51*exertion+.32*fatigue))
	if safe: target *= .58
	if pending or panic > 0: target = 1.
	# Slow release creates post-chase recovery without a repeating audio bed.
	strain = move_toward(strain,target,delta*(.84 if target > strain else .055))
	cooldown = maxf(0.,cooldown-delta)
	if hush:
		pending = false
		panic = 0
		rest = maxf(rest,.45)
	if playing:
		if hush or pending or level <= -65.:
			volume_db = move_toward(volume_db,-70.,delta*930.)
			if volume_db <= -69.: stop()
		else:
			volume_db = move_toward(volume_db,level-attenuation,delta*56.)
		if playing: return
	if hush: return
	rest -= delta
	if strain > .56 and rest > 2.6: rest = .55
	elif strain >= .25 and rest > 3.25: rest = rng.randf_range(.65,1.75)
	if pending:
		pending = false
		_play_take(GASP,-13.,rng.randf_range(.94,1.045))
		rest = rng.randf_range(.14,.32)
	elif rest <= 0.:
		_next_breath()

func _next_breath():
	var bank = SOFT
	var pause := rng.randf_range(3.1,6.3)
	var rate := rng.randf_range(.89,1.01)
	if panic > 0:
		panic -= 1
		bank = PANT
		pause = rng.randf_range(.13,.32) if panic else rng.randf_range(.86,1.46)
		rate = rng.randf_range(1.06,1.18)
	elif strain >= .55:
		bank = PANT if rng.randf() < (.44 if stream in PANT else .85) else STRAIN
		rate = rng.randf_range(.97,1.06)+.11*strain
		pause = rng.randf_range(.26,.78)*(1.35-.64*strain)
		bursts += 1
		if bursts >= 3 and (rng.randf() < .53 or bursts >= 5):
			bursts = 0
			pause += rng.randf_range(.83,1.76)
	elif strain >= .25:
		bank = STRAIN if rng.randf() < .58 else SOFT
		pause = rng.randf_range(.86,3.25)
		rate += .055
	else:
		bursts = 0
		if safe: pause += rng.randf_range(4.,8.)
	var take := rng.randi_range(0,bank.size()-1)
	if bank[take] == stream: take = (take+1)%bank.size()
	var loudness := lerpf(-30.,-14.,strain) + rng.randf_range(-1.5,1.)
	_play_take(bank[take],loudness-3. if safe else loudness,rate)
	rest = pause

func _play_take(take: AudioStream, db: float, rate: float):
	stream = take
	pitch_scale = rate
	level = db
	volume_db = level-attenuation
	play()
