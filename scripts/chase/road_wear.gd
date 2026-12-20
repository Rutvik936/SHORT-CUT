extends RefCounted
## Chase-only road wear. Cut a bowl into individual five-metre asphalt strips.
## The continuous road collider supports the motorcycle. Tyre travel over each
## broken rim drives the suspension without adding physics edges to the floor.
const HALF=3.95
const TOP=.028
const STEPS=32
var patches=[]
var seed_rng=RandomNumberGenerator.new()
var ground
var first
var layout=[]
var asphalt
var grit
var water
var asphalt_mat
var gravel_mat
var water_mat

func build(route, start):
	ground=route.ground
	first=start
	asphalt=ground.get_node("PassAsphalt")
	asphalt_mat=asphalt.get_active_material(0)
	gravel_mat=StandardMaterial3D.new()
	gravel_mat.albedo_texture=preload("res://assets/environments/chase_Diffuse.res")
	gravel_mat.normal_enabled=true
	gravel_mat.normal_texture=preload("res://assets/environments/chase_nor_gl.res")
	gravel_mat.roughness=.95
	gravel_mat.vertex_color_use_as_albedo=true
	gravel_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	water_mat=StandardMaterial3D.new()
	water_mat.albedo_color=Color(.16,.20,.21)
	water_mat.roughness=.20
	water_mat.normal_enabled=true
	water_mat.normal_texture=preload("res://assets/ui/menu/environment/textures/asphalt_track_nor_gl_1k.jpg")
	water_mat.normal_scale=.12
	water_mat.metallic_specular=.46
	# Only the two shoulders of the underlying soil ribbon should be visible.
	# Its original collision mesh and recovery path remain independent.
	var soil=ground.get_node("PassVerge")
	var verge=_surface(soil.get_active_material(0))
	for i in range(first,ground.stations.size()-1):
		_strip(verge,i,-6.25,-HALF+.03,0.)
		_strip(verge,i,HALF-.03,6.25,0.)
	soil.mesh=_finish(verge)

func _safe(c, d):
	# Reserve the whole cross section for warnings, lane changes and recovery.
	for ev in c.EVENTS:
		var ahead=ev[0]*c.intro.escape_speed-d
		var approach=90. if ev[1] in ["T01","S03"] else 49.
		if ahead>=-37. and ahead<=approach:return false
	return true

func prepare(c):
	var key=[c.origin,c.intro.escape_speed]
	if key==layout:return
	layout=key
	seed_rng.seed=70913
	patches.clear()
	var road=_surface(asphalt_mat)
	grit=_surface(gravel_mat)
	water=_surface(water_mat)
	var next=60.
	var last_size=-1
	var has_water=false
	for i in range(first,ground.stations.size()-1):
		var d=(ground.distances[i]+ground.distances[i+1])*.5-c.origin
		if d>=next and d<273.*c.intro.escape_speed and _safe(c,d):
			var size=seed_rng.randi_range(0,2)
			if size==last_size:size=(size+seed_rng.randi_range(1,2))%3
			last_size=size
			var lane=seed_rng.randf_range(-2.48,2.48)
			var wet=seed_rng.randf()<.42
			has_water=has_water or wet
			_bowl(road,i,d+c.origin,lane,size,wet)
			next=d+seed_rng.randf_range(86.,159.)
		else:
			_strip(road,i,-HALF,HALF,TOP)
	var mesh=_finish(road)
	if patches.size():_finish(grit,mesh)
	if has_water:_finish(water,mesh)
	asphalt.mesh=mesh
	grit=null
	water=null

func _surface(mat):
	var s=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(mat)
	return s

func _finish(s,mesh=null):
	s.generate_normals()
	s.generate_tangents()
	return s.commit(mesh)

func _v(s,p,tint=Color.WHITE):
	s.set_color(tint)
	s.set_uv(Vector2(p.x,p.z)*(2.8 if s==grit else .35))
	s.add_vertex(p)

func _tri(s,a,b,c,color=Color.WHITE):
	_v(s,a,color)
	_v(s,b,color)
	_v(s,c,color)

func _strip(s,i,left,right,h):
	var a=ground.stations[i]+Vector3(left,h,0)
	var b=ground.stations[i+1]+Vector3(left,h,0)
	var width=Vector3.RIGHT*(right-left)
	_tri(s,a,b+width,a+width)
	_tri(s,a,b,b+width)

func _bowl(s,i,depth,lane,size,wet):
	var rng=seed_rng
	var start=ground.stations[i]
	var segment=ground.stations[i+1]-start
	var centre=start+segment*.5+Vector3(lane,TOP,0)
	var rx=[.33,.52,.76][size]*rng.randf_range(.94,1.12)
	var rz=rx*rng.randf_range(.78,1.34)
	var drop=[.041,.079,.131][size]*rng.randf_range(.87,1.11)
	var angles=[]
	for j in STEPS:angles.append(TAU*j/STEPS)
	# Exact corners let the undamaged asphalt meet the adjacent strips.
	for x in [-HALF-lane,HALF-lane]:
		for z in [-2.5,2.5]:
			angles.append(fposmod(atan2(z,x),TAU))
	angles.sort()
	var outer=[]
	var rim=[]
	var lip=[]
	var basin=[]
	var polygon=PackedVector2Array()
	var phase=rng.randf()*TAU
	# Detail variation must not change the route's random sequence.
	var chips=RandomNumberGenerator.new()
	chips.seed=i*591
	for a in angles:
		var ray=Vector2(cos(a),sin(a))
		var wall=(HALF-signf(ray.x)*lane)/maxf(.00001,absf(ray.x))
		var edge=ray*minf(wall,2.5/maxf(.00001,absf(ray.y)))
		outer.append(centre+Vector3.RIGHT*edge.x+segment*edge.y/5.)
		var irregular=1.+.13*sin(3.*a+phase)+.09*cos(7.*a-phase)+rng.randf_range(-.072,.072)
		var offset=(Vector3.RIGHT*ray.x*rx+segment*ray.y*rz/5.)*irregular
		var p=centre+offset
		polygon.append(Vector2(p.x,p.z))
		rim.append(p)
		lip.append(p-offset*rng.randf_range(.05,.15)-Vector3.UP*drop*rng.randf_range(.38,.6))
		basin.append(centre+offset*rng.randf_range(.48,.72)-Vector3.UP*drop*rng.randf_range(.86,.99))
	var bottom=centre-Vector3.UP*drop
	var level=centre.y-drop*.55
	for edge in rim:level=minf(level,edge.y-.005)
	for j in angles.size():
		var k=(j+1)%angles.size()
		_tri(s,outer[j],rim[k],outer[k])
		_tri(s,outer[j],rim[j],rim[k])
		for pair in [[rim,lip],[lip,basin]]:
			var out=pair[0]
			var inner=pair[1]
			# A charcoal asphalt cap over paler exposed aggregate.
			var tint=Color(.43,.48,.54) if is_same(out,rim) else Color(.62,.67,.71)
			tint*=rng.randf_range(.64,1.18)
			_tri(grit,out[j],inner[k],out[k],tint)
			_tri(grit,out[j],inner[j],inner[k],tint*.87)
		_tri(grit,basin[j],bottom,basin[k],Color(.32,.36,.39))
		if wet:
			var a=rim[j]
			var b=rim[k]
			a.y=level
			b.y=level
			_tri(water,a,Vector3(centre.x,level,centre.z),b)
		if j%5==1:
			var tip=rim[j].lerp(outer[j],rng.randf_range(.08,.22))
			var bend=rim[j].lerp(tip,.48)+(rim[k]-rim[j])*.52
			var offset=(rim[k]-rim[j]).normalized()*chips.randf_range(.015,.034)
			var h=Vector3.UP*.0025
			_tri(grit,rim[j]+h,bend+h,rim[j]+h+offset,Color(.12,.11,.10))
			_tri(grit,rim[j]+h+offset,bend+h,bend+h+offset,Color(.12,.11,.10))
			_tri(grit,bend+h,bend+h+offset,tip+h,Color(.16,.14,.12))
			var fork=bend.lerp(tip,.42)+(rim[k]-rim[j])*.81
			_tri(grit,bend+h,bend+h+offset*.63,fork+h,Color(.17,.19,.22))
		# A few individual chips sit just outside the lip and on the basin floor.
		if chips.randf()<.68:
			var spread=chips.randf_range(.02,.34)
			var at=rim[j].lerp(outer[j],minf(.52,spread/rim[j].distance_to(outer[j])))
			_chip(at,chips)
			if not wet:_chip(basin[j].lerp(bottom,chips.randf()),chips)
		if j%2==0:
			var base=rim[j].lerp(lip[j],rng.randf())
			var r=rng.randf_range(.012,.043)
			var v=Vector3.RIGHT*r
			var w=Vector3.FORWARD*r
			var top=base+Vector3.UP*r*.69
			for pair in [[v,w],[w,-v],[-v,-w],[-w,v]]:
				_tri(grit,base+pair[0],top,base+pair[1],Color(.77,.82,.87))
	patches.append({"depth":depth,"lane":lane,"size":size,"wet":wet,"centre":centre,"polygon":polygon})

func _chip(base, rng):
	var radius=rng.randf_range(.01,.038)
	var v=Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)*radius
	var w=Vector3.UP.cross(v)*rng.randf_range(.38,.9)
	var top=base+Vector3.UP*radius*rng.randf_range(.4,.79)+v*.21
	var color=Color(.62,.68,.74)*rng.randf_range(.58,1.48)
	for pair in [[v,w],[w,-v],[-v,-w],[-w,v]]:
		_tri(grit,base+pair[0],top,base+pair[1],color)
