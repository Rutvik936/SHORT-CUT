extends StaticBody3D

const PILLAR_EXPORT := preload("res://temple 3d/Temple Pillar.glb")
const BAKED_MATERIAL := "Basalt | baked for game"


func _ready() -> void:
	# The source export also contains a cube and two unbaked pillar revisions.
	var source := PILLAR_EXPORT.instantiate()
	var baked: MeshInstance3D
	for candidate in source.find_children("*", "MeshInstance3D", true, false):
		var model := candidate as MeshInstance3D
		var material := model.get_active_material(0)
		if material != null and material.resource_name == BAKED_MATERIAL:
			if baked != null:
				push_error("Multiple baked pillars in the test export.")
				source.free()
				return
			baked = model
	if baked == null:
		push_error("The baked basalt pillar is missing from the test export.")
		source.free()
		return
	var visual := MeshInstance3D.new()
	visual.name = "BakedPillar"
	visual.mesh = baked.mesh
	visual.material_override = baked.get_active_material(0)
	# The selected export node is already upright, centred and grounded.
	source.free()
	var collision := CollisionShape3D.new()
	collision.name = "PillarCollision"
	collision.shape = visual.mesh.create_trimesh_shape()
	add_child(visual)
	add_child(collision)
