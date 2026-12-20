extends Node3D
## Isolated visual effects. An optional CLI mask supports repeatable A/B profiling.
const HDR_PATH := "res://assets/tests/parking/parking_sunset_2k.hdr"
const PAVING := preload("res://assets/tests/parking/paver_polish.gdshader")
const AO := preload("res://assets/tests/parking/paver_contact_ao.png")
const WINDOW := preload("res://assets/tests/parking/window_polish.gdshader")
const LEAF := preload("res://assets/tests/parking/parking_foliage.gdshader")
const TREES := preload("res://assets/ui/menu/environment/island_tree_01_menu.gltf")
const EFFECTS := ["sky","grade","glow","shadows","contact","glass","paving","foliage","mirrors","wind","distance"]
var selected := PackedStringArray(EFFECTS)
var halo_texture: ImageTexture


func apply(stage: Node3D, standalone_surroundings := true) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--parking-fx="):
			selected = arg.trim_prefix("--parking-fx=").split(",",false)
	if get_tree().root.has_meta("parking_effect_mask"):
		selected = get_tree().root.get_meta("parking_effect_mask")
	var sun: DirectionalLight3D = stage.get_node("DuskKey")
	if standalone_surroundings:
		var environment: Environment = stage.get_node("Evening").environment.duplicate()
		stage.get_node("Evening").environment = environment
		if _on("sky"):
			var pano := PanoramaSkyMaterial.new()
			pano.panorama = load(HDR_PATH) as Texture2D
			pano.energy_multiplier = .56
			var sky := Sky.new()
			sky.radiance_size = Sky.RADIANCE_SIZE_128
			sky.sky_material = pano
			environment.sky = sky
			environment.sky_rotation.y = deg_to_rad(83)
		if _on("grade"):
			environment.ambient_light_color = Color(.72,.80,.95)
			environment.ambient_light_energy = .32
			sun.light_energy = .74
			sun.light_color = Color(1,.79,.60)
	if _on("shadows"):
		sun.shadow_blur = 2.45
		sun.shadow_opacity = .72
		sun.directional_shadow_max_distance = 43.0
	if standalone_surroundings and _on("glow"):
		_glow(Vector3(-9.65,2.426,2.2),.36,.18)
		_glow(Vector3(-9.65,2.426,-.58),.36,.15)
		_glow(Vector3(-1.88,3.21,-2.14),.60,.14)
		_glow(Vector3(1.88,3.21,-2.14),.60,.14)
		_glow(Vector3(3.21,2.25,10.435),.30,.16)
	var parking: Node3D = stage.get_node("Parking")
	if _on("contact") or _on("paving"):
		var pavers := parking.find_child("PaverGround",true,false) as MeshInstance3D
		var stock := pavers.get_active_material(0) as StandardMaterial3D
		var mat := ShaderMaterial.new()
		mat.shader = PAVING
		mat.set_shader_parameter("albedo_map",stock.albedo_texture)
		mat.set_shader_parameter("normal_map",stock.normal_texture)
		mat.set_shader_parameter("contact_map",AO)
		mat.set_shader_parameter("tint",stock.albedo_color if standalone_surroundings else stock.albedo_color * Color(.78,.79,.80))
		mat.set_shader_parameter("weather_enabled",_on("paving"))
		mat.set_shader_parameter("contact_enabled",_on("contact"))
		if not standalone_surroundings:
			mat.set_shader_parameter("night_paving",true)
			mat.set_shader_parameter("aggregate",preload("res://assets/ui/menu/environment/textures/asphalt_track_diff_1k.jpg"))
		pavers.material_override = mat
	if standalone_surroundings and _on("glass"):
		var window := ShaderMaterial.new()
		window.shader = WINDOW
		parking.find_child("OfficeWindows",true,false).material_override = window
	if _on("mirrors"):
		var bike := stage.get_node("Motorcycle")
		for title in ["Left chrome mirror and angled stem","Right chrome mirror and angled stem"]:
			var mirror := bike.find_child(title,true,false) as MeshInstance3D
			for surface in mirror.mesh.get_surface_count():
				var source := mirror.get_active_material(surface) as StandardMaterial3D
				if source != null and source.resource_name.contains("aluminium"):
					var lens := source.duplicate() as StandardMaterial3D
					lens.albedo_color = Color(.65,.70,.74)
					lens.roughness = .19
					lens.metallic = .88
					mirror.set_surface_override_material(surface,lens)
	if _on("foliage") or _on("wind"):
		_foliage(stage.get_node("GoldenHourVisuals"))
	if standalone_surroundings and _on("distance"):
		_distance()


func _on(effect: String) -> bool:
	return effect in selected


func _glow(where: Vector3, size: float, opacity: float) -> void:
	if halo_texture == null:
		var image := Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
		for y in range(32):
			for x in range(32):
				var radius := (Vector2(x,y) - Vector2(15.5,15.5)).length()/15.5
				var fade := pow(maxf(1.0-radius,0.0),2.60)
				image.set_pixel(x,y,Color(1,.59,.29,fade))
		halo_texture = ImageTexture.create_from_image(image)
	var halo := Sprite3D.new()
	halo.texture = halo_texture
	halo.pixel_size = size/32
	halo.modulate.a = opacity
	halo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	halo.position = where


func _foliage(visuals: Node3D) -> void:
	var cached: Dictionary[Material,ShaderMaterial] = {}
	for item: MeshInstance3D in visuals.find_children("*","MeshInstance3D",true,false):
		if item.mesh == null or item.position.distance_squared_to(Vector3.ZERO) > 400:
			continue
		for surface in item.mesh.get_surface_count():
			var source := item.get_active_material(surface) as StandardMaterial3D
			if source == null or source.albedo_texture == null or source.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				continue
			if not cached.has(source):
				var leaves := ShaderMaterial.new()
				leaves.shader = LEAF
				leaves.set_shader_parameter("atlas",source.albedo_texture)
				leaves.set_shader_parameter("normal_atlas",source.normal_texture)
				leaves.set_shader_parameter("arm_atlas",source.roughness_texture)
				leaves.set_shader_parameter("parking_wind",1.0 if _on("wind") else 0.0)
				leaves.set_shader_parameter("parking_cutoff",.42 if _on("foliage") else source.alpha_scissor_threshold)
				cached[source] = leaves
			item.set_surface_override_material(surface,cached[source])


func _distance() -> void:
	var source := TREES.instantiate()
	var item := source.find_child("BroadleafFar",true,false) as MeshInstance3D
	var trees := MultiMesh.new()
	trees.transform_format = MultiMesh.TRANSFORM_3D
	trees.mesh = item.mesh
	source.free()
	trees.instance_count = 28
	for i in trees.instance_count:
		var side := -1.0 if i%2 == 0 else 1.0
		var depth := 3.0 + (i*13)%44
		var scale := .84 + (i%7)*.154
		var pose := Transform3D(Basis(Vector3.UP,i*1.72).scaled_local(Vector3(scale,scale*1.2,scale)),
			Vector3(side*(14.7+(i*19)%23),-.16,depth))
		trees.set_instance_transform(i,pose)
	var verge := MultiMeshInstance3D.new()
	verge.name = "DistantVerge"
	verge.multimesh = trees
	verge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(verge)
