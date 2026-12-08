extends Node3D
## Phase 1 street assembly. All coordinates here are local to the imported street.

const SOLID_BUILDING_MESHES := [
	"BuildingPlasterWarm", "BuildingPlasterRose", "CompoundWallAndPlinth",
	"RailingsAndFrames", "TeaStallWoodCounter", "ParkedScootersBody",
	"PlazaPavers", "DrivewayAsphalt", "GraniteWallAndPlinth", "DarkSteelGateAndTrim",
	"TowerCompositePanel", "CurtainMullions", "TowerCurtainGlass", "DrivewaySpeedBump",
]
const WINDOWS := ["dusk_glass", "glass_dusk", "interior_glow"]
const FIXTURES := ["warm_amber_glow", "warm_glow", "lantern_glow"]
const FACADE_FINISHES := ["plaster_warm", "plaster_rose", "tower_panel"]

var _walkers: Array[Dictionary] = []
var _walk_time := 0.0


func _ready() -> void:
	for surface: MeshInstance3D in $Road.get_children():
		if surface.name.begins_with("Dash") or "Edge" in surface.name:
			continue
		var shape := BoxShape3D.new()
		shape.size = (surface.mesh as BoxMesh).size * surface.scale
		var body := StaticBody3D.new()
		body.name = "%sCollision" % surface.name
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		add_child(body)
		body.position = surface.position

	var materials := {}
	var finishes := [Color(0.92, 0.95, 1.0), Color(1.0, 0.91, 0.80), Color(0.85, 0.95, 0.89)]
	var window_tints := [
		Color(1.0, 0.80, 0.50),
		Color(0.86, 0.93, 1.0),
		Color(1.0, 0.74, 0.42),
		Color(0.95, 0.88, 0.72),
	]
	for index in $Buildings.get_child_count():
		var building: Node3D = $Buildings.get_child(index)
		var win_tint: Color = window_tints[index % window_tints.size()]
		var lit_boost := 1.0 if index % 3 != 2 else 0.65
		for mesh: MeshInstance3D in building.find_children("*", "MeshInstance3D", true, false):
			if mesh.name in SOLID_BUILDING_MESHES:
				mesh.create_trimesh_collision()
			_finish_materials(mesh, materials, finishes[index % finishes.size()], win_tint, lit_boost)
	for mesh: MeshInstance3D in $Streetlights.find_children("*", "MeshInstance3D", true, false):
		_finish_materials(mesh, materials, Color.WHITE, Color.WHITE, 1.0)
	_add_building_entrance_lights()
	_build_east_street_extension()
	_build_west_traffic_road()
	_close_building_alleys()
	_spawn_footpath_pedestrians()


func _process(delta: float) -> void:
	if _walkers.is_empty():
		return
	_walk_time += delta
	for walker in _walkers:
		var root: Node3D = walker.node
		var dir: float = walker.dir
		var speed: float = walker.speed
		var min_x: float = walker.min_x
		var max_x: float = walker.max_x
		root.position.x += dir * speed * delta
		if root.position.x >= max_x:
			root.position.x = max_x
			walker.dir = -1.0
			root.rotation.y = -PI * 0.5
		elif root.position.x <= min_x:
			root.position.x = min_x
			walker.dir = 1.0
			root.rotation.y = PI * 0.5
		var phase: float = _walk_time * (speed * 4.4) + float(walker.phase)
		var swing: float = sin(phase) * 0.42
		(walker.leg_l as Node3D).rotation.x = swing
		(walker.leg_r as Node3D).rotation.x = -swing
		(walker.arm_l as Node3D).rotation.x = -swing * 0.75
		(walker.arm_r as Node3D).rotation.x = swing * 0.75


func _finish_materials(mesh: MeshInstance3D, materials: Dictionary, tint: Color,
		win_tint: Color, lit_boost: float) -> void:
	for surface in mesh.mesh.get_surface_count():
		var original := mesh.get_active_material(surface) as StandardMaterial3D
		if original == null:
			continue
		var finish := original.resource_name.to_lower()
		var facade := finish in FACADE_FINISHES
		if not facade and finish not in WINDOWS and finish not in FIXTURES:
			continue
		var variant := tint if facade else (win_tint * lit_boost if finish in WINDOWS else Color.WHITE)
		var key := "%s/%s" % [original.get_instance_id(), variant]
		if not materials.has(key):
			var material := original.duplicate() as StandardMaterial3D
			if facade:
				material.albedo_color *= tint
			elif finish == "dusk_glass" or finish == "glass_dusk":
				material.roughness = 0.28
				material.emission_enabled = true
				material.emission = win_tint
				material.emission_energy_multiplier = 0.45 * lit_boost
			elif finish == "interior_glow":
				material.albedo_color *= Color(0.82, 0.76, 0.68)
				material.emission_enabled = true
				material.emission = win_tint
				material.emission_energy_multiplier = 1.15 * lit_boost
			else:
				material.emission_enabled = true
				material.emission_energy_multiplier = 1.35
			materials[key] = material
		mesh.set_surface_override_material(surface, materials[key])


func _add_building_entrance_lights() -> void:
	var light_spots := [
		{"pos": Vector3(-11.0, 2.7, -4.65), "color": Color(1.0, 0.80, 0.50), "energy": 1.15},
		{"pos": Vector3(13.0, 3.0, -5.2), "color": Color(0.88, 0.94, 1.0), "energy": 1.05},
		{"pos": Vector3(24.6, 3.0, 5.2), "color": Color(1.0, 0.82, 0.54), "energy": 1.05},
		{"pos": Vector3(48.0, 2.7, 4.65), "color": Color(1.0, 0.78, 0.48), "energy": 1.1},
	]
	var container := Node3D.new()
	container.name = "BuildingLights"
	add_child(container)
	for i in light_spots.size():
		var light := OmniLight3D.new()
		light.name = "BuildingLight_%02d" % i
		light.position = light_spots[i].pos
		light.light_color = light_spots[i].color
		light.light_energy = light_spots[i].energy
		light.omni_range = 8.0
		light.omni_attenuation = 1.2
		light.shadow_enabled = false
		container.add_child(light)


func _build_east_street_extension() -> void:
	var ext := Node3D.new()
	ext.name = "EastStreetExtension"
	add_child(ext)

	var road_mesh: MeshInstance3D = $Road/Carriageway
	var road_mat := road_mesh.get_active_material(0)
	var fp_mesh: MeshInstance3D = $Road/SouthFootpath
	var fp_mat := fp_mesh.get_active_material(0)
	var curb_mesh: MeshInstance3D = $Road/SouthCurb
	var curb_mat := curb_mesh.get_active_material(0)
	var dash_mesh: MeshInstance3D = $Road/SouthEdge
	var dash_mat := dash_mesh.get_active_material(0)

	var ext_road := BoxMesh.new()
	ext_road.size = Vector3(50.0, 0.2, 7.0)
	var ext_road_inst := MeshInstance3D.new()
	ext_road_inst.mesh = ext_road
	ext_road_inst.material_override = road_mat
	ext_road_inst.position = Vector3(-55.0, -0.1, 0.0)
	ext_road_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ext.add_child(ext_road_inst)

	var ext_fp := BoxMesh.new()
	ext_fp.size = Vector3(50.0, 0.34, 1.3)
	var ext_curb := BoxMesh.new()
	ext_curb.size = Vector3(50.0, 0.2, 0.22)
	for z_sign in [-1.0, 1.0]:
		var fp := MeshInstance3D.new()
		fp.mesh = ext_fp
		fp.material_override = fp_mat
		fp.position = Vector3(-55.0, -0.03, z_sign * 4.36)
		fp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ext.add_child(fp)
		var curb := MeshInstance3D.new()
		curb.mesh = ext_curb
		curb.material_override = curb_mat
		curb.position = Vector3(-55.0, 0.08, z_sign * 3.61)
		curb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ext.add_child(curb)

	var ext_dash := BoxMesh.new()
	ext_dash.size = Vector3(2.2, 0.012, 0.14)
	for x in range(-33, -76, -5):
		var d := MeshInstance3D.new()
		d.mesh = ext_dash
		d.material_override = dash_mat
		d.position = Vector3(float(x), 0.008, 0.0)
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ext.add_child(d)

	var street_block_scene := load("res://assets/tests/urban_phase1/street_block_building.glb") as PackedScene
	var tech_park_scene := load("res://assets/tests/urban_phase1/tech_park_building.glb") as PackedScene
	var lamp_scene := load("res://scenes/tests/urban_streetlight.tscn") as PackedScene
	var materials := {}
	if street_block_scene != null:
		var b_south := street_block_scene.instantiate() as Node3D
		b_south.position = Vector3(-37.0, 0.0, -5.3)
		ext.add_child(b_south)
		for mesh: MeshInstance3D in b_south.find_children("*", "MeshInstance3D", true, false):
			_finish_materials(mesh, materials, Color(0.92, 0.95, 1.0), Color(1.0, 0.80, 0.50), 1.0)
	if tech_park_scene != null:
		var b_north := tech_park_scene.instantiate() as Node3D
		b_north.position = Vector3(-48.0, 0.0, 6.4)
		b_north.rotation.y = PI
		ext.add_child(b_north)
		for mesh: MeshInstance3D in b_north.find_children("*", "MeshInstance3D", true, false):
			_finish_materials(mesh, materials, Color(0.85, 0.95, 0.89), Color(0.86, 0.93, 1.0), 0.9)
	if lamp_scene != null:
		for lamp_spec in [
			{"pos": Vector3(-33.0, 0.14, -4.58), "rot": 0.0},
			{"pos": Vector3(-47.0, 0.14, 4.58), "rot": PI},
		]:
			var lamp := lamp_scene.instantiate() as Node3D
			lamp.position = lamp_spec.pos
			lamp.rotation.y = lamp_spec.rot
			ext.add_child(lamp)
			for mesh: MeshInstance3D in lamp.find_children("*", "MeshInstance3D", true, false):
				_finish_materials(mesh, materials, Color.WHITE, Color.WHITE, 1.0)


func _build_west_traffic_road() -> void:
	var ext := Node3D.new()
	ext.name = "WestTrafficRoad"
	add_child(ext)

	var road_mat := ($Road/Carriageway as MeshInstance3D).get_active_material(0)
	var fp_mat := ($Road/SouthFootpath as MeshInstance3D).get_active_material(0)
	var curb_mat := ($Road/SouthCurb as MeshInstance3D).get_active_material(0)
	var dash_mat := ($Road/SouthEdge as MeshInstance3D).get_active_material(0)

	const ROAD_LEN := 340.0
	const CENTER_X := 270.0 # Spans local x = 100..440 (world x = -100..-440)

	var road_mesh := BoxMesh.new()
	road_mesh.size = Vector3(ROAD_LEN, 0.2, 7.0)
	_add_static_box(ext, "TrafficCarriageway", Vector3(CENTER_X, -0.1, 0.0), road_mesh.size, road_mesh, road_mat)

	var fp_mesh := BoxMesh.new()
	fp_mesh.size = Vector3(ROAD_LEN, 0.34, 1.3)
	var curb_mesh := BoxMesh.new()
	curb_mesh.size = Vector3(ROAD_LEN, 0.2, 0.22)
	var edge_mesh := BoxMesh.new()
	edge_mesh.size = Vector3(ROAD_LEN, 0.012, 0.14)
	for z_sign in [-1.0, 1.0]:
		var gap_start := 349.9 if z_sign < 0.0 else 355.8
		var gap_end := 355.1 if z_sign < 0.0 else 362.2
		var seg1_len := gap_start - 100.0
		var seg1_cx := 100.0 + seg1_len * 0.5
		var seg2_len := 440.0 - gap_end
		var seg2_cx := gap_end + seg2_len * 0.5
		for seg in [[seg1_cx, seg1_len], [seg2_cx, seg2_len]]:
			var s_fp_mesh := BoxMesh.new()
			s_fp_mesh.size = Vector3(seg[1], 0.34, 1.3)
			var s_curb_mesh := BoxMesh.new()
			s_curb_mesh.size = Vector3(seg[1], 0.2, 0.22)
			_add_static_box(ext, "TrafficFootpath", Vector3(seg[0], -0.03, z_sign * 4.36), s_fp_mesh.size, s_fp_mesh, fp_mat)
			_add_static_box(ext, "TrafficCurb", Vector3(seg[0], 0.08, z_sign * 3.61), s_curb_mesh.size, s_curb_mesh, curb_mat)
		var edge := MeshInstance3D.new()
		edge.mesh = edge_mesh
		edge.material_override = dash_mat
		edge.position = Vector3(CENTER_X, 0.008, z_sign * 3.32)
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ext.add_child(edge)

	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(2.2, 0.012, 0.14)
	for x in range(102, 438, 5):
		var d := MeshInstance3D.new()
		d.mesh = dash_mesh
		d.material_override = dash_mat
		d.position = Vector3(float(x), 0.008, 0.0)
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ext.add_child(d)

	var lamp_scene := load("res://scenes/tests/urban_streetlight.tscn") as PackedScene
	var street_block_scene := load("res://assets/tests/urban_phase1/street_block_building.glb") as PackedScene
	var tech_park_scene := load("res://assets/tests/urban_phase1/tech_park_building.glb") as PackedScene
	var materials := {}
	if lamp_scene != null:
		for i in 24:
			var lx := 107.0 + float(i) * 14.0
			if i == 18:
				lx = 354.0
			var side := -1.0 if i % 2 == 0 else 1.0
			var lamp := lamp_scene.instantiate() as Node3D
			lamp.position = Vector3(lx, 0.14, side * 4.58)
			lamp.rotation.y = 0.0 if side < 0.0 else PI
			ext.add_child(lamp)
			for mesh: MeshInstance3D in lamp.find_children("*", "MeshInstance3D", true, false):
				_finish_materials(mesh, materials, Color.WHITE, Color.WHITE, 1.0)

	for i in 13:
		if i == 10:
			continue
		var bx := 112.0 + float(i) * 25.0
		for side_idx in 2:
			var is_south := side_idx == 0
			var use_tech := (i + side_idx) % 2 == 1
			var b_scene := tech_park_scene if use_tech else street_block_scene
			if b_scene == null:
				continue
			var b := b_scene.instantiate() as Node3D
			var z_off := (-6.5 if use_tech else -5.3) if is_south else (6.5 if use_tech else 5.3)
			b.position = Vector3(bx, 0.0, z_off)
			b.rotation.y = 0.0 if is_south else PI
			ext.add_child(b)
			var win_tint := Color(1.0, 0.80, 0.50) if (i + side_idx) % 2 == 0 else Color(0.86, 0.93, 1.0)
			for mesh: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
				_finish_materials(mesh, materials, Color(0.92, 0.95, 1.0), win_tint, 0.95)


func _add_static_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3,
		box_mesh: BoxMesh, mat: Material) -> void:
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = box_mesh
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	var body := StaticBody3D.new()
	body.name = "%sCollision" % node_name
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)


func _close_building_alleys() -> void:
	var group := Node3D.new()
	group.name = "AlleyClosures"
	add_child(group)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.28, 0.29, 0.31)
	wall_mat.roughness = 0.92

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.18, 0.19, 0.21)
	trim_mat.roughness = 0.85

	var fp_mat := ($Road/SouthFootpath as MeshInstance3D).get_active_material(0)

	# Local UrbanStreet coordinates (note: UrbanStreet is rotated 180 deg around Y at (0, 0.02, 16.1)).
	# Note: x = -3.8 already has the approved parking perimeter wall at z ~ 9.6; omit duplicate AlleyWall_00 there.
	var gaps := [
		# Gap west of parking wall / Vertex Tech Park (South side in local space, North in world space).
		{"pos": Vector3(13.0, 0.0, 6.15), "width": 6.5, "height": 2.5},
		{"pos": Vector3(36.0, 0.0, 5.85), "width": 6.5, "height": 2.5},
		{"pos": Vector3(60.0, 0.0, 5.85), "width": 6.5, "height": 2.5},
		{"pos": Vector3(81.5, 0.0, 5.85), "width": 6.5, "height": 2.5},
		# Opposite side alley gaps.
		{"pos": Vector3(1.0, 0.0, -5.85), "width": 6.5, "height": 2.5},
		{"pos": Vector3(25.0, 0.0, -5.85), "width": 6.5, "height": 2.5},
		{"pos": Vector3(50.0, 0.0, -5.85), "width": 6.5, "height": 2.5},
		{"pos": Vector3(75.0, 0.0, -5.85), "width": 6.5, "height": 2.5},
	]

	for i in gaps.size():
		var g: Dictionary = gaps[i]
		var w: float = g.width
		var h: float = g.height
		var pos: Vector3 = g.pos

		var wall_body := StaticBody3D.new()
		wall_body.name = "AlleyWall_%02d" % i
		wall_body.position = pos
		group.add_child(wall_body)

		var wall_mesh := BoxMesh.new()
		wall_mesh.size = Vector3(w, h, 0.35)
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = wall_mesh
		mesh_inst.material_override = wall_mat
		mesh_inst.position = Vector3(0.0, h * 0.5, 0.0)
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wall_body.add_child(mesh_inst)

		var cap_mesh := BoxMesh.new()
		cap_mesh.size = Vector3(w + 0.12, 0.14, 0.44)
		var cap_inst := MeshInstance3D.new()
		cap_inst.mesh = cap_mesh
		cap_inst.material_override = trim_mat
		cap_inst.position = Vector3(0.0, h + 0.07, 0.0)
		cap_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wall_body.add_child(cap_inst)

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(w, h, 0.4)
		col.shape = shape
		col.position = Vector3(0.0, h * 0.5, 0.0)
		wall_body.add_child(col)

		# Paved apron behind the footpath only (avoid overlapping the main sidewalk).
		var apron_mesh := BoxMesh.new()
		apron_mesh.size = Vector3(w, 0.28, 1.2)
		var apron := MeshInstance3D.new()
		apron.mesh = apron_mesh
		apron.material_override = fp_mat
		apron.position = Vector3(pos.x, -0.06, pos.z - (0.55 if pos.z > 0.0 else -0.55))
		apron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(apron)


func _spawn_footpath_pedestrians() -> void:
	var group := Node3D.new()
	group.name = "FootpathPedestrians"
	add_child(group)

	var shared_meshes := {
		"head": SphereMesh.new(),
		"torso": CapsuleMesh.new(),
		"limb": CapsuleMesh.new(),
	}
	(shared_meshes.head as SphereMesh).radius = 0.12
	(shared_meshes.head as SphereMesh).height = 0.24
	(shared_meshes.head as SphereMesh).radial_segments = 10
	(shared_meshes.head as SphereMesh).rings = 6
	(shared_meshes.torso as CapsuleMesh).radius = 0.17
	(shared_meshes.torso as CapsuleMesh).height = 0.62
	(shared_meshes.torso as CapsuleMesh).radial_segments = 10
	(shared_meshes.limb as CapsuleMesh).radius = 0.065
	(shared_meshes.limb as CapsuleMesh).height = 0.58
	(shared_meshes.limb as CapsuleMesh).radial_segments = 8

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.55, 0.38, 0.28)
	skin_mat.roughness = 0.85
	var pant_mat := StandardMaterial3D.new()
	pant_mat.albedo_color = Color(0.14, 0.16, 0.22)
	pant_mat.roughness = 0.9

	var shirt_colors := [
		Color(0.72, 0.76, 0.82),
		Color(0.20, 0.36, 0.56),
		Color(0.68, 0.32, 0.24),
		Color(0.26, 0.42, 0.34),
		Color(0.78, 0.66, 0.34),
	]
	var specs := [
		{"pos": Vector3(-12.0, 0.14, -4.18), "walk": true, "dir": 1.0, "min_x": -18.0, "max_x": 28.0, "speed": 1.15, "phase": 0.0},
		{"pos": Vector3(18.0, 0.14, -4.22), "walk": true, "dir": -1.0, "min_x": 4.0, "max_x": 52.0, "speed": 1.05, "phase": 1.7},
		{"pos": Vector3(44.0, 0.14, 4.18), "walk": true, "dir": 1.0, "min_x": 12.0, "max_x": 74.0, "speed": 1.1, "phase": 3.1},
		{"pos": Vector3(-14.5, 0.14, 4.20), "walk": true, "dir": -1.0, "min_x": -26.0, "max_x": -5.0, "speed": 0.95, "phase": 2.2},
		{"pos": Vector3(-9.2, 0.14, -4.35), "walk": false, "yaw": 0.35},
		{"pos": Vector3(-8.3, 0.14, -4.30), "walk": false, "yaw": -2.4},
		{"pos": Vector3(24.2, 0.14, 4.42), "walk": false, "yaw": 3.0},
	]

	for i in specs.size():
		var spec: Dictionary = specs[i]
		var shirt_mat := StandardMaterial3D.new()
		shirt_mat.albedo_color = shirt_colors[i % shirt_colors.size()]
		shirt_mat.roughness = 0.85
		var ped := _build_pedestrian(shared_meshes, skin_mat, shirt_mat, pant_mat)
		ped.root.name = "Pedestrian_%02d" % i
		ped.root.position = spec.pos
		group.add_child(ped.root)
		if spec.walk:
			ped.root.rotation.y = PI * 0.5 if spec.dir > 0.0 else -PI * 0.5
			_walkers.append({
				"node": ped.root,
				"leg_l": ped.leg_l,
				"leg_r": ped.leg_r,
				"arm_l": ped.arm_l,
				"arm_r": ped.arm_r,
				"dir": spec.dir,
				"min_x": spec.min_x,
				"max_x": spec.max_x,
				"speed": spec.speed,
				"phase": spec.phase,
			})
		else:
			ped.root.rotation.y = spec.yaw


func _build_pedestrian(meshes: Dictionary, skin_mat: Material, shirt_mat: Material,
		pant_mat: Material) -> Dictionary:
	var root := Node3D.new()
	var torso := MeshInstance3D.new()
	torso.mesh = meshes.torso
	torso.material_override = shirt_mat
	torso.position = Vector3(0.0, 0.98, 0.0)
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(torso)

	var head := MeshInstance3D.new()
	head.mesh = meshes.head
	head.material_override = skin_mat
	head.position = Vector3(0.0, 1.44, 0.0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(head)

	var leg_l := _ped_limb(meshes.limb, pant_mat, Vector3(-0.09, 0.70, 0.0), -0.28)
	var leg_r := _ped_limb(meshes.limb, pant_mat, Vector3(0.09, 0.70, 0.0), -0.28)
	var arm_l := _ped_limb(meshes.limb, shirt_mat, Vector3(-0.22, 1.18, 0.0), -0.24)
	var arm_r := _ped_limb(meshes.limb, shirt_mat, Vector3(0.22, 1.18, 0.0), -0.24)
	root.add_child(leg_l)
	root.add_child(leg_r)
	root.add_child(arm_l)
	root.add_child(arm_r)
	return {"root": root, "leg_l": leg_l, "leg_r": leg_r, "arm_l": arm_l, "arm_r": arm_r}


func _ped_limb(limb_mesh: Mesh, mat: Material, pivot_pos: Vector3, offset_y: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pivot_pos
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = limb_mesh
	mesh_inst.material_override = mat
	mesh_inst.position = Vector3(0.0, offset_y, 0.0)
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mesh_inst)
	return pivot
