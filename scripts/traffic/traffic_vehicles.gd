class_name TrafficVehicles
extends RefCounted
## Only the visual layer changes. Traffic owns the original footprints, lamps and velocities.
const Models := preload("res://scripts/traffic/street_models.gd")
# Rear and front axle offsets (fraction of body length), hub height and track half-width.
const AXLES := {
	"hatchback": Vector4(-.334,.293,.31,.45), "sedan": Vector4(-.284,.317,.324,.45),
	"suv": Vector4(-.31,.296,.369,.442), "bus": Vector4(-.23,.28,.44,.40),
	"auto": Vector4(-.32,.386,.235,.41), "motorcycle": Vector4(-.34,.335,.31,.095),
	"delivery": Vector4(-.322,.35,.282,.09), "scooter": Vector4(-.32,.362,.242,.093)
}
# Model-space lens centres sampled on each atlas mesh (rear depth, height, front depth, height).
const LAMPS := {
	"hatchback": Vector4(.455,.55,.429,.46), "sedan": Vector4(.464,.555,.446,.465),
	"suv": Vector4(.452,.597,.439,.507), "bus": Vector4(.494,.29,.487,.29),
	"auto": Vector4(.50,.32,.41,.45), "motorcycle": Vector4(.422,.6,.386,.65),
	"delivery": Vector4(.395,.56,.307,.65), "scooter": Vector4(.466,.45,.289,.65)
}
static var spokes: ArrayMesh
static var lens: SphereMesh

static func create_vehicle(kind: String, body_color: Color) -> Dictionary:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	var visual := Node3D.new()
	visual.name = "Visuals"
	body.add_child(visual)

	var brake_mat := _emissive_mat(Color(0.85, 0.08, 0.08), 0.35)
	var left_ind_mat := _emissive_mat(Color(1.0, 0.62, 0.05), 0.0)
	var right_ind_mat := _emissive_mat(Color(1.0, 0.62, 0.05), 0.0)
	var head_mat := _emissive_mat(Color(1.0, 0.94, 0.78), 1.9)
	var wheels: Array[Node3D] = []
	var length := 3.45
	var width := 1.62
	var height := 1.48

	match kind:
		"bus":
			length = 9.00
			width = 2.38
			height = 2.85

		"suv":
			length = 4.40
			width = 1.82
			height = 1.72

		"sedan":
			length = 4.15
			width = 1.68
			height = 1.44

		"hatchback":
			length = 3.45
			width = 1.62
			height = 1.46

		"auto":
			length = 2.50
			width = 1.24
			height = 1.72

		"delivery", "motorcycle":
			length = 1.95
			width = 0.68
			height = 1.42

		_:
			length = 1.75
			width = 0.58
			height = 1.38

	var model_kind := kind if AXLES.has(kind) else "scooter"
	var narrow := width < 1.
	var roof := (1.17 if kind == "scooter" else 1.29) if narrow else height
	if kind == "bus": roof = 3.24
	Models.vehicle(visual,model_kind,Vector3(length,roof,width),body_color)
	if narrow or kind == "auto": Models.driver(visual,model_kind,body_color)
	var axle: Vector4 = AXLES[model_kind]
	for side in [-1.,1.]:
		for offset in [axle.x,axle.y]:
			var track := .065 if kind == "auto" and offset > 0 else axle.w
			var hub := MeshInstance3D.new()
			if not spokes: spokes = _hub()
			hub.mesh = spokes
			hub.scale = Vector3.ONE * axle.z * (.38 if narrow else .58)
			hub.position = Vector3(offset*length,axle.z,side*width*track)
			hub.visibility_range_end = 28.
			if kind == "auto" and offset < 0:
				# The open rickshaw shell only includes the front tyre.
				hub.mesh = preload("res://assets/street/auto_wheel.res")
				hub.scale = Vector3(.47,.47,.156)
				if side > 0: hub.rotation.y = PI
				hub.visibility_range_end = 160.
			hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			visual.add_child(hub)
			if kind == "auto" and offset < 0 and side > 0:
				# Rotate the mirrored outer face in the same world direction.
				var pivot := Node3D.new()
				visual.add_child(pivot)
				pivot.position = hub.position
				hub.reparent(pivot,false)
				hub.position = Vector3.ZERO
				wheels.append(pivot)
			else:
				wheels.append(hub)
		var lamps: Vector4 = LAMPS[model_kind]
		var z: float = width * side * (.045 if narrow else .32)
		var tail := Vector3(-length*lamps.x,roof*lamps.y,z)
		var front := Vector3(length*lamps.z,roof*lamps.w,z)
		var span := width * (.06 if narrow else .14)
		var slope := 0. if narrow or kind in ["auto","bus"] else (.38 if kind == "sedan" else .66)
		_lens(visual,tail,span,.055,side*slope,brake_mat)
		_lens(visual,tail+Vector3(0,-.041,0),span*.65,.022,side*slope,left_ind_mat if side < 0 else right_ind_mat)
		if kind != "auto" or side > 0:
			if kind == "auto": front.z = 0.
			_lens(visual,front,span,.068,-side*minf(.78,slope*1.6),head_mat)

	var col := CollisionShape3D.new()
	col.name = "Collision"
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, height, width)
	col.shape = shape
	col.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(col)

	return {
		"node": body,
		"kind": kind,
		"length": length,
		"width": width,
		"wheels": wheels,
		"brake_mat": brake_mat,
		"left_ind_mat": left_ind_mat,
		"right_ind_mat": right_ind_mat,
	}


# The tyres are part of each atlas. Rotate a shared five-spoke face over each hub.
static func _hub() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var alloy := _mat(Color("747678"),.38,.4)
	alloy.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(alloy)
	for i in 5:
		var axis := Vector3.UP.rotated(Vector3.BACK,i*TAU/5.)
		var across := axis.cross(Vector3.BACK)
		for v in [-across*.12,axis-across*.064,axis+across*.064,-across*.12,axis+across*.064,across*.12]:
			tool.add_vertex(v)
	tool.generate_normals()
	return tool.commit()

static func _lens(parent: Node3D, pos: Vector3, span: float, height: float, yaw: float, mat: Material) -> void:
	if not lens:
		lens = SphereMesh.new()
		lens.height = 1.
		lens.radial_segments = 10
		lens.rings = 4
	var inst := MeshInstance3D.new()
	inst.mesh = lens
	inst.material_override = mat
	inst.position = pos
	inst.rotation.y = yaw
	inst.scale = Vector3(.064,height,span)
	inst.visibility_range_end = 68.
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)


static func _mat(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


static func _emissive_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
