extends Node3D
var intro
var game
var rain=MultiMeshInstance3D.new()
var wet=ShaderMaterial.new()
var storm_light=DirectionalLight3D.new()
var drift=Vector2.ZERO
var pool=[]
var layers={}
var blasts={}
var next_voice=0
var flash=0.
var thunder=-1.
var strike=Vector3.ZERO
var duck_mix=0.
var intensity=0.
var clocks=0.
var last_wet=-1.
var clips={
	"wood":preload("res://assets/audio/chase/wood.res"),
	"tree":preload("res://assets/audio/chase/fall.res"),
	"rock":preload("res://assets/audio/chase/grit.res"),
	"impact":preload("res://assets/audio/chase/slab.res"),
	"thunder":preload("res://assets/audio/chase/thunder.res"),
	"jump":preload("res://assets/audio/return/kick_rush.res"),
	"step":preload("res://assets/audio/forest/bush0.ogg"),
	"snap":preload("res://assets/audio/forest/twig1.ogg"),
	"scream":preload("res://assets/audio/return/bhakshi_lunge.res"),
	"ghost":preload("res://assets/audio/return/bhakshi_departure.res"),
	"blink":preload("res://assets/audio/return/teleport.res"),
	"skid":preload("res://assets/audio/accident_tyre_screech.wav"),
	"hit":preload("res://assets/audio/traffic_bump.wav"),
	"sting":preload("res://assets/audio/jumpscares/rabbit/sting.res"),
	"grip":preload("res://assets/audio/return/cloth.res")
}
var speech={
	"morya":["GANPATI BAPPA MORYA!",preload("res://assets/audio/chase/morya.res")],
	"relief":["Saala... peecha hi nahi chhod rahi!",preload("res://assets/audio/chase/relief.res")],
	"gone":["Gayi kya?...",preload("res://assets/audio/chase/gone.res")],
	"jai":["JAI HANUMAN!",preload("res://assets/audio/chase/jai.res")]
}
var voice=AudioStreamPlayer.new()

func build(c):
	intro=c.intro
	game=c.game
	voice.bus="Dialogue"
	add_child(voice)
	for i in 9:
		var audio=AudioStreamPlayer3D.new()
		audio.bus="Sound Effects"
		audio.unit_size=7.
		audio.max_distance=62.
		audio.max_db=-6.
		add_child(audio)
		pool.append(audio)
	var music={"percussion":preload("res://assets/audio/chase/drums.res"),"storm":preload("res://assets/audio/chase/shower.res"),"peak":preload("res://assets/audio/chase/fury.res"),"heart":preload("res://assets/audio/return/pulse.res")}
	for key in music:
		var channel=AudioStreamPlayer.new()
		channel.bus="Ambient" if key=="storm" else ("Sound Effects" if key=="heart" else "Music")
		channel.stream=music[key]
		channel.volume_db=-63.
		add_child(channel)
		layers[key]=channel
	storm_light.light_color=Color(.63,.76,.89)
	storm_light.rotation_degrees=Vector3(-48.,153.,0.)
	storm_light.shadow_enabled=false
	storm_light.hide()
	add_child(storm_light)
	var drops=MultiMesh.new()
	drops.transform_format=MultiMesh.TRANSFORM_3D
	drops.mesh=QuadMesh.new()
	drops.use_custom_data=true
	drops.instance_count=1450
	var rng=RandomNumberGenerator.new()
	rng.seed=7396
	for i in drops.instance_count:
		drops.set_instance_transform(i,Transform3D.IDENTITY)
		drops.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),1.))
	wet.shader=preload("res://scripts/chase/squall.gdshader")
	rain.multimesh=drops
	rain.custom_aabb=AABB(Vector3(-9,-3,-17),Vector3(18,10,19))
	rain.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.material_override=wet
	add_child(rain)
	for key in ["dust","chips","leaves","pebbles","shade"]:
		var puff=CPUParticles3D.new()
		puff.emitting=false
		puff.one_shot=true
		puff.amount=16 if key!="dust" else 26
		puff.explosiveness=.83
		puff.lifetime=.75 if key!="shade" else .43
		puff.direction=Vector3.UP
		puff.spread=71.
		puff.initial_velocity_min=1.2
		puff.initial_velocity_max=4.8
		puff.angular_velocity_max=360.
		puff.angular_velocity_min=-270.
		puff.scale_amount_min=.38
		puff.scale_amount_max=1.13
		puff.gravity=Vector3(1,-9,0)
		puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh=QuadMesh.new()
		var mat=StandardMaterial3D.new()
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo=true
		mat.albedo_color=Color(.44,.27,.13)
		mesh.size=Vector2(.045,.19)
		if key=="dust" or key=="shade":
			puff.gravity=Vector3(1,1,0)
			puff.initial_velocity_max=1.9
			mesh.size=Vector2(.73,.55) if key=="dust" else Vector2(.16,1.19)
			mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color=Color(.37,.32,.24,.28) if key=="dust" else Color(.025,.032,.034,.6)
			var falloff=GradientTexture2D.new()
			falloff.fill=GradientTexture2D.FILL_RADIAL
			falloff.fill_from=Vector2(.5,.5)
			falloff.fill_to=Vector2(.5,1.)
			falloff.gradient=Gradient.new()
			falloff.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
			mat.albedo_texture=falloff
		if key=="leaves":
			mesh.size=Vector2(.095,.18)
			mat.albedo_color=Color(.29,.36,.105)
			puff.gravity=Vector3(3.,-3.,1.)
		if key=="pebbles":
			puff.mesh=c.hazards.models.rock2
			puff.scale_amount_min=.025
			puff.scale_amount_max=.11
		else:
			mesh.material=mat
			puff.mesh=mesh
		puff.scale_amount_curve=Curve.new()
		puff.scale_amount_curve.add_point(Vector2(0.,1.))
		puff.scale_amount_curve.add_point(Vector2(.57,.92))
		puff.scale_amount_curve.add_point(Vector2(1.,0.))
		add_child(puff)
		blasts[key]=puff
	# Prime material variants in the loading viewport, away from the road.
	rain.position=Vector3(0,-40,0)
	for key in blasts:burst(key,Vector3(0,-39,0))
	intro.escape.get_node("../PetrolDiscovery")._prime_view(to_global(Vector3(0,-39,3)),to_global(Vector3(0,-39,0)))
	RenderingServer.frame_post_draw.connect(rain.hide,CONNECT_ONE_SHOT)

func burst(key,p):
	blasts[key].position=p
	blasts[key].restart()
	blasts[key].emitting=true

func cue(key,p,db=-6.,pitch=1.):
	var channel=pool[next_voice]
	next_voice=(next_voice+1)%pool.size()
	channel.position=p
	channel.stream=clips[key]
	channel.volume_db=db
	channel.pitch_scale=pitch
	channel.play()
	duck_mix=maxf(duck_mix,.44 if key in ["wood","rock","ghost","scream","tree","impact"] else 0.)

func line(key):
	voice.stream=speech[key][1]
	voice.volume_db=-4.
	voice.play()
	intro.escape._talk(speech[key][0],voice.stream.get_length()+.62)
	duck_mix=voice.stream.get_length()+.25

func lightning(p):
	strike=p
	thunder=.32
	flash=.47

func start():
	intro.get_node("Score").bus="Music"
	for ch in layers.values():ch.play()
	for ch in [intro.get_node("Score"),game.soundscape.wind,intro.escape.jungle.ambience]:
		if not ch.playing:ch.play()
	rain.show()

func reset():
	rain.hide()
	storm_light.hide()
	for ch in layers.values()+pool+[voice]:ch.stop()
	for puff in blasts.values():puff.emitting=false
	flash=0.
	thunder=-1.
	last_wet=-1.
	clocks=0.
	duck_mix=0.
	intro.get_node("Score").volume_db=-10.

func _fade(channel,target,dt):
	channel.volume_db=move_toward(channel.volume_db,clampf(target,-62.,0.),dt*17.)

func tick(c,t,speed,dt):
	var strength=clampf(speed/c.intro.escape_speed,0.,1.)
	var stage4=smoothstep(177.,191.,t)*(1.-smoothstep(265.,270.,t))
	intensity=clamp((.09+.75*smoothstep(1.,248.,t)+.16*stage4)*c.weather,0.,1.)
	var rate=clocks
	clocks+=dt
	rain.position=c.local
	rain.multimesh.visible_instance_count=int(1450*intensity)
	wet.set_shader_parameter("storm",intensity)
	wet.set_shader_parameter("speed",strength*4.)
	drift+=Vector2(1.28+sin(clocks*.78)*.63,strength*4.)*dt
	wet.set_shader_parameter("drift",drift)
	if absf(last_wet-intensity)>.02:
		c.route.rain(intensity)
		last_wet=intensity
	if thunder>=0.:
		thunder-=dt
		if thunder<0.:cue("thunder",strike,0.,.89)
	flash=maxf(0.,flash-dt)
	storm_light.visible=flash>0. and get_node("/root/InterfaceSettings").values.menu_flicker
	storm_light.light_energy=.74*sin(PI*pow(1.-flash/.47,.45))
	duck_mix=maxf(duck_mix-dt,0.)
	var focus=c.reaction.focus
	var duck=7.*smoothstep(0.,.32,duck_mix)+focus*14.
	# The motorcycle updates its engine mix every riding tick. Leave dialogue alone.
	if c.bike._engine_audio and c.riding and focus>0.:
		c.bike._engine_audio.volume_db-=focus*9.
		c.bike._engine_audio.pitch_scale*=1.-focus*.27
	var mix_dt=dt*(1.+focus*28.)
	var bed=clampf(c.music,0.,1.6)
	var gain=linear_to_db(maxf(bed,.001))-duck
	var lull=t>=111. and t<145.
	var score=intro.get_node("Score")
	_fade(game.soundscape.wind,-32.+strength*(15.5+2.*stage4)-10.*focus,mix_dt)
	_fade(intro.escape.jungle.ambience,-20.-strength*5.-9.*focus,mix_dt)
	_fade(layers.storm,-31.+intensity*18.-12.*focus,mix_dt)
	if t>=270.:
		for ch in [layers.heart,layers.percussion,layers.peak,score]:
			if ch.playing:ch.stop()
		return
	var beat=lerpf(.88,.48,clampf(t/228.,0.,1.))
	if int(rate/beat)!=int(clocks/beat) and not lull and focus==0.:layers.heart.play()
	_fade(layers.heart,-17.+stage4*4.+gain,mix_dt)
	_fade(score,(-62. if lull else -11.-8.*smoothstep(39.,67.,t)-stage4*10.)+gain,mix_dt)
	_fade(layers.percussion,(-61. if lull else -33.+20.*smoothstep(7.,87.,t)-12.*stage4)+gain,mix_dt)
	_fade(layers.peak,(-60.+46.*smoothstep(173.,190.,t)+3.*smoothstep(252.,265.,t))+gain,mix_dt)
