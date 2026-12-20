extends Node3D
## A bounded walk on the outside bank. The shrine is scenery only.
const SHRINE=preload("res://assets/chase_exit/hill_shrine.res")
const END=15.
var route
var shrine
var gate
var displaced=[]
var mouth:Vector3
var start_depth:float
var rng=RandomNumberGenerator.new()

func restore():
	if gate:gate.collision_layer=1
	for item in displaced:item[0].set_instance_transform(item[1],item[2])

func _wall(a,b):
	var w=StaticBody3D.new()
	var col=CollisionShape3D.new()
	var box=BoxShape3D.new()
	box.size=Vector3(.26,4.4,a.distance_to(b)+.22)
	col.shape=box
	w.position=(a+b)*.5+Vector3.UP*1.7
	w.rotation.y=atan2(b.x-a.x,b.z-a.z)
	w.add_child(col)
	add_child(w)

func _point(d:float,side:=0.)->Vector3:
	var station=start_depth+d*.21+1.15*sin(d*.27)
	var p=route.point(station,-5.13-d)
	p.z+=side
	p.y+=smoothstep(0.,18.,d)*3.71+smoothstep(16.,25.,d)*1.83
	p.y+=smoothstep(.9,4.,d)*(.083*sin(d*1.74+side*.72)+.04*cos(side*2.7))
	return p

func _floor_mesh():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(route.ground.get_node("ChaseVerge").material_override)
	for d in range(0,42):
		for j in range(-11,11):
			for corner in [Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(1,0)]:
				var offset=j+corner.y
				var point=_point(d+corner.x,offset)
				var edge=smoothstep(5.,11.,absf(offset))
				point.y+=edge*(.6*sin((d+corner.x)*.82)-1.8)
				if d+corner.x>34:point.y-=(d+corner.x-34)*.58
				st.set_uv(Vector2(point.x,point.z)*.35)
				st.add_vertex(point)
	st.generate_normals()
	var floor_mesh=MeshInstance3D.new()
	floor_mesh.mesh=st.commit()
	floor_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mesh)
	floor_mesh.create_trimesh_collision()

func _clear():
	for item in route.road.get_children():
		if not item is MultiMeshInstance3D:continue
		if absf(item.get_aabb().get_center().z-mouth.z)>50.:continue
		var mm=item.multimesh
		for j in mm.instance_count:
			var tr=mm.get_instance_transform(j)
			var d=mouth.x-tr.origin.x
			if d< -1.2 or d>9.:continue
			var offset=tr.origin.z-_point(maxf(0.,d)).z
			if absf(offset)>3.05:continue
			displaced.append([mm,j,tr])
			tr.origin.z+=signf(offset+.00001)*(3.15-absf(offset))
			mm.set_instance_transform(j,tr)

func _plants():
	var batches={}
	for sign_z in [-1.,1.]:
		for i in 14:
			var d=3.6+1.65*i+rng.randf_range(-.46,.46)
			var v=sign_z*rng.randf_range(3.18,6.3)
			var key="Broadleaf %d LOD"%rng.randi_range(1,5)
			if d<12.:key=key.replace("LOD","near")
			if not batches.has(key):batches[key]=[]
			var size=rng.randf_range(.77,1.28)
			batches[key].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size),_point(d,v)-Vector3.UP*.14))
		for key in ["Grass","Ferns","Rocks","Branches","DeepBrush"]:
			if not route.road.models.has(key):continue
			if not batches.has(key):batches[key]=[]
			for j in {"Grass":140,"Ferns":44,"Rocks":9,"Branches":7,"DeepBrush":12}[key]:
				var d=rng.randf_range(1.1,20.)
				var v=rng.randf_range(.92 if key=="Grass" else 1.85,5.7)
				var scale_factor=rng.randf_range(.28,.62) if key=="Grass" else rng.randf_range(.66,1.32)
				if key=="DeepBrush":v+=2.
				var p=_point(d,sign_z*v)
				if key=="Ferns":p.y+=.35*scale_factor
				if key=="DeepBrush":p.y+=1.2
				batches[key].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*scale_factor),p))
	for key in batches:
		var m=MultiMesh.new()
		m.transform_format=MultiMesh.TRANSFORM_3D
		m.mesh=route.road.models[key]
		m.instance_count=batches[key].size()
		for i in m.instance_count:m.set_instance_transform(i,batches[key][i])
		var patch=MultiMeshInstance3D.new()
		patch.multimesh=m
		patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.visibility_range_end=58.
		add_child(patch)

func build(c):
	route=c.route
	rng.seed=7852
	# Pick a west wall just ahead of the actual stopping point, even on a bend.
	var score=INF
	for w in route.west:
		var delta=route.depth_at(w.position)-c.depth
		if absf(delta-6.)<score:
			score=absf(delta-6.)
			gate=w
	start_depth=route.depth_at(gate.position)
	mouth=route.point(start_depth,-5.13)
	gate.collision_layer=1<<14
	var center=gate.position-Vector3.UP*2.
	var tangent=gate.basis.z
	var length=gate.get_child(0).shape.size.z*.5
	for side in [-1.,1.]:
		var edge=center+tangent*side*2.12
		_wall(edge,center+tangent*side*length)
		for i in int(END):
			_wall(_point(i,side*2.12),_point(i+1,side*2.12))
	_wall(_point(END,-2.12),_point(END,2.12))
	_clear()
	_floor_mesh()
	_plants()
	shrine=MeshInstance3D.new()
	shrine.mesh=SHRINE
	shrine.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shrine.position=_point(26.)
	shrine.position.y-=.19
	shrine.rotation.y=PI*.5
	add_child(shrine)
