extends "res://scripts/props/carryable_prop.gd"

signal collected

const FUEL_UNITS := 5.0
const REFUEL_REACH := 2.5

var pickup_enabled := false
var refuelling_enabled := false
var spent := false
var remaining_fuel := FUEL_UNITS
var timed_refuelling := false


func interaction_prompt() -> String:
	return "E  Pick up petrol canister" if pickup_enabled and not spent else ""


func interact(interactor: Node) -> void:
	if pickup_enabled and not spent:
		var held := is_carried
		super.interact(interactor)
		if is_carried and not held:
			collected.emit()


func allows_throwing() -> bool:
	return false


## Later chapters may enable this action after the confrontation.
func try_refuel(bike: Node3D, interactor: Node) -> bool:
	if timed_refuelling or not can_refuel(bike, interactor):
		return false
	if remaining_fuel > bike.fuel_capacity - bike.fuel:
		return false
	if transfer_fuel(bike, remaining_fuel) <= 0.0:
		return false
	interactor.clear_carried_prop()
	_set_spent(true)
	return true


func can_refuel(bike: Node3D, interactor: Node) -> bool:
	return refuelling_enabled and not spent and remaining_fuel > 0.0 and interactor.carried_prop == self \
		and not interactor.has_vehicle() and not interactor.is_hiding() and bike.fuel < bike.fuel_capacity \
		and bike.is_stopped() and interactor.player.global_position.distance_to(bike.global_position) <= REFUEL_REACH


func transfer_fuel(bike: Node3D, requested: float) -> float:
	var amount := minf(minf(requested, remaining_fuel), bike.fuel_capacity - bike.fuel)
	if amount <= 0.0:
		return 0.0
	bike.refuel(amount)
	remaining_fuel = maxf(0.0, remaining_fuel - amount)
	return amount


func empty_on_ground(interactor: Node, position: Vector3) -> void:
	interactor.drop_for_encounter(self, position)
	_set_spent(true)


func capture_checkpoint() -> Dictionary:
	return {"pose": global_transform, "held": is_carried, "spent": spent,
		"velocity": linear_velocity, "spin": angular_velocity,
		"pickup_enabled": pickup_enabled, "refuelling_enabled": refuelling_enabled,
		"remaining_fuel": remaining_fuel, "timed_refuelling": timed_refuelling}


func restore_checkpoint(saved: Dictionary, interactor: Node) -> void:
	relocate(saved.pose)
	_set_spent(saved.spent)
	pickup_enabled = saved.pickup_enabled
	refuelling_enabled = saved.refuelling_enabled
	remaining_fuel = saved.remaining_fuel
	timed_refuelling = saved.timed_refuelling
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
	visible = true
	freeze = false
	collision_layer = 1
	collision_mask = 1
