extends Node3D

const Finale := preload("res://scripts/chapters/jungle_final_pursuit.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")
const Bike := Finale.Bike

const BLADDER := &"bladder"
const START_PRESSURE := 25.0
const RELIEF_SECONDS := 5.0
const STARTER_INTERVAL := 0.65
const PARKING := Rect2(8.2, -1498, 4.5, 35)
const POCKETS := [Rect2(9.0, -1528, 4.4, 10), Rect2(9.0, -1560, 4.4, 10)]
const RESTART_LINES := [
	"Chal na yaar... thoda sa aur chal ja.",
	"Petrol toh bilkul khatam hai. Ab paidal hi jaana padega.",
]
const PARKING_LINE := "Yahin khadi kar deta hoon. Aage shayad koi madad mil jaaye."

signal foundation_ready

@export var draw_ground_markers := true

@onready var finale: Finale = get_node_or_null("../JungleFinalPursuit")
@onready var jungle: Finale.Pursuit.Escape.Jungle = finale.jungle if finale else $"../JungleEntry"
@onready var bike: Bike = finale.bike if finale else $"../Motorcycle"
@onready var player: Finale.Pursuit.Bhakshi.Player = finale.player if finale else $"../Player"
@onready var state: Finale.Pursuit.Bhakshi.State = finale.state if finale else $"../RunState"
@onready var road: Node3D = finale.road if finale else $"../ForestPass"
@onready var interaction = player.interaction
@onready var subtitle = $"../HUD/OptionalSubtitle"

var active := false
var restart_attempts := 0
var parking_noted := false
var relief_active := false
var relief_pocket := -1
var relief_rate := 0.0
var starter_left := 0.0
var pending_lines: Array[String] = []
var parking_area := PARKING
var relief_areas: Array = POCKETS

func _ready() -> void:
	jungle.checkpoint_prepared.connect(_register)
	if finale:
		finale.safe_jungle_ready.connect(_begin)
	else:
		road.safe_jungle_ready.connect(_begin)
	if draw_ground_markers:
		_mark_ground(parking_area, Color(0.16, 0.16, 0.13))
		for pocket: Rect2 in relief_areas:
			_mark_ground(pocket, Color(0.10, 0.17, 0.12))

func _register(store: Checkpoints) -> void:
	store.register_participant(&"safe_jungle", _capture, _restore)

func _begin(payload: Dictionary) -> void:
	if active or jungle.checkpoint == null or not payload.safe_jungle.ready:
		return
	if finale and (finale.phase != Finale.Phase.COMPLETE or finale.rain_elapsed < finale.rain_fade_seconds \
			or road.intensity != 0 or finale.ghost.attack != Finale.Pursuit.Attack.NONE):
		return
	if bike.fuel != 0.0 or bike.engine_running or bike.fallen or not bike.is_stopped() \
			or bike.mode == Bike.Mode.PUSHING or state.meter_value(&"health") <= state.meter_bounds(&"health").x:
		return
	active = true
	if not jungle.checkpoint.activate(Checkpoints.CP5):
		active = false
		return
	_enable_interactions()
	foundation_ready.emit()

func _enable_interactions() -> void:
	interaction.encounter_action = _action
	interaction.ambient_prompt = _prompt
	jungle.combat_item_input = _item_input
	if not finale:
		interaction.encounter_vehicle_blocked = true
		road.arrive()
	else:
		jungle.opening.objective.text = "Safe jungle · Explore on foot"

func _capture() -> Dictionary:
	return {"active": active, "restart_attempts": restart_attempts, "parking_noted": parking_noted}

func _restore(saved: Dictionary) -> void:
	active = saved.active
	restart_attempts = saved.restart_attempts
	parking_noted = saved.parking_noted
	relief_active = false
	relief_pocket = -1
	relief_rate = 0
	starter_left = 0
	pending_lines.clear()
	if active:
		subtitle.clear()
		_enable_interactions()
	elif interaction.encounter_action == _action:
		interaction.encounter_action = finale.pursuit.escape._interaction if finale else Callable()
		interaction.ambient_prompt = Callable()

func _item_input(event: InputEventKey) -> bool:
	if event.physical_keycode == KEY_U:
		relief_active = false
	return false

func _action(action: StringName) -> bool:
	if not active:
		return false
	if not finale and (road.encounters.active or action == &"bike_engine"):return true
	if action == &"bike_engine" and interaction.vehicle == bike and bike.mode == Bike.Mode.RIDING \
			and bike.is_stopped() and bike.fuel == 0 and not bike.engine_running:
		_restart_attempt()
		return true
	if not finale and action == &"interact" and road.encounters.begin():return true
	if not finale and action == &"interact" and (road.examine.active or road.examine.begin()):
		return true
	if action != &"interact":
		if relief_active:
			relief_active = false
		return false
	if relief_active:
		return true
	var pocket := _pocket()
	if not _can_relieve(pocket) or not Input.is_action_pressed("interact"):
		return false
	if pocket != relief_pocket:
		relief_pocket = pocket
		relief_rate = _pressure() / RELIEF_SECONDS
	relief_active = true
	return true

func _restart_attempt() -> void:
	if restart_attempts < RESTART_LINES.size():
		pending_lines.append(RESTART_LINES[restart_attempts])
		restart_attempts += 1
	finale.ghost._notice("No fuel")
	if starter_left <= 0:
		finale.ghost._cue(Finale.Cue.CRANK)
		starter_left = STARTER_INTERVAL

func _physics_process(delta: float) -> void:
	if not active:
		return
	starter_left = maxf(0, starter_left - delta)
	var pocket := _pocket()
	if pocket != relief_pocket:
		relief_active = false
		relief_pocket = -1
	if relief_active:
		if not Input.is_action_pressed("interact") or not _can_relieve(pocket):
			relief_active = false
		else:
			var pressure := _pressure()
			var amount := relief_rate * delta
			state.change_meter(BLADDER, -pressure if pressure <= amount + 0.0001 else -amount)
			if _pressure() <= 0:
				relief_active = false
				relief_pocket = -1
	if not finale:
		road.listen(delta)
	elif subtitle.text.is_empty() and not pending_lines.is_empty():
		jungle._subtitle(pending_lines.pop_front())
	if finale and not parking_noted and bike.mode == Bike.Mode.PARKED and bike.is_stopped() \
			and parking_area.has_point(_surface(bike)) and _surface(player).distance_to(_surface(bike)) < 4.0:
		parking_noted = true
		pending_lines.append(PARKING_LINE)

func _prompt() -> String:
	if not finale and active and road.encounters.available():return "[E] Investigate"
	if not finale and road.examine.target() != null:
		return "[E] Examine"
	if not active or not _can_relieve(_pocket()):
		return ""
	if relief_active:
		return "Hold E · Relieving pressure (%.0f)" % state.meter_value(BLADDER)
	return "Hold E · Relieve yourself"

func _can_relieve(pocket: int) -> bool:
	if pocket < 0 or interaction.has_vehicle() or interaction.is_hiding() or is_instance_valid(interaction.carried_prop):
		return false
	if not player.is_on_floor() or player.get_real_velocity().slide(Vector3.UP).length() > 0.05 \
			or not Input.get_vector("move_left", "move_right", "move_forward", "move_back").is_zero_approx() \
			or Input.is_action_pressed("jump") or player.encounter_motion_locked:
		return false
	var target: Object = interaction._target()
	if target != null and target.has_method("interact"):
		return false
	return _pressure() > 0 and (pocket == relief_pocket or _pressure() >= START_PRESSURE)

func _pressure() -> float:
	return state.meter_value(BLADDER) - state.meter_bounds(BLADDER).x

func _pocket() -> int:
	var surface := _surface(player)
	for index in relief_areas.size():
		if relief_areas[index].has_point(surface):
			return index
	return -1

func _surface(body: Node3D) -> Vector2:
	var point := road.to_local(body.global_position)
	return Vector2(point.x, point.z)

func _mark_ground(area: Rect2, color: Color) -> void:
	var center := area.get_center()
	var material: StandardMaterial3D = road.terrain._material(color)
	material.roughness = 0.42
	road.terrain._box(Vector3(center.x, 0.014, center.y), Vector3(area.size.x, 0.02, area.size.y), material, false)
