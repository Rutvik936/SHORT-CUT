extends "res://scripts/chapters/jungle_terrain.gd"
## The same arrival and three cuts as the base game, rotated to meet the production road.
signal safe_jungle_ready(payload: Dictionary)
const Sound = preload("res://scripts/forest5/listener.gd")
@onready var chase = $"../JungleEntry/MountainChase"
@onready var safe = $"../SafeJungle"
@onready var loop = $"../JungleLoop"
@onready var cam = $"../Player/Camera3D"
var encounters = preload("res://scripts/forest5/encounters.gd").new()
var examine = preload("res://scripts/forest5/examine.gd").new()
var phone = preload("res://scripts/forest5/phone_light.gd").new()
var audio = Sound.new()
var reveal = preload("res://scripts/forest5/discovery.gd").new()
var displaced = []
var gate:StaticBody3D
var open := false
var slope:MeshInstance3D
var night:Environment
var previous:Environment
var sides = Node3D.new()
var payload = {}

func _ready():
	# No Chapter 3 terrain is built by this second, isolated ground provider.
	position.y=-1200.
	hide()
	chase.mountain_exhausted.connect(_prepare)
	chase.jungle.checkpoint_prepared.connect(_register)
	add_child(sides)
	examine.bind(self)
	phone.bind(self)
	add_child(phone)
	add_child(audio)
	add_child(reveal)
	reveal.bind(self)
	audio.bind(self)
	add_child(encounters)
	encounters.bind(self)
	night=$"../WorldEnvironment".environment.duplicate()
	night.fog_enabled=true
	night.fog_mode=Environment.FOG_MODE_DEPTH
	night.fog_depth_begin=4.
	night.fog_depth_end=49.
	night.fog_depth_curve=1.34
	night.fog_light_color=Color(.115,.168,.207)
	night.fog_light_energy=.7
	night.fog_sky_affect=.57
	night.ambient_light_color=Color(.58,.69,.81)
	night.ambient_light_energy=.42
	night.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR

	if DisplayServer.get_name()!="headless":
		_prime_bend.call_deferred()

func _prime_bend():
	# The pass is parked 1.2 km below the road while the chapter loads.
	# Exercise the clustered bend draw once, before the first playable crossing.
	if open or not is_inside_tree() or not loop.ghat:return
	var preview=SubViewport.new()
	preview.size=Vector2i(160,90)
	preview.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(preview)
	var eye=Camera3D.new()
	eye.environment=night
	preview.add_child(eye)
	eye.global_transform=global_transform*Transform3D(Basis.from_euler(Vector3(-.19,-.34,0)),Vector3(-4.73,3.18,-1465.19))
	show()
	# Warm both skinned surfaces and the phone shadow variant on this same
	# hidden draw. The pass is still parked below the world until the handoff.
	encounters.prime(eye)
	await RenderingServer.frame_post_draw
	if not open:
		encounters.deer.hide()
		encounters.owl.hide()
		phone.hide()
		hide()
	preview.queue_free()

func _register(store):
	store.register_participant(&"pass_geometry",func():return {"open":open},_restore_pass)

func _prepare(state):
	payload=state
	var route=chase.route
	var best=INF
	for w in route.west:
		var score=absf(route.depth_at(w.position)-chase.depth-5.)
		if score<best:
			best=score
			gate=w
	var center=gate.position-Vector3.UP*2.
	var tangent=gate.basis.z
	var length=gate.get_child(0).shape.size.z*.5
	gate.collision_layer=1<<14
	# The first half metre of the approach laps the shoulder, well outside asphalt.
	var across=gate.basis.x
	if across.x<0:across=-across
	var north=across
	var east=Vector3.UP.cross(north)
	var axes=Basis(east,Vector3.UP,north)
	global_transform=chase.global_transform*Transform3D(axes,center-across*.58-axes*Vector3(-5,0,-1440))
	for s in [-1.,1.]:
		var a=to_local(chase.to_global(center+east*s*2.14))
		var b=to_local(chase.to_global(center+east*s*length))
		fence(a,b,sides)
	for item in route.road.get_children():
		if not item is MultiMeshInstance3D:continue
		if absf(item.get_aabb().get_center().z-center.z)>62.:continue
		var mm=item.multimesh
		for j in mm.instance_count:
			var tr=mm.get_instance_transform(j)
			var p=to_local(item.to_global(tr.origin))
			if p.z> -1438.5 or absf(p.x+5.)>7.+maxf(0.,-1440.-p.z):continue
			displaced.append([mm,j,tr])
			tr.origin.y-=90.
			mm.set_instance_transform(j,tr)
	# The chase's decorative west shoulder lies above the walkable heightfield.
	for mesh in route.ground.get_children():
		if mesh is MeshInstance3D and mesh.name=="PassSlope" and mesh.get_aabb().get_center().x<0.:
			slope=mesh
			slope.hide()
	previous=cam.environment
	open=true
	show()
	reset_physics_interpolation()
	reveal.prepare()

func fence(a:Vector3,b:Vector3,parent:Node3D):
	var body=StaticBody3D.new()
	var shape=BoxShape3D.new()
	var col=CollisionShape3D.new()
	shape.size=Vector3(.22,5.+absf(a.y-b.y),Vector2(b.x-a.x,b.z-a.z).length()+.2)
	col.shape=shape
	body.position=(a+b)*.5+Vector3.UP*1.55
	body.rotation.y=atan2(b.x-a.x,b.z-a.z)
	body.collision_mask=0
	body.add_child(col)
	parent.add_child(body)
	body.add_to_group("pass_edge")

func dismounted():
	if not open or chase.bike.mode!=chase.bike.Mode.PARKED or chase.storm.intensity>0.:return
	payload.safe_jungle={"ready":true,"fuel":chase.bike.fuel,"origin_depth":1440.}
	safe_jungle_ready.emit(payload)
	payload.clear()

func arrive():
	encounters.reset()
	phone.off()
	chase.encounter.state=chase.encounter.Phase.FREE_RIDE
	chase.intro.phase=chase.intro.Phase.CHASE
	chase.bike.fuel_floor=0.
	chase.game.objective.text="Reach the temple."
	cam.environment=night
	chase.game.soundscape.quiet=true
	chase.game.soundscape.wind.stop()
	chase.jungle.ambience.stop()
	audio.start()
	returned(0)

func _restore_pass(data):
	silence()
	reveal.finish()
	if data.open or not open:return
	gate.collision_layer=1
	if slope:slope.show()
	for item in displaced:item[0].set_instance_transform(item[1],item[2])
	displaced.clear()
	for w in sides.get_children():w.queue_free()
	cam.environment=previous
	open=false
	hide()
	position.y=-1200.

func returned(count):
	loop.ghat.rites.phase(count)
	audio.stage=count

func listen(delta):
	# Both ends of the hairpin share the same low mist and visibility.
	var p=to_local(cam.global_position)
	var distance=INF
	for port:Vector3 in loop.ghat.PORTS:
		distance=minf(distance,Vector2(p.x-port.x,p.z-port.z).length())
	var veil=1.-smoothstep(2.8,16.,distance)
	night.fog_depth_end=1./lerpf(1./49.,1./8.2,veil)
	night.fog_sky_affect=lerpf(.57,1.,veil)
	examine.tick(delta)
	encounters.tick(delta)
	if not encounters.active:audio.tick(delta)

func silence():
	encounters.reset()
	examine.finish()
	phone.off()
	audio.stop()
