extends RefCounted

## Menu overrides are local copies of the GLB surfaces. The playable bike keeps its materials.

static func apply(bike: Node3D, environment: Environment) -> void:
	var wet_normal := _rain_normal()
	var finishes: Dictionary[Material, Material] = {}
	for mesh: MeshInstance3D in bike.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(index) as StandardMaterial3D
			if source == null:
				continue
			if not finishes.has(source):
				finishes[source] = _surface(source, wet_normal)
			if finishes[source] != source:
				mesh.set_surface_override_material(index, finishes[source])
	environment.sky = _reflection_sky()
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY


static func _surface(source: StandardMaterial3D, rain: ImageTexture) -> StandardMaterial3D:
	var title := source.resource_name
	var result := source.duplicate() as StandardMaterial3D
	if title.contains("Gloss black enamel"):
		result.metallic = 0.14
		result.roughness = 0.225
		result.clearcoat_enabled = true
		result.clearcoat = 0.74
		result.clearcoat_roughness = 0.20
		result.normal_enabled = true
		result.normal_texture = rain
		result.normal_scale = 0.33
	elif title.contains("Chrome"):
		result.metallic = 0.97
		result.roughness = 0.23
	elif title.contains("Cast and brushed aluminium"):
		result.metallic = 0.79
		result.roughness = 0.44
	elif title.contains("Tyre rubber") or title.contains("Rubber contact band"):
		result.metallic = 0.0
		result.roughness = 0.86
	elif title.contains("Headlamp optical face"):
		result.metallic = 0.02
		result.roughness = 0.22
		result.clearcoat_enabled = true
		result.clearcoat = 0.72
	else:
		return source
	return result


static func _rain_normal() -> ImageTexture:
	var resolution := 128
	var image := Image.create_empty(resolution, resolution, true, Image.FORMAT_RGBA8)
	image.fill(Color(0.5, 0.5, 1.0))
	var random := RandomNumberGenerator.new()
	random.seed = 6047
	for index in 155:
		var center := Vector2i(random.randi_range(0, resolution - 1), random.randi_range(0, resolution - 1))
		var radius := random.randi_range(1, 4)
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var point := Vector2(x, y) / float(radius)
				var strength := maxf(1.0 - point.length_squared(), 0.0)
				if strength > 0.0:
					image.set_pixel(posmod(center.x + x, resolution), posmod(center.y + y, resolution),
						Color(0.5 + point.x * strength * 0.7, 0.5 + point.y * strength * 0.7, 0.96))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _reflection_sky() -> Sky:
	var image := Image.create_empty(192, 96, false, Image.FORMAT_RGBAF)
	for y in image.get_height():
		var v := float(y) / image.get_height()
		for x in image.get_width():
			var u := float(x) / image.get_width()
			var ridge := pow(maxf(sin(u * TAU * 9.0) * sin(u * TAU * 14.0), 0.0), 3.0)
			var opening := 1.0 - 0.72 * ridge
			var cool := exp(-pow((u - 0.69) * 7.0, 2.0) - pow((v - 0.24) * 5.3, 2.0)) * opening
			var warm := exp(-pow((u - 0.14) * 12.0, 2.0) - pow((v - 0.49) * 14.0, 2.0))
			var sky_color := Color(0.023, 0.038, 0.068) + Color(0.36, 0.60, 0.83) * cool \
				+ Color(0.62, 0.43, 0.23) * warm
			image.set_pixel(x, y, Color(sky_color.r, sky_color.g, sky_color.b))
	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = ImageTexture.create_from_image(image)
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.sky_material = panorama
	return sky
