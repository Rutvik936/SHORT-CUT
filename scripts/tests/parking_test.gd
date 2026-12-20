extends Node3D
## Test-only collision and staging. The imported GLB resources are left intact.

const SOLIDS := ["BoundaryWalls", "Planters", "OfficeBuilding", "OfficeTrim", "OfficeWindows",
	"BikeCanopyFrame", "BikeCanopyRoof", "EntryGatePillars", "GuardCabin", "GuardCabinTrim", "GuardCabinGlass"]
const GoldenHour := preload("res://scripts/tests/parking_golden_hour.gd")
const Cinematic := preload("res://scripts/tests/parking_cinematic.gd")

@export var standalone_surroundings := true

func _ready() -> void:
	for name in SOLIDS:
		var mesh := $Parking.find_child(name, true, false) as MeshInstance3D
		mesh.create_trimesh_collision()
	var arm := $Parking.find_child("BoomBarrierArm", true, false) as MeshInstance3D
	var hinge := Vector3(-2.85, 1.02, 9.65)
	var rotation := Basis(Vector3.BACK, deg_to_rad(85.0))
	arm.transform = Transform3D(rotation, hinge - rotation * hinge)
	arm.create_trimesh_collision()
	# The connected production scene already contains the editable forecourt.
	if standalone_surroundings:
		var polish := GoldenHour.new()
		polish.name = "GoldenHourVisuals"
		add_child(polish)
		polish.build($Parking, $TemporaryExitRoad/Surface)
	else:
		var stub := $TemporaryExitRoad
		remove_child(stub)
		stub.queue_free()
	var cinematic := Cinematic.new()
	cinematic.name = "CinematicFinish"
	add_child(cinematic)
	cinematic.apply(self, standalone_surroundings)
	for z in [-0.2, 1.0, 3.4, 4.6, 5.8]:
		_box("DisplayBike", Vector3(-9.8, 0.46, z), Vector3(1.8, 0.88, 0.34))
	for z in [-0.9, 1.3, 3.5, 5.7]:
		_box("ParkedCar", Vector3(9.1, 0.56, z), Vector3(4.15, 1.12, 1.74))
	_box("ParkingPaverCollision", Vector3(0, -0.08, 1.2), Vector3(24.4, 0.20, 22.8))
	var coordinates := $Player.get_node("Interaction/HUD/DebugCoordinates") as Label
	if is_instance_valid(coordinates) and OS.is_debug_build():
		coordinates.show()
		coordinates._update_coordinates()
		coordinates.refresh.start()


func _box(label: String, center: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = label
	if label == "ParkingPaverCollision":
		body.add_to_group(&"recovery_road")
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	body.add_child(collision)
	add_child(body, true)
	body.position = center
