extends Node
const Temple=preload("res://scripts/chapters/temple_approach.gd")
const Lines={
	"question":["Waha kya hai?",preload("res://assets/forest5/waha.res")],
	"bell":["Ghanti ki awaaz? Mandir hai kya?... Shit, mujhe jaldi se yahan se nikalna hoga.",preload("res://assets/forest5/bell.res")],
	"direction":["Ghanti ki awaaz iss taraf se aa rahi hai.",preload("res://assets/forest5/direction.res")],
	"wrong":["Shayad yeh raasta nahi tha... par mujhe lag raha hai aage se koi raasta mil jayega.",preload("res://assets/forest5/wrong.res")],
	"edge":["Nahi yaar... anjaan jagah hai. Raaste se hi jaana better hai.",preload("res://assets/forest5/edge.res")],
	"entry":["Bas kisi tarah yahan se nikal jaun.",preload("res://assets/forest5/entry.res")],
	"deer":["Shit... yeh kya hai?",preload("res://assets/forest5/deer.res")],
	"rite":["Yahan kaun yeh sab kar raha tha?",preload("res://assets/forest5/rite.res")],
	"laugh":["Kaun hai be?... Phir se wohi hai kya?",preload("res://assets/forest5/laugh.res")],
	"repeat":["Yeh jagah... main yahan pehle bhi aaya tha.",preload("res://assets/forest5/repeat.res")],
	"seen":["Ek minute... main yahan pehle bhi aaya tha na?",preload("res://assets/forest5/seen.res")],
	"loop0":["Arey? Ye jagah toh dekhi hui lag rahi hai...",preload("res://assets/forest5/loop0.res")],
	"loop1":["Ek minute... main wapas yahin kaise aa gaya?",preload("res://assets/forest5/loop1.res")],
	"loop2":["Kuch toh gadbad hai. Is raaste se bahar nahi nikal paunga. Dusra raasta dhundhna padega.",preload("res://assets/forest5/loop2.res")],
	"loop3":["Yaar, mujhe ghar jaana hai... ye kya ho raha hai mere saath?",preload("res://assets/forest5/loop3.res")]
}
const Sounds=[preload("res://assets/audio/forest/twig1.ogg"),preload("res://assets/audio/forest/bush0.ogg"),preload("res://assets/audio/forest/hoot.ogg"),preload("res://assets/audio/forest/howl0.ogg"),preload("res://assets/audio/forest/leaves1.ogg"),preload("res://assets/audio/forest/bird1.ogg")]
var world
var safe
var stage=0
var bell=AudioStreamPlayer3D.new()
var noise=AudioStreamPlayer3D.new()
var talk=AudioStreamPlayer.new()
var rng=RandomNumberGenerator.new()
var seen={}
var quiet=0.
var ringing=0.
var next_noise=0.
var last=-1
var edge_delay=0.
var edge_time=0.
var age=0.
var bell_delay=0.

func bind(pass_node):
	world=pass_node
	safe=world.safe
	for node in [bell,noise,talk]:add_child(node)
	bell.stream=preload("res://assets/chase_exit/bell.res")
	bell.unit_size=25.
	bell.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	noise.unit_size=6.
	noise.max_distance=36.
	talk.volume_db=-4.

func start():
	stop()
	seen.clear()
	age=0.
	quiet=2.
	edge_delay=0.
	edge_time=0.
	ringing=10.
	next_noise=rng.randf_range(12.,22.)
	bell_delay=-1.
	last=-1
	bell.global_position=world.to_global(Vector3(Temple.TEMPLE.x,Temple.LANDING_HEIGHT+1.2,Temple.TEMPLE.y))

func stop():
	for a in [bell,noise,talk]:a.stop()

func say(id):
	if seen.has(id) or quiet>0. or talk.playing or not safe.subtitle.text.is_empty():return false
	seen[id]=true
	goto_line(id)
	return true

func goto_line(id):
	talk.stream=Lines[id][1]
	talk.play()
	world.chase.encounter._talk(Lines[id][0],talk.stream.get_length()+.48)
	quiet=talk.stream.get_length()+3.2

func tick(dt):
	age+=dt
	quiet-=dt
	ringing-=dt
	next_noise-=dt
	edge_delay-=dt
	var p=world.to_local(safe.player.global_position)
	var at=Vector2(p.x,p.z)
	if ringing<=0. and not noise.playing and not talk.playing:
		bell.max_distance=Temple.RANGES[stage]
		bell.volume_db=Temple.LEVELS[stage]
		bell.play()
		ringing=rng.randf_range(8.,12.)
		if safe.player.camera.global_position.distance_to(bell.global_position)<bell.max_distance*.94:bell_delay=.65
	if next_noise<=0. and quiet<=0. and not bell.playing and ringing>4.:
		var idx=rng.randi_range(0,Sounds.size()-1)
		if stage>=2 and (not seen.has("laugh") or rng.randf()<.22):idx=Sounds.size()
		if idx==last:idx=(idx+1)%Sounds.size()
		last=idx
		noise.stream=world.chase.encounter.CLIPS.laugh if idx==Sounds.size() else Sounds[idx]
		noise.global_position=safe.player.global_position+Vector3.UP*1.2+Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*rng.randf_range(8.,16.)
		noise.pitch_scale=rng.randf_range(.85,1.03)
		noise.volume_db=rng.randf_range(-15.,-9.)
		noise.play()
		next_noise=rng.randf_range(20.,38.)-2.*stage
	var player=safe.player
	for i in player.get_slide_collision_count():
		var obj=player.get_slide_collision(i).get_collider()
		if is_instance_valid(obj) and obj.is_in_group("pass_edge") and Input.get_vector("move_left","move_right","move_forward","move_back").length()>.2:
			edge_time+=dt
			break
	if edge_time>.3 and edge_delay<=0.:
		edge_time=0.
		if say("edge"):edge_delay=120.
	if quiet>0. or not safe.subtitle.text.is_empty():return
	if safe.pending_lines:
		var text=safe.pending_lines.pop_front()
		for id in Lines:
			if Lines[id][0]==text:
				goto_line(id)
				return
		safe.jungle._subtitle(text)
		return
	if bell_delay>=0.:
		bell_delay-=dt
		if bell_delay<0. and say("direction"):return
	if last==Sounds.size() and not noise.playing and say("laugh"):return
	if p.z< -1442. and stage==0 and say("entry"):return
	if stage==1 and p.z< -1487. and say("repeat"):return
	if stage==2 and p.z< -1487. and say("seen"):return
	if stage>0 and p.z< -1501. and say("wrong"):return
	for spot in world.loop.ghat.rites.spots:
		if at.distance_to(spot)<4.2 and say(world.loop.ghat.rites.spots[spot]):return
