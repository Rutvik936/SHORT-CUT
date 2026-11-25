extends "res://scripts/props/carryable_prop.gd"

const FUEL_UNITS := 5.0
const REFUEL_REACH := 2.5

var pickup_enabled := false
var refuelling_enabled := false
var spent := false


func interaction_prompt() -> String:
	return "E  Pick up petrol canister" if pickup_enabled and not spent else ""


func interact(interactor: Node) -> void:
	if pickup_enabled and not spent:
		super.interact(interactor)


func allows_throwing() -> bool:
	return false


## Later chapters may enable this action after the confrontation.
func try_refuel(bike: Node3D, interactor: Node) -> bool:
	if not refuelling_enabled or spent or interactor.carried_prop != self or bike.fuel >= bike.fuel_capacity:
		return false
	if not bike.is_stopped() or interactor.player.global_position.distance_to(bike.global_position) > REFUEL_REACH:
		return false
	bike.refuel(FUEL_UNITS)
	interactor.clear_carried_prop()
	_set_spent(true)
	return true


func capture_checkpoint() -> Dictionary:
	return {"pose": global_transform, "held": is_carried, "spent": spent,
		"velocity": linear_velocity, "spin": angular_velocity,
		"pickup_enabled": pickup_enabled, "refuelling_enabled": refuelling_enabled}


func restore_checkpoint(saved: Dictionary, interactor: Node) -> void:
	relocate(saved.pose)
	_set_spent(saved.spent)
	pickup_enabled = saved.pickup_enabled
	refuelling_enabled = saved.refuelling_enabled
	if saved.held and not spent:
		interactor.pick_up(self)
	elif not spent:
		linear_velocity = saved.velocity
		angular_velocity = saved.spin


func relocate(pose: Transform3D) -> void:
	global_transform = pose
	reset_physics_interpolation()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false


func _set_spent(value: bool) -> void:
	spent = value
	visible = not value
	freeze = value
	collision_layer = 0 if value else 1
	collision_mask = 0 if value else 1
