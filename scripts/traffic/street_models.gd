extends RefCounted
## Shared meshes, texture atlases and Godot-generated LODs. Model forward is +Z.
const VEHICLES := {
	"hatchback": preload("res://assets/street/hatchback.glb"),
	"sedan": preload("res://assets/street/sedan.glb"),
	"suv": preload("res://assets/street/suv.glb"),
	"motorcycle": preload("res://assets/street/motorcycle.glb"),
	"scooter": preload("res://assets/street/scooter.glb"),
	"delivery": preload("res://assets/street/delivery.glb"),
	"auto": preload("res://assets/street/auto.glb"),
	"bus": preload("res://assets/street/bus.glb"),
	"truck": preload("res://assets/street/truck.glb")
}
const DRIVER := preload("res://assets/street/casual-man.glb")

static var ground_shadow: QuadMesh

static func contact(parent: Node3D, length: float, width: float) -> void:
	# One soft, local contact patch. No extra light or shadow map.
	if not ground_shadow:
		ground_shadow = QuadMesh.new()
		ground_shadow.orientation = PlaneMesh.FACE_Y
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://assets/street/contact.gdshader")
		ground_shadow.material = mat
	var shadow := MeshInstance3D.new()
	shadow.name = "Contact"
	shadow.mesh = ground_shadow
	shadow.position.y = .011
	shadow.scale = Vector3(length*1.11,1.,width*1.24)
	shadow.visibility_range_end = 43.
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shadow)

static func vehicle(parent: Node3D, kind: String, size: Vector3, tint: Color) -> void:
	contact(parent,size.x,size.z)
	var model: Node3D = VEHICLES[kind].instantiate()
	parent.add_child(model)
	var surface: MeshInstance3D = model.find_children("*","MeshInstance3D",true,false)[0]
	var bounds := surface.get_aabb()
	var fit := Vector3(size.z,size.y,size.x) / bounds.size
	model.rotation.y = PI/2
	model.scale = fit
	var center := bounds.get_center()
	center.y = bounds.position.y
	model.position = -(model.basis * center)
	surface.visibility_range_end = 160.
	surface.lod_bias = .72
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint: StandardMaterial3D = surface.get_active_material(0).duplicate()
	paint.albedo_color = Color.WHITE.lerp(tint,.65 if kind in ["sedan","suv"] else .36)
	surface.material_override = paint

static func outfit(model: Node3D, color: Color) -> void:
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visibility_range_end = 85.
		mesh.lod_bias = .65
		for i in mesh.mesh.get_surface_count():
			var mat: StandardMaterial3D = mesh.get_active_material(i)
			if mat.resource_name.begins_with("Tee_") or mat.resource_name.begins_with("Shirt_"):
				var cloth := mat.duplicate() as StandardMaterial3D
				cloth.albedo_color = color
				mesh.set_surface_override_material(i,cloth)

static func driver(parent: Node3D, kind: String, tint: Color) -> void:
	var driver_model := DRIVER.instantiate() as Node3D
	parent.add_child(driver_model)
	driver_model.name = "Driver"
	driver_model.rotation.y = PI/2
	driver_model.scale = Vector3.ONE * .92
	var enclosed := kind == "auto"
	# Hips follow the seat, independently of the unchanged vehicle hitbox.
	var seat: Vector2 = {"auto": Vector2(.28,.745),"delivery": Vector2(-.18,.838),
		"motorcycle": Vector2(-.25,.976),"scooter": Vector2(-.213,.75)}[kind]
	driver_model.position = Vector3(seat.x,seat.y-.97*.92,0)
	outfit(driver_model, Color("717569").lerp(tint,.6))
	var rig: Skeleton3D = driver_model.find_children("*","Skeleton3D",true,false)[0]
	var lean := .10 if enclosed else (.38 if kind == "motorcycle" else .15)
	rig.set_bone_pose_rotation(rig.find_bone("Spine"), Quaternion(Vector3.RIGHT,lean))
	rig.set_bone_pose_rotation(rig.find_bone("Neck"), Quaternion(Vector3.RIGHT,-lean*.8))
	for side in ["_L","_R"]:
		var sign_side := 1. if side == "_L" else -1.
		var thigh := Quaternion(Vector3.UP,sign_side*.26) * Quaternion(Vector3.RIGHT,-1.58 if enclosed else (-1.35 if kind == "scooter" else -1.14))
		rig.set_bone_pose_rotation(rig.find_bone("UpperLeg"+side),thigh)
		rig.set_bone_pose_rotation(rig.find_bone("LowerLeg"+side),Quaternion(Vector3.RIGHT,1.91 if enclosed else (1.34 if kind == "scooter" else 1.78)))
		rig.set_bone_pose_rotation(rig.find_bone("Foot"+side),Quaternion(Vector3.RIGHT,-.52))
		var reach := Quaternion(Vector3.RIGHT,-1.26 if kind == "motorcycle" else -1.11) * Quaternion(Vector3.BACK,-sign_side*.60)
		rig.set_bone_pose_rotation(rig.find_bone("UpperArm"+side),reach)
		rig.set_bone_pose_rotation(rig.find_bone("LowerArm"+side),Quaternion(Vector3.RIGHT,-.89))
		rig.set_bone_pose_rotation(rig.find_bone("Hand"+side),Quaternion(Vector3.RIGHT,.99))
