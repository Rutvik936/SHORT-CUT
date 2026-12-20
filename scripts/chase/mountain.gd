extends Node3D
## Coordinates in metres down the centreline, shared by warnings, hits and animation.
const LENGTH=4110 # 300 s at 13 m/s, plus entry variation and coasting room.
const STEP=5
var wear=preload("res://scripts/chase/road_wear.gd").new()
var ground
var road
var wet=[]
var west=[]
var trunks=[[],[]]
var brush=[]
var swaying=[]
var cell=-1
var rng=RandomNumberGenerator.new()

func station(depth:float)->int:
	return clampi(ground.distances.bsearch(depth)-1,0,ground.distances.size()-2)

func point(depth:float,x:=0.,h:=0.)->Vector3:
	var i=station(depth)
	var a=inverse_lerp(ground.distances[i],ground.distances[i+1],depth)
	return ground.stations[i].lerp(ground.stations[i+1],a)+Vector3(x,h,0)

func depth_at(local:Vector3)->float:
	var i=ground.stations.size()-1
	var k=0
	while i-k>1:
		var mid=(i+k)>>1
		if ground.stations[mid].z>local.z:k=mid
		else:i=mid
	return lerpf(ground.distances[k],ground.distances[i],inverse_lerp(ground.stations[k].z,ground.stations[i].z,local.z))

func build(grove):
	road=grove
	ground=road.ground
	rng.seed=17254
	var first=ground.stations.size()-1
	var start=ground.stations[first]
	# Relocate only the old end cap. Keep the reveal's original grove and actors.
	var cap
	for child in ground.get_children():
		if child is StaticBody3D and child.position.distance_to(start+Vector3.UP*2.)<.05:cap=child
	for i in range(STEP,LENGTH+1,STEP):
		var fade=smoothstep(0.,72.,i)
		var x=fade*(7.*sin(i*.014)+2.4*sin(i*.031+.86))
		var y=fade*(i*.012+2.85*sin(i*.012)+.77*sin(i*.047))
		var at=start+Vector3(x,y,-i)
		var prev=ground.stations[-1]
		ground.distances.append(ground.distances[-1]+prev.distance_to(at))
		ground.stations.append(at)
		ground._recovery_points.append(at)
		if i%15==0:
			for s in [-1.,1.]:
				var off=Vector3.RIGHT*s*5.13
				ground._wall(ground.stations[-4]+off,at+off)
				if s<0.:west.append(ground.get_child(-1))
	cap.position=ground.stations[-1]+Vector3.UP*2.
	for child in ground.get_children():
		if child.name in ["ChaseAsphalt","ChaseVerge"]:
			var mat=child.get_active_material(0).duplicate()
			child.material_override=mat
			wet.append([mat,mat.roughness,mat.albedo_color])
	var soil=ground.get_node("ChaseVerge").material_override
	var surface=ground.get_node("ChaseAsphalt").material_override
	ground._ribbon("PassVerge",-6.25,6.25,0.,soil,true,first)
	ground._ribbon("PassAsphalt",-3.95,3.95,.028,surface,false,first)
	wear.build(self,first)
	for s in [-1.,1.]:
		ground._ribbon("PassSlope",minf(6.25*s,42.*s),maxf(6.25*s,42.*s),-.09,soil,false,first)
	for n in road.trees.size():
		var p=road.trees[n]
		trunks[1].append(Vector2(depth_at(p),p.x))
	# Include the original irregular west row in the same contact table.
	for child in road.get_children():
		if not child is MultiMeshInstance3D:continue
		var mesh=child.multimesh
		if mesh.mesh not in [road.models["Broadleaf 1 near"],road.models["Broadleaf 2 near"],road.models["Broadleaf 3 near"],road.models["Broadleaf 4 near"],road.models["Broadleaf 5 near"]]:continue
		for j in mesh.instance_count:
			var p=mesh.get_instance_transform(j).origin
			if p.x<0:trunks[0].append(Vector2(depth_at(p),p.x))
	for child in road.get_children():
		if child is MultiMeshInstance3D and child.multimesh.mesh in [road.models.Ferns,road.models.Canopy]:
			brush.append([child,depth_at(child.get_aabb().get_center())])
	for n in range(first,ground.stations.size()-1,6):
		_section(n)
	for row in trunks:row.sort()

func rain(amount):
	for pair in wet:
		pair[0].roughness=lerpf(pair[1],.49,amount)
		pair[0].albedo_color=pair[2].lerp(pair[2]*Color(.81,.87,.93),amount)

func _section(n):
	var poses={}
	var start=ground.distances[n]
	var length=ground.distances[n+6]-start
	for side in [-1.,1.]:
		for j in 6:
			var d=start+(j+rng.randf_range(.2,.8))*length/6.
			var x=side*rng.randf_range(5.69,6.93)
			trunks[int(side>0)].append(Vector2(d,x))
			var slot="Broadleaf %d "%rng.randi_range(1,5)
			var radius=rng.randf_range(.95,1.39)
			var basis=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(radius,rng.randf_range(1.13,1.68),radius))
			var tr=Transform3D(basis,point(d,x,-.12))
			for lod in ["near","LOD"]:
				var key=slot+lod
				if not poses.has(key):poses[key]=[]
				poses[key].append([tr,-1])
		var crag=sin(start*.021)*side>.28
		var counts={"Ferns":33,"Branches":9,"Grass":114,"Canopy":22,"Rocks":16 if crag else 6,"DeepBrush":13}
		for key in counts:
			if not road.models.has(key):continue
			if not poses.has(key):poses[key]=[]
			for j in counts[key]:
				var d=start+rng.randf()*length
				var x=side*rng.randf_range(4.65,9.)
				var tilt=0.
				var size=Vector3.ONE
				var y=0.
				match key:
					"Ferns":
						size=Vector3(1.65,1.,1.62)*rng.randf_range(.7,1.48)
						y=.38*size.y
					"Grass":
						x=side*rng.randf_range(4.17,7.7)
						size=Vector3(1.45,1.,1.44)*rng.randf_range(.23,.58)
						y=size.y*.39
					"Branches":
						size=Vector3(.15,1.21,.2)
						tilt=1.5
						y=.066
						x+=side
					"Rocks":
						size=Vector3(1.05,.71,.88)*rng.randf_range(.32,1.28)
						if crag and j%2==0:
							x=side*rng.randf_range(9.,15.)
							size=Vector3(3.7,4.2,4.8)*rng.randf_range(.51,1.37)
					"Canopy":
						x=side*rng.randf_range(6.5,12.)
						size=Vector3.ONE*rng.randf_range(.86,1.74)
					"DeepBrush":
						x=side*rng.randf_range(12.,20.)
						size=Vector3(11,11,11)*rng.randf_range(.78,1.12)
						y=4.5
				var p=point(d,x,y)
				if abs(x)>6.25:p.y+=ground._bank_height(p.z,x)-.09
				var basis=Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,tilt)*Basis.from_scale(size)
				poses[key].append([Transform3D(basis,p),-1])
	for key in poses:
		var far=78. if "LOD" in key or key in ["Canopy","DeepBrush"] else (31. if "near" in key else 45.)
		road._batch(key,poses[key],31. if "LOD" in key else 0.,far)
		if key in ["Ferns","Canopy"]:brush.append([road.get_child(-1),start+15.])

func wind(d,clock,intensity):
	var next=floori(d/12.)
	if next!=cell:
		for node in swaying:node.position=Vector3.ZERO
		swaying.clear()
		for entry in brush:
			if absf(d-entry[1])<46.:swaying.append(entry[0])
		cell=next
	var phase=clock*3.
	for i in swaying.size():
		var offset=.034*sin(phase+i*.86)+.018*cos(phase*1.74-i)
		swaying[i].position.x=offset*intensity
