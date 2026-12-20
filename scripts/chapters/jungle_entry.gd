extends Node3D

const Opening := preload("res://scripts/chapters/office_traffic.gd")
const Tapri := preload("res://scripts/chapters/shortcut_tapri.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")
const Canister := preload("res://scripts/props/petrol_canister.gd")
const Terrain := preload("res://scripts/chapters/jungle_terrain.gd")
const FLAT_TANK_LINE := "Abe yaar! Abhi hi petrol khatam hona tha?"
const JEEP_LINE := "Bhai, bas petrol mil jaaye... aur kuch nahi chahiye."

enum Stage { WAITING, RIDING, EMPTY, EXPLORING, HANDOFF }
signal confrontation_reached(payload: Dictionary)
signal checkpoint_prepared(store: Checkpoints)

@onready var opening: Opening = get_parent()
@onready var tapri: Tapri = opening.get_node("ShortcutTapri")
@onready var terrain: Terrain = $Terrain
@onready var canister: Canister = $Canister
@onready var fuel_stop: Marker3D = $FuelStop
@onready var trail_mouth: Marker3D = $TrailMouth
@onready var jeep: Marker3D = $Jeep
@onready var ambience: AudioStreamPlayer = $ForestAmbience
@onready var sputter: AudioStreamPlayer3D = $EngineSputter
@onready var discovery = get_node_or_null("PetrolDiscovery")

@export var production_environment := false

var stage := Stage.WAITING
var checkpoint: Checkpoints
var cp1_active := false
var entry_fuel := 0.0
var fuel_progress := 0.0
var fuel_warned := false
var engine_sputtered := false
var jeep_seen := false
var _flags: Dictionary = {}
var perfect_peace := false
var _recovery_cooldown := 0.0
var combat_item_input: Callable
var supports_placed_canister: Callable
var daylight_active := false


func _ready() -> void:
	tapri.chase_reached.connect(_begin)


func _begin(payload: Dictionary) -> void:
	if stage != Stage.WAITING:
		return
	var bike := opening.bike
	entry_fuel = bike.fuel
	if production_environment:
		bike.set_collision_mask_value(15, true)
	_flags = payload.flags.duplicate(true)
	stage = Stage.RIDING
	# Meter this leg against distance using only the fuel actually present at the seam.
	bike.fuel_consumption_enabled = false
	tapri.get_node("EndBoundary/Collision").set_deferred("disabled", true)
	tapri.get_node("EndBoundary/Mesh").hide()
	if DisplayServer.get_name() != "headless":
		sputter.reparent(bike, false)
		if not production_environment:
			ambience.stream = _make_audio(false)
		sputter.stream = _make_audio(true)
		if not production_environment:
			ambience.play()
	checkpoint = Checkpoints.new(opening.run_state)
	checkpoint.register_participant(&"jungle", _capture_world, _restore_world)
	checkpoint_prepared.emit(checkpoint)
	checkpoint.capture_entry()
	_refresh_objective()


func _exit_tree() -> void:
	if is_instance_valid(ambience):
		ambience.stop()
	if is_instance_valid(sputter):
		sputter.stop()


func _physics_process(delta: float) -> void:
	if stage == Stage.WAITING:
		return
	if opening.run_state.meter_value(&"health") <= opening.run_state.meter_bounds(&"health").x:
		if boss_defeat.is_valid() and boss_defeat.call():
			return
		if retry_jungle():
			_subtitle("Returned to the last safe point.")
		return
	if perfect_peace:
		return
	if not daylight_active:
		_update_lighting()
	_recovery_cooldown -= delta
	if _recovery_cooldown <= 0.0:
		_recover_canister()
		_recovery_cooldown = 0.25
	match stage:
		Stage.RIDING: _update_fuel()
		Stage.EMPTY:
			if discovery and discovery.running:
				discovery.tick(delta)
				if discovery.running:
					return
			_try_activate_cp1()
		Stage.EXPLORING: _update_exploration()


func _update_fuel() -> void:
	var bike := opening.bike
	if bike.engine_running and bike.mode == Motorcycle.Mode.RIDING:
		var local := to_local(bike.global_position)
		var distance: float = terrain.call("route_distance", local) if production_environment else -local.z
		fuel_progress = maxf(fuel_progress, clampf(distance, 0.0, -fuel_stop.position.z))
		var fraction := fuel_progress / -fuel_stop.position.z
		bike.drain_fuel(bike.fuel - entry_fuel * (1.0 - fraction))
		if fraction >= 0.88 and not fuel_warned:
			fuel_warned = true
			_subtitle("Fuel low.")
		if fraction >= 0.94 and not engine_sputtered:
			engine_sputtered = true
			if sputter.stream != null:
				sputter.play()
			_subtitle("The engine sputters.")
	if bike.fuel == 0.0:
		stage = Stage.EMPTY
		if discovery and bike.mode == Motorcycle.Mode.RIDING:
			discovery.begin()
		else:
			_subtitle(FLAT_TANK_LINE)
		_refresh_objective()


func _try_activate_cp1() -> void:
	if not opening.bike.is_stopped():
		return
	stage = Stage.EXPLORING
	canister.pickup_enabled = true
	cp1_active = checkpoint.activate(Checkpoints.CP1)
	_refresh_objective()


func _update_exploration() -> void:
	var position := opening.player.global_position
	if not jeep_seen and position.distance_to(jeep.global_position) < 7.5:
		jeep_seen = true
		_subtitle(JEEP_LINE)
	var point := to_local(position)
	if not production_environment and canister.is_carried and point.x >= trail_mouth.position.x and absf(point.z - trail_mouth.position.z) < 6.0:
		stage = Stage.HANDOFF
		_refresh_objective()
		var payload := _capture_world()
		payload.run = opening.run_state.snapshot()
		payload.flags = _flags.duplicate(true)
		confrontation_reached.emit(payload)


var boss_defeat: Callable
var final_debug_blocked := false


func retry_jungle() -> bool:
	if checkpoint == null:
		return false
	var perfect := checkpoint.latest_perfect()
	if perfect != &"":
		return checkpoint.retry(perfect)
	if checkpoint.has_checkpoint(Checkpoints.CP12):
		return checkpoint.retry(Checkpoints.CP12)
	if checkpoint.has_checkpoint(Checkpoints.CP11):
		return checkpoint.retry(Checkpoints.CP11)
	if checkpoint.has_checkpoint(Checkpoints.CP10):
		return checkpoint.retry(Checkpoints.CP10)
	if checkpoint.has_checkpoint(Checkpoints.CP9):
		return checkpoint.retry(Checkpoints.CP9)
	if checkpoint.has_checkpoint(Checkpoints.CP8):
		return checkpoint.retry(Checkpoints.CP8)
	if checkpoint.has_checkpoint(Checkpoints.CP7):
		return checkpoint.retry(Checkpoints.CP7)
	if checkpoint.has_checkpoint(Checkpoints.CP6):
		return checkpoint.retry(Checkpoints.CP6)
	if checkpoint.has_checkpoint(Checkpoints.CP5):
		return checkpoint.retry(Checkpoints.CP5)
	if checkpoint.has_checkpoint(Checkpoints.CP4):
		return checkpoint.retry(Checkpoints.CP4)
	if checkpoint.has_checkpoint(Checkpoints.CP3):
		return checkpoint.retry(Checkpoints.CP3)
	if checkpoint.has_checkpoint(Checkpoints.CP2):
		return checkpoint.retry(Checkpoints.CP2)
	return checkpoint.retry(Checkpoints.CP1) if cp1_active else checkpoint.retry_entry()


func shortcut_history() -> Dictionary:
	return _flags.get("shortcut", {}).duplicate(true)


func _capture_world() -> Dictionary:
	var camera: Camera3D = opening.player.get_node("Camera3D")
	return {"player": opening.player.global_transform, "camera": camera.rotation,
		"player_velocity": opening.player.velocity, "bike": opening.bike.capture_checkpoint(),
		"canister": canister.capture_checkpoint(), "flags": _flags.duplicate(true),
		"stage": stage, "fuel_progress": fuel_progress, "fuel_warned": fuel_warned,
		"engine_sputtered": engine_sputtered, "jeep_seen": jeep_seen}


func _restore_world(saved: Dictionary) -> void:
	if discovery:
		discovery.finish()
	opening.interaction.clear_carried_prop()
	opening.interaction.detach_for_checkpoint()
	opening.bike.restore_checkpoint(saved.bike, opening.interaction)
	opening.player.global_transform = saved.player
	opening.player.reset_physics_interpolation()
	opening.player.velocity = Vector3.ZERO
	opening.player.get_node("Camera3D").rotation = saved.camera
	canister.restore_checkpoint(saved.canister, opening.interaction)
	_flags = saved.flags
	stage = saved.stage
	if discovery:
		cp1_active = stage >= Stage.EXPLORING
	fuel_progress = saved.fuel_progress
	fuel_warned = saved.fuel_warned
	engine_sputtered = saved.engine_sputtered
	jeep_seen = saved.jeep_seen
	sputter.stop()
	_refresh_objective()


func _recover_canister() -> void:
	if canister.is_carried or canister.spent:
		return
	var point := canister.global_position
	if supports_placed_canister.is_valid() and supports_placed_canister.call(point):
		return
	var supported := terrain.contains_ground(point)
	# A normal drop on the existing B07 road remains where it landed.
	if point.z > global_position.z and point.z <= -37.0 and absf(point.x) < 6.1:
		supported = true
	if supported and point.y >= -0.32 and point.y < 5.0 and (production_environment or not canister.sleeping or point.y <= 2.15):
		return
	var safe := terrain.recovery_position(canister, canister.shape)
	if safe.is_finite():
		canister.relocate(Transform3D(Basis.IDENTITY, safe))


func _update_lighting() -> void:
	var depth := clampf(-to_local(opening.player.global_position).z / 290.0, 0.0, 1.0)
	var world: WorldEnvironment = opening.get_node("WorldEnvironment")
	var moon: DirectionalLight3D = opening.get_node("NightLight")
	if production_environment:
		world.environment.ambient_light_energy = lerpf(0.11, 0.075, depth)
		moon.light_energy = lerpf(0.065, 0.038, depth)
		return
	world.environment.ambient_light_energy = lerpf(0.24, 0.18, depth)
	moon.light_energy = lerpf(0.14, 0.085, depth)


func _refresh_objective() -> void:
	match stage:
		Stage.RIDING: opening.objective.text = "Jungle Road  ·  Follow the trail"
		Stage.EMPTY: opening.objective.text = "Tank empty  ·  Let the motorcycle stop"
		Stage.EXPLORING:
			opening.objective.text = "Investigate the light in the forest." if discovery else "Tank empty  ·  Look for fuel on foot"
		Stage.HANDOFF: opening.objective.text = "Petrol recovered  ·  End of B08.2 prototype"


func _subtitle(line: String) -> void:
	opening.get_node("HUD/OptionalSubtitle").show_line(line)


func _unhandled_key_input(event: InputEvent) -> void:
	if discovery and discovery.running:
		return
	if stage == Stage.WAITING or not event is InputEventKey or not event.pressed or event.echo:
		return
	if combat_item_input.is_valid() and combat_item_input.call(event):
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_U and opening.run_state.drink_water():
		_subtitle("Drank water.")
	elif event.physical_keycode == KEY_K and "--jungle-test-controls" in OS.get_cmdline_user_args():
		if not final_debug_blocked:
			opening.run_state.apply_damage(opening.run_state.meter_bounds(&"health").y)
	else:
		return
	get_viewport().set_input_as_handled()


## Small synthetic wind and sputter clips keep the prototype self-contained.
func _make_audio(engine: bool) -> AudioStreamWAV:
	const RATE := 11025
	var count := RATE * 2 if engine else RATE * 4
	var random := RandomNumberGenerator.new()
	random.seed = 802
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	if not engine:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = count
	var data := PackedByteArray()
	data.resize(count * 2)
	var wind := 0.0
	for sample in count:
		var time := float(sample) / RATE
		var noise := random.randf_range(-1.0, 1.0)
		var fade := minf(1.0, minf(time, float(count - sample - 1) / RATE) * 8.0)
		var value: float
		if engine:
			var burst := pow(maxf(0.0, sin(TAU * (3.0 * time - time * time * 0.32))), 2.0)
			value = (sin(TAU * 46.0 * time) * 0.65 + noise * 0.35) * burst * 0.63
		else:
			wind = lerpf(wind, noise, 0.06)
			var insects := sin(TAU * 660.0 * time) * pow(maxf(0.0, sin(TAU * 2.5 * time)), 6.0)
			value = wind * 0.7 + insects * 0.045
		data.encode_s16(sample * 2, roundi(value * fade * 30000.0))
	stream.data = data
	return stream
