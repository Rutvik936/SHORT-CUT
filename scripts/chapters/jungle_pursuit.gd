extends Node

const Escape := preload("res://scripts/chapters/jungle_escape.gd")
const Bhakshi := preload("res://scripts/chapters/bhakshi_encounter.gd")
const Bike := preload("res://scripts/vehicles/motorcycle.gd")
const Store := preload("res://scripts/state/checkpoint_store.gd")
const Road := preload("res://scripts/chapters/pursuit_road.gd")
const Attack := Bhakshi.Attack
const Cue := Bhakshi.Cue
const PHASE_METRES := [0.0, 120.0, 280.0, 480.0]
const INTERVALS := [Vector2(8, 12), Vector2(8, 12), Vector2(6, 8), Vector2(4, 6)]
const REMINDER := "Itna lamba raasta paidal nahi bhaag paunga... Bullet lekar aani padegi."
enum TreeState { STANDING, FALLING, DOWN }

signal pursuit_completed(payload: Dictionary)

@export var tree_distance := 800.0
@export var warning_seconds := 1.8
@export var tree_seconds := 2.5
@export var stall_grace_seconds := 6.0
@export var blackout_seconds := 2.5
@export var flicker_seconds := 0.22
@export var lift_seconds := 2.0
@export var lift_cost := 20.0
@export var reserve_ratio := 0.05
@export var attack_seed := 805

@onready var escape: Escape = $"../JungleEscape"
@onready var jungle := escape.jungle
@onready var ghost := escape.ghost
@onready var bike: Bike = $"../Motorcycle"
@onready var player: Bhakshi.Player = $"../Player"
@onready var state: Bhakshi.State = $"../RunState"
@onready var road: Road = $"../PursuitRoad"

var active := false
var complete := false
var origin_depth := 0.0
var progress := 0.0
var phase := 0
var tree_state := TreeState.STANDING
var tree_time := 0.0
var crashed := false
var lifted := false
var restart_line := false
var lift_time := 0.0
var reserve := false
var fuel_warned := false
var interference_seen := false
var stall_seen := false
var blackout_left := 0.0
var power_left := 0.0
var safe_left := 0.0
var cooldown := 0.0
var hidden_time := 0.0
var idle_time := 0.0
var reminder_seen := false
var silhouette_left := 0.0
var leap_start := Vector3.ZERO
var leap_end := Vector3.ZERO
var forest_beat := 0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	jungle.checkpoint_prepared.connect(_register)
	escape.chase_ready.connect(_begin)
	bike.obstacle_hit.connect(_on_contact)

func _register(store: Store) -> void:
	store.register_participant(&"pursuit", _capture, _restore)

func _begin(_payload: Dictionary) -> void:
	origin_depth = _depth(bike)
	active = true
	rng.seed = attack_seed
	road.set_route_open(true)
	road.set_tree(origin_depth + tree_distance, 0)
	road.set_weather(1)
	bike.fuel_consumption_enabled = true
	bike.fuel_floor = minf(bike.fuel, bike.fuel_capacity * reserve_ratio)
	ghost.escape_combat = true
	jungle.combat_item_input = ghost._queue_item
	jungle.opening.interaction.encounter_primary = ghost._primary
	jungle.opening.objective.text = "Jungle pursuit · Follow the forest road"
	ghost._cue(Cue.WHISPER)
	cooldown = 8.0

func _depth(body: Node3D) -> float:
	return -road.to_local(body.global_position).z

func _physics_process(delta: float) -> void:
	if not active:
		return
	road.tick_weather(player.global_position, delta)
	_update_fuel()
	if complete:
		return
	ghost._tick_items(delta)
	_update_interference(delta)
	progress = maxf(progress, _depth(player) - origin_depth)
	while phase + 1 < PHASE_METRES.size() and progress >= PHASE_METRES[phase + 1]:
		phase += 1
		road.set_weather(phase + 1)
		_shadow()
		if phase == 2:
			ghost._line("Jai Hanuman gyan gun sagar,\nJai Kapis tihun lok ujagar.")
	if phase > 0:
		var beat := floori(progress / 78.0)
		if beat > forest_beat:
			forest_beat = beat
			if ghost.attack == Attack.NONE and tree_state == TreeState.STANDING:
				_shadow()
				if beat % 3 == 0:
					ghost._line("Bas ek aur...")
	silhouette_left = maxf(0, silhouette_left - delta)
	if silhouette_left > 0 and phase >= 2 and ghost.vulnerable_left <= 0 and ghost.attack == Attack.NONE:
		var t := 1.0 - silhouette_left / 1.5
		ghost.ghost.global_position = leap_start.lerp(leap_end, t) + Vector3.UP * sin(PI * t) * 1.6
	if silhouette_left <= 0 and ghost.attack == Attack.NONE and ghost.vulnerable_left <= 0:
		ghost.ghost.hide()
	var bike_progress := _depth(bike) - origin_depth
	if tree_state == TreeState.STANDING and bike.mode == Bike.Mode.RIDING and bike.engine_running:
		if not interference_seen and bike_progress >= 280 and bike_progress < tree_distance - 40:
			_interfere(false)
		elif not stall_seen and bike_progress >= 410 and bike_progress < tree_distance - 40:
			_interfere(true)
	_tick_tree(bike_progress, delta)
	if complete:
		return
	_tick_lift(delta)
	if lifted and not restart_line and bike.mode == Bike.Mode.RIDING and bike.engine_running:
		restart_line = true
		ghost._line("Bullet hai bhai... jhel legi!")
	if not reminder_seen and progress >= tree_distance - 24 and not player.interaction.has_vehicle():
		reminder_seen = true
		ghost._line(REMINDER)
	_tick_threats(delta)

func _shadow() -> void:
	if ghost.vulnerable_left > 0 or ghost.attack != Attack.NONE:
		return
	var side := -1.0 if forest_beat % 2 == 0 else 1.0
	ghost._place_ghost(Vector3(side * 7.6, 0, player.global_position.z - 12))
	ghost.ghost.global_position.y = 2.2
	leap_start = ghost.ghost.global_position
	leap_end = leap_start + Vector3(side * 0.6, 0, -6)
	ghost._face_ghost(player.global_position)
	silhouette_left = 1.5
	road.flash_left = 0.8
	ghost._cue(Cue.LAUGH if phase < 2 else Cue.TELEPORT)

func _clear_hazards() -> void:
	ghost._clear_attack()
	ghost._branch_left = 0
	ghost._branch.hide()

func _interfere(stall: bool) -> void:
	interference_seen = true
	if stall:
		stall_seen = true
	_clear_hazards()
	if bike.blocks_interference(Bike.DIRECT_SUPERNATURAL):
		blackout_left = flicker_seconds
		ghost._notice("The sticker glows · Headlight flickers")
	else:
		if stall:
			bike.engine_running = false
			safe_left = stall_grace_seconds
			ghost._notice("Engine stalled · Press F to restart")
		else:
			blackout_left = blackout_seconds
			power_left = 3.0
			bike.drive_power = 0.6
			ghost._notice("Headlight out · Engine losing power")
	jungle.tapri.headlight.visible = blackout_left <= 0

func _update_interference(delta: float) -> void:
	blackout_left = maxf(0, blackout_left - delta)
	power_left = maxf(0, power_left - delta)
	safe_left = maxf(0, safe_left - delta)
	jungle.tapri.headlight.visible = blackout_left <= 0
	if power_left == 0:
		bike.drive_power = 1.0

func _update_fuel() -> void:
	if not fuel_warned and bike.fuel <= bike.fuel_capacity * 0.12:
		fuel_warned = true
		ghost._notice("Fuel low")
	if not reserve and bike.fuel_floor > 0 and bike.fuel <= bike.fuel_floor + 0.00001:
		reserve = true
		if jungle.sputter.stream != null:
			jungle.sputter.play()
		ghost._notice("The engine sputters · Fuel low")

func _tick_threats(delta: float) -> void:
	hidden_time = hidden_time + delta if player.is_hiding() else 0.0
	idle_time = idle_time + delta if bike.speed() < 0.15 else 0.0
	cooldown = maxf(0, cooldown - delta)
	if tree_state == TreeState.FALLING or safe_left > 0 or blackout_left > 0:
		return
	if player.is_hiding() and hidden_time < 4.0:
		_clear_hazards()
		return
	if ghost.attack == Attack.DIRECT and player.interaction.has_vehicle():
		ghost._clear_attack()
	ghost._update_branch(delta)
	if ghost.attack != Attack.BRANCH and ghost._branch_left <= 0:
		ghost._branch.hide()
	if ghost.attack != Attack.NONE:
		if ghost.attack == Attack.BRANCH:
			var fraction := clampf(ghost._warning_left / warning_seconds, 0, 1)
			ghost._branch.global_transform = ghost._branch_pose
			ghost._branch.global_position.y += 3.5 * fraction
			ghost._branch.show()
		var previous := ghost.attack
		ghost._advance_attack(delta)
		if previous == Attack.TELEPORT and ghost.attack == Attack.NONE and ghost.ghost.visible:
			silhouette_left = 0.75
			leap_start = ghost.ghost.global_position
			leap_end = leap_start + Vector3.UP * 0.25
		return
	if cooldown > 0 or ghost._branch_left > 0 or ghost.stun_left > 0 or ghost.stagger_left > 0:
		return
	var bounds: Vector2 = INTERVALS[phase]
	cooldown = rng.randf_range(bounds.x, bounds.y)
	if phase == 0:
		ghost._cue(Cue.LAUGH if idle_time > 15 else Cue.WHISPER)
		return
	var choices := [Attack.TELEPORT, Attack.SCREAM, Attack.NONE]
	if phase >= 2 and not player.interaction.has_vehicle():
		choices.append(Attack.DIRECT)
	if phase == 2 and stall_seen and not bike.engine_running:
		choices.append(Attack.ROCK)
	if phase >= 3:
		choices.append_array([Attack.ROCK, Attack.BRANCH])
		var moving_slowly: bool = not player.interaction.has_vehicle() or bike.speed() < 1
		if moving_slowly:
			choices.append(Attack.ROCK)
	var kind: int = choices[rng.randi_range(0, choices.size() - 1)]
	if kind == Attack.NONE:
		_shadow()
		state.change_meter(&"fear", 10)
		ghost._notice("A shadow passes between the trees")
	else:
		ghost._arm(kind, warning_seconds)
		if kind in [Attack.ROCK, Attack.BRANCH] and bike.mode == Bike.Mode.RIDING:
			# Warn at a fixed predicted point, never home in after the warning.
			ghost._target = player.global_position + bike.velocity.slide(Vector3.UP) * warning_seconds
			ghost._marker.global_position = Vector3(ghost._target.x, 0.035, ghost._target.z)
			ghost._branch_pose = Transform3D(Basis.IDENTITY, ghost._marker.global_position + Vector3.UP * 0.065)
			if kind == Attack.ROCK:
				ghost._attack_origin = ghost._rock_start()
			else:
				ghost.warning.text = "Branch falling on the mark · Steer or brake"

func _tick_tree(bike_progress: float, delta: float) -> void:
	if tree_state == TreeState.STANDING and bike_progress >= tree_distance - 24:
		_clear_hazards()
		tree_state = TreeState.FALLING
		road.set_weather(5)
		ghost._cue(Cue.TWIG)
		jungle.opening.objective.text = "Tree cracking ahead · Brake or pass on the right"
	if tree_state == TreeState.FALLING:
		tree_time = minf(tree_seconds, tree_time + delta)
		road.set_tree(origin_depth + tree_distance, tree_time / tree_seconds)
		if tree_time >= tree_seconds:
			tree_state = TreeState.DOWN
			cooldown = 5.0
			if not crashed:
				jungle.opening.objective.text = "Fallen tree · Ride around the right end"
	if tree_state == TreeState.DOWN and bike_progress >= tree_distance + 15 and _depth(player) >= origin_depth + tree_distance + 15:
		if bike.mode == Bike.Mode.RIDING and bike.engine_running and not bike.fallen and state.meter_value(&"health") > 0:
			_finish()

func _on_contact(body: Object) -> void:
	if not active or complete or crashed or body != road.trunk or tree_state == TreeState.STANDING or bike.mode != Bike.Mode.RIDING:
		return
	bike._try_leave()
	if bike.mode != Bike.Mode.PARKED:
		return
	crashed = true
	bike.fallen = true
	bike.velocity = Vector3.ZERO
	bike.get_node("Visuals").rotation.z = -1.08
	_clear_hazards()
	ghost._cue(Cue.IMPACT)
	state.apply_damage(25)
	state.change_meter(&"fear", 20)
	if state.meter_value(&"health") > 0:
		safe_left = 5.0
		jungle.opening.objective.text = "Motorcycle down · Approach and hold E to lift"

func _tick_lift(delta: float) -> void:
	if not bike.fallen:
		return
	var progress := advance_lift(delta, lift_time)
	lift_time = progress.elapsed
	jungle.opening.objective.text = progress.hint
	if progress.done:
		lifted = true
		jungle.opening.objective.text = "Motorcycle upright · Mount, restart and ride around the right end"


## The pursuit and the post-victory route own separate hold progress.
func advance_lift(delta: float, elapsed: float) -> Dictionary:
	if not bike.fallen:
		return {"elapsed": 0.0, "done": false, "hint": ""}
	var interactor = jungle.opening.interaction
	if interactor.is_hiding() or interactor.carried_prop != null or interactor._target() != bike or not Input.is_action_pressed("interact"):
		return {"elapsed": 0.0, "done": false, "hint": "Motorcycle down · Aim at it and hold E to lift"}
	if state.meter_value(&"stamina") < lift_cost:
		return {"elapsed": 0.0, "done": false, "hint": "Catch your breath · Lifting needs %.0f stamina" % lift_cost}
	elapsed += delta
	if elapsed >= lift_seconds - 0.00001:
		state.change_meter(&"stamina", -lift_cost)
		bike.fallen = false
		bike.get_node("Visuals").rotation.z = 0
		return {"elapsed": 0.0, "done": true, "hint": ""}
	return {"elapsed": elapsed, "done": false, "hint": "Lifting · %d%%" % mini(100, roundi(100 * elapsed / lift_seconds))}

func _finish() -> void:
	complete = true
	_clear_hazards()
	ghost._cancel_water()
	ghost.escape_combat = false
	ghost.ghost.hide()
	if jungle.checkpoint.activate(Store.CP4):
		jungle.opening.objective.text = "CP4 saved · Beyond the fallen tree · End of prototype"
		var payload := jungle._capture_world()
		payload.run = state.snapshot()
		payload.pursuit = _capture()
		pursuit_completed.emit(payload)

func _capture() -> Dictionary:
	return {"active": active, "complete": complete, "origin": origin_depth, "progress": progress,
		"phase": phase, "tree": tree_state, "crashed": crashed, "lifted": lifted, "line": restart_line,
		"reserve": reserve, "floor": bike.fuel_floor, "fuel_warned": fuel_warned, "interference": interference_seen,
		"stall": stall_seen, "beat": forest_beat, "reminder": reminder_seen}

func _restore(saved: Dictionary) -> void:
	active = saved.active
	complete = saved.complete
	origin_depth = saved.origin
	progress = saved.progress
	phase = saved.phase
	tree_state = saved.tree
	tree_time = tree_seconds if tree_state == TreeState.DOWN else 0.0
	crashed = saved.crashed
	lifted = saved.lifted
	restart_line = saved.line
	reserve = saved.reserve
	bike.fuel_floor = saved.floor
	fuel_warned = saved.fuel_warned
	interference_seen = saved.interference
	stall_seen = saved.stall
	forest_beat = saved.beat
	reminder_seen = saved.reminder
	bike.fallen = false
	bike.get_node("Visuals").rotation.z = 0
	bike.drive_power = 1.0
	lift_time = 0
	safe_left = 0
	power_left = 0
	blackout_left = 0
	hidden_time = 0
	idle_time = 0
	silhouette_left = 0
	road.flash_left = 0
	road.set_route_open(active)
	jungle.tapri.headlight.visible = true
	if escape.phase == Escape.Phase.COMPLETE:
		jungle.opening.get_node("HUD/OptionalSubtitle").clear()
	if complete:
		road.set_tree(origin_depth + tree_distance, 1)
		road.set_weather(5)
		bike._speed = 0
		bike.velocity = Vector3.ZERO
		jungle.opening.objective.text = "CP4 · Beyond the fallen tree · End of prototype"
	elif escape.phase == Escape.Phase.COMPLETE:
		# CP3 was captured immediately before chase_ready and the one-time damage grace.
		_begin({})
