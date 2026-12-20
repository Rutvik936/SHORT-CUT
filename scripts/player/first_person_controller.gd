extends CharacterBody3D

const RunState := preload("res://scripts/state/run_state.gd")

@export var run_state: RunState
@export_range(0.1, 20.0, 0.1) var walk_speed: float = 3.5
@export_range(0.1, 20.0, 0.1) var sprint_speed: float = 6.0
@export_range(0.1, 1.0, 0.05) var jump_height: float = 0.45
@export_range(0.0001, 0.02, 0.0001) var mouse_sensitivity: float = 0.0025

const PITCH_LIMIT: float = deg_to_rad(85.0)
const CROUCH := &"temple_crouch"
const CROUCH_HEIGHT := 1.1
const CROUCH_SPEED := 1.8

var encounter_motion_locked := false
var encounter_sprint_blocked := false
var haveli_pull_velocity := Vector3.ZERO
var encounter_look: Callable
var sprint_drain_policy: Callable
var crouch_allowed: Callable
var crouched := false
var standing_shape: CapsuleShape3D
var crouch_shape: CapsuleShape3D
var standing_camera_height: float
var standing_collision_height: float

@onready var camera: Camera3D = $Camera3D
@onready var capsule: CollisionShape3D = $Collision
@onready var interaction = $Interaction


func is_hiding() -> bool:
	return interaction.is_hiding()


func _ready() -> void:
	var preferences := get_node_or_null("/root/InterfaceSettings")
	if preferences:
		preferences.changed.connect(_apply_input_settings)
		_apply_input_settings()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _apply_input_settings() -> void:
	var settings: Dictionary = get_node("/root/InterfaceSettings").values
	mouse_sensitivity = settings.mouse
	var hands := camera.get_node_or_null("Hands")
	if hands and "camera_motion" in hands:
		if not hands.has_meta("authored_motion"):
			hands.set_meta("authored_motion", hands.camera_motion)
		hands.camera_motion = hands.get_meta("authored_motion") if settings.camera_shake else 0.0


func _unhandled_input(event: InputEvent) -> void:
	if _handle_gameplay_input(event, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		get_viewport().set_input_as_handled()


func _handle_gameplay_input(event: InputEvent, mouse_captured: bool) -> bool:
	if event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return true
	if event.is_action_pressed("capture_mouse") and not mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return true
	if event is InputEventMouseMotion and mouse_captured:
		apply_mouse_look(event.screen_relative)
		return false
	return mouse_captured and interaction.queue_input(event)


func apply_mouse_look(motion: Vector2) -> void:
	if encounter_look.is_valid():
		encounter_look.call(motion)
		return
	if interaction.has_vehicle():
		camera.rotate_y(-motion.x * mouse_sensitivity)
	else:
		rotate_y(-motion.x * mouse_sensitivity)
	camera.rotation.x = clampf(camera.rotation.x - motion.y * mouse_sensitivity, -PITCH_LIMIT, PITCH_LIMIT)

func enable_crouch(allowed: Callable) -> void:
	crouch_allowed = allowed
	if not InputMap.has_action(CROUCH):
		InputMap.add_action(CROUCH)
		var control := InputEventKey.new()
		control.physical_keycode = KEY_CTRL
		InputMap.action_add_event(CROUCH, control)
	standing_shape = capsule.shape as CapsuleShape3D
	crouch_shape = standing_shape.duplicate() as CapsuleShape3D
	crouch_shape.height = CROUCH_HEIGHT
	standing_camera_height = camera.position.y
	standing_collision_height = capsule.position.y

func restore_stance(low: bool) -> void:
	if crouch_shape == null or crouched == low:
		return
	crouched = low
	capsule.shape = crouch_shape if low else standing_shape
	var lowered := standing_shape.height - CROUCH_HEIGHT if low else 0.0
	capsule.position.y = standing_collision_height - lowered * 0.5
	camera.position.y = standing_camera_height - lowered

func _standing_clear() -> bool:
	var pose := capsule.global_transform
	pose.origin.y += standing_collision_height - capsule.position.y + 0.015
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = standing_shape
	query.transform = pose
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func _physics_process(delta: float) -> void:
	if interaction.has_vehicle():
		return
	if is_hiding():
		if run_state != null:
			run_state.recover_stamina(delta, false)
		return

	if crouch_allowed.is_valid():
		if crouch_allowed.call() and Input.is_action_pressed(CROUCH):
			restore_stance(true)
		elif crouched and _standing_clear():
			restore_stance(false)

	# get_vector limits combined input to unit length, including diagonals.
	var movement := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if encounter_motion_locked:
		movement = Vector2.ZERO
	var forward := -camera.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	var direction := right * movement.x - forward * movement.y
	var sprinting := not crouched and Input.is_action_pressed("sprint") and not encounter_sprint_blocked and not encounter_motion_locked
	if run_state != null:
		var drain: float = sprint_drain_policy.call() if sprint_drain_policy.is_valid() else -1.0
		sprinting = run_state.update_sprint(sprinting, not movement.is_zero_approx(), delta, drain)
	var speed := CROUCH_SPEED if crouched else (sprint_speed if sprinting else walk_speed)
	velocity.x = direction.x * speed + haveli_pull_velocity.x
	velocity.z = direction.z * speed + haveli_pull_velocity.z

	if is_on_floor() and Input.is_action_just_pressed("jump") and not encounter_motion_locked:
		velocity.y = sqrt(2.0 * absf(get_gravity().y) * jump_height)
	elif not is_on_floor():
		velocity += get_gravity() * delta

	move_and_slide()
