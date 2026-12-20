extends Node3D
## All coordinates are metres, heading down -Z. The temple threshold is z=-155.
var bushes=[]
var rocks=[]
var trunks=[]
var rng=RandomNumberGenerator.new()
var sources={}
var batches={}
var wipe
var pebble
var trail:Node3D
const SEARCH_BUSH=Vector3(1.04,0,-1.23)
const HOME=Vector3(-2.2,0,-1.)
var stone_start:Vector3

func _shape(p,shape):
	var body=StaticBody3D.new()
	var child=CollisionShape3D.new()
	child.shape=shape
	body.add_child(child)
	add_child(body)
	body.position=p

func _box(p,size):
	var shape=BoxShape3D.new()
	shape.size=size
	_shape(p,shape)

func _ground(bank):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var soil=ShaderMaterial.new()
	soil.shader=preload("res://scripts/forest5/final/trail_soil.gdshader")
	for id in ["floor_map","grass"]:soil.set_shader_parameter(id,bank.stage_material.get_shader_parameter(id))
	soil.set_shader_parameter("detail",preload("res://assets/ui/menu/environment/textures/forest_floor_nor_gl_1k.jpg"))
	st.set_material(soil)
	var footings=[]
	for item in $Trail/Corridor.get_children():
		if item.name.begins_with("Trunk"):
			footings.append(Vector2(item.position.x,item.position.z))
	for z in range(-178,31,2):
		if z==-26:
			st.generate_normals()
			st.generate_tangents()
			var trail_floor=MeshInstance3D.new()
			trail_floor.mesh=st.commit()
			trail_floor.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(trail_floor)
			st=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(bank.stage_material)
		for x in range(-26,26,2):
			for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				var a=x+2.*corner.x
				var b=z+2.*corner.y
				var edge=smoothstep(5.,22.,absf(a))
				var y=edge*(6.+2.2*sin(.13*b+a)+.95*cos(.34*b))
				y-=.095*smoothstep(145.,147.,-b)
				var occlusion=1.
				if z< -26 and absf(a)<9.:
					for base in footings:
						var distance=Vector2(a,b).distance_squared_to(base)
						occlusion=minf(occlusion,lerpf(.27,1.,smoothstep(.24,7.6,distance)))
				st.set_color(Color(1.-smoothstep(.1,3.4,absf(a-1.7*sin(.11*b))),.71+.2*cos(b+2.*a),edge,occlusion))
				if z< -26:st.set_uv(Vector2(a,b)*.305)
				st.add_vertex(Vector3(a,y,b))
	st.generate_normals()
	var ground=MeshInstance3D.new()
	ground.mesh=st.commit()
	add_child(ground)
	_box(Vector3(0,-.25,-145),Vector3(15,.5,338))
	for side in [-1,1]:_box(Vector3(6.25*side,2,-145),Vector3(.5,5,338))
	_box(Vector3(0,2,14),Vector3(14,5,1))

func _plant(key,p,size,angle):
	if not sources.has(key):return
	var bucket=floori(p.z/19.)
	if not batches.has(bucket):batches[bucket]={}
	var cell=batches[bucket]
	if not cell.has(key):cell[key]=[]
	cell[key].append(Transform3D(Basis(Vector3.UP,angle).scaled_local(size),p))

func _flush():
	for cell in batches.values():
		for key in cell:
			var item=MultiMeshInstance3D.new()
			var mm=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=sources[key][0]
			mm.instance_count=cell[key].size()
			for i in mm.instance_count:mm.set_instance_transform(i,cell[key][i])
			item.material_override=sources[key][1]
			item.multimesh=mm
			item.set_meta("species",key)
			item.visibility_range_end=56. if key.ends_with("LOD") or key=="DeepBrush" else 23.
			if key.ends_with("LOD"):item.visibility_range_begin=23.
			if key=="Canopy":item.visibility_range_end=50.
			if key in ["Litter","Grass"]:item.visibility_range_end=18.
			if key=="Shrub":item.visibility_range_end=23.
			item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(item)
	batches.clear()
	sources.clear()

func _leaves(simple=false):
	# Folded, pointed leaves on radiating woody stems. Shared by all bushes.
	var surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://scripts/forest5/final/leaf.gdshader")
	surface.set_material(mat)
	for i in 45:
		var az=i*2.39996
		var axis=Vector3(cos(az),0,sin(az))
		var across=axis.cross(Vector3.UP)
		var length=rng.randf_range(.27,1.14)
		var stem=axis*length+Vector3.UP*(1.55-length*.43)*rng.randf_range(.84,1.14)
		surface.set_color(Color(.16,.103,.071))
		for p in [across*.018,-across*.018,stem]:surface.add_vertex(p)
		for j in 13:
			var base=stem*(.23+.057*j)
			var dir=(axis+across*(1. if j%2 else -1.)+Vector3.UP*rng.randf_range(-.5,1.)).normalized()
			var cross=dir.cross(Vector3.UP).normalized()*.092
			var tip=base+dir*rng.randf_range(.28,.49)-Vector3.UP*.047
			var mid=(base+tip)*.5
			var vein=mid+Vector3.UP*.05
			surface.set_color(Color(.137,.25,.115)*rng.randf_range(.52,1.25))
			if simple:
				if j%2==0:
					for p in [base,mid+cross*1.41,tip,base,tip,mid-cross*1.41]:surface.add_vertex(p)
			else:
				for p in [base,mid+cross,vein,vein,mid+cross,tip,base,vein,mid-cross,mid-cross,vein,tip]:surface.add_vertex(p)
	surface.generate_normals()
	return surface.commit()

func trunk(r):
	var node=MeshInstance3D.new()
	var trunk_mesh=CylinderMesh.new()
	trunk_mesh.bottom_radius=r*1.09
	trunk_mesh.top_radius=r*.86
	trunk_mesh.height=11.
	trunk_mesh.radial_segments=56
	var bark=ShaderMaterial.new()
	bark.shader=preload("res://scripts/forest5/final/bark.gdshader")
	trunk_mesh.material=bark
	node.mesh=trunk_mesh
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func landmark(p,r):
	var col=CylinderShape3D.new()
	col.height=8.
	col.radius=r*1.06
	_shape(p+Vector3.UP*3.94,col)
	var bole=trunk(r)
	bole.position=p+Vector3.UP*4.9
	bole.visibility_range_end=48.
	for i in 3:
		var crown=MeshInstance3D.new()
		crown.mesh=sources["Broadleaf 2 LOD"][0]
		crown.material_override=sources["Broadleaf 2 LOD"][1]
		crown.position=p+Vector3.UP*(3.+i*1.52)
		crown.scale=Vector3(1.84,1.28,1.84)
		crown.rotation.y=i*2.
		crown.visibility_range_end=49.
		crown.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(crown)
	_plant("Canopy",p+Vector3.UP*5.2,Vector3(1.7,1.25,1.7),.76)
	for i in 5:
		var axis=Vector3.FORWARD.rotated(Vector3.UP,i*TAU/5.)
		_plant("Bark",p+axis*(r*.86),Vector3(.92,1.25,.92),i*1.47)

func _bush(p):
	bushes.append(p)
	for i in 3:
		var a=i*TAU/3.+.54
		var stem=p+Vector3(cos(a)*.58,-.06,sin(a)*.58)
		var size=Vector3(1.06,rng.randf_range(.86,1.06),1.04)
		if p==HOME and i==0:
			# Shorter near fronds leave a rear view over Rutvik's shoulder.
			stem.x-=.21
			size.y*=.38
		elif p==HOME and i==1:
			size.y*=.75
		_plant("Shrub",stem,size,a)
		_plant("Ferns",p+Vector3(cos(a),.16,sin(a)),Vector3(1.18,.67,1.25),a)

func concealed(p):
	for b in bushes:
		if (p-b).slide(Vector3.UP).length_squared()<2.35:return true
	return false

func nearest(p):
	var best=bushes[0]
	for b in bushes:
		if b.distance_squared_to(p)<best.distance_squared_to(p):best=b
	return best

func _trunk(p,r):
	trunks.append(p)
	_plant("Bark",p,Vector3(r*3.8,1.32,r*3.8),rng.randf()*TAU)
	var c=CylinderShape3D.new()
	c.height=4.
	c.radius=r
	_shape(p+Vector3.UP*2,c)

func _dress_corridor():
	# Layer the Jeep clearing's cutouts and LODs around the authored trunks.
	# A separate seed keeps the approved hiding shots untouched.
	rng.seed=16093
	for node in trail.get_node("Corridor").get_children():
		if not node.name.begins_with("Trunk"):continue
		var p=node.position.slide(Vector3.UP)
		var s=signf(p.x)
		var yaw=rng.randf()*TAU
		_plant("Canopy",Vector3(s*2.15,5.1+rng.randf(),p.z),Vector3(2.57,1.9,3.54),yaw)
		_plant("Canopy",Vector3(s*4.12,3.1,p.z+1.9),Vector3(1.43,1.65,2.4),yaw+.38)
		_plant("Ferns",p+Vector3(-s*.36,1.1,1.22),Vector3(2.91,2.35,2.64),yaw)
		_plant("Rocks",p+Vector3(-s*.46,.21,-1.47),Vector3(1.28,1.12,2.21),yaw)
		for i in 12:
			var at=Vector3(s*rng.randf_range(3.,4.67),.0,p.z+rng.randf_range(-3.1,3.1))
			var h=rng.randf_range(.21,.56)
			_plant("Grass",at+Vector3.UP*h*.41,Vector3(2.,1.,1.8)*h,yaw+i)
			if i%4==0:_plant("Ferns",at+Vector3.UP*.38,Vector3(1.46,1.1,1.51),yaw+i)
	# Break the straight paving edge where forest duff meets the courtyard.
	for side in [-1.,1.]:
		for i in 26:
			var x=side*rng.randf_range(2.07,8.94)
			var p=Vector3(x,.08,-146.9+rng.randf_range(-.39,.54))
			var h=rng.randf_range(.15,.43)
			_plant("Grass",p,Vector3(2.5,1.1,2.1)*h,i)
			if i%3==0:_plant("Ferns",p+Vector3.UP*.1,Vector3(.96,.57,1.11),i)
		for i in 6:
			var edge=Vector3(side*(4.84+i*.8),-.12,-143.-.53*i)
			_plant("Broadleaf 3 near",edge,Vector3(1.24,1.35,1.14),i*1.6)
			_plant("Broadleaf 3 LOD",edge,Vector3(1.24,1.35,1.14),i*1.6)
			_plant("Ferns",edge+Vector3.UP*.87,Vector3(2.7,2.05,2.62),i)
	# Dry litter is instanced, opaque and confined to the chase floor.
	var leaf=PrismMesh.new()
	leaf.size=Vector3(.095,.012,.188)
	var tint=StandardMaterial3D.new()
	tint.albedo_color=Color(.31,.232,.13)
	tint.roughness=1.
	sources["Litter"]=[leaf,tint]
	for i in 1380:
		var x=rng.randf_range(-3.9,3.9)
		var z=rng.randf_range(-141.,-27.)
		_plant("Litter",Vector3(x,.007,z),Vector3.ONE*rng.randf_range(.33,1.11),rng.randf()*TAU)

var low_light=false
var saved_light=[]
var tints={}

func stealth_light(g,enabled):
	if enabled==low_light:return
	var sun=g.get_node("NightLight")
	var night=g.night
	low_light=enabled
	if enabled:
		saved_light=[sun.light_color,sun.light_energy,night.ambient_light_energy,night.fog_light_color,night.fog_depth_end,night.fog_depth_curve]
		sun.light_color=Color(.57,.72,.91)
		sun.light_energy=.34
		night.ambient_light_energy*=.74
		night.fog_light_color=Color(.051,.069,.062)
		night.fog_depth_end=38.
		night.fog_depth_curve=1.28
	else:
		sun.light_color=saved_light[0]
		sun.light_energy=saved_light[1]
		night.ambient_light_energy=saved_light[2]
		night.fog_light_color=saved_light[3]
		night.fog_depth_end=saved_light[4]
		night.fog_depth_curve=saved_light[5]
	for node in tints:node.material_override=tints[node][int(enabled)]
	for node in crowns:node.multimesh.mesh=crowns[node][int(enabled)]

func _stealth_palette():
	# Share material variants within this chapter. Never edit imported materials.
	var palette={}
	for n in get_children():
		if not n is MultiMeshInstance3D:continue
		var key=n.get_meta("species","")
		var mesh=n.multimesh.mesh
		var source=n.material_override if n.material_override else mesh.surface_get_material(0)
		if key in ["Shrub","Verge"]:
			var leaf=source.duplicate()
			leaf.set_shader_parameter("midnight",true)
			tints[n]=[n.material_override,leaf]
		elif key in ["DeepBrush","Canopy","Ferns","Grass"] and source is StandardMaterial3D:
			if not palette.has(key):
				var painted=source.duplicate()
				var scale=Color(.42,.69,.49) if key in ["DeepBrush","Canopy"] else Color(.77,.64,.59)
				painted.albedo_color*=scale
				palette[key]=painted
			tints[n]=[n.material_override,palette[key]]
			if key in ["DeepBrush","Canopy"]:n.material_override=palette[key]
		elif key.begins_with("Broadleaf"):
			# Batch-local copies keep separate trunk and crown surfaces.
			if not palette.has(key):
				var copy=mesh.duplicate()
				for i in copy.get_surface_count():
					var mat=mesh.surface_get_material(i)
					if i==1 and mat is StandardMaterial3D:
						var dark=mat.duplicate()
						dark.albedo_color*=Color(.39,.67,.46)
						copy.surface_set_material(i,dark)
				palette[key]=copy
			crowns[n]=[mesh,palette[key]]
			n.multimesh.mesh=palette[key]
	for item in trail.find_children("Leaves*","MeshInstance3D",true,false):
		if not palette.has("Close"):
			var cover=item.mesh.surface_get_material(0).duplicate()
			cover.set_shader_parameter("midnight",true)
			palette["Close"]=cover
		tints[item]=[item.material_override,palette["Close"]]

var crowns={}
func update_visibility(camera,temple,exhibit=false):
	# The reveal flies up the corridor. Later shots only need the temple
	# once the fog no longer occludes the entire courtyard.
	var near_temple=exhibit or camera.global_position.distance_squared_to(temple.global_position)<68.*68.
	if temple.visible!=near_temple:temple.visible=near_temple

func build(bank):
	rng.seed=47123
	_ground(bank)
	var baked=bank.terrain.chase.route.ground
	if baked.has_node("JungleEnvironment"):baked=baked.get_node("JungleEnvironment")
	for key in bank.terrain.chase.route.road.models:
		sources[key]=[bank.terrain.chase.route.road.models[key],null]
	for node in baked.get_children():
		if not node is MultiMeshInstance3D:continue
		if "385West" in node.name:sources[node.name.get_slice("385West",0)]=[node.multimesh.mesh,node.material_override]
		if node.name.begins_with("DeepBrush"):sources["DeepBrush"]=[node.multimesh.mesh,node.material_override]
	sources["Ferns"]=[bank.cover_mesh,bank.cover_mat]
	sources["Bark"]=[bank.growth[1],null]
	sources["Rocks"]=[bank.rock_mesh,bank.stone]
	sources["Shrub"]=[_leaves(),null]
	# Preserve the random stream and the original close-cover leaf geometry.
	var order=rng.state
	sources["Verge"]=[_leaves(true),null]
	rng.state=order
	for z in range(-174,28,2):
		for side in [-1.,1.]:
			var verge=10.8 if z< -145 else 5.84
			for row in 2:
				var p=Vector3(side*(verge+rng.randf_range(0.,1.85)+row*3.16),-.24,z+rng.randf())
				var id=rng.randi_range(1,5)
				var yaw=rng.randf()*TAU
				var sz=Vector3.ONE*rng.randf_range(.88,1.43)
				# Retain the inner row, thin the outer row behind its silhouettes.
				if row==1 and z%4==0 and z> -142:
					continue
				for detail in ["near","LOD"]:_plant("Broadleaf %d "%id+detail,p,sz,yaw)
				if row==1:_plant("DeepBrush",p+Vector3.UP*2.4,Vector3(5.9,6.5,5.5),yaw)
				if row==0:
					if z> -143 and z%4==0:_plant("Verge",Vector3(side*5.97,0,z),Vector3(1.21,1.52,1.7),yaw)
					if z%4==0 or z< -139:_plant("Canopy",p+Vector3.UP*1.8,Vector3(1.55,1.15,1.76),yaw)
					if z>= -28 and z<=12 and z%4==0:
						_plant("Canopy",Vector3(side*1.76,6.52+.42*sin(z),z),Vector3(2.82,1.34,2.94),yaw)
						_plant("DeepBrush",Vector3(side*6.53,1.85,z),Vector3(4.1,4.8,4.2),yaw)
						_plant("Ferns",Vector3(side*4.86,.8,z),Vector3(2.57,2.03,2.44),yaw)
					_plant("Ferns",p+Vector3.UP*.61,Vector3(3.,1.8,3.),yaw)
					if z> -145:
						if z%4==0 or z> -28:_plant("Bark",p,Vector3(2.,1.7,2.),yaw)
						for i in 5:
							_plant("Ferns",Vector3(side*rng.randf_range(1.,5.),.09,z+rng.randf()*2),Vector3(.74,.37,.74),yaw+i)
	# Preserve the original home bush variation regardless of the new route length.
	rng.seed=4015
	_bush(HOME)
	_bush(Vector3(2.78,0,-8.6))
	trail=$Trail
	stone_start=trail.get_node("StoneBush").position+trail.get_node("StoneBush/Stone").position
	for id in ["WhisperBush","StoneBush","Distract"]:bushes.append(trail.get_node(id).position)
	trunks.append(trail.get_node("CoverTree").position)
	_plant("Canopy",trunks.front()+Vector3.UP*5.2,Vector3(1.7,1.25,1.7),.76)
	_bush(SEARCH_BUSH)
	_plant("Shrub",HOME+Vector3(1.16,0,-.64),Vector3(.36,.78,.4),.6)
	wipe=trunk(1.28)
	pebble=MeshInstance3D.new()
	pebble.mesh=bank.rock_mesh
	pebble.material_override=bank.stone
	pebble.scale=Vector3(.173,.147,.165)
	pebble.position=stone_start
	add_child(pebble)
	_dress_corridor()
	_flush()
	_stealth_palette()
