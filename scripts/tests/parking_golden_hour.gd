extends Node3D
## Golden Hour visual layer. Existing parking bodies continue to own their collision.

const Models := preload("res://scripts/traffic/street_models.gd")
var shrubs: Array[Node3D] = []
var idle: ShaderMaterial
var elapsed := 0.
var shift := randf_range(8.,15.)
var target := Vector2.ZERO
var pose := Vector2.ZERO
const SHRUBS := preload("res://assets/ui/menu/environment/shrub_01_menu.gltf")
const TREES := preload("res://assets/ui/menu/environment/island_tree_01_menu.gltf")
const ASPHALT := preload("res://assets/ui/menu/environment/textures/asphalt_track_diff_1k.jpg")
const ROAD_NORMAL := preload("res://assets/ui/menu/environment/textures/asphalt_track_nor_gl_1k.jpg")
const ROAD_ARM := preload("res://assets/ui/menu/environment/textures/asphalt_track_arm_1k.jpg")

var steel := finish("#33383e", .52, .47)
var trim := finish("#8c9295", .68, .39)
var rubber := finish("#222321", 0.0, .89)
var glass := finish("#405763", .24, .33)
var stone := finish("#aaa69a", 0.0, .84)
var warm := finish("#d8cdb5", 0.0, .64)
var amber := finish("#d58525", .08, .37)
var random := RandomNumberGenerator.new()


func build(parking: Node3D, road: MeshInstance3D) -> void:
	random.seed = 2465
	for item in ["Shrubs","GuardCabin","GuardCabinGlass","BackgroundBikes","BackgroundBikesMetal",
		"BackgroundCars_Silver","BackgroundCars_White","BackgroundCars_Dark"]:
		parking.find_child(item, true, false).hide()
	var glazed := ShaderMaterial.new()
	glazed.shader = preload("res://assets/tests/parking/office_glass.gdshader")
	parking.find_child("OfficeWindows", true, false).material_override = glazed
	var paving := parking.find_child("PaverGround", true, false) as MeshInstance3D
	var paver := paving.get_active_material(0).duplicate() as StandardMaterial3D
	paver.roughness = .83
	paver.metallic = 0.0
	paver.normal_scale = .68
	paving.material_override = paver
	_facade(parking)
	_canopy()
	_gate()
	_entrance()
	_vehicles()
	_planting(parking, road != null)
	if road != null:
		_surroundings(road)


func finish(color: String, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.metallic = metallic
	material.roughness = roughness
	return material


func _facade(parking: Node3D) -> void:
	var facade := parking.find_child("OfficeBuilding", true, false) as MeshInstance3D
	facade.material_override = finish("#9e9b91", 0.0, .88)
	var sill := finish("#737876", .11, .77)
	for floor_y in [2.78, 5.57, 8.53]:
		block(self, Vector3(0,floor_y,-3.93), Vector3(17.92,.17,.28), sill)
	for ix in [-8.7,-6.5,-4.35,-2.16,0,2.16,4.35,6.5,8.7]:
		block(self, Vector3(ix,6.08,-3.94), Vector3(.075,5.51,.17), sill)
	for ix in [-7.55,-5.39,-3.24,-1.08,1.08,3.24,5.39,7.55]:
		for y in [4.23,7.05]:
			block(self, Vector3(ix,y,-3.82), Vector3(.038,1.56,.075), steel)
	for ix in [-2.30,-1.15,0,1.15,2.30]:
		block(self, Vector3(ix,1.57,-3.07), Vector3(.05,2.29,.06), steel)
	for ix in [-.15,.15]:
		block(self, Vector3(ix,1.36,-2.99), Vector3(.035,.49,.055), trim)
	for ix in [-1.77,1.77]:
		block(self, Vector3(ix,1.48,-3.04), Vector3(.95,.05,.025), trim)
	parking.find_child("InfotexSigns",true,false).hide()
	block(self, Vector3(0,3.33,-3.08), Vector3(6.88,.18,1.94), steel)
	block(self, Vector3(0,3.62,-2.19), Vector3(6.88,.70,.13), steel)
	label(self,"INFOTEX SOLUTIONS",Vector3(0,3.61,-2.105),.011,32,Color("#eee9da"))
	label(self,"VISITOR ENTRANCE",Vector3(0,2.61,-3.01),.0032,30,Color("#f1ece2"))
	for x in [-8.42,8.42]:
		block(self,Vector3(x,2.30,-3.82),Vector3(.56,.36,.25),warm)
		for slat in 6:
			block(self,Vector3(x-.20+slat*.08,2.30,-3.68),Vector3(.024,.23,.015),steel)
		_camera_fixture(Vector3(x,3.0,-3.68),0.4 if x<0 else -0.5)
	for x in [-3.35,3.35]:
		block(self,Vector3(x,.41,-2.30),Vector3(.29,.77,.32),steel)
		block(self,Vector3(x,.67,-2.13),Vector3(.17,.083,.012),rubber)
	for step in range(3):
		block(self,Vector3(0,.176+step*.15,-2.17-step*.32),Vector3(6.11,.009,.052),trim)


func _canopy() -> void:
	for z in [-1.9,.8,3.5,6.3]:
		for x in [-11.35,-8.10]:
			block(self,Vector3(x,.046,z),Vector3(.22,.054,.21),steel)
			tube(self,Vector3(x,2.13,z),Vector3(x+(.53 if x < -10 else -.53),2.57,z),.023,steel)
	for x in [-11.36,-8.06]:
		block(self,Vector3(x,2.48,2.20),Vector3(.115,.115,8.75),steel)
	for z in [-.58,2.2,5.0]:
		block(self,Vector3(-9.67,2.45,z),Vector3(1.43,.047,.075),warm)
	block(self,Vector3(-11.34,1.40,6.3),Vector3(.17,.26,.18),steel)
	var bay := label(self,"RESERVED",Vector3(-8.51,.039,2.20),.005,34,Color("#e9bf49"))
	bay.rotation.x = -PI/2


func _gate() -> void:
	_security_cabin()
	for x in [-3.25,3.25]:
		for y in [.18,1.12,2.38]:
			block(self,Vector3(x,y,10.0),Vector3(.755,.034,.754),trim)
		block(self,Vector3(x,2.25,10.375),Vector3(.12,.22,.07),warm)
	block(self,Vector3(5.5,2.28,7.35),Vector3(2.16,.22,.055),steel)
	label(self,"SECURITY",Vector3(5.5,2.28,10.266),.006,28,Color("#eee9da"))
	for x in [4.58,5.5,6.42]:
		block(self,Vector3(x,1.52,10.0),Vector3(.055,1.13,.052),steel)
	block(self,Vector3(5.55,.91,9.97),Vector3(2.57,.14,.12),stone)
	block(self,Vector3(6.45,.57,9.94),Vector3(.77,.125,.11),steel)
	block(self,Vector3(6.81,1.22,10.01),Vector3(.04,.19,.04),trim)
	block(self,Vector3(4.21,.86,7.44),Vector3(.52,1.63,.085),steel)
	block(self,Vector3(4.15,2.30,7.18),Vector3(.58,.30,.23),warm)
	_camera_fixture(Vector3(3.35,2.8,10.45),-.9)
	block(self,Vector3(-3.0,.48,9.48),Vector3(.49,.92,.35),finish("#ba8c35",.12,.66))
	for ix in [-2.46,2.46]:
		block(self,Vector3(ix,.027,9.2),Vector3(.49,.013,.21),steel)
		for groove in range(8):
			block(self,Vector3(ix-.195+groove*.055,.037,9.2),Vector3(.022,.007,.21),trim)


func _security_cabin() -> void:
	var cabin_glass := finish("#889e9e", .08, .31)
	cabin_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cabin_glass.albedo_color.a = .31
	block(self,Vector3(5.5,.40,8.65),Vector3(3.0,.76,2.50),warm)
	block(self,Vector3(5.5,2.31,8.65),Vector3(3.0,.37,2.50),warm)
	for z in [7.4,9.9]:
		block(self,Vector3(5.50,1.48,z),Vector3(2.84,1.28,.04),cabin_glass)
	for x in [4.0,7.0]:
		block(self,Vector3(x,1.48,8.65),Vector3(.04,1.28,2.37),cabin_glass)
		for z in [7.43,9.87]:
			block(self,Vector3(x,1.38,z),Vector3(.11,1.31,.10),steel)
	block(self,Vector3(5.47,1.10,8.99),Vector3(1.81,.11,.52),warm)
	block(self,Vector3(5.02,1.32,9.02),Vector3(.36,.26,.055),steel)
	block(self,Vector3(6.32,.93,8.45),Vector3(.36,.14,.33),steel)
	block(self,Vector3(6.32,1.17,8.31),Vector3(.37,.40,.067),steel)
	block(self,Vector3(5.41,2.11,8.59),Vector3(.78,.045,.112),warm)


func _camera_fixture(base: Vector3, yaw: float) -> void:
	var fixture := anchor(base,yaw)
	block(fixture,Vector3(0,0,-.045),Vector3(.12,.16,.09),steel)
	block(fixture,Vector3(0,0,.13),Vector3(.105,.085,.29),warm)
	block(fixture,Vector3(0,-.008,.284),Vector3(.072,.048,.026),glass)


func _vehicles() -> void:
	var colors := ["#b5b4ac","#dedbd1","#566979","#4c5158"]
	for i in 4:
		var base := anchor(Vector3(9.1,.021,[-.9,1.3,3.5,5.7][i]), PI if i%2 else 0.0)
		var kind: String = ["hatchback","sedan","suv","sedan"][i]
		Models.vehicle(base,kind,Vector3(4.10,[1.45,1.41,1.63,1.43][i],1.73),Color(colors[i]))
	for i in 5:
		var base := anchor(Vector3(-9.8,.021,[-.2,1.0,3.4,4.6,5.8][i]),0)
		var paint := Color(["#42526a","#685750","#343e41","#59616c","#7e4140"][i])
		Models.vehicle(base,"scooter" if i%2 else "motorcycle",Vector3(1.80,1.16,.62),paint)


func _entrance() -> void:
	# Open steel leaves run parallel with the existing boundary, clear of the boom.
	for side in [-1,1]:
		var leaf := anchor(Vector3(4.98*side,.02,9.54 if side < 0 else 10.42),0)
		for y in [.2,.49,1.70,1.94]:
			block(leaf,Vector3(0,y,0),Vector3(2.83,.063,.085),steel)
		for i in 17:
			var x := (i-8)*.173
			block(leaf,Vector3(x,1.07,0),Vector3(.038,1.86,.044),steel)
		block(leaf,Vector3(0,.345,0),Vector3(2.8,.25,.044),trim)
		for x in [-1.2,1.2]:
			tube(leaf,Vector3(x,.09,-.04),Vector3(x,.09,.04),.087,rubber)
		_solid(leaf, Vector3(2.85,1.98,.1))
		block(self,Vector3(side*3.25,1.41,9.61),Vector3(.61,.33,.04),steel)
		label(self,"EXIT",Vector3(side*3.25,1.41,9.582),.0046,32,Color("#efe4c4")).rotation.y = PI
	block(self,Vector3(5.5,2.53,8.64),Vector3(3.47,.105,2.99),steel)
	block(self,Vector3(5.5,2.47,7.16),Vector3(3.42,.042,.044),amber)
	label(self,"SECURITY",Vector3(5.5,2.28,7.31),.0053,31,Color("#fff4d3")).rotation.y = PI
	for x in [4.58,5.5,6.42]:
		block(self,Vector3(x,1.44,7.35),Vector3(.04,1.33,.05),steel)
	block(self,Vector3(5.76,.91,7.32),Vector3(2.45,.094,.26),stone)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(4.74,2.31,6.38)
	lamp.light_color = Color("#ffe2ae")
	lamp.light_energy = 1.19
	lamp.omni_range = 3.55
	lamp.shadow_enabled = false
	add_child(lamp)
	var seat := anchor(Vector3(4.73,.021,6.71),PI+.60)
	seat.name = "GateWatch"
	Models.contact(seat,1.05,1.13)
	var chair := preload("res://assets/street/chair.glb").instantiate() as Node3D
	chair.scale.x = 1.23
	chair.position.z = -.038
	seat.add_child(chair)
	var guard := preload("res://assets/street/guard.glb").instantiate() as Node3D
	seat.add_child(guard)
	guard.position.z = .016
	var mesh: MeshInstance3D = guard.find_children("*","MeshInstance3D",true,false)[0]
	idle = ShaderMaterial.new()
	idle.shader = preload("res://assets/street/guard_idle.gdshader")
	idle.set_shader_parameter("uniform_map",mesh.get_active_material(0).albedo_texture)
	mesh.material_override = idle
	_solid(seat, Vector3(.77,1.35,.95),.1)
	for spot in [Vector2(-8.76,6.92),Vector2(-8.77,-2.33),Vector2(-3.96,-1.92),
			Vector2(3.96,-1.92),Vector2(6.54,6.86),Vector2(-4.2,8.89)]:
		var pot := anchor(Vector3(spot.x,.021,spot.y),spot.x)
		var plant := preload("res://assets/street/plant.glb").instantiate() as Node3D
		pot.add_child(plant)
		plant.scale = Vector3.ONE * 1.23
		Models.contact(pot,.72,.72)
		_solid(pot,Vector3(.47,.46,.47))
	# Fill the long existing planters with one instanced layer of broad leaves.
	var sample := preload("res://assets/street/plant.glb").instantiate()
	var leaves := MultiMesh.new()
	leaves.transform_format = MultiMesh.TRANSFORM_3D
	leaves.mesh = sample.find_child("potted_plant_02_leaves",true,false).mesh
	sample.free()
	leaves.instance_count = 32
	for i in leaves.instance_count:
		var loc := Vector3((-1 if i < 9 else 1)*(4.61+(i%9)*.48),.06,-2.85)
		if i >= 18: loc = Vector3(-11.44,.04,-.96+(i-18)*.53)
		var scale_factor := 1.12+.17*sin(i*2.4)
		leaves.set_instance_transform(i,Transform3D(Basis(Vector3.UP,i*2.39).scaled(Vector3.ONE*scale_factor),loc))
	var border := MultiMeshInstance3D.new()
	border.multimesh = leaves
	border.visibility_range_end = 45.
	border.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(border)
	for x in [-6.9,-5.7,-4.9,4.9,5.7,6.9,-11.48,-11.48]:
		var shrub := preload("res://assets/street/shrub.glb").instantiate() as Node3D
		add_child(shrub)
		shrub.position = Vector3(x,.41,-2.78) if x > -11 else Vector3(x,.37,1.8 if shrubs.size()==6 else 4.4)
		shrub.scale = Vector3(3.2,1.94,3.2)
		shrub.rotation.y = x
		shrubs.append(shrub)


func _solid(parent: Node3D, size: Vector3, offset := 0.) -> void:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = Vector3(0,size.y*.5,offset)
	body.add_child(collision)
	parent.add_child(body)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not idle or not camera or camera.global_position.distance_squared_to(global_position) > 40.*40.: return
	elapsed += delta
	shift -= delta
	if shift <= 0.:
		shift = random.randf_range(8.,15.)
		target = Vector2(random.randf_range(-.032,.04),random.randf_range(-.36,.31))
	pose = pose.lerp(target,1.-exp(-1.9*delta))
	idle.set_shader_parameter("lean",pose.x)
	idle.set_shader_parameter("glance",pose.y+.084*sin(elapsed*.81))
	idle.set_shader_parameter("breath",sin(elapsed*1.56))
	for i in shrubs.size():
		shrubs[i].rotation.z = .019*sin(elapsed*1.37+i*.87)


func _planting(parking: Node3D, standalone_surroundings: bool) -> void:
	var bush := SHRUBS.instantiate()
	var data := bush.find_child("BroadleafShrub",true,false) as MeshInstance3D
	for segment in [[-6.65,-2.96,5], [6.65,-2.96,5],[-11.55,3.0,6],[11.52,7.3,4]]:
		for i in segment[2]:
			var x: float = segment[0] + (i - (segment[2]-1)*.5)*.81 if absf(segment[0])<10 else segment[0]
			var z: float = segment[1] + (i - (segment[2]-1)*.5)*1.20 if absf(segment[0])>10 else segment[1]
			var shrub := instance(self,data.mesh,Vector3(x,.59,z))
			shrub.rotation.y = random.randf_range(-.45,.45) + (PI/2 if absf(x)>10 else 0)
			shrub.scale = Vector3(.50,1.11,.68)
	bush.free()
	var trees := TREES.instantiate()
	var tree := trees.find_child("BroadleafMid",true,false) as MeshInstance3D
	for i in 28:
		var side := 1 if i%2 else -1
		var point := Vector3(side*random.randf_range(13,25),-.14,random.randf_range(-17,42 if standalone_surroundings else -3))
		var model := tree if absf(point.z) < 24 else trees.find_child("BroadleafFar",true,false) as MeshInstance3D
		var item := instance(self,model.mesh,point)
		item.rotation.y = random.randf_range(-PI,PI)
		item.scale = Vector3.ONE * random.randf_range(.85,1.62)
	trees.free()


func _surroundings(road: MeshInstance3D) -> void:
	var asphalt := finish("#82837f",0.0,.92)
	asphalt.albedo_texture = ASPHALT
	asphalt.normal_enabled = true
	asphalt.normal_texture = ROAD_NORMAL
	asphalt.normal_scale = .54
	asphalt.roughness_texture = ROAD_ARM
	asphalt.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	asphalt.uv1_scale = Vector3(3.5,8,1)
	road.material_override = asphalt
	block(self,Vector3(0,-.25,25),Vector3(105,.22,115),finish("#736b53",0.0,.98))
	block(self,Vector3(0,-.037,38),Vector3(74,.09,7),asphalt)
	for x in [-3.35,3.35]:
		block(self,Vector3(x,-.004,22.95),Vector3(.62,.16,21.5),stone)
		block(self,Vector3(x,.09,22.95),Vector3(.044,.075,21.5),warm)
	for z in range(15,35,3):
		block(self,Vector3(0,.022,z),Vector3(.083,.003,1.12),warm)
	for i in 10:
		var x := -49.0 + i * 10.1
		var height := random.randf_range(3.4,9.1)
		block(self,Vector3(x,height*.5,46+random.randf_range(-3,6)),Vector3(random.randf_range(4,8),height,5.5),stone)
		for y in range(1,int(height),2):
			block(self,Vector3(x,y,43.23),Vector3(3.48,.22,.05),glass)


func anchor(pos: Vector3, yaw: float) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	node.position = pos
	node.rotation.y = yaw
	return node


func instance(parent: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	parent.add_child(item)
	item.position = pos
	return item


func block(parent: Node3D, pos: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = material
	return instance(parent,mesh,pos)


func label(parent: Node3D, words: String, pos: Vector3, pixel: float, size: int, color: Color) -> Label3D:
	var text := Label3D.new()
	text.text = words
	text.pixel_size = pixel
	text.font_size = size
	text.modulate = color
	text.outline_size = 0
	parent.add_child(text)
	text.position = pos
	return text


func tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 10
	mesh.rings = 0
	mesh.material = material
	var item := instance(parent,mesh,(a+b)*.5)
	item.basis = Basis(Quaternion(Vector3.UP,(b-a).normalized()))
