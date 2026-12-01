extends Node3D

const Escape := preload("res://scripts/chapters/temple_escape.gd")
const Sleep := preload("res://scripts/chapters/temple_sleep.gd")
const DaylightExit := preload("res://scripts/chapters/temple_daylight_exit.gd")
const Reunion := preload("res://scripts/chapters/survived_reunion.gd")
const Canister := preload("res://scripts/props/petrol_canister.gd")
const Bike := preload("res://scripts/vehicles/motorcycle.gd")
const PetrolScene := preload("res://scenes/props/petrol_canister.tscn")
const FUEL := 20.0
const MIN_EXIT_SPEED := 0.3
const FAREWELL: Array[String] = [
	"Rutvik: Pandit ji, subah ho gayi?",
	"Pandit ji: Haan beta. Ab tum yahan se ja sakte ho.",
	"Rutvik: Lekin meri bike ka petrol khatam ho gaya hai.",
	"Pandit ji: Mere paas thoda petrol hai. Le jao, tumhare kaam aayega.",
	"Rutvik: Bahut bahut dhanyavaad, Pandit ji. Aapne meri jaan bachayi.",
	"Pandit ji: Hanuman ji tumhari raksha karein, beta. Ab jaldi apni maa ke paas jao.",
]

@onready var escape: Escape = $"../TempleEscape"
@onready var rest: Sleep = $"../TempleSleep"
@onready var safe := escape.safe
@onready var jungle := safe.jungle
@onready var bike := safe.bike
@onready var interaction = safe.interaction
@onready var pandit = $"../SacredSanctuary/PanditJi"
@onready var world: WorldEnvironment = $"../WorldEnvironment"
@onready var sun: DirectionalLight3D = $"../NightLight"
@onready var pickup: Marker3D = $MorningPetrolPickup

var route: DaylightExit
var canister: Canister
var reunion: Reunion
var active := false
var farewell_started := false
var reward_given := false
var collected := false
var refuelled := false
var ending_started := false
var previous_bike := Vector3.ZERO
var recovery_pose := Transform3D.IDENTITY
var night: Dictionary
var suspended: Dictionary[Node, bool] = {}
var last_objective := ""
var exit_diagnostics := false
var last_exit_diagnostic := ""


func _ready() -> void:
	exit_diagnostics = OS.is_debug_build() and "--debug-daylight-exit" in OS.get_cmdline_user_args()
	world.environment = world.environment.duplicate()
	route = DaylightExit.new()
	route.name = "DaylightExit"
	add_child(route)
	route.configure(escape.temple.ghat)
	rest.dawn_transition.connect(_fade_to_dawn)
	rest.dawn_reached.connect(_wake)
	escape.sanctuary_reset.connect(_reset)


func _fade_to_dawn(progress: float) -> void:
	if not jungle.daylight_active:
		var env := world.environment
		night = {"sky": env.background_color, "ambient_color": env.ambient_light_color,
			"ambient_energy": env.ambient_light_energy, "light": sun.light_color,
			"energy": sun.light_energy, "rotation": sun.rotation_degrees}
		jungle.daylight_active = true
		_suspend_curse()
		route.set_open(true)
	var amount := smoothstep(0.0, 1.0, progress)
	var env := world.environment
	env.background_color = (night.sky as Color).lerp(Color(0.67, 0.74, 0.76), amount)
	env.ambient_light_color = (night.ambient_color as Color).lerp(Color(0.87, 0.88, 0.82), amount)
	env.ambient_light_energy = lerpf(night.ambient_energy, 0.62, amount)
	sun.light_color = (night.light as Color).lerp(Color(1.0, 0.84, 0.65), amount)
	sun.light_energy = lerpf(night.energy, 0.58, amount)
	sun.rotation_degrees = (night.rotation as Vector3).lerp(Vector3(-27.0, -65.0, 0.0), amount)


func _suspend_curse() -> void:
	for child_name in ["JungleLoop", "TempleApproach", "SilentHunt", "TempleMotherIllusion",
			"JungleEscape", "JunglePursuit", "JungleFinalPursuit", "BhakshiEncounter"]:
		var node := get_parent().get_node(child_name)
		suspended[node] = node.is_physics_processing()
		node.set_physics_process(false)
	escape.hunt.finish_at_sanctuary()
	var combat := escape.hunt.combat
	combat._clear_attack()
	combat._pending_items.clear()
	combat.sound.stop()
	escape.temple.stop_navigation_bell()
	$"../TempleMotherIllusion"._reset()
	safe.pending_lines.clear()
	safe.subtitle.clear()


func _wake() -> void:
	active = true
	previous_bike = safe.road.to_local(bike.global_position)
	pandit.dismiss_exit_choices()
	pandit.choices.hide()
	pandit.morning_prompt = "E  Talk to Pandit ji"
	pandit.morning_farewell = _begin_farewell
	_objective("Speak with Pandit ji.")


func _begin_farewell() -> void:
	if not active or farewell_started:
		return
	farewell_started = true
	pandit.morning_prompt = ""
	safe.pending_lines.append_array(FAREWELL)


func _give_petrol() -> void:
	reward_given = true
	canister = PetrolScene.instantiate()
	canister.name = "MorningPetrolCanister"
	canister.remaining_fuel = FUEL
	canister.pickup_enabled = true
	canister.refuelling_enabled = true
	canister.timed_refuelling = true
	add_child(canister)
	canister.relocate(pickup.global_transform)
	recovery_pose = pickup.global_transform


func _physics_process(delta: float) -> void:
	if ending_started:
		return
	if (active or exit_diagnostics) and _try_daylight_exit():
		return
	if not active:
		return
	if not reward_given and farewell_started and safe.subtitle.text != FAREWELL.back() \
			and not safe.pending_lines.has(FAREWELL.back()):
		_give_petrol()
	if not reward_given:
		return
	collected = collected or interaction.carried_prop == canister
	_recover_canister()
	if canister.can_refuel(bike, interaction) and Input.is_action_pressed("interact"):
		canister.transfer_fuel(bike, FUEL * delta / 3.0)
		if canister.remaining_fuel <= 0.00001:
			canister.transfer_fuel(bike, canister.remaining_fuel)
			var behind := bike.global_position + bike.global_basis.z * 2.3
			var drop := jungle.terrain.recovery_position(canister, canister.shape, behind)
			canister.empty_on_ground(interaction, drop if drop.is_finite() else behind + Vector3.UP * 0.3)
			refuelled = true
		elif bike.fuel >= bike.fuel_capacity:
			refuelled = true
	if refuelled:
		_objective("Leave the jungle.")
	elif not collected:
		_objective("Collect the petrol canister.")
	elif safe.player.global_position.distance_to(bike.global_position) <= Canister.REFUEL_REACH:
		_objective("Refuel your motorcycle.")
		if interaction.carried_prop == canister:
			interaction.prompt.text = "Hold E  Refuel  ·  %.0f%%   |   G  Drop" % ((1.0 - canister.remaining_fuel / FUEL) * 100.0)
	else:
		_objective("Return to your motorcycle.")


func _try_daylight_exit() -> bool:
	if ending_started:
		return false
	var current := safe.road.to_local(bike.global_position)
	var moving_west := current.x < previous_bike.x
	previous_bike = current
	var rejection := route.exit_position_rejection(current)
	if not rejection.is_empty() and not exit_diagnostics:
		return false
	var speed := bike.speed()
	if not active or not jungle.daylight_active:
		rejection = "daylight inactive"
	elif interaction.vehicle != bike or bike.mode != Bike.Mode.RIDING:
		rejection = "original Bullet is not mounted in riding mode"
	elif not refuelled:
		rejection = "morning refuelling incomplete"
	elif rejection.is_empty():
		if speed <= MIN_EXIT_SPEED:
			rejection = "speed at or below 0.3 m/s"
		elif not moving_west:
			rejection = "Bullet is not moving west"
	if exit_diagnostics:
		_log_exit(current, speed, rejection)
	if not rejection.is_empty():
		return false
	_begin_reunion()
	return true


func _log_exit(bike_position: Vector3, speed: float, rejection: String) -> void:
	var player_position := safe.road.to_local(safe.player.global_position)
	if not _near_exit(bike_position) and not _near_exit(player_position):
		last_exit_diagnostic = ""
		return
	var decision := "accepted" if rejection.is_empty() else "rejected: " + rejection
	if decision == last_exit_diagnostic:
		return
	last_exit_diagnostic = decision
	print("B10.6 Road B exit ", decision, " | road-local Bullet=", bike_position,
		" player=", player_position, " speed=%.2f m/s" % speed)


func _near_exit(at: Vector3) -> bool:
	return at.x <= DaylightExit.EXIT_X + 4.0 and at.x >= DaylightExit.ROAD_END - 4.0 \
		and absf(at.z - DaylightExit.EXIT_Z) <= DaylightExit.HALF_WIDTH + 4.0


func _recover_canister() -> void:
	if canister.spent or canister.is_carried:
		return
	var at := canister.global_position
	var ground := PhysicsRayQueryParameters3D.create(at, at - Vector3.UP * 1.2, 1,
		[canister.get_rid(), bike.get_rid(), safe.player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ground)
	if not hit.is_empty() and hit.normal.y > 0.77 and canister.linear_velocity.length_squared() < 0.16:
		recovery_pose = Transform3D(Basis.IDENTITY, hit.position + Vector3.UP * 0.26)
	elif canister.global_position.y < -2.0:
		canister.relocate(recovery_pose)


func _objective(line: String) -> void:
	last_objective = line
	jungle.opening.objective.text = line


func _begin_reunion() -> void:
	ending_started = true
	reunion = Reunion.new()
	add_child(reunion)
	reunion.begin(safe)


func _reset() -> void:
	if not jungle.daylight_active:
		return
	if is_instance_valid(reunion):
		reunion.restore_controls()
		reunion.queue_free()
		reunion = null
	if is_instance_valid(canister):
		if interaction.carried_prop == canister:
			interaction.clear_carried_prop()
		canister.queue_free()
		canister = null
	for node in suspended:
		# TempleEscape restores the loop for nighttime retry after sanctuary entry.
		node.set_physics_process(true if node == escape.temple.loop else suspended[node])
	suspended.clear()
	route.set_open(false)
	pandit.morning_farewell = Callable()
	pandit.morning_prompt = ""
	var env := world.environment
	env.background_color = night.sky
	env.ambient_light_color = night.ambient_color
	env.ambient_light_energy = night.ambient_energy
	sun.light_color = night.light
	sun.light_energy = night.energy
	sun.rotation_degrees = night.rotation
	jungle.daylight_active = false
	if jungle.opening.objective.text == last_objective:
		jungle.opening.objective.text = "Safe jungle · Explore on foot"
	last_objective = ""
	active = false
	farewell_started = false
	reward_given = false
	collected = false
	refuelled = false
	ending_started = false
	previous_bike = Vector3.ZERO
	last_exit_diagnostic = ""
