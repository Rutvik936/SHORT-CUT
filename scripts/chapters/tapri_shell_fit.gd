@tool
extends Node3D
## Extend the existing shell toward the back and the refrigerator side.
## The original UVs, materials, counter and loose props are retained.

const SHELL_PARTS := [
	"Tapri_Corrugated_Roof",
	"Tapri_Lower_Blue_Walls",
	"Tapri_Upper_And_Back_Walls",
	"Tapri_Timber_Frame_And_Counter",
]


func _ready() -> void:
	for part_name in SHELL_PARTS:
		var part := find_child(part_name, true, false) as MeshInstance3D
		var original := part.mesh as ArrayMesh
		var fitted := ArrayMesh.new()
		for surface in original.get_surface_count():
			var arrays := original.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in vertices.size():
				var point := vertices[i]
				if part_name == "Tapri_Timber_Frame_And_Counter" and point.y < 1.08 and point.z > 0.42:
					continue
				point.x += 0.248 * smoothstep(0.64, 0.94, point.x)
				point.z -= 0.22 * smoothstep(0.28, 0.70, -point.z)
				vertices[i] = point
			arrays[Mesh.ARRAY_VERTEX] = vertices
			fitted.add_surface_from_arrays(original.surface_get_primitive_type(surface), arrays)
			fitted.surface_set_material(surface, original.surface_get_material(surface))
		part.mesh = fitted
