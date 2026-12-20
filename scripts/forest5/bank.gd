extends "res://scripts/chapters/ghat_terrain.gd"
## Production dressing of the original height grid. Both the collider and render
## surface still use the road cuts, grade samples and junctions in GhatLayout.
var rites=preload("res://scripts/forest5/remains.gd").new()
var cover_mesh:Mesh
var cover_mat:Material
var growth=[]
var trunks_at=PackedVector3Array()
var batches={}
var sightings=[]
var bend_index=-1
var rng=RandomNumberGenerator.new()
var stage_material:ShaderMaterial
var stone:ShaderMaterial

func _landforms(p:Vector2)->float:
	var h=super(p)
	var scale_factor=1.-.32*smoothstep(9.,18.,h)
	return h*scale_factor+.16*sin(p.x*1.2+p.y)*cos(p.y*.81)

func _cut_surface(local:Vector2,distance:float)->float:
	var angle=super(local,distance)
	return -.018*local.y+.61*(angle+.018*local.y)

func _vertex_height(p:Vector2,index:int)->float:
	var h=super(p,index)
	if p.y> -1446.0:
		h=lerpf(clampf(h,-1.,.0),h,smoothstep(1440.,1446.,-p.y))
	# Break up only the inaccessible banks. Retain the shared loop cuts and driving/walking grades.
	if margins[index]<2.2 and _seam_local(p)==Vector3.INF and p.y < -1447.:
		var relief=.33*sin(.75*p.x+.17*p.y)*cos(.54*p.y)+.123*sin(1.58*p.y-.62*p.x)
		h+=relief*(1.-smoothstep(-.75,2.2,margins[index]))*smoothstep(1447.,1451.,-p.y)
	return h

func _ground_color(p:Vector2,i:int,slope:float)->Color:
	var port=_seam_local(p)
	var local=p
	var margin=margins[i]
	if port!=Vector3.INF:
		local=p-Vector2(port.x,port.z)
		if absf(local.y)<8.:margin=6.65-_cut_distance(local)
	var dirt=smoothstep(4.12,5.94,margin+.23*sin(local.y*1.65+local.x)+.14*cos(local.x*2.3))
	var shade=.72+.19*sin(.34*local.x+.53*local.y)+.075*cos(local.y*2.3-local.x)
	return Color(dirt,shade,smoothstep(.5,1.3,slope))

func _material(kind:int):
	var m=ShaderMaterial.new()
	m.shader=preload("res://scripts/forest5/ground.gdshader")
	m.set_shader_parameter("floor_map",preload("res://assets/ui/menu/environment/textures/forest_floor_diff_1k.jpg"))
	m.set_shader_parameter("grass",preload("res://assets/environments/tapri/grass_ground.jpg"))
	m.set_shader_parameter("mineral",preload("res://assets/ui/menu/environment/textures/asphalt_track_diff_1k.jpg"))
	m.set_shader_parameter("basalt_map",preload("res://assets/forest5/basalt.res"))
	m.set_shader_parameter("stone",kind==1)
	m.set_shader_parameter("ports",PackedVector3Array(PORTS))
	return m

func _build_surface():
	super()
	stage_material=_material(0)
	surface.get_child(0).material_override=stage_material
	stone=_material(1)
	_boundaries()

func _inside(i):
	return margins[i]>3.72

func _boundaries():
	# One two-sided static shape along the irregular edge of the union of the
	# walkable formations. No per-tree physics and no walls across junctions.
	var faces=PackedVector3Array()
	for z in grid.y-1:
		for x in grid.x-1:
			var idx=_flat_index(x,z)
			var p=_coordinate(x,z)
			for inc in [1,grid.x]:
				if _inside(idx)==_inside(idx+inc):continue
				var mid=p+(Vector2(.25,0) if inc==1 else Vector2(0,.25))
				var span=Vector2(0,.26) if inc==1 else Vector2(.26,0)
				var a=standing_position(mid-span)-Vector3.UP
				var b=standing_position(mid+span)-Vector3.UP
				var rise=Vector3.UP*5.
				faces.append_array([a,b,b+rise,a,b+rise,a+rise])
	var edge_body=StaticBody3D.new()
	var col=CollisionShape3D.new()
	var shape=ConcavePolygonShape3D.new()
	shape.backface_collision=true
	shape.set_faces(faces)
	col.shape=shape
	edge_body.add_child(col)
	edge_body.add_to_group("pass_edge")
	add_child(edge_body)
	for port:Vector3 in PORTS:
		for side in [-1.,1.]:
			var a=port+Vector3(side*2.12,0.,-1.55)
			terrain.fence(a,a+Vector3(0,0,2.95),self)
	terrain.fence(standing_position(Vector2(-11,-1577.75)),standing_position(Vector2(-7,-1577.75)),self)

func _build_landmarks():
	# Give each outcrop the same irregular hull used for its visible basalt.
	var base=rock_mesh.get_mesh_arrays()
	var pts=base[Mesh.ARRAY_VERTEX]
	for i in pts.size():
		var p=pts[i]
		pts[i]=p*(1.+.15*sin(p.x*8.+p.y*4.)*cos(p.z*11.))+Vector3(.105*p.y,0.,0.)
	base[Mesh.ARRAY_VERTEX]=pts
	var hull=ArrayMesh.new()
	hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,base)
	rock_shape=hull.create_convex_shape()
	# Round the coarse rock faces for close lighting while retaining the original hull.
	var dense=SphereMesh.new()
	dense.radial_segments=17
	dense.rings=10
	var data=dense.get_mesh_arrays()
	var points=data[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var v=points[i]
		var shape=1.+.15*sin(v.x*8.+v.y*4.)*cos(v.z*11.)
		var fracture=.055*sin(17.*v.x+4.*v.z)*cos(19.*v.y-5.*v.z)
		points[i]=v*(shape+fracture)+Vector3(.105*v.y,0.,0.)
	data[Mesh.ARRAY_VERTEX]=points
	var stone_mesh=ArrayMesh.new()
	stone_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	super()
	for item in get_children():
		if item is StaticBody3D and item.get_child_count()>0 and item.get_child(0) is MeshInstance3D and item!=surface:
			item.get_child(0).mesh=stone_mesh
			item.get_child(0).material_override=stone
	# Fallen trunk at the original end of the footpath.
	_pair("Branches",Vector2(-9,-1577.54),Vector3(.64,4.2,.57),0.,.44,1.52)
	_pair("Ferns",Vector2(-9.8,-1577.),Vector3.ONE,.6,.29)

func _pair(key,p,size,yaw,h=0.,tilt=0.):
	# Keep the silhouette and dolly corridors clear of the large background
	# cards and trunk centres. Preserve floor cover and all collision geometry.
	if key=="DeepBrush" or key.begins_with("Broadleaf") or key=="Canopy" or key=="Ferns":
		var radius=6.4 if key=="DeepBrush" else (1.24 if key!="Canopy" else 2.35)
		if _framing(p,.51 if key=="Ferns" else radius):return
	var bucket=Vector2i(floori(p.x/18.),floori(p.y/18.))
	if bend_index>=0:bucket=Vector2i(100,bend_index)
	elif _shared(p):return
	if not batches.has(bucket):batches[bucket]={}
	var cell=batches[bucket]
	if not cell.has(key):cell[key]=[]
	var basis=Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,tilt)*Basis.from_scale(size)
	cell[key].append(Transform3D(basis,standing_position(p)+Vector3.UP*h))

func _framing(p,radius):
	for site in sightings:
		if p.distance_squared_to(site.at)>460.:continue
		for line in site.lines:
			if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,line[0],line[1]))<radius*radius:return true
	return false

func _tree_at(p):
	trunks_at.append(standing_position(p))
	var id=rng.randi_range(1,5)
	var w=rng.randf_range(.79,1.29)
	var size=Vector3(w,rng.randf_range(1.04,1.52),w)
	var yaw=rng.randf_range(0.,TAU)
	
	for detail in ["near","LOD"]:_pair("Broadleaf %d "%id+detail,p,size,yaw,-.22)
	if rng.randf()<.54:_pair("Canopy",p,Vector3(1.48,1.15,1.54),yaw,1.5)
	for i in 2:
		var angle=yaw+i*2.4
		_pair("Branches",p+Vector2(cos(angle),-sin(angle))*.5,Vector3(.12,1.24,.13),angle,.065,1.65)

func _shared(p):
	for port:Vector3 in PORTS:
		if absf(p.x-port.x)<9. and absf(p.y-port.z)<8.5:return true
	return false

func _belt():
	# Two staggered rows. Respect intersecting trails, the entry sightline and the ritual sites.
	var bounds=Rect2(BOUNDS).grow(-.36)
	var trunks=[]
	for index in roads.size():
		var road=roads[index]
		var spacing=0.
		for i in range(1,road.size()-1):
			spacing+=road[i].distance_to(road[i-1])
			if spacing<1.41:continue
			spacing=0.
			var p=Vector2(road[i].x,road[i].z)
			var f=Vector2(road[i+1].x-road[i-1].x,road[i+1].z-road[i-1].z).normalized()
			for side in [-1.,1.]:
				var n=Vector2(f.y,-f.x)*side
				var edge=Layout.WIDTHS[index]*.5
				for j in 9:
					var scrub=p+n*(edge+rng.randf_range(.05,3.45))+f*rng.randf_range(-.92,.92)
					if not bounds.has_point(scrub) or walkable(scrub):continue
					if scrub.distance_to(rites.DOE)>1.42 and scrub.distance_to(rites.RACK)>1.28:_scrub(scrub)
				var row=rng.randi_range(0,1)
				var trunk=p+n*(edge+1.05+row*3.16+rng.randf_range(-.43,.94))+f*rng.randf_range(-.64,.64)
				if trunk.y> -1470. and absf(trunk.x+5.8)<4.85:trunk.x=-5.8+signf(trunk.x+5.8)*rng.randf_range(4.86,5.95)
				if not bounds.has_point(trunk) or walkable(trunk) or _shared(trunk):continue
				var crowded=false
				for old in trunks:
					if trunk.distance_squared_to(old)<3.42:
						crowded=true
						break
				if crowded:continue
				trunks.append(trunk)
				_tree_at(trunk)
				_pair("Ferns",trunk,Vector3(2.21,1.4,2.16),rng.randf()*TAU,.36)
				var screen=trunk+n*(1.35 if row else 3.45)
				if not bounds.has_point(screen) or walkable(screen):continue
				if screen.y> -1474. and absf(screen.x+5.8)<5.:continue
				var h=rng.randf_range(4.2,7.8)
				var yaw=rng.randf()*TAU
				if screen.y< -1474. or absf(screen.x+5.8)>6.5:
					_pair("DeepBrush",screen,Vector3(5.7,h,5.8),yaw,h*.43)

func _build_forest():
	add_child(rites)
	rites.build(self)
	rng.seed=7755
	_sightlines()
	_belt()
	# Prebuild identical foregrounds. Nothing is rebuilt at crossing time.
	for index in PORTS.size():
		bend_index=index
		var port:Vector3=PORTS[index]
		var center=Vector2(port.x,port.z)
		rng.seed=801
		for s in [-1.,1.]:
			for z in [-7.,-3.1,.25,3.65,7.2]:
				var point=center+Vector2(_cut_center(z).x+s*rng.randf_range(3.64,4.45),z+rng.randf_range(-.3,.3))
				_tree_at(point)
				_pair("Ferns",point,Vector3(2.2,1.34,2.27),rng.randf()*TAU,.38)
		for i in 320:
			var local=Vector2(rng.randf_range(-8.75,5.7),rng.randf_range(-8.5,8.5))
			if _cut_distance(local)>2.42:_scrub(center+local)
	bend_index=-1
	_scatter_edges()
	var ground=terrain.chase.route.ground
	var baked=ground.get_node_or_null("JungleEnvironment")
	if baked==null:baked=ground
	var jeep={}
	for item in baked.get_children():
		if not item is MultiMeshInstance3D:continue
		if item.name.begins_with("DeepBrush") and ("_-2_-20" in item.name or not jeep.has("DeepBrush")):
			jeep["DeepBrush"]=item
		if "385West" in item.name:
			var label=item.name.get_slice("385West",0)
			if not jeep.has(label) or "_-3_-20" in item.name:jeep[label]=item
	for cell in batches.values():
		for key in cell:
			var near_limit=18. if "LOD" in key else 0.
			var far_limit=18. if "near" in key else (51. if "LOD" in key or key=="DeepBrush" else 15.)
			if not jeep.has(key) and not terrain.chase.route.road.models.has(key):continue
			var m=MultiMesh.new()
			m.transform_format=MultiMesh.TRANSFORM_3D
			m.mesh=jeep[key].multimesh.mesh if jeep.has(key) else terrain.chase.route.road.models[key]
			m.instance_count=cell[key].size()
			for i in m.instance_count:m.set_instance_transform(i,cell[key][i])
			var node=MultiMeshInstance3D.new()
			node.multimesh=m
			if key=="Ferns":node.set_meta("ferns",true)
			if jeep.has(key):node.material_override=jeep[key].material_override
			if key=="Rocks":node.material_override=stone
			if "near" in key or key in ["Branches","Rocks","Ferns"]:
				node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			else:
				node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_begin=near_limit
			node.visibility_range_end=far_limit
			add_child(node)
			if key=="Ferns" and not cover_mesh:
				cover_mesh=m.mesh
				cover_mat=node.material_override
	batches.clear()
	# Only a few existing trees get an irregular second stem and hanging growth.
	for kind in 3:growth.append(preload("res://scripts/forest5/false_trees.gd").mesh(kind))
	var last=Vector3.INF
	var n=0
	for p in trunks_at:
		if p.z> -1487. or _shared(Vector2(p.x,p.z)) or p.distance_to(last)<13.:continue
		if _framing(Vector2(p.x,p.z),1.68):continue
		var twist=MeshInstance3D.new()
		twist.mesh=growth[n%3]
		twist.rotation.y=p.x*.73
		twist.position=p
		twist.visibility_range_end=35.
		twist.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(twist)
		last=p
		n+=1

func _scrub(p):
	var angle=rng.randf()*TAU
	var size=rng.randf_range(.54,1.18)
	var dice=rng.randf()
	if dice<.27:_pair("Ferns",p,Vector3(1.55,1.,1.58)*size,angle,.32*size)
	elif dice<.39:_pair("Rocks",p,Vector3(.95,.67,.87)*size,angle,-.12)
	elif dice<.47:_pair("Branches",p,Vector3(.062,.91,.073)*size,angle,.05,1.54)
	else:_pair("Grass",p,Vector3(.67,.42,.68)*size,angle,.15*size)


func _scatter_edges():
	rng.seed=2031
	for road in roads:
		for i in range(4,road.size()-1,6):
			var p=Vector2(road[i].x,road[i].z)
			if _is_cut_foreground(p):continue
			var t=Vector2(road[i+1].x-p.x,road[i+1].z-p.y).normalized()
			var edge=Vector2(t.y,-t.x)*(1. if rng.randf()>.5 else -1.)
			var shoulder=p+edge*rng.randf_range(.84,2.57)
			for j in rng.randi_range(2,6):
				var pebble=shoulder+t*rng.randf_range(-.68,.68)+edge*rng.randf_range(-.23,.46)
				var k=rng.randf_range(.053,.165)
				_pair("Rocks",pebble,Vector3(k,.45*k,.71*k),rng.randf()*TAU,-.007)
			if rng.randf()<.35:
				var sp=p+edge*rng.randf_range(2.34,2.94)
				if sp.distance_to(rites.DOE)>1.35 and sp.distance_to(rites.RACK)>1.28:
					_pair("Grass",sp,Vector3(.58,.23,.6),rng.randf()*TAU,.072)

# Samples are on the existing splines. Offsets are measured from the edge.
func _offset(route,index,side,depth):
	var road=roads[route]
	var dir=(road[index+1]-road[index-1]).slide(Vector3.UP).normalized()
	var v=road[index]+dir.cross(Vector3.UP)*side*(Layout.WIDTHS[route]*.5+depth)
	return Vector2(v.x,v.z)

func _sightlines():
	var growth_mesh=preload("res://scripts/forest5/false_trees.gd")
	var snags=[growth_mesh.snag(false),growth_mesh.snag(true)]
	for r in [1,2]:
		var first=_offset(r,134,1.,2.22)
		var perch=_offset(r,97 if r==1 else 87,-1.,4.43)
		var third=_offset(r,145 if r==1 else 135,-1.,6.28)
		var a=roads[r][112]
		var dir=(roads[r][113]-roads[r][111]).slide(Vector3.UP).normalized()
		var at=Vector2(a.x,a.z)
		var bush=_offset(r,113,-1.,-.24)
		var stance=bush.move_toward(at,1.38)
		var site={"at":at,"forward":dir,"first":first,"perch":perch,"third":third,"bush":bush,"stance":stance,
			"lines":[[at,first],[at,perch],[stance,third],[bush,third]]}
		sightings.append(site)
		# Frame the two backlit ridges with a staggered group of existing trees.
		# Keep all dressing behind the actors and outside any intersecting trail.
		for mark in [perch,third]:
			var away=(mark-at).normalized()
			for n in 5:
				var p=mark+away*(4.9+1.2*sin(n*4.))+away.orthogonal()*(n-2.25)*2.37
				if walkable(p) or _shared(p) or _framing(p,1.45):continue
				var size=Vector3(1.07,1.12+.23*sin(n*7.),1.07)
				for lod in ["near","LOD"]:_pair("Broadleaf %d "%(1+n)+lod,p,size,n*2.3,-.21)
				_pair("Ferns",p,Vector3(2.2,1.55,2.2),n*1.13,.49)
		site.wood=[]
		for j in 2:
			var unit=MeshInstance3D.new()
			unit.mesh=snags[j]
			unit.material_override=unit.mesh.surface_get_material(0).duplicate()
			site.wood.append(unit.material_override)
			unit.position=standing_position([first,perch][j])
			var view=(a-unit.position).slide(Vector3.UP).normalized()
			unit.basis=Basis.looking_at(view,Vector3.UP,true)
			unit.visibility_range_end=39.
			add_child(unit)
