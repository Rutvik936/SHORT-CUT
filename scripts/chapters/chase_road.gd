extends Node3D
## Append to the baked end station without altering the Jeep or the CP1 route.
@export_range(180,600,20) var metres := 300
@export_range(4.,6.,.1) var spacing := 5.
@onready var ground = $"../../Terrain"
var barrier: StaticBody3D
var trees: Array[Vector3] = []
var contact := {}
var models := {}
var rng := RandomNumberGenerator.new()

func _ready():
	var baked = ground.get_node("RoadCollision/..") if ground.has_node("RoadCollision") else ground.get_child(0)
	var end: Vector3 = ground.stations[-1]
	for child in baked.get_children():
		if child is StaticBody3D and child.position.distance_to(end+Vector3.UP*2.)<.05:
			barrier=child
		if child is MultiMeshInstance3D:
			var label=child.name.get_slice("0West",0)
			if "0West" in child.name or child.name=="DeepBrush":
				models[label]=child.multimesh.mesh
	assert(barrier!=null)
	var first: int = ground.stations.size()-1
	for i in range(5,metres+1,5):
		ground.stations.append(end+Vector3.FORWARD*i)
		ground.distances.append(ground.distances[-1]+5.)
		ground._recovery_points.append(ground.stations[-1])
	var soil=baked.get_node("RoadFoundation").get_active_material(0)
	ground._ribbon("ChaseVerge",-6.25,6.25,0.,soil,true,first)
	ground._ribbon("ChaseAsphalt",-3.95,3.95,.028,baked.get_node("Asphalt").get_active_material(0),false,first)
	var far:Vector3=ground.stations[-1]
	for s in [-1.,1.]:
		ground._ribbon("ChaseBank",minf(s*6.25,s*42.),maxf(s*6.25,s*42.),-.17,soil,false,first)
		var offset=Vector3.RIGHT*s*6.2
		ground._wall(end+offset,far+offset)
	ground._wall(far+Vector3.LEFT*6.25,far+Vector3.RIGHT*6.25)
	rng.seed=36828
	for i in floori(metres/spacing):
		trees.append(end+Vector3(rng.randf_range(5.61,6.03),0,-(i+.5)*spacing))
	for start in range(0,metres,20):
		for side in [-1.,1.]:
			_grove(end,start,side)

func _grove(end:Vector3,start:int,side:float):
	var sets={}
	for i in trees.size():
		var depth=end.z-trees[i].z
		if depth<start or depth>=start+20:continue
		var p=trees[i] if side>0 else Vector3(-rng.randf_range(5.7,7.1),0,trees[i].z+rng.randf_range(-1.6,1.6))
		var slot="Broadleaf %d "%rng.randi_range(1,5)
		var pose=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(1.26,rng.randf_range(1.17,1.57),1.26)),p)
		for lod in ["near","LOD"]:
			var key=slot+lod
			if not sets.has(key): sets[key]=[]
			sets[key].append([pose,i if side>0 and lod=="near" else -1])
	for key in sets:
		_batch(key,sets[key],25. if "LOD" in key else 0.,25. if "near" in key else 77.)
	for key in ["Canopy","Ferns","Grass","Rocks","Branches","DeepBrush"]:
		if not models.has(key):continue
		var group=[]
		var count={"Canopy":18,"Ferns":23,"Grass":88,"Rocks":5,"Branches":5,"DeepBrush":9}[key]
		for j in count:
			var p=end+Vector3(side*rng.randf_range(5.65,10.),0,-start-rng.randf()*20.)
			var size=Vector3.ONE
			var tilt=0.
			match key:
				"Grass":
					p.x=side*rng.randf_range(4.52,8.)
					size=Vector3(1.55,1.,1.55)*rng.randf_range(.26,.58)
					p.y=size.y*.4
				"Ferns":
					size=Vector3(1.5,.87,1.5)
					p.y=.38
				"Canopy":
					p.x=side*rng.randf_range(7.1,13.6)
					size=Vector3.ONE*rng.randf_range(.75,1.67)
				"DeepBrush":
					p.x=side*rng.randf_range(13.,18.)
					size=Vector3(10.,9.,10.)
					p.y=3.8
				"Rocks":size=Vector3(1.18,.68,.93)
				"Branches":
					tilt=1.48
					size=Vector3(.21,1.6,.23)
					p.y=.07
			if absf(p.x)>6.25:p.y+=ground._bank_height(p.z,p.x)-.17
			var basis=Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,tilt)*Basis.from_scale(size)
			group.append([Transform3D(basis,p),-1])
		_batch(key,group,0.,72. if key in ["Canopy","DeepBrush"] else 40.)

func _batch(key,entries,near_limit,far_limit):
	var batch=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=models[key]
	mm.instance_count=entries.size()
	for i in entries.size():
		var e=entries[i]
		mm.set_instance_transform(i,e[0])
		if e[1]>=0:contact[e[1]]=[mm,i,e[0]]
	batch.multimesh=mm
	batch.visibility_range_begin=near_limit
	batch.visibility_range_end=far_limit
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)

func shake(index:int,age:float):
	if not contact.has(index):return
	var entry=contact[index]
	var tr:Transform3D=entry[2]
	if age>=0. and age<.8:
		tr.basis=Basis(Vector3.RIGHT,.024*sin(age*25.)*exp(-5.*age))*tr.basis
	entry[0].set_instance_transform(entry[1],tr)

