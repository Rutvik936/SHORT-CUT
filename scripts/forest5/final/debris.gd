extends Node3D
## Pooled, world-space CPU debris. Only the dust uses blended pixels.
var bursts=[]
var skids=[]
var friction=AudioStreamPlayer3D.new()

func _material(tint):
	var m=StandardMaterial3D.new()
	m.roughness=1.
	m.albedo_color=tint
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

func _ready():
	var splinter=PrismMesh.new()
	splinter.size=Vector3(.034,.031,.213)
	splinter.material=_material(Color(.61,.42,.245))
	var bark=BoxMesh.new()
	bark.size=Vector3(.085,.027,.12)
	bark.material=_material(Color(.285,.185,.125))
	var leaf=PrismMesh.new()
	leaf.size=Vector3(.066,.007,.124)
	leaf.material=_material(Color(.54,.375,.145))
	var pebble=SphereMesh.new()
	pebble.radial_segments=5
	pebble.rings=2
	pebble.radius=.042
	pebble.height=.054
	pebble.material=_material(Color(.274,.247,.213))
	var dust=QuadMesh.new()
	dust.size=Vector2(.86,.61)
	var mist=ShaderMaterial.new()
	mist.shader=preload("res://scripts/forest5/final/soil_puff.gdshader")
	dust.material=mist
	for mesh in [splinter,bark,leaf,pebble,dust]:
		bursts.append(_emitter(mesh,22 if mesh!=dust else 11,mesh==dust,false))
		if mesh in [leaf,pebble,dust]:
			skids.append(_emitter(mesh,14,mesh==dust,true))
	friction.bus="ForestEnding"
	friction.stream=preload("res://assets/audio/chase/grit.res")
	add_child(friction)

func _emitter(mesh,count,haze,continuous):
	var spray=CPUParticles3D.new()
	spray.emitting=false
	spray.one_shot=not continuous
	spray.local_coords=false
	spray.mesh=mesh
	spray.amount=count
	spray.explosiveness=.95 if not continuous else .05
	spray.lifetime=.44 if continuous else (.74 if haze else .64)
	spray.gravity=Vector3.UP*(.27 if haze else -12.)
	spray.angular_velocity_min=-660.
	spray.angular_velocity_max=660.
	spray.scale_amount_min=.38
	spray.scale_amount_max=1.28
	spray.scale_amount_curve=Curve.new()
	spray.scale_amount_curve.add_point(Vector2(0.,.26 if haze else 1.))
	spray.scale_amount_curve.add_point(Vector2(.42 if haze else .72,1.))
	spray.scale_amount_curve.add_point(Vector2(1.,0.))
	spray.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	spray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spray)
	return spray

func erupt(at,heading,width,power,soil_only=false):
	for i in bursts.size():
		if soil_only and i<2:continue
		var fx=bursts[i]
		var strength=power*(.28 if i==4 else 1.)
		fx.position=at
		fx.direction=heading
		fx.spread=42. if absf(heading.x)>.65 else 69.
		fx.initial_velocity_min=.34*strength
		fx.initial_velocity_max=strength
		fx.emission_box_extents=Vector3(width,.085,.16)
		fx.restart()
		fx.emitting=true

func scrape(p,weight,diagonal):
	for i in skids.size():
		var jet=skids[i]
		jet.position=p+Vector3(.03,.065,-.81)
		jet.emission_box_extents=Vector3(.46,.045,.12)
		jet.direction=Vector3(.15,1.,.61)
		jet.spread=71.
		jet.initial_velocity_min=.44
		jet.initial_velocity_max=1.12 if i==2 else 2.92
		jet.emitting=weight>.04
	friction.position=p
	friction.volume_db=(-2. if diagonal else -5.)+linear_to_db(maxf(.001,weight))
	if weight>.015:
		if not friction.playing:friction.play()
	elif friction.playing:friction.stop()

func clear():
	friction.stop()
	for emitter in bursts+skids:emitter.emitting=false
