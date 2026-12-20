extends Node3D

const JEEP := Vector3(24.60, 11.75, -1669.70)
const CANISTER_SOCKET := Vector3(24.10, 12.35, -1669.10)
const TEMPLE_ARRIVAL := Vector3(-14.720, 15.721, -1687.320)
const TAPRI_ARRIVAL := Vector3(0, 0.001, -101)
const TEMPLE_EXIT_X := -22.24
const FINAL_EXIT_Z := -48.00

const STONE := Color(0.32, 0.30, 0.26)
const WOOD := Color(0.26, 0.15, 0.09)
const RUST := Color(0.37, 0.20, 0.13)
const METAL := Color(0.16, 0.18, 0.16)
var materials: Dictionary[Color, StandardMaterial3D] = {}


func build(toilet: bool) -> void:
	_jeep_platform(toilet)
	if toilet:
		_toilet_connector()
	else:
		_main_connector()
	_temple_platform()


func _jeep_platform(toilet: bool) -> void:
	_pier("JeepPier1", 22, -1673, 5.422500, 11.57, 0.55)
	_pier("JeepPier2", 26, -1673, 5.387504, 11.57, 0.55)
	_pier("JeepPier3", 22, -1667, 5.854398, 11.57, 0.55)
	_pier("JeepPier4", 26, -1667, 5.413996, 11.57, 0.55)
	_box("JeepPlatform", Vector3(24, 11.66, -1670), Vector3(5, 0.18, 7), STONE)
	var southeast := Vector3(26.5, 11.75, -1673.5)
	var northeast := Vector3(26.5, 11.75, -1666.5)
	var northwest := Vector3(21.5, 11.75, -1666.5)
	_rail("JeepSouthGuard", Vector3(23.18, 11.75, -1673.5), southeast)
	_rail("JeepEastGuard", southeast, northeast)
	_rail("JeepWestGuard", northwest, Vector3(21.50, 11.75, -1671.66))
	if toilet:
		_rail("JeepNorthEastGuard", northeast, Vector3(24.84, 11.75, -1666.5))
		_rail("JeepNorthWestGuard", Vector3(22.56, 11.75, -1666.5), northwest)
	else:
		_rail("JeepNorthGuard", northeast, northwest)
	_ramp("PlatformBridge", Vector3(20.45, 11.75, -1673.50), Vector3(22.70, 11.75, -1672.46), 2.10)
	_rail("BridgeSouthGuard", Vector3(20.87, 11.75, -1674.53), Vector3(23.18, 11.75, -1673.50))

	_box("StaticJeepBed", JEEP + Vector3.UP * 0.15, Vector3(1.85, 0.30, 3.80), RUST)
	_box("StaticJeepRoof", JEEP + Vector3(0, 1.75, 0.60), Vector3(1.85, 0.14, 2.50), METAL)
	# The remaining shell is decorative. The verified bed and roof define the pickup clearance.
	_box("JeepHood", JEEP + Vector3(0, 0.49, -1.38), Vector3(1.73, 0.41, 0.92), RUST, Basis.IDENTITY, false)
	_box("JeepGrille", JEEP + Vector3(0, 0.36, -1.87), Vector3(1.42, 0.32, 0.06), METAL, Basis.IDENTITY, false)
	for pair: Vector2 in [Vector2(-0.80, -1.15), Vector2(0.80, -1.15), Vector2(-0.80, 1.17), Vector2(0.80, 1.17)]:
		_box("JeepWheel", JEEP + Vector3(pair.x, 0.24, pair.y), Vector3(0.25, 0.48, 0.62), METAL, Basis.IDENTITY, false)
	for pair: Vector2 in [Vector2(0.87, -0.54), Vector2(0.87, 1.76), Vector2(-0.87, 1.76)]:
		_box("JeepRoofSupport", JEEP + Vector3(pair.x, 0.97, pair.y), Vector3(0.07, 1.46, 0.08), RUST, Basis.IDENTITY, false)


func _main_connector() -> void:
	var west := Vector3(18.35, 7.882823, -1644)
	var level_west := Vector3(19.05, 8.10, -1644)
	var level_east := Vector3(20.65, 8.10, -1644)
	var east := Vector3(21.55, 7.550001, -1644)
	_ramp("RockyWestTie", west, level_west, 1.50)
	_ramp("RockyGapDeck", level_west, level_east, 1.50)
	_ramp("RockyEastTie", level_east, east, 1.50)


func _toilet_connector() -> void:
	_box("DoorwayDeck", Vector3(19.08, 11.66, -1673.50), Vector3(2.74, 0.18, 2.10), STONE)
	_rail("DoorwayNorth", Vector3(18.02, 11.75, -1672.45), Vector3(20.10, 11.75, -1672.45))
	_rail("DoorwaySouth", Vector3(18.02, 11.75, -1674.55), Vector3(20.44, 11.75, -1674.55))
	var start := Vector3(23.70, 11.75, -1666.56)
	var mid := Vector3(23.30, 9.90, -1660.82)
	var end := Vector3(21.70, 7.593554, -1654.45)
	_pier("ToiletConnectorPier", mid.x, mid.z, 6.801234, 9.72, 0.55)
	_guarded_ramp("ToiletRockyUpper", start, mid)
	_guarded_ramp("ToiletRockyLower", mid, end, 0.25)


func _temple_platform() -> void:
	_pier("TemplePier1", -23.5, -1688.85, 14.508021, 15.54, 0.56)
	_pier("TemplePier2", -14.5, -1688.85, 14.508021, 15.54, 0.56)
	_pier("TemplePier3", -23.5, -1685.85, 13.224722, 15.54, 0.56)
	_pier("TemplePier4", -14.5, -1685.85, 13.224722, 15.54, 0.56)
	_box("LevelRidingSurface", Vector3(-18.75, 15.63, -1687.32), Vector3(10.60, 0.18, 3.90), STONE)
	_ramp("CourtyardWalkingSeam", Vector3(-18.35, 15.72, -1688.89), Vector3(-18.35, 16, -1692.36), 2.20)


func _guarded_ramp(label: String, a: Vector3, b: Vector3, west_setback := 0.0) -> void:
	var side := Vector3.UP.cross(b - a).normalized() * 1.005
	_ramp(label, a, b, 2.10)
	_rail(label + "East", a + side, b + side)
	_rail(label + "West", a - side, b - side - (b - a).normalized() * west_setback)


func _pier(label: String, x: float, z: float, ground_y: float, top: float, width: float) -> void:
	var bottom := ground_y - 0.10
	_box(label, Vector3(x, (bottom + top) * 0.5, z), Vector3(width, top - bottom, width), STONE)


func _ramp(label: String, a: Vector3, b: Vector3, width: float) -> void:
	var frame := _along(a, b)
	_box(label, (a + b) * 0.5 - frame.y * 0.09, Vector3(width, 0.18, a.distance_to(b) + 0.05), STONE, frame)


func _rail(label: String, a: Vector3, b: Vector3) -> void:
	_box(label, (a + b) * 0.5 + Vector3.UP * 0.61,
		Vector3(0.09, 1.22, a.distance_to(b)), WOOD, _along(a, b))


func _along(a: Vector3, b: Vector3) -> Basis:
	var along := (b - a).normalized()
	var across := Vector3.UP.cross(along).normalized()
	return Basis(across, along.cross(across), along)


func _box(label: String, at: Vector3, size: Vector3, tint: Color, basis := Basis.IDENTITY, solid := true) -> void:
	var piece: Node3D = StaticBody3D.new() if solid else Node3D.new()
	piece.name = label
	add_child(piece, true)
	piece.global_transform = Transform3D(basis, at)
	var view := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	if not materials.has(tint):
		var material := StandardMaterial3D.new()
		material.albedo_color = tint
		material.roughness = 0.93
		materials[tint] = material
	mesh.material = materials[tint]
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(view)
	if solid:
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		piece.add_child(collision)

