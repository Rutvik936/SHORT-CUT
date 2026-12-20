extends Node3D
## Keep the artist's placements in StaticLayout. Split wide batches so the
## renderer can cull distant groups independently when the road bends.
enum Group { TREE, SHRUB, SEDAN }

func _ready() -> void:
	var layout: Node3D = get_parent().get_node("StaticLayout")
	for id in ["StageDTreeCanopies", "DistantJamTails", "DistantJamHeads"]:
		layout.get_node(id).hide()
	_partition(layout.get_node("StageDTreeTrunks"), preload("res://scenes/city/CrownFar.res"), Group.TREE)
	_partition(layout.get_node("StageDBushes"), _model_mesh(preload("res://assets/street/shrub.glb")), Group.SHRUB)
	_partition(layout.get_node("DistantJamBodies"), _model_mesh(preload("res://assets/street/sedan.glb")), Group.SEDAN)

func _model_mesh(scene: PackedScene) -> Mesh:
	var model := scene.instantiate()
	var mesh: Mesh = model.find_children("*", "MeshInstance3D", true, false)[0].mesh
	model.free()
	return mesh

func _partition(source: MultiMeshInstance3D, mesh: Mesh, kind: Group) -> void:
	var poses := {}
	for i in source.multimesh.instance_count:
		var t := source.multimesh.get_instance_transform(i)
		var section := floori((-t.origin.x - 595.) / 22.) if kind == Group.SEDAN else floori(t.origin.x / 28.)
		if not poses.has(section):
			poses[section] = []
		var size := 1. + .17 * sin(i * 2.37)
		t.origin.y = .01
		match kind:
			Group.TREE:
				t.basis = Basis(Vector3.UP, i * 1.38).scaled(Vector3(2.4, 2.35, 2.4) * size)
			Group.SHRUB:
				t.basis = Basis(Vector3.UP, i * 1.09).scaled(Vector3(9., 3.2, 9.) * size)
			Group.SEDAN:
				t.origin.y = .70
				t.basis = Basis(Vector3.UP, -PI * .5) * Basis.from_scale(Vector3(2., 2.22, 2.12))
		poses[section].append(t)
	for section in poses:
		var chunk := MultiMeshInstance3D.new()
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = poses[section].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i, poses[section][i])
		chunk.name = "%s_%d" % [source.name, section]
		chunk.multimesh = batch
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.lod_bias = .45
		chunk.visibility_range_end = 98. if kind == Group.SEDAN else (105. if kind == Group.TREE else 73.)
		chunk.visibility_range_end_margin = 8.
		add_child(chunk)
		chunk.global_transform = source.global_transform
	source.hide()
