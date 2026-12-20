extends Node3D

const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const WHEEL_RADIUS := 0.321
const DIAL_AXIS := Vector3(0, 0.921, -0.39)
# Rider-side mirror, in the imported steering head's local coordinates.
const MIRROR_CENTER := Vector3(-0.355, 0.257, -0.073)
const MIRROR_NORMAL := Vector3(-0.24, 0.24, -0.94)

@onready var model: Node3D = $Lean/Bullet
@onready var steering: Node3D = model.find_child("Pivot_SteeringHead", true, false)
@onready var front_axle: Node3D = model.find_child("Pivot_FrontAxle", true, false)
@onready var rear_axle: Node3D = model.find_child("Pivot_RearAxle", true, false)
@onready var speed_needle: Node3D = model.find_child("Pivot_SpeedometerNeedle", true, false)
@onready var brake_lever: Node3D = model.find_child("Pivot_FrontBrakeLever", true, false)
@onready var tail_lamp: MeshInstance3D = model.find_child("Rear tail lamp plate bracket and wiring cover", true, false)
@onready var headlamp: MeshInstance3D = model.find_child("Round headlamp shell and optical fluting", true, false)
@onready var bike := get_parent() as Motorcycle

var _brake_lens: StandardMaterial3D
var _headlamp_lens: StandardMaterial3D
var _mirror_cue: Node3D


func _ready() -> void:
	# The main menu displays the same geometry without a motorcycle controller.
	set_physics_process(bike != null)
	_brake_lens = _local_lens(tail_lamp, "Red tail lens")
	_headlamp_lens = _local_lens(headlamp, "Headlamp optical face")


func _physics_process(delta: float) -> void:
	var in_use := bike.mode != Motorcycle.Mode.PARKED and not bike.petrol_check and bike.is_physics_processing()
	var steer_input := Input.get_axis("move_left", "move_right") if in_use else 0.0
	if bike.cinematic_drive:
		steer_input = bike.cinematic_input.x
	var travel := bike.get_position_delta().dot(-bike.global_basis.z)
	var spin := travel / WHEEL_RADIUS
	front_axle.rotation.x = wrapf(front_axle.rotation.x + spin, -PI, PI)
	rear_axle.rotation.x = wrapf(rear_axle.rotation.x + spin, -PI, PI)
	steering.rotation.y = move_toward(steering.rotation.y, steer_input * -0.32, 2.4 * delta)
	var riding := bike.mode == Motorcycle.Mode.RIDING and not bike.fallen
	var speed := bike.speed() if riding else 0.0
	var lean := -steer_input * 0.16 * clampf(speed / bike.max_speed, 0.0, 1.0)
	$Lean.rotation.z = move_toward($Lean.rotation.z, lean, 1.1 * delta)
	speed_needle.basis = Basis(DIAL_AXIS.normalized(), deg_to_rad(clampf(speed * 3.6 / 160.0, 0.0, 1.0) * 284.0))

	var brake := Input.get_action_strength("move_back") if in_use and riding and travel > 0.0 else 0.0
	if bike.cinematic_drive:
		brake = 0.
	brake_lever.rotation.y = brake * -0.22
	_brake_lens.emission_energy_multiplier = brake * 2.0
	var light := bike.get_node_or_null("Headlight") as SpotLight3D
	_headlamp_lens.emission_energy_multiplier = light.light_energy if light != null and light.visible else 0.0
	_fit_mirror_cue()


func _fit_mirror_cue() -> void:
	if not is_instance_valid(_mirror_cue):
		_mirror_cue = bike.get_node_or_null("Mirror") as Node3D
		if _mirror_cue == null:
			return
		# Keep the existing scare node and timer. Its old glass was a separate visual proxy.
		_mirror_cue.get_node("Glass").hide()
		_mirror_cue.get_node("Silhouette").scale = Vector3.ONE * 0.54
	var face := Basis.looking_at(-MIRROR_NORMAL)
	_mirror_cue.global_transform = steering.global_transform * Transform3D(face, MIRROR_CENTER + MIRROR_NORMAL * 0.010)


func _local_lens(part: MeshInstance3D, material_name: String) -> StandardMaterial3D:
	for index in part.mesh.get_surface_count():
		var source := part.mesh.surface_get_material(index) as StandardMaterial3D
		if source != null and source.resource_name.contains(material_name):
			var lens := source.duplicate() as StandardMaterial3D
			lens.emission_enabled = true
			lens.emission = source.albedo_color
			lens.emission_energy_multiplier = 0.0
			part.set_surface_override_material(index, lens)
			return lens
	push_error("Bullet lens material missing: " + material_name)
	return StandardMaterial3D.new()
