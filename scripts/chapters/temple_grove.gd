extends Node3D
## Static render batches only. The original cover shapes and hiding areas own physics.
const PLANTS = preload("res://assets/temple/sanctuary/grove.res")
var verge := Node3D.new()
var rear := Node3D.new()
var entrance := Node3D.new()
var batches := {}
var rng := RandomNumberGenerator.new()

func _plant(group: Node3D, species: String, p: Vector3, size: Vector3, angle := -1.) -> void:
	if not batches.has(group):
		batches[group] = {}
	if not batches[group].has(species):
		batches[group][species] = []
	var yaw := rng.randf()*TAU if angle < 0. else angle
	# Replace the oversized strips closest to the gate while retaining the old seed.
	if group==entrance and absf(p.x)<5.4 and p.z>=11.9:
		if size.x>=4. or (species in ["Broadleaf 3 near","Verge"] and size.x>1.5):return
	batches[group][species].append(Transform3D(Basis(Vector3.UP,yaw).scaled_local(size),p))

func _edge(group: Node3D, p: Vector3, i: int) -> void:
	var scale_factor := rng.randf_range(1.04,1.42)
	if group == entrance:
		_plant(group,"Broadleaf 3 near",p,Vector3.ONE*1.52)
	else:
		_plant(group,"Broadleaf 4 LOD",p,Vector3.ONE*scale_factor)
	_plant(group,"DeepBrush",p+Vector3.UP*2.42,Vector3(6.6,6.1,6.6))
	_plant(group,"Ferns",p+Vector3.UP*1.1,Vector3(4.5,2.7,4.5))
	_plant(group,"Canopy",p+Vector3.UP*5.25,Vector3(2.42,1.42,2.42))
	if i%2 == 0:
		_plant(group,"Rocks",p+Vector3.UP*.43,Vector3(2.4,1.75,2.3))
		_plant(group,"Verge",p,Vector3(1.74,1.55,1.74))

# Close approach dressing uses the forest trail palette, independent of the
# courtyard seed. Keep the centre clear for the visitor and the existing rush.
func _dress_gate(approach) -> void:
	var escape=get_node("../../TempleEscape")
	# Local moonlight at the edge of the canopy, matching the forest night key.
	var moon:=OmniLight3D.new()
	moon.name="CanopyBounce"
	moon.position=Vector3(1.05,3.28,7.12)
	moon.light_color=Color(.57,.72,.91)
	moon.light_energy=1.12
	moon.omni_range=8.8
	moon.omni_attenuation=.77
	moon.light_specular=.12
	moon.shadow_enabled=false
	entrance.add_child(moon)
	for side in [-1.,1.]:
		for i in 24:
			var z:=rng.randf_range(8.19,11.08)
			var x:float=side*rng.randf_range(.72,2.52)
			var y:float=escape._approach_level(x-19.,z-1597.25)-16.
			var h:=rng.randf_range(.17,.44)
			_plant(entrance,"Grass",Vector3(x,y+h*.40,z),Vector3(2.,1.,1.8)*h)
			if i%2==0:
				_plant(entrance,"Ferns",Vector3(x,y+.18,z),Vector3(.81,.51,.83))
			if i%4==0:
				_plant(entrance,"Rocks",Vector3(x,y+.016,z),Vector3(.33,.23,.38)*rng.randf_range(.67,1.53))
		for i in 4:
			var p:=Vector3(side*(1.51+i*.58),0.,10.43+rng.randf_range(-.46,.56))
			p.y=escape._approach_level(p.x-19.,p.z-1597.25)-16.
			_plant(entrance,"DeepBrush",p+Vector3.UP*.51,Vector3(1.31,1.19,1.25))
	# Break up the silhouette of the existing cover rock.
	for k in 6:
		var p:=Vector3(-1.68+.24*k,0,9.07+.125*k)
		p.y=escape._approach_level(p.x-19.,p.z-1597.25)-16.
		_plant(entrance,"Ferns",p+Vector3.UP*.32,Vector3(.95,.91,.95))
		_plant(entrance,"DeepBrush",p+Vector3.UP*.36,Vector3.ONE*rng.randf_range(.81,1.1))
	# Two staggered bands on the existing descent.
	for row in 2:
		for i in range(-3,4):
			var x:=i*1.65+(.59 if row else -.31)+rng.randf_range(-.32,.32)
			var z:=12.56+row*2.8+rng.randf_range(-.47,.47)
			var base:=Vector3(x,approach.ghat.grade(Vector2(x-19.,z-1597.25))-16.,z)
			if (i+row)%2==0:
				_plant(entrance,"Broadleaf 3 near",base,Vector3(.92,1.11,.92))
			_plant(entrance,"Canopy",base+Vector3.UP*rng.randf_range(1.2,2.),Vector3(.74,.95,.72))
			_plant(entrance,"DeepBrush",base+Vector3.UP*1.04,Vector3(1.92,1.96,1.92))
			_plant(entrance,"Ferns",base+Vector3.UP*.47,Vector3(1.61,1.26,1.78))
	# Fill the line of sight above the dipping trail in the close-up.
	for i in range(-1,2):
		_plant(entrance,"DeepBrush",Vector3(i*.96+.7,1.13,13.24),Vector3(2.15,2.45,2.04))
	for i in 73:
		var x:=rng.randf_range(-1.79,1.79)
		var z:=rng.randf_range(8.12,11.06)
		var y:float=escape._approach_level(x-19.,z-1597.25)-16.
		_plant(entrance,"Litter",Vector3(x,y+.012,z),Vector3(.68,1.,1.)*rng.randf_range(.23,.56))
		var leaves:Array=batches[entrance]["Litter"]
		var pitch:float=atan((y+16.-escape._approach_level(x-19.,z-1597.20))/.05)
		leaves[-1].basis=Basis(Vector3.RIGHT,pitch)*leaves[-1].basis

func _gate_material(key:String,mesh:Mesh) -> Material:
	if key=="Rocks":
		var stone:=ShaderMaterial.new()
		stone.shader=preload("res://scripts/forest5/ground.gdshader")
		stone.set_shader_parameter("stone",true)
		stone.set_shader_parameter("floor_map",preload("res://assets/ui/menu/environment/textures/forest_floor_diff_1k.jpg"))
		stone.set_shader_parameter("grass",preload("res://assets/environments/tapri/grass_ground.jpg"))
		stone.set_shader_parameter("mineral",preload("res://assets/ui/menu/environment/textures/asphalt_track_diff_1k.jpg"))
		stone.set_shader_parameter("basalt_map",preload("res://assets/forest5/basalt.res"))
		return stone
	if key not in ["DeepBrush","Ferns","Canopy","Grass"]:return null
	var mat:StandardMaterial3D=mesh.surface_get_material(0).duplicate()
	if key=="DeepBrush":
		mat.albedo_texture=preload("res://assets/environments/tapri/broadleaf_clusters.png")
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold=.43
	mat.albedo_color=Color(.55,.76,.57)
	mat.metallic_specular=.05
	# Soft reflected sky on the cutout surfaces, as on the damp trail.
	mat.emission_enabled=true
	mat.emission_texture=mat.albedo_texture
	mat.emission=Color(.12,.18,.20)
	mat.emission_energy_multiplier=.067 if key in ["Ferns","Grass"] else .046
	return mat

func build(approach) -> void:
	rng.seed = 62501
	entrance.name = "DoorwaySightline"
	verge.name = "CourtyardSides"
	rear.name = "BehindSanctum"
	for group in [entrance,verge,rear]:
		add_child(group)
	# Replace the visual children of the existing approach shapes in place.
	for node in approach.ghat.terrain.get_children():
		var visual = node.get_child(0) if node is StaticBody3D and node.get_child_count() else node
		if not visual is MeshInstance3D or not visual.mesh is BoxMesh:
			continue
		var p := to_local(visual.global_position)
		if absf(p.x)>9. or p.z<2. or p.z>12.:
			continue
		var size: Vector3 = visual.mesh.size
		if size.is_equal_approx(Vector3(2.,1.9,2.2)):
			_plant(entrance,"Rocks",p-Vector3.UP*.16,Vector3(2.52,2.45,2.75))
		elif size.is_equal_approx(Vector3(.47,3.2,.46)):
			_plant(entrance,"Broadleaf 1 near",p-Vector3.UP*1.62,Vector3(1.43,1.27,1.43))
		elif not size.is_equal_approx(Vector3(2.1,1.65,2.)):
			continue
		visual.hide()
		if size.y>1.7:
			for i in 5:
				var a := i*TAU/5.
				var root_pos := p-Vector3.UP*size.y*.5+Vector3(sin(a),0,cos(a))*.83
				_plant(entrance,"Ferns",root_pos+Vector3.UP*.36,Vector3(1.42,.84,1.33))
				_plant(entrance,"Grass",root_pos+Vector3.UP*.18,Vector3(.88,.52,.73))
		# Each exterior rock used to be paired with an interior rock and five
		# fern/grass pairs. Preserve their random draws for the forest outside.
		if size.is_equal_approx(Vector3(2.,1.9,2.2)):
			for unused in 11:
				rng.randf()
	for bush in approach.bushes:
		for leaf in bush.get_children():
			if leaf is MeshInstance3D and leaf.mesh is SphereMesh:
				leaf.hide()
		var pos:=to_local(bush.global_position)
		if absf(pos.x)<4. and pos.z>7.:
			_plant(entrance,"DeepBrush",pos+Vector3.UP*.73,Vector3(2.06,1.63,1.74),0.)
		else:
			_plant(entrance,"Verge",pos,Vector3(1.13,1.04,.81),0.)
		_plant(entrance,"Ferns",to_local(bush.global_position)+Vector3.UP*.62,Vector3(2.25,1.5,1.95))
		# Reserve the former courtyard companion's fern rotation, too.
		rng.randf()
	for side in [-1,1]:
		for i in 12:
			var z := -16.+i*2.85
			var x: float = side*rng.randf_range(12.55,13.42)
			var y := minf(0.,approach.ghat.grade(Vector2(x-19.,z-1597.25))-16.)
			_edge(rear if z < -4. else verge, Vector3(x,maxf(y,-1.45),z),i)
		for i in 5:
			_edge(rear,Vector3(side*(.8+2.55*i),-.86,-17.4),i)
		for i in 5:
			var p := Vector3(side*(2.9+2.23*i),0.,12.+i%2*3.)
			p.y = approach.ghat.grade(Vector2(p.x-19.,p.z-1597.25))-16.
			_edge(entrance,p,i)
		for j in 2:
			for i in 3:
				_plant(entrance,"Canopy",Vector3(side*(1.9+i*4.),7.65+rng.randf(),9.4+5.25*j),Vector3(2.5,1.51,2.5))
		# Plant outside the parapet only, following the sloped western bank.
		for i in 6:
			var edge_z := .65+1.38*i
			var edge_x: float = side*10.36
			var level: float = approach.ghat.grade(Vector2(edge_x-19.,edge_z-1597.25))-16.
			var base := Vector3(edge_x,level-.26,edge_z)
			_plant(verge,"Ferns",base+Vector3.UP*.56,Vector3(2.2,1.53,2.1))
			_plant(verge,"Verge",base,Vector3(.99,1.1,1.04))
			if side < 0:
				_plant(verge,"Ferns",Vector3(-9.53,.81,edge_z),Vector3(.96,1.38,1.26))
		for j in 3:
			_plant(rear,"Canopy",Vector3(side*(2.+j*4.),8.95,-15.73),Vector3(2.78,2.24,2.77))
		# Short tufts at the foot of the outside wall. None in the walkable centre.
		for i in 12:
			var spot := Vector3(side*rng.randf_range(8.42,8.65),.023,rng.randf_range(.85,7.48))
			_plant(verge,"Grass",spot,Vector3(.16,.065,.16))
		for i in 8:
			var spot := Vector3(side*rng.randf_range(2.14,8.37),.023,7.63)
			_plant(entrance,"Grass",spot,Vector3(.16,.065,.16))
	for i in 165:
		var x := rng.randf_range(-8.1,8.1)
		var z := rng.randf_range(1.45,7.85)
		if absf(x)>1.65:
			_plant(entrance,"Litter",Vector3(x,.009,z),Vector3.ONE*rng.randf_range(.42,1.04))
	_dress_gate(approach)
	# Nine courses across the eight-metre court. Root tiny clumps in the
	# transverse joints, away from the processional path and lamp bases.
	for side in [-1.,1.]:
		for i in 24:
			var x: float = side*rng.randf_range(1.85,8.26)
			var z := rng.randi_range(1,8)*8./9.
			for tuft in rng.randi_range(2,4):
				var h := rng.randf_range(.038,.071)
				var foot := Vector3(x+rng.randf_range(-.14,.14),h*.4,z)
				_plant(entrance,"Grass",foot,Vector3(2.4,1.,2.)*h)
	for group in batches:
		for species in batches[group]:
			var transforms: Array = batches[group][species]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = PLANTS.get_item_mesh(PLANTS.find_item_by_name(species))
			batch.instance_count = transforms.size()
			for i in transforms.size():
				batch.set_instance_transform(i,transforms[i])
			var item := MultiMeshInstance3D.new()
			item.name = species
			item.multimesh = batch
			if group==entrance:item.material_override=_gate_material(species,batch.mesh)
			item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			item.visibility_range_end = 58.
			group.add_child(item)
	batches.clear()
	process_mode = Node.PROCESS_MODE_DISABLED

func update_zone(p: Vector3, portal_visible: bool) -> void:
	var inside_hall := p.z < -2.7 and absf(p.x)<4.87 and p.z > -8.45
	var inside_shrine := p.z < -9.52 and absf(p.x)<2.46 and p.z > -13.46
	var enclosed := (inside_hall or inside_shrine) and p.y<3.52 and p.y>.6
	# Keep the entire front band visible through the entrance in either direction.
	entrance.visible = portal_visible
	rear.visible = not enclosed and portal_visible
	verge.visible = portal_visible and (not enclosed or absf(p.x)>1.6)
