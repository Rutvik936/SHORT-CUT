extends "res://scripts/chapters/jungle_terrain.gd"

const TEXTURES := "res://assets/ui/menu/environment/textures/"
const BIKE_LAYER := 15
const LENGTH := 430
const STEP := 5
# Each rectangle meets its neighbour edge to edge. Only the road mouth is open.
const PASSAGES := [
	Rect2(-48,-407.8,41.8,3.6), Rect2(-48,-404.2,3.6,21.2),
	Rect2(-53,-383,12,10), Rect2(-20,-417,3.6,9.2), Rect2(-27,-428,16,11)
]
# Clockwise perimeter, starting on the north jamb of the entrance.
const OUTLINE := [
	Vector2(-6.2,-407.8),Vector2(-16.4,-407.8),Vector2(-16.4,-417),Vector2(-11,-417),
	Vector2(-11,-428),Vector2(-27,-428),Vector2(-27,-417),Vector2(-20,-417),
	Vector2(-20,-407.8),Vector2(-48,-407.8),Vector2(-48,-383),Vector2(-53,-383),
	Vector2(-53,-373),Vector2(-41,-373),Vector2(-41,-383),Vector2(-44.4,-383),
	Vector2(-44.4,-404.2),Vector2(-6.2,-404.2)
]

@export var baked_geometry: PackedScene
var stations: PackedVector3Array
var distances: PackedFloat32Array


func _ready() -> void:
	_walkable = [ROAD] + PASSAGES
	for depth in range(0, LENGTH + 1, STEP):
		var envelope := smoothstep(5.0, 50.0, depth) * (1.0 - smoothstep(335.0, 380.0, depth))
		var point := Vector3(5.0 * sin(depth * 0.032), 1.3 * sin(depth * 0.024), -depth)
		point.x *= envelope
		point.y *= envelope
		distances.append(0.0 if stations.is_empty() else distances[-1] + point.distance_to(stations[-1]))
		stations.append(point)
	# Keep the authored 430 m length measured along the curved centreline.
	var correction := (distances[-1] - LENGTH) / 50.0
	for index in range(10, stations.size()):
		stations[index].z += correction * clampf((index - 10) * STEP, 0.0, 50.0)
		distances[index] = distances[index - 1] + stations[index - 1].distance_to(stations[index])
	if baked_geometry != null:
		var geometry := baked_geometry.instantiate()
		add_child(geometry)
		for body in geometry.get_children():
			if body.is_in_group("jungle_support"):
				_ground.append(body)
		for area in PASSAGES:
			_sample_floor(area)
		for point in stations:
			_recovery_points.append(point + Vector3.RIGHT * 2.0)
			_recovery_points.append(point + Vector3.LEFT * 2.0)
		return
	_build_environment()


func route_distance(point: Vector3) -> float:
	var best := INF
	var result := 0.0
	point.y = 0.0
	for index in range(stations.size() - 1):
		var a := stations[index]
		var b := stations[index + 1]
		a.y = 0.0
		b.y = 0.0
		var along := b - a
		var fraction := clampf((point - a).dot(along) / along.length_squared(), 0.0, 1.0)
		var distance := point.distance_squared_to(a + along * fraction)
		if distance < best:
			best = distance
			result = lerpf(distances[index], distances[index + 1], fraction)
	return result


func contains_ground(point: Vector3) -> bool:
	var local := to_local(point)
	var road := _centre(-local.z)
	if local.z <= 0.0 and local.z >= stations[-1].z and absf(local.x - road.x) < 6.25:
		return true
	for area: Rect2 in PASSAGES:
		if area.has_point(Vector2(local.x, local.z)):
			return true
	return false


func _centre(depth: float) -> Vector3:
	for index in range(stations.size() - 1):
		if depth <= -stations[index + 1].z:
			var a := stations[index]
			var b := stations[index + 1]
			return a.lerp(b, clampf(inverse_lerp(a.z, b.z, -depth), 0.0, 1.0))
	return stations[-1]


func _sample_floor(area: Rect2) -> void:
	for x in range(ceili(area.position.x + 1.0), floori(area.end.x), 2):
		for z in range(ceili(area.position.y + 1.0), floori(area.end.y), 2):
			_recovery_points.append(Vector3(x, 0, z))


func _build_environment() -> void:
	var soil := _textured("res://assets/environments/tapri/grass_ground.jpg", Color(0.45, 0.50, 0.34))
	soil.uv1_triplanar = true
	soil.uv1_world_triplanar = true
	soil.uv1_scale = Vector3.ONE * 0.35
	var asphalt := preload("res://assets/environments/forest_asphalt.tres")
	var bark := _textured(TEXTURES + "island_tree_01_diff_1k.jpg", Color(0.51, 0.42, 0.34))
	_ribbon("RoadFoundation", -6.25, 6.25, 0.0, soil, true)
	_ribbon("Asphalt", -3.95, 3.95, 0.028, asphalt)
	_ribbon("EastForestFloor", 6.25, 61.0, -0.17, soil)
	_ribbon("WestForestFloor", -61.0, -6.25, -0.17, soil)
	for area: Rect2 in PASSAGES:
		var center := area.get_center()
		var floor_body := _box(Vector3(center.x, -0.2, center.y), Vector3(area.size.x, 0.4, area.size.y), soil)
		_support(floor_body)
		_sample_floor(area)
	# The outer foliage ring extends past the playable road cap.
	_box(Vector3(-32,-0.15,stations[-1].z-6.0),Vector3(59,0.23,12),soil,false)
	for i in range(stations.size() - 1):
		var a := stations[i]
		var b := stations[i + 1]
		_wall(a + Vector3.RIGHT * 6.2, b + Vector3.RIGHT * 6.2)
		if b.z >= -404.2 or a.z <= -407.8:
			_wall(a + Vector3.LEFT * 6.2, b + Vector3.LEFT * 6.2)
		else:
			if a.z > -404.2:
				_wall(a + Vector3.LEFT * 6.2, Vector3(-6.2, 0, -404.2))
			if b.z < -407.8:
				_wall(Vector3(-6.2, 0, -407.8), b + Vector3.LEFT * 6.2)
	var end := stations[-1]
	_wall(end + Vector3.LEFT * 6.25, end + Vector3.RIGHT * 6.25)
	_wall(Vector3(-6.2, 0, -404.2), Vector3(-6.2, 0, -407.8), true)
	for i in range(OUTLINE.size()-1):
		var a: Vector2 = OUTLINE[i]
		var b: Vector2 = OUTLINE[i+1]
		_wall(Vector3(a.x,0,a.y),Vector3(b.x,0,b.y))
	_vegetation(bark)
	_build_vehicle()
	_build_jeep_trail(jeep_trail(),"JeepFootTrail")
	var spur := Curve3D.new()
	spur.add_point(Vector3(-18.2,0,-406))
	spur.add_point(Vector3(-18.2,0,-422))
	_build_jeep_trail(spur,"ClearingTrail")


func _support(body: StaticBody3D) -> void:
	body.add_to_group("jungle_support", true)
	_ground.append(body)


func _ribbon(label: String, left: float, right: float, height: float, material: Material, solid := false, first := 0) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	var columns := 12 if right - left > 30.0 else 1
	for index in range(first, stations.size() - 1):
		for column in columns:
			var x0 := lerpf(left, right, float(column) / columns)
			var x1 := lerpf(left, right, float(column + 1) / columns)
			for corner: Vector2i in [Vector2i(0,0), Vector2i(1,1), Vector2i(1,0), Vector2i(0,0), Vector2i(0,1), Vector2i(1,1)]:
				var point := stations[index + corner.y]
				var offset := x0 if corner.x == 0 else x1
				point.x += offset
				point.y += height + _bank_height(point.z, offset)
				surface.set_uv(Vector2(point.x, point.z) * 0.35)
				surface.add_vertex(point)
	surface.generate_normals()
	var model := MeshInstance3D.new()
	model.name = label
	model.mesh = surface.commit()
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if solid:
		var body := StaticBody3D.new()
		body.name = "RoadCollision"
		var collider := CollisionShape3D.new()
		collider.shape = model.mesh.create_trimesh_shape()
		body.add_child(collider)
		collider.owner = body
		add_child(body)
		_support(body)
		body.add_to_group("recovery_road", true)
		var path := Path3D.new()
		path.name = "RecoveryCenterline"
		path.curve = Curve3D.new()
		for point in stations.slice(first):
			path.curve.add_point(point)
		body.add_child(path)
	add_child(model)


func _bank_height(z: float, offset: float) -> float:
	var distance := absf(offset)
	if distance <= 6.25:
		return 0.0
	if offset < 0.0 and z < -365 and z > -440:
		return 0.14
	return smoothstep(6.25, 30.0, distance) * (2.3 + 0.9 * sin(z * 0.13 + offset * 0.7))


func _wall(a: Vector3, b: Vector3, bike_only := false) -> void:
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.30, 5.0, a.distance_to(b) + 0.38)
	collision.shape = box
	wall.position = (a + b) * 0.5 + Vector3.UP * 2.0
	wall.rotation.y = atan2(b.x - a.x, b.z - a.z)
	wall.collision_layer = (1 << (BIKE_LAYER - 1)) if bike_only else 1
	wall.collision_mask = 0
	wall.add_child(collision)
	add_child(wall)


func _textured(path: String, tint: Color) -> StandardMaterial3D:
	var material := _material(tint)
	material.albedo_texture = load(path)
	return material


func _cutout(path: String, tint: Color) -> StandardMaterial3D:
	var material := _textured(path, tint)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.48
	return material

func _vegetation(bark: Material) -> void:
	var templates := preload("res://scenes/chapters/tapri_forest.scn").instantiate()
	var grass := _cutout("res://assets/environments/tapri/short_grass.png", Color(0.46, 0.50, 0.29))
	var fern := _cutout(TEXTURES + "fern_02_diff_1k_cutout.png", Color(0.42, 0.51, 0.31))
	var trunk := CylinderMesh.new()
	trunk.radial_segments = 6
	trunk.rings = 0
	trunk.top_radius = 0.26
	trunk.bottom_radius = 0.56
	trunk.height = 1.0
	trunk.material = bark
	var rock := SphereMesh.new()
	rock.radial_segments = 6
	rock.rings = 3
	rock.material = _textured(TEXTURES + "forest_floor_diff_1k.jpg", Color(0.34, 0.32, 0.30))
	var understory := templates.find_child("Deep understory", true, false) as MultiMeshInstance3D
	var meshes: Array[Mesh] = [trunk, understory.multimesh.mesh, _cards(grass), _cards(fern), rock]
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://assets/shaders/jungle_moss_bark.gdshader")
	wood.set_shader_parameter("bark", load(TEXTURES + "island_tree_01_diff_1k.jpg"))
	var variants := {}
	for batch: MultiMeshInstance3D in templates.find_children("*", "MultiMeshInstance3D", true, false):
		var source := batch.multimesh.mesh
		if source.resource_name.begins_with("Broadleaf ") and not variants.has(source.resource_name):
			var tree: ArrayMesh = source.duplicate()
			tree.surface_set_material(0, wood)
			var leaves: Material = tree.surface_get_material(1).duplicate()
			if leaves is StandardMaterial3D:
				leaves.albedo_color *= Color(0.78,0.89,0.72)
			tree.surface_set_material(1, leaves)
			variants[source.resource_name] = tree
	templates.free()
	var labels: Array[String] = ["Branches","Canopy","Grass","Ferns","Rocks"]
	for i in range(1,6):
		for detail in ["near","LOD"]:
			var key := "Broadleaf %d %s" % [i, detail]
			meshes.append(variants[key])
			labels.append(key)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5814
	var verge_noise := FastNoiseLite.new()
	verge_noise.frequency = 0.29
	verge_noise.seed = 724
	var fringe := RandomNumberGenerator.new()
	fringe.seed = 514
	var clearing_rng := RandomNumberGenerator.new()
	clearing_rng.seed = 9732
	var leaf := _cutout(TEXTURES+"shrub_01_diff_1k_cutout.png",Color(0.33,0.45,0.28))
	var backdrop := _cards(leaf)
	for start in range(0, LENGTH, 35):
		for side in [-1, 1]:
			var batches := []
			for mesh in meshes:
				batches.append([])
			for depth in range(start + 2, mini(start + 35, LENGTH), 4):
				for row in 2:
					var d := depth + rng.randf_range(-1.5, 1.5)
					var offset: float = side * (7.7 + row * 4.7 + rng.randf_range(-0.65, 1.9))
					var centre := _centre(d)
					var p := Vector3(centre.x + offset, centre.y - 0.17 + _bank_height(-d, offset), -d)
					if _reserved(p, 2.0):
						continue
					var stretch := rng.randf_range(1.18,1.68)
					var size := Vector3(stretch,rng.randf_range(1.1,1.78),stretch)
					var yaw := rng.randf_range(0.0,TAU)
					var slot := 5 + 2 * rng.randi_range(0,4)
					_place(batches[slot], p, size, yaw)
					_place(batches[slot+1], p, size, yaw)
					if _reserved(p, 3.0):
						continue
					if row == 1:
						_place(batches[1], p, Vector3(1.72,1.54,1.72), yaw)
					else:
						_place(batches[1], p, Vector3(1.02,0.78,1.02), yaw)
				for patch in 12:
					var off: float = side * rng.randf_range(5.35, 15.0)
					var c := _centre(depth)
					var base := Vector3(c.x + off, c.y + _bank_height(c.z, off) - (0.17 if absf(off) > 6.25 else 0.0), c.z)
					base.z += rng.randf_range(-1.7, 1.7)
					if _reserved(base, 1.1):
						continue
					var size := rng.randf_range(0.28, 0.74)
					var tuft := base
					var shift := verge_noise.get_noise_2d(base.x,base.z) * 2.4
					tuft.x += side * shift
					if _reserved(tuft,1.08):
						tuft.x = base.x
					var ground := _centre(-tuft.z)
					var lateral := tuft.x-ground.x
					tuft.y = ground.y + _bank_height(tuft.z,lateral) - (0.17 if absf(lateral)>6.25 else 0.0)
					_place(batches[2], tuft + Vector3.UP * size * 0.35, Vector3(size * 1.7, size, size * 1.7), rng.randf() * TAU)
					if patch % 3 == 0:
						_place(batches[3], base + Vector3.UP * 0.40, Vector3(1.50, 0.90, 1.50), rng.randf() * TAU)
					if patch == 0:
						_place(batches[4], base, Vector3(1.5, 0.68, 0.9), rng.randf() * TAU)
						_place(batches[0], base + Vector3.UP * 0.07, Vector3(0.25, 1.7, 0.25), rng.randf() * TAU, 1.48)
			if side == -1 and start == 385:
				var edges_rng := RandomNumberGenerator.new()
				edges_rng.seed = 71811
				var planted: Array[Vector2] = []
				for i in range(OUTLINE.size()-1):
					var a: Vector2 = OUTLINE[i]
					var b: Vector2 = OUTLINE[i+1]
					var along := (b-a).normalized()
					var outward := Vector2(-along.y,along.x)
					# Break up the ground silhouette at the perimeter without filling the clearing.
					var tufts := ceili(a.distance_to(b)/0.95)
					for j in tufts:
						var xy := a.lerp(b,(j+fringe.randf_range(0.1,0.9))/tufts)
						var drift := verge_noise.get_noise_2d(xy.x,xy.y)*1.15+fringe.randf_range(-0.34,0.34)
						var edge := xy+outward*clampf(drift,-0.62,1.15)
						# Keep the trail intact. Scatter only the two clearing rims
						# over broken arcs, with open centres and clear approaches.
						for clearing: Rect2 in [PASSAGES[2],PASSAGES[4]]:
							if not clearing.grow(0.01).has_point(xy): continue
							var origin := clearing.get_center()
							var radius := clearing.size*0.5
							var radial := ((xy-origin)/radius).normalized()
							var arc := radial.rotated(clearing_rng.randf_range(-0.14,0.14))
							var noise := verge_noise.get_noise_2d(xy.x*0.65,xy.y*0.65)
							var reach := clampf(0.89+noise*0.37+clearing_rng.randf_range(-0.19,0.25),0.60,1.18)
							var candidate := origin+arc*radius*reach
							var approach := Vector2(-46.2,-383) if clearing==PASSAGES[2] else Vector2(-18.2,-417)
							if absf(candidate.x-approach.x)<1.45 and absf(candidate.y-approach.y)<3.4:
								candidate.x = approach.x + (1.55 if xy.x>approach.x else -1.55)
							edge = candidate
							drift = (reach-0.92)*2.2
							break
						var verge := Vector3(edge.x,0.12,edge.y)
						if absf(verge.x)>6.6:
							_place(batches[2],verge,Vector3(1.1,0.44,1.1)*clampf(1.0+drift*0.52,0.55,1.22),edges_rng.randf()*TAU)
						var outside := xy+outward*edges_rng.randf_range(1.25,1.85)
						var brush := Vector3(outside.x,-0.04,outside.y)
						if absf(brush.x)>7.0 and not _reserved(brush,1.15):
							_place(batches[1],brush,Vector3(0.92,edges_rng.randf_range(0.54,0.99),0.92),edges_rng.randf()*TAU)
					for row in 2:
						var steps := maxi(1,ceili(a.distance_to(b)/3.8))
						for j in steps:
							var xy := a.lerp(b,(j+edges_rng.randf_range(0.2,0.8))/steps)
							xy += outward*(2.2+row*3.6+edges_rng.randf_range(-0.4,0.5))
							var p := Vector3(xy.x,0,xy.y)
							if _reserved(p,0.9) or absf(p.x)<7.0:
								continue
							var crowded := false
							for other in planted:
								if xy.distance_squared_to(other)<7:
									crowded = true
									break
							if crowded: continue
							planted.append(xy)
							p.y = _centre(-p.z).y-0.17+_bank_height(p.z,p.x-_centre(-p.z).x)
							var slot := 5+2*edges_rng.randi_range(0,4)
							var size := Vector3.ONE*edges_rng.randf_range(1.15,1.58)
							var angle := edges_rng.randf()*TAU
							_place(batches[slot],p,size,angle)
							_place(batches[slot+1],p,size,angle)
							if not _reserved(p,2.4):
								_place(batches[1],p,Vector3(1.47,1.45,1.47),angle)
			var cover := []
			for d in range(start,mini(start+35,LENGTH),3):
				var centre := _centre(d)
				var x: float = side*fringe.randf_range(16.5,21.5)
				var p := centre+Vector3(x,_bank_height(centre.z,x)-0.17,0)
				if not _reserved(p,4.0):
					_cluster(cover,p,fringe)
			if side == -1 and start == 385:
				for i in range(OUTLINE.size()-1):
					var a: Vector2 = OUTLINE[i]
					var b: Vector2 = OUTLINE[i+1]
					var normal := Vector2(a.y-b.y,b.x-a.x).normalized()
					for j in range(0,int(a.distance_to(b)),3):
						var q := a.move_toward(b,j)+normal*fringe.randf_range(6.5,8.6)
						var p := Vector3(q.x,-0.05,q.y)
						if q.x < -10 and q.x > -60 and not _reserved(p,4.1):
							_cluster(cover,p,fringe)
			_background(self,cover,backdrop)
			for type in meshes.size():
				if batches[type].is_empty():
					continue
				var buffer := MultiMesh.new()
				buffer.transform_format = MultiMesh.TRANSFORM_3D
				buffer.mesh = meshes[type]
				buffer.instance_count = batches[type].size()
				for i in buffer.instance_count:
					buffer.set_instance_transform(i, batches[type][i])
				var instance := MultiMeshInstance3D.new()
				instance.name = labels[type] + str(start) + ("West" if side < 0 else "East")
				instance.multimesh = buffer
				instance.visibility_range_end = 55.0 if type >= 2 else 105.0
				if type >= 5:
					instance.visibility_range_begin = 32.0 if type % 2 == 0 else 0.0
					instance.visibility_range_end = 105.0 if type % 2 == 0 else 32.0
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(instance)


func _cluster(poses: Array, ground: Vector3, rng: RandomNumberGenerator) -> void:
	var h := rng.randf_range(4.2,8.6)
	var w := rng.randf_range(5.1,7.6)
	_place(poses,ground+Vector3.UP*h*0.43,Vector3(w,h,w),rng.randf()*TAU,rng.randf_range(-0.2,0.2))

func _background(parent: Node3D, poses: Array, mesh: Mesh) -> void:
	if poses.is_empty(): return
	var batch := MultiMeshInstance3D.new()
	batch.name = "DeepBrush"
	var buffer := MultiMesh.new()
	buffer.transform_format = MultiMesh.TRANSFORM_3D
	buffer.mesh = mesh
	buffer.instance_count = poses.size()
	for i in poses.size():
		buffer.set_instance_transform(i,poses[i])
	batch.multimesh = buffer
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.visibility_range_end = 72.0
	parent.add_child(batch,true)

func _reserved(p: Vector3, margin: float) -> bool:
	if absf(p.x - _centre(-p.z).x) < 4.05 + margin:
		return true
	for area: Rect2 in PASSAGES:
		if area.grow(margin).has_point(Vector2(p.x, p.z)):
			return true
	# Leave a narrow sightline through the trees to the abandoned headlamps.
	var sightline := Vector2(-1,-405) - Vector2(-48,-378)
	var offset := Vector2(p.x,p.z) - Vector2(-48,-378)
	return p.x > -46 and p.x < -5 and absf(offset.cross(sightline.normalized())) < 1.45 + margin


func _cards(material: Material) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	for angle in [0.0, PI / 3.0, 2.0 * PI / 3.0]:
		for uv: Vector2 in [Vector2(0,0), Vector2(1,0), Vector2(1,1), Vector2(0,0), Vector2(1,1), Vector2(0,1)]:
			surface.set_uv(uv)
			surface.add_vertex(Vector3(uv.x - 0.5, 0.5 - uv.y, 0).rotated(Vector3.UP, angle))
	surface.generate_normals()
	return surface.commit()


func _place(batch: Array, p: Vector3, size: Vector3, yaw: float, tilt := 0.0) -> void:
	batch.append(Transform3D(Basis.from_euler(Vector3(tilt, yaw, 0)).scaled_local(size), p))


func _build_vehicle() -> void:

	var marker: Marker3D = get_parent().get_node("Jeep")
	var jeep: Node3D = load("res://assets/environments/jungle_jeep/abandoned_4x4.glb").instantiate()
	jeep.name = "AbandonedJeep"
	jeep.position = marker.position + Vector3(0.25,0,0)
	jeep.rotation.y = -PI/2
	var enamel := ShaderMaterial.new()
	enamel.shader = preload("res://assets/environments/jungle_jeep/worn_enamel.gdshader")
	enamel.set_shader_parameter("enamel",preload("res://assets/environments/jungle_jeep/abandoned_4x4_paint.png"))
	for part: MeshInstance3D in jeep.find_children("*","MeshInstance3D",true,false):
		for index in part.mesh.get_surface_count():
			if part.mesh.surface_get_material(index).resource_name == "Chipped olive enamel":
				part.set_surface_override_material(index,enamel)
	add_child(jeep)
	var body := StaticBody3D.new()
	body.name = "JeepCollision"
	body.position = marker.position + Vector3(0,0.86,0)
	var collider := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(3.51,1.59,1.66)
	collider.shape = bounds
	body.add_child(collider)
	add_child(body)
	for side in [-1,1]:
		var lamp := SpotLight3D.new()
		lamp.name = "JeepHeadlight"
		lamp.position = marker.position + Vector3(1.75,0.90,side*0.59)
		lamp.rotation_degrees = Vector3(-5,-90,0)
		lamp.light_color = Color(1.0,0.88,0.69)
		lamp.light_energy = 1.95
		lamp.spot_range = 22.0
		lamp.spot_angle = 32.0
		lamp.shadow_enabled = false
		add_child(lamp)
	var spill := OmniLight3D.new()
	spill.name = "JeepReflectedLight"
	spill.position = marker.position + Vector3(2.3,1.35,0)
	spill.light_color = Color(0.95,0.85,0.68)
	spill.light_energy = 0.48
	spill.omni_range = 5.5
	add_child(spill)


func jeep_trail() -> Curve3D:
	var path := Curve3D.new()
	var points := PackedVector3Array([Vector3(-4.1,0,-406),Vector3(-18.2,0,-406),
		Vector3(-44.8,0,-406),Vector3(-46.2,0,-404.6),Vector3(-46.2,0,-384),
		Vector3(-44.6,0,-380.0)])
	for i in points.size():
		var tangent := (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()*1.4
		path.add_point(points[i],-tangent,tangent)
	path.bake_interval = 0.35
	return path


func _build_jeep_trail(path: Curve3D, label: String) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dirt := _textured(TEXTURES+"forest_floor_diff_1k.jpg",Color(0.40,0.38,0.29))
	dirt.roughness = 0.84
	surface.set_material(dirt)
	var points := path.get_baked_points()
	var edges := PackedVector3Array()
	for i in points.size():
		var tangent := (points[mini(i+1,points.size()-1)]-points[maxi(0,i-1)]).normalized()
		var lateral := tangent.cross(Vector3.UP)
		for side in [-1,1]:
			var v: Vector3 = points[i]+lateral*side*(0.62+0.09*sin(i*0.27+side)+0.045*cos(i*1.03-side))
			v.y = 0.019+0.007*sin(i*0.34+side)
			edges.append(v)
	for i in range(points.size()-1):
		for k in [0,1,2,1,3,2]:
			var v := edges[2*i+k]
			surface.set_uv(Vector2(v.x,v.z)*0.70)
			surface.add_vertex(v)
	dirt.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.generate_normals()
	var trail := MeshInstance3D.new()
	trail.name = label
	trail.mesh = surface.commit()
	add_child(trail)



