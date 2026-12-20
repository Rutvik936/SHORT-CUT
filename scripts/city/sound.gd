extends Node
## Local sound stage. Simulation and damage stay with the two traffic controllers.
@export_range(-60.,0.) var traffic_db := -29.
@export_range(-60.,0.) var horn_db := -15.
@export_range(-60.,0.) var voice_db := -8.
@export_range(-60.,6.) var bullet_gain_db := 0.
const STEPS := [preload("res://assets/audio/forest/step0.ogg"),preload("res://assets/audio/forest/step1.ogg"),preload("res://assets/audio/forest/step2.ogg")]
const LINES := {"block":"Are bhai, aage chalo na!","stop":"Are bhai, kya kar raha hai?","close":"Dekh ke chala!","jam":"Are yaar, kitna traffic hai!","bump":"Andha hai kya?"}
var scene
var bike
var street
var engines: Array[AudioStreamPlayer3D]=[]
var speakers: Dictionary={}
var clips: Dictionary={}
var cooldown: Dictionary={}
var waiting: Dictionary={}
var bed:=AudioStreamPlayer.new()
var voice: AudioStreamPlayer3D
var walla: AudioStreamPlayer3D
var step: AudioStreamPlayer3D
var horn: AudioStreamPlayer3D
var talker: Node3D
var rng:=RandomNumberGenerator.new()
var level:=0.
var elapsed:=0.
var scan:=0.
var next_line:=0.
var next_horn:=4.
var next_chat:=1.
var next_step:=0.
var brake_time:=0.
var previous_speed:=0.
var busy:=false
var from_voice:=""
var previous_take:={}
var steps_left:=0
var walker:Node3D

func setup(world) -> void:
	scene=world
	bike=scene.bike
	street=scene.environment.get_node("UrbanStreet")
	scene.traffic.directed_audio=true
	scene.stage_d.directed_audio=true
	scene.traffic.vehicle_bumped.connect(_bump)
	process_physics_priority=5
	for key in ["block","stop","close","jam","bump","talk","shop","murmur"]:
		for i in 2:
			var id:=str(key)+str(i)
			clips[id]=_wav(id)
	bed.stream=_wav("avenue")
	bed.bus="Ambient"
	add_child(bed)
	voice=_player(18.,4.,"Dialogue")
	horn=_player(38.,5.,"Sound Effects")
	walla=_player(20.,3.,"Ambient")
	step=_player(9.,2.,"Ambient")
	for i in 5:
		var engine:=_player(31.,3.5,"Ambient")
		engine.stream=scene.traffic._ambience_player.stream
		engine.volume_db=-70.
		engines.append(engine)

static func _wav(key:String) -> AudioStreamWAV:
	var path:="res://assets/audio/city/"+key+".wav"
	var clip:AudioStreamWAV=load(path) if ResourceLoader.exists(path) else AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(path))
	if key in ["avenue","air"]: clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
	return clip

func _player(reach:float,unit:float,bus:String) -> AudioStreamPlayer3D:
	var p:=AudioStreamPlayer3D.new()
	p.max_distance=reach
	p.unit_size=unit
	p.max_db=0.
	p.bus=bus
	add_child(p)
	return p

func _physics_process(delta:float) -> void:
	if not scene: return
	var here:Vector3=scene.player.global_position
	var city:=smoothstep(7.,13.,here.z) if here.x> -247. else smoothstep(8.9,16.,here.z)
	if scene._tapri_loading: city=0.
	busy=scene.accident.cinematic_active or scene._tapri_loading or not scene.subtitle_label.text.is_empty() or scene.call_state in [scene.CallState.CONVERSATION,scene.CallState.RINGING,scene.CallState.DECISION]
	level=move_toward(level,city*(.43 if busy else 1.),delta*2.4)
	if city>0. and bike._engine_audio and bike._engine_audio.playing and bike.mode==bike.Mode.RIDING:
		var speed:=clampf(bike._speed/bike.max_speed,0.,1.)
		var load_amount:=Input.get_action_strength("move_forward") if not bike.cinematic_drive else 0.
		bike._engine_audio.volume_db=bullet_gain_db-24.+5.*speed+2.*load_amount
		bike._engine_audio.pitch_scale=.85+.53*speed+.09*load_amount
	if level<=.001:
		if bed.playing:
			bed.stop()
			for p in engines+[horn,walla,step,voice]: p.stop()
			speakers.clear()
			waiting.clear()
		return
	elapsed+=delta
	var db:=linear_to_db(level)
	bed.volume_db=traffic_db+db
	if not bed.playing: bed.play()
	horn.volume_db=horn_db+db
	walla.volume_db=traffic_db+db+5.
	step.volume_db=traffic_db+db+7.
	if is_instance_valid(talker) and voice.playing:
		voice.global_position=talker.global_position+Vector3.UP*1.31
		voice.volume_db=voice_db+linear_to_db(maxf(.001,city))
		if busy and scene.subtitle_label.text!=from_voice: voice.stop()
	var speed:float=absf(bike._speed)
	if previous_speed>2.6 and Input.is_action_pressed("move_back"): brake_time=elapsed+.85
	previous_speed=speed
	scan-=delta
	if scan<=0.:
		scan=.14
		_scan(here)
	for actor in speakers:
		if not is_instance_valid(actor): continue
		var info:Dictionary=speakers[actor]
		var p:AudioStreamPlayer3D=info.player
		p.global_position=actor.global_position+Vector3.UP*.64
		var rev:=clampf(float(info.vehicle.get("speed",0.))/6.5,0.,1.)
		p.pitch_scale=lerpf(p.pitch_scale,info.pitch+rev*.48,delta*6.)
		p.volume_db=move_toward(p.volume_db,traffic_db+db+6.+rev*7.,delta*105.)

func _scan(here:Vector3) -> void:
	var near:=[]
	var now_waiting:={}
	for id in cooldown.keys():
		if cooldown[id]<elapsed: cooldown.erase(id)
	for list in [scene.traffic.vehicles,scene.stage_d.jam_vehicles]:
		for v in list:
			var car:Node3D=v.node
			if not is_instance_valid(car) or not car.is_visible_in_tree(): continue
			var offset:=here-car.global_position
			var dist:=offset.length_squared()
			if dist>900.: continue
			near.append([dist,v])
			if dist>100. or busy: continue
			if v.get("blocked_by_bike",false):
				now_waiting[car]=waiting.get(car,elapsed)
				if elapsed<brake_time and previous_speed<1.: _say(car,"stop")
				elif elapsed-now_waiting[car]>1.65: _say(car,"block")
			elif v.has("speed") and previous_speed>3.8 and absf(offset.x)<.85 and absf(offset.z)-v.width*.5<.86:
				_say(car,"close")
	waiting=now_waiting
	near.sort_custom(func(a,b):return a[0]<b[0])
	var keep:={}
	for pair in near.slice(0,engines.size()): keep[pair[1].node]=pair[1]
	for car in speakers.keys():
		if not keep.has(car):
			var p:AudioStreamPlayer3D=speakers[car].player
			p.stop()
			p.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
			speakers.erase(car)
	for car in keep:
		if speakers.has(car): continue
		for p in engines:
			if p.playing: continue
			var v:Dictionary=keep[car]
			var pitch:=rng.randf_range(.83,1.02)*(.78 if v.length>6. else (1.22 if v.length<2.5 else 1.))
			speakers[car]={"player":p,"vehicle":v,"pitch":pitch}
			p.global_position=car.global_position+Vector3.UP*.64
			p.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
			p.volume_db=-56.
			p.pitch_scale=pitch
			p.play(rng.randf()*.7)
			break
	if busy: return
	if near.size()>=3 and near[0][0]<49. and near[2][0]<144. and near[0][1].has("crawl_offset") and rng.randf()<.02:
		_say(near[0][1].node,"jam")
	if not near.is_empty() and elapsed>next_horn and not voice.playing:
		_beep(near[rng.randi_range(0,mini(near.size()-1,4))][1].node)
	_sidewalk(here)

func _sidewalk(here:Vector3) -> void:
	if here.x< -202.: return
	if previous_speed>3.6 and elapsed>next_line:
		for person in street.get_node("FootpathPedestrians").get_children():
			if person.global_position.distance_squared_to(here)<1.55:
				_say(person,"close")
				break
	if elapsed>=next_chat:
		next_chat=elapsed+rng.randf_range(5.,10.)
		var people:Array=street.get_node("FootpathPedestrians").get_children().filter(func(n):return n.global_position.distance_squared_to(here)<205.)
		if not people.is_empty() and not voice.playing:
			var person:Node3D=people[rng.randi_range(0,people.size()-1)]
			walla.global_position=person.global_position+Vector3.UP*1.42
			var sound:="murmur"
			if rng.randf()<.36:
				sound="talk"
				for shop in street.get_tree().get_nodes_in_group("street_shops"):
					if shop.global_position.distance_to(here)<12.:
						walla.global_position=shop.global_position
						sound="shop"
						break
			walla.stream=clips[sound+str(rng.randi_range(0,1))]
			walla.pitch_scale=rng.randf_range(.9,1.04)
			walla.play()
	if elapsed<next_step: return
	if steps_left==0:
		next_step=elapsed+1.
		for moving in street._walkers:
			if moving.node.global_position.distance_to(here)<5.5:
				walker=moving.node
				steps_left=4
				break
	if steps_left>0:
		step.global_position=walker.global_position
		step.stream=STEPS[rng.randi_range(0,2)]
		step.pitch_scale=rng.randf_range(1.12,1.26)
		step.play()
		steps_left-=1
		next_step=elapsed+(.54 if steps_left else rng.randf_range(3.,6.))

func _beep(actor:Node3D) -> void:
	if scene.traffic._horn_clips.is_empty(): return
	horn.global_position=actor.global_position+Vector3.UP*.7
	horn.stream=scene.traffic._horn_clips[rng.randi_range(0,scene.traffic._horn_clips.size()-1)]
	horn.pitch_scale=rng.randf_range(.86,1.07)
	horn.play()
	next_horn=elapsed+rng.randf_range(8.,16.)

func _bump(car:Node3D) -> void:
	if busy or level<.2: return
	if elapsed>next_horn: _beep(car)
	_say(car,"bump")

func _say(actor:Node3D,event:String) -> void:
	var id:=actor.get_instance_id()
	if busy or elapsed<next_line or cooldown.has(id) or voice.playing or level<.4: return
	var take:int=1-previous_take.get(event,rng.randi_range(0,1))
	previous_take[event]=take
	cooldown[id]=elapsed+rng.randf_range(8.,15.)
	next_line=elapsed+rng.randf_range(5.,8.)
	talker=actor
	voice.global_position=actor.global_position+Vector3.UP*1.31
	voice.volume_db=voice_db
	voice.stream=clips[event+str(take)]
	voice.pitch_scale=rng.randf_range(.965,1.035)
	voice.play()
	from_voice=LINES[event]
	scene._on_traffic_reaction(from_voice)
