extends Node3D
## Only the playable sanctuary uses this script. The cinematic shares the unmodified GLB.
const STONE = preload("res://assets/temple/sanctuary/masonry.res")
const Forest = preload("res://scripts/chapters/temple_grove.gd")
const TEXTURES = "res://glb  files/hemadpanthi_temple_optimized_v1_"
@onready var model: Node3D = $"../IntegratedTemple"
@onready var sun: DirectionalLight3D = $"../NightLight"
@onready var dawn = $"../TempleDawn"
var grove := Forest.new()
var hillside: MeshInstance3D
var original: Environment
var night: Environment
var sunlight: float
var last_weight := -1.
var concealed := false
var enclosed_props: Array[Node3D] = []

func _ready() -> void:
	_masonry()
	_diyas()
	# Wait until the scene's dawn controller has created its own environment.
	get_parent().ready.connect(_surroundings, CONNECT_ONE_SHOT)

func _masonry() -> void:
	var wet := ShaderMaterial.new()
	wet.shader = preload("res://assets/temple/sanctuary/basalt.gdshader")
	wet.set_shader_parameter("origin",global_position)
	wet.set_shader_parameter("dressed",preload(TEXTURES+"architecture_dressed_charcoal_basalt_base_color.png"))
	wet.set_shader_parameter("moulding",preload(TEXTURES+"architecture_moulding_basalt_base_color.png"))
	wet.set_shader_parameter("paving",preload(TEXTURES+"architecture_honed_floor_basalt_base_color.png"))
	wet.set_shader_parameter("mid_grey",preload(TEXTURES+"architecture_slab_mid_grey_base_color.png"))
	wet.set_shader_parameter("warm_grey",preload(TEXTURES+"architecture_slab_warm_grey_base_color.png"))
	wet.set_shader_parameter("joints",preload(TEXTURES+"architecture_recessed_basalt_joints_base_color.png"))
	wet.set_shader_parameter("grain",preload(TEXTURES+"basalt_normal.png"))
	wet.set_shader_parameter("slab",preload(TEXTURES+"slab_normal.png"))
	for id in STONE.get_item_list():
		var part: MeshInstance3D = model.get_node(NodePath(STONE.get_item_name(id)))
		part.mesh = STONE.get_item_mesh(id)
		part.material_override = wet
	var carving := wet.duplicate()
	carving.set_shader_parameter("carved",true)
	for part in model.get_children():
		if not part is MeshInstance3D:
			continue
		if part.name.begins_with("Approved V2 Pillar"):
			var original_mat = part.mesh.surface_get_material(0)
			carving.set_shader_parameter("moulding",original_mat.albedo_texture)
			carving.set_shader_parameter("grain",original_mat.normal_texture)
			part.material_override = carving
		if part.name.begins_with("Garbhagriha") or part.name.begins_with("Murti |"):
			enclosed_props.append(part)
		for index in part.mesh.get_surface_count():
			var mat = part.mesh.surface_get_material(index)
			if mat is StandardMaterial3D and "basalt" in mat.resource_name.to_lower() and not part.material_override:
				var damp = mat.duplicate()
				damp.metallic = 0.
				damp.roughness = .58
				damp.metallic_specular = .53
				damp.albedo_color *= Color(.83,.82,.8)
				part.set_surface_override_material(index,damp)

func _diyas() -> void:
	var flame := ShaderMaterial.new()
	flame.shader = preload("res://assets/temple/sanctuary/oil.gdshader")
	flame.set_shader_parameter("frames",preload("res://assets/temple/sanctuary/wick.res"))
	var plane := QuadMesh.new()
	plane.size = Vector2(.20,.20)
	plane.material = flame
	for wick in $DiyaFlames.get_children():
		# Match the cotton tip nearest the authored marker (samai have multiple wicks).
		var samai: bool = "Samai" in wick.name
		var tower: bool = "Deepstambh" in wick.name
		var lamp: MeshInstance3D = model.get_node(NodePath(wick.get_meta("lamp_name")))
		var tip: Vector3 = wick.position
		var distance := INF
		for surface in lamp.mesh.get_surface_count():
			if "wick" not in lamp.mesh.surface_get_material(surface).resource_name.to_lower():
				continue
			for vertex in lamp.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var point: Vector3 = lamp.transform * vertex
				var d := point.distance_squared_to(wick.position)
				if d < distance:
					distance = d
					tip = point
		wick.position = tip
		wick.scale = Vector3.ONE*(.76 if tower else (1.21 if samai else 1.))
		wick.mesh = plane
		wick.extra_cull_margin = .12
		wick.visibility_range_end = 29.
	for light in $WarmLights.get_children():
		light.shadow_enabled = false
		light.light_color = Color(1.,.693,.393)
		light.light_specular = .76
		light.light_energy *= 1.24
	$WarmLights/ShrineKey.position = Vector3(-.27,1.78,-11.64)
	$WarmLights/MandapFront.position = Vector3(-2.01,1.47,-2.46)
	$WarmLights/MandapRear.position = Vector3(2.17,1.56,-6.27)
	$WarmLights/EntranceWarmPool.position = Vector3(1.11,1.17,.54)
	$WarmLights/DeepstambhWarmPool.light_energy = .84
	$WarmLights/TulsiWarmPool.light_energy = .54

# The final forest uses local X=0 for the worn trail, with the temple at Z=-155.
# Put the existing render vertices in that coordinate space. Physics stays untouched.
func _corridor_soil(grade:MeshInstance3D) -> void:
	var trail := ShaderMaterial.new()
	trail.shader = preload("res://scripts/forest5/final/trail_soil.gdshader")
	trail.set_shader_parameter("floor_map",preload("res://assets/ui/menu/environment/textures/forest_floor_diff_1k.jpg"))
	trail.set_shader_parameter("grass",preload("res://assets/environments/tapri/grass_ground.jpg"))
	trail.set_shader_parameter("detail",preload("res://assets/ui/menu/environment/textures/forest_floor_nor_gl_1k.jpg"))
	var offset := grade.to_local(to_global(Vector3(0,0,8.))) + Vector3.BACK*155.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arrays := grade.mesh.surface_get_arrays(0)
	var points:PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p := points[i]-offset
		st.set_normal(arrays[Mesh.ARRAY_NORMAL][i])
		st.set_uv(Vector2(p.x,p.z))
		st.set_color(Color(.7,.75+.14*sin(p.x*2.3+p.z),0.,1.))
		st.add_vertex(p)
	st.generate_tangents()
	grade.mesh=st.commit()
	grade.position+=offset
	grade.material_override=trail

func _surroundings() -> void:
	grove.name = "TempleForest"
	add_child(grove)
	grove.build($"../TempleApproach")
	var soil := ShaderMaterial.new()
	soil.shader = preload("res://assets/temple/sanctuary/soil.gdshader")
	soil.set_shader_parameter("litter",preload("res://assets/ui/menu/environment/textures/forest_floor_diff_1k.jpg"))
	soil.set_shader_parameter("grass",preload("res://assets/environments/tapri/grass_ground.jpg"))
	soil.set_shader_parameter("center",Vector2(global_position.x,global_position.z))
	hillside = $"../TempleApproach".ghat.surface.get_child(0)
	hillside.material_override = soil
	for area in [$"../TempleEscape/FinalApproachGrade",$"../TempleEscape/TempleRearTerrain"]:
		for item in area.get_children():
			if item is MeshInstance3D:
				if area.name=="FinalApproachGrade":_corridor_soil(item)
				else:item.material_override = soil
	original = dawn.world.environment.duplicate()
	sunlight = sun.light_energy
	night = dawn.world.environment

# Only omit the hillside when the solid hall is between the lens and exterior.
# Test the oversized doorway against all six camera planes, including cinematic cuts.
func _can_see_out(camera: Camera3D,p: Vector3) -> bool:
	var hall := absf(p.x)<4.88 and p.z < -.94 and p.z > -8.42
	var shrine := absf(p.x)<2.41 and p.z < -9.56 and p.z > -13.42
	if not (hall or shrine) or p.y < .61 or p.y > 3.48:
		return true
	var center := to_global(Vector3(0.,2.,-.24))
	for plane in camera.get_frustum():
		var extent := plane.normal.abs().dot(Vector3(2.15,1.96,.5))
		if plane.distance_to(center) > extent:
			return false
	return true

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not night:
		return
	var p := to_local(camera.global_position)
	var portal := _can_see_out(camera,p)
	grove.update_zone(p,portal)
	hillside.visible = portal
	$DiyaFlames.visible = p.length_squared() < 45.*45.
	# Behind solid side/rear walls only. Never cull the long axial shrine view.
	var sealed := (absf(p.x)>6.2 or p.z < -14.6) and p.z < -.48 and p.y < 3.32
	if sealed != concealed:
		concealed = sealed
		for prop in enclosed_props:
			prop.visible = not sealed
	var weight := 1.-smoothstep(20.,44.,p.length())
	if dawn.jungle.daylight_active:
		# Dawn owns ambient, sky and sun until its existing reset signal.
		night.fog_enabled = original.fog_enabled
		last_weight = -1.
		return
	if is_equal_approx(weight,last_weight):
		return
	last_weight = weight
	night.ambient_light_color = original.ambient_light_color.lerp(Color(.53,.67,.81),weight)
	night.ambient_light_energy = lerpf(original.ambient_light_energy,.385,weight)
	sun.light_energy = lerpf(sunlight,.24,weight)
	night.background_color = original.background_color.lerp(Color(.042,.068,.084),weight)
	night.fog_enabled = weight>0. or original.fog_enabled
	night.fog_mode = Environment.FOG_MODE_DEPTH
	night.fog_light_color = Color(.046,.072,.077)
	night.fog_depth_begin = 8.
	night.fog_depth_end = 31.
	night.fog_depth_curve = 1.25
	night.fog_density = weight
