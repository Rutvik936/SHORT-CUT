extends Node3D

# The Bullet export faces +Z. Its hand markers sit on the bar ends, 37 mm
# outboard of the rubber centre. Solve back from there to the wrist and elbow.

const PALM := Vector3(0, 0.036, 0.064)
@onready var bike = get_parent()
@onready var visuals = $"../Visuals"
@onready var left: Node3D = visuals.steering.find_child("MARK_LeftHand", true, false)
@onready var right: Node3D = visuals.steering.find_child("MARK_RightHand", true, false)
@onready var throttle: Node3D = visuals.steering.find_child("Pivot_Throttle", true, false)
@onready var clutch: Node3D = visuals.steering.find_child("Pivot_ClutchLever", true, false)
var release := 0.0
var cap_reach := 0.0
var cap_hold := Transform3D.IDENTITY
var ignition := 0.0
var _button_time := 0.0
var _twist := 0.0
var launch_twist := 0.0
var throttle_closeup := 0.0
@onready var grip_rest: Basis = throttle.basis
const GRIP_AXIS := Vector3(-0.963771, 0.0, -0.266731)
var _squeeze := 0.0
var _brake := 0.0
var _phase := 0.0
var tremor := 0.0
var start_press := 0.0
@onready var seat: Node3D = visuals.model.find_child("MARK_RiderSeat", true, false)
@onready var foot_l: Node3D = visuals.model.find_child("MARK_LeftFoot", true, false)
@onready var foot_r: Node3D = visuals.model.find_child("MARK_RightFoot", true, false)

func press_starter() -> void:
	_button_time = 0.36

func _physics_process(delta: float) -> void:
	visible = bike.mode == bike.Mode.RIDING and not bike.fallen and release < 1.0
	# The escape camera owns the grip briefly before the riding handoff.
	if not visible and launch_twist <= 0.0:
		if _twist or _squeeze or _button_time or _brake:
			_twist = 0.0
			_squeeze = 0.0
			_button_time = 0.0
			_brake = 0.0
			clutch.rotation.y = 0.0
			throttle.basis = grip_rest
		return
	var live: bool = visible and bike.is_physics_processing() and not bike.petrol_check
	var drive := Input.get_action_strength("move_forward") if live and bike.engine_running else launch_twist
	if bike.cinematic_drive:
		drive = bike.cinematic_input.y
	var braking := clampf(-visuals.brake_lever.rotation.y / 0.22, 0.0, 1.0) if visible else 0.0
	_button_time = maxf(0.0, _button_time - delta)
	var press := maxf(ignition, sin(PI * _button_time / 0.36))
	# Automatic transmission. Feather the clutch at launch, on braking and at restart.
	var engage := maxf(press, maxf(braking, drive * (1.0 - smoothstep(0.0, 1.5, absf(bike._speed)))))
	_twist = move_toward(_twist, drive * (1.0 - braking), delta * 7.0)
	_squeeze = move_toward(_squeeze, engage, delta * 8.0)
	_brake = move_toward(_brake, braking, delta * 12.0)
	clutch.rotation.y = 0.24 * _squeeze
	# The tilted rubber grip and palm rotate about the same line in the
	# chase insert. Blend back to the regular rider pose on the pull-out.
	if throttle_closeup > 0.0:
		var ordinary := Basis(Vector3.RIGHT, -0.22 * _twist)
		var rolled := Basis(GRIP_AXIS, _roll_angle())
		throttle.basis = grip_rest * ordinary.slerp(rolled, throttle_closeup)
	else:
		throttle.rotation.x = -0.22 * _twist
	_phase = fmod(_phase + delta * (72.0 + 6.0 * absf(bike._speed)), TAU)
	tremor = sin(_phase) * 0.00085 if bike.engine_running else 0.0
	start_press = press

func _roll_angle() -> float:
	return lerpf(-0.33, 0.51, _twist)

# World-space wrist goal in metres. No camera-space scaling or extended sleeve.
func wrist_goal(side: float) -> Transform3D:
	var anchor := left if side < 0.0 else right
	var bar := anchor.global_basis * Basis(Vector3.UP, PI)
	var grip := anchor.global_position + bar * Vector3(-0.037 * side, -0.011 + tremor, 0.008)
	var twist := _twist if side > 0.0 else 0.0
	var press := start_press if side > 0.0 else 0.0
	var angle := lerpf(0.22 * twist, _roll_angle(), throttle_closeup) if side > 0.0 else 0.0
	var palm := bar * Basis(Vector3.UP, -0.27 * side) * Basis(Vector3.RIGHT, angle - 0.09)
	var wrist := grip + palm * PALM - bar.x * (0.010 * press)
	var goal := Transform3D(palm, wrist)
	return goal.interpolate_with(cap_hold, cap_reach) if side > 0.0 and cap_reach > 0.0 else goal
