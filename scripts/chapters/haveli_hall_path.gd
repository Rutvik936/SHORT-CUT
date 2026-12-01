extends RefCounted

const Path := preload("res://scripts/chapters/haveli_throw_path.gd")
const LANDING := Vector3(-2.15, 0.0, 11.80)
const ACTOR_START := Vector3(1.10, 0.0, 8.50)
const ACTOR_STOP := Vector3(-0.70, 0.0, 10.45)
const FLOOR_EYE := 0.32
const LIFT_AT := 8.30
const SLAM_AT := 10.55
const THROW_AT := 10.80
const LAND_AT := 13.20
const APPROACH_AT := 16.95
const PRAYER_AT := 20.95
const STANDING_AT := 26.0
const FINISH_AT := 41.95


## Wada-local feet in XYZ and first-person eye height above the feet in W.
static func pose_at(t: float) -> Vector4:
	if t < THROW_AT:
		var lift := smoothstep(LIFT_AT, 9.55, t)
		var drop := clampf(inverse_lerp(9.85, SLAM_AT, t), 0.0, 1.0)
		var retract := drop * drop
		var rising_eye := lerpf(FLOOR_EYE, 0.92, smoothstep(7.0, LIFT_AT, t))
		var eye := lerpf(lerpf(rising_eye, Path.EYE_HEIGHT, lift), FLOOR_EYE, retract)
		return Vector4(Path.LANDING.x, 1.35 * lift * (1.0 - retract), Path.LANDING.z, eye)
	if t < LAND_AT:
		var u := inverse_lerp(THROW_AT, LAND_AT, t)
		var arc := 4.0 * u * (1.0 - u)
		var feet := Path.LANDING.lerp(LANDING, smoothstep(0.0, 1.0, u))
		return Vector4(feet.x, 0.85 * arc, feet.z, lerpf(FLOOR_EYE, Path.EYE_HEIGHT, arc))
	var standing := smoothstep(22.45, STANDING_AT, t)
	return Vector4(LANDING.x, LANDING.y, LANDING.z, lerpf(FLOOR_EYE, Path.EYE_HEIGHT, standing))


static func actor_at(t: float, from_stairs: Vector3) -> Vector3:
	if t < APPROACH_AT:
		return from_stairs.lerp(ACTOR_START, smoothstep(0.0, 4.2, t))
	return ACTOR_START.lerp(ACTOR_STOP, smoothstep(APPROACH_AT, PRAYER_AT, t))


static func facing(eye: Vector3, t: float, actor: Vector3, wallet: Vector3) -> Basis:
	var toward_actor := Basis.looking_at(actor + Vector3.UP * 1.34 - eye, Vector3.UP)
	if t < LIFT_AT:
		var toward_wallet := Basis.looking_at(wallet - eye, Vector3.UP)
		return toward_wallet.slerp(toward_actor, smoothstep(7.0, LIFT_AT, t))
	if t < THROW_AT:
		var contact := smoothstep(9.85, SLAM_AT, t) - smoothstep(SLAM_AT, THROW_AT, t)
		return toward_actor.rotated(-toward_actor.z, deg_to_rad(10.0) * contact)
	if t < LAND_AT:
		var u := inverse_lerp(THROW_AT, LAND_AT, t)
		var travel := (LANDING - Path.LANDING).normalized() * 1.30 + Vector3.DOWN * 0.18
		var ahead := Basis.looking_at(travel, Vector3.UP)
		var turn := smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.75, 1.0, u))
		var facing_throw := toward_actor.slerp(ahead, turn)
		return facing_throw.rotated(-facing_throw.z, deg_to_rad(12.0) * sin(PI * u))
	var level := Basis.looking_at(ACTOR_STOP - LANDING, Vector3.UP)
	return toward_actor.slerp(level, smoothstep(STANDING_AT, 27.0, t))
