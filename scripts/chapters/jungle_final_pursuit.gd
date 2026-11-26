extends Node3D

const Pursuit := preload("res://scripts/chapters/jungle_pursuit.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")
const Bike := Pursuit.Bike
const Cue := Pursuit.Cue
const SCARE_LINE := "Abe! Ek se mann nahi bhara tera?!"
const EMPTY_LINE := "Bas yahi baaki tha..."
const ROAR_SECONDS := 0.85

signal safe_jungle_ready(payload: Dictionary)

enum Phase { WAITING, APPROACH, WARNING, BOULDER, RELIEF, SCARE, CLEARING, DEPLETING, COMPLETE }

@export var warning_distance := 64.0
@export var warning_seconds := 2.6
@export var boulder_radius := 1.35
@export var boulder_speed := 5.0
@export var boulder_travel := 15.0
@export var boulder_damage := 20.0
@export var boulder_fear := 15.0
@export var scare_distance := 164.0
@export var clearing_distance := 184.0
@export var rain_fade_seconds := 4.0
@export var depletion_metres := 60.0
@export var minimum_drive_power := 0.55
@export var idle_exhaustion_seconds := 50.0

@onready var pursuit: Pursuit = $"../JunglePursuit"
@onready var jungle := pursuit.jungle
@onready var road := pursuit.road
@onready var ghost := pursuit.ghost
@onready var bike := pursuit.bike
@onready var player := pursuit.player
@onready var state := pursuit.state

var phase := Phase.WAITING
var origin := 0.0
var phase_time := 0.0
var rain_elapsed := 0.0
var entry_fuel := 0.0
var previous_depth := 0.0
var boulder_hit := false
var reminded := false
var empty_announced := false
var sputtered := false
var pressure_left := 6.0
var approach_flash := false
var boulder: AnimatableBody3D
var track: MeshInstance3D
var swing: Node3D
var branch: MeshInstance3D
var engine: AudioStreamPlayer3D
var forest_volume := -27.0

func _ready() -> void:
	jungle.checkpoint_prepared.connect(_register)
	pursuit.pursuit_completed.connect(_begin)
	bike.obstacle_hit.connect(_on_bike_contact)
	forest_volume = jungle.ambience.volume_db
	_build_placeholders()

func _register(store: Checkpoints) -> void:
	store.register_participant(&"final_pursuit", _capture, _restore)

func _capture() -> Dictionary:
	return {"started": pursuit.complete, "complete": phase == Phase.COMPLETE,
		"origin": origin if phase == Phase.COMPLETE else pursuit._depth(bike)}

func _restore(saved: Dictionary) -> void:
	phase = Phase.WAITING
	phase_time = 0
	rain_elapsed = 0
	entry_fuel = 0
	previous_depth = 0
	boulder_hit = false
	reminded = false
	empty_announced = false
	sputtered = false
	pressure_left = 6
	approach_flash = false
	bike.leave_engine_idling = false
	_set_boulder(false, false)
	track.hide()
	branch.hide()
	swing.hide()
	engine.stop()
	jungle.ambience.volume_db = forest_volume
	if saved.complete:
		origin = saved.origin
		phase = Phase.COMPLETE
		rain_elapsed = rain_fade_seconds
		empty_announced = true
		_clear_pursuit()
		road.set_weather(0)
		jungle.combat_item_input = _queue_pursuit_item
	elif saved.started:
		_start(saved.origin)

func _begin(_payload: Dictionary) -> void:
	_start(pursuit._depth(bike))

func _start(depth: float) -> void:
	origin = depth
	phase = Phase.APPROACH
	_clear_pursuit()
	jungle.combat_item_input = _queue_pursuit_item
	jungle.ambience.volume_db = forest_volume - 13
	ghost._objective("CP4 saved · Ride deeper into the forest")

func _physics_process(delta: float) -> void:
	if phase == Phase.WAITING:
		return
	_update_engine_sound()
	if phase == Phase.COMPLETE:
		return
	if state.meter_value(&"health") <= state.meter_bounds(&"health").x:
		return
	phase_time += delta
	var distance := pursuit._depth(bike) - origin
	var advancing := bike.mode == Bike.Mode.RIDING and bike.velocity.z < -0.1
	if phase < Phase.RELIEF:
		ghost._tick_items(delta)
	if not reminded and phase < Phase.SCARE and not player.interaction.has_vehicle() \
			and pursuit._depth(player) - pursuit._depth(bike) > 14.0:
		reminded = true
		ghost._line(Pursuit.REMINDER)
	match phase:
		Phase.APPROACH:
			if pursuit._depth(player) - origin >= warning_distance:
				_warn_boulder()
			else:
				if not approach_flash and distance >= 34 and ghost.attack == Pursuit.Attack.NONE:
					approach_flash = true
					road.flash_left = 0.8
					ghost._cue(Cue.IMPACT)
				_on_foot_pressure(delta)
		Phase.WARNING:
			if phase_time >= warning_seconds:
				_enter(Phase.BOULDER)
				_set_boulder(true, true)
		Phase.BOULDER:
			_roll_boulder()
		Phase.RELIEF:
			if advancing and distance >= scare_distance:
				_scare()
		Phase.SCARE:
			_animate_scare()
			if phase_time >= ROAR_SECONDS:
				swing.hide()
				branch.hide()
				ghost.sound.stop()
				ghost._line(SCARE_LINE)
				_enter(Phase.CLEARING)
				ghost._objective("The forest grows quiet · Follow the road")
		Phase.CLEARING:
			if advancing and distance >= clearing_distance:
				_begin_depletion()
		Phase.DEPLETING:
			_deplete(distance, delta)
	if phase >= Phase.SCARE:
		_update_rain(delta)
	if phase == Phase.DEPLETING and bike.fuel == 0 and bike.is_stopped() and distance >= clearing_distance and rain_elapsed >= rain_fade_seconds:
		_finish()

func _enter(next: Phase) -> void:
	phase = next
	phase_time = 0

func _on_foot_pressure(delta: float) -> void:
	if ghost.attack != Pursuit.Attack.NONE:
		if player.interaction.has_vehicle():
			ghost._clear_attack()
		else:
			ghost._advance_attack(delta)
		return
	if player.interaction.has_vehicle():
		pressure_left = 6.0
		return
	pressure_left -= delta
	if pressure_left <= 0.0 and (not player.is_hiding() or pressure_left <= -4.0) and ghost.stun_left <= 0:
		pressure_left = 7.0
		ghost._arm(Pursuit.Attack.ROCK, 1.8)

func _queue_pursuit_item(event: InputEventKey) -> bool:
	if phase < Phase.APPROACH or phase >= Phase.RELIEF or event.physical_keycode not in [KEY_U, KEY_V, KEY_B]:
		return false
	ghost._pending_items.append(event.physical_keycode)
	return true

func _warn_boulder() -> void:
	_clear_pursuit()
	_enter(Phase.WARNING)
	boulder.global_position = road.to_global(Vector3(0, boulder_radius, -origin - warning_distance - 31))
	track.global_position = boulder.global_position + Vector3(0, 0.04 - boulder_radius, boulder_travel * 0.5)
	track.show()
	_set_boulder(true, false)
	ghost.warning.text = "BOULDER · Brake or steer outside the marked center"
	ghost._cue(Cue.ROCK)

func _roll_boulder() -> void:
	var travelled := minf(boulder_travel, phase_time * boulder_speed)
	boulder.global_position.z = road.global_position.z - origin - warning_distance - 31 + travelled
	boulder.rotation.x = travelled / boulder_radius
	if not player.interaction.has_vehicle():
		for index in player.get_slide_collision_count():
			if player.get_slide_collision(index).get_collider() == boulder:
				_impact()
	if travelled >= boulder_travel:
		_set_boulder(false, false)
		track.hide()
		_clear_pursuit()
		road.set_weather(2)
		_enter(Phase.RELIEF)
		ghost._objective("Follow the forest road")

func _on_bike_contact(body: Object) -> void:
	if body == boulder and player.interaction.has_vehicle():
		_impact()

func _impact() -> void:
	if phase != Phase.BOULDER or boulder_hit:
		return
	boulder_hit = true
	state.apply_damage(boulder_damage)
	state.change_meter(&"fear", boulder_fear)
	ghost._cue(Cue.IMPACT)

func _clear_pursuit() -> void:
	pursuit._clear_hazards()
	ghost._cancel_water()
	ghost._pending_items.clear()
	ghost.ghost.hide()
	ghost.escape_combat = false
	ghost.sound.stop()
	ghost.feedback.text = ""
	road.flash_left = 0
	road.lightning.hide()

func _scare() -> void:
	_clear_pursuit()
	_enter(Phase.SCARE)
	var forward := -bike.global_basis.z
	var tip := player.camera.global_position + forward * 3.7
	tip.y = road.global_position.y
	swing.global_position = tip + Vector3.UP * 3.23
	swing.global_basis = Basis.looking_at(forward)
	branch.global_position = tip + Vector3(0, 3.32, 0)
	branch.show()
	swing.show()
	_animate_scare()
	state.change_meter(&"fear", 15)
	ghost._cue(Cue.SCREAM)
	road.set_weather(1)

func _animate_scare() -> void:
	var drop := smoothstep(0.0, 0.23, phase_time)
	var pull := smoothstep(0.42, ROAR_SECONDS, phase_time)
	swing.rotation.x = lerpf(-1.50, -0.12, drop * (1.0 - pull))

func _update_rain(delta: float) -> void:
	rain_elapsed = minf(rain_fade_seconds, rain_elapsed + delta)
	var fraction := rain_elapsed / rain_fade_seconds
	road.fade_drizzle(1.0 - fraction)
	jungle.ambience.volume_db = lerpf(forest_volume - 13, forest_volume, fraction)

func _begin_depletion() -> void:
	_enter(Phase.DEPLETING)
	bike.fuel_floor = 0.0
	bike.fuel_consumption_enabled = false
	bike.leave_engine_idling = true
	pursuit.reserve = false
	entry_fuel = bike.fuel
	previous_depth = pursuit._depth(bike) - origin
	ghost._objective("Safe jungle · Fuel running low")

func _deplete(distance: float, delta: float) -> void:
	var travel := maxf(0.0, distance - previous_depth)
	previous_depth = distance
	if bike.engine_running and distance >= clearing_distance and entry_fuel > 0.0:
		# Forward travel sets the normal riding duration. A running parked bike burns much more slowly.
		var consumption := maxf(travel / depletion_metres, delta / idle_exhaustion_seconds)
		bike.drain_fuel(entry_fuel * consumption)
		var fraction := bike.fuel / entry_fuel
		bike.drive_power = lerpf(minimum_drive_power, 1.0, fraction)
		if not sputtered and fraction <= 0.35:
			sputtered = true
			if jungle.sputter.stream != null:
				jungle.sputter.play()
	if bike.fuel == 0.0 and not empty_announced:
		empty_announced = true
		bike.drive_power = 1.0
		bike.fuel_consumption_enabled = true
		bike.leave_engine_idling = false
		bike.engine_running = false
		ghost._line(EMPTY_LINE)

func _finish() -> void:
	_enter(Phase.COMPLETE)
	ghost._objective("Safe jungle · Motorcycle out of fuel")
	var payload := jungle._capture_world()
	payload.run = state.snapshot()
	payload.pursuit = pursuit._capture()
	payload.safe_jungle = {"ready": true, "fuel": bike.fuel, "origin_depth": origin + clearing_distance}
	safe_jungle_ready.emit(payload)

func _set_boulder(shown: bool, solid: bool) -> void:
	boulder.visible = shown
	boulder.collision_layer = int(solid)
	if not shown:
		boulder.rotation = Vector3.ZERO

func _build_placeholders() -> void:
	boulder = AnimatableBody3D.new()
	boulder.sync_to_physics = false
	add_child(boulder)
	var sphere := SphereMesh.new()
	sphere.radius = boulder_radius
	sphere.height = boulder_radius * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	sphere.material = _material(Color(0.38, 0.28, 0.24), 0.34)
	var visual := MeshInstance3D.new()
	visual.mesh = sphere
	boulder.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = boulder_radius
	collision.shape = shape
	boulder.add_child(collision)
	_set_boulder(false, false)
	track = _box(self, Vector3.ZERO, Vector3(2.0 * (boulder_radius + 1.0), 0.025, boulder_travel + 2.0),
		Color(0.62, 0.22, 0.08), 0.75)
	branch = _box(self, Vector3.ZERO, Vector3(16, 0.28, 0.38), Color(0.18, 0.11, 0.08), 0.25)
	swing = Node3D.new()
	add_child(swing)
	_box(swing, Vector3(0, -0.56, 0), Vector3(0.50, 1.14, 0.34), Color(0.24, 0.13, 0.24), 0.6)
	_box(swing, Vector3(0, -1.27, 0.05), Vector3(0.34, 0.36, 0.26), Color(0.58, 0.43, 0.38), 0.85)
	_box(swing, Vector3(0, -1.50, -0.10), Vector3(0.58, 0.79, 0.28), Color(0.067, 0.032, 0.048), 0.66)
	for side: float in [-1.0, 1.0]:
		_box(swing, Vector3(side * 0.22, -1.56, 0.04), Vector3(0.13, 0.80, 0.18), Color(0.06, 0.028, 0.046), 0.66)
		_box(swing, Vector3(side * 0.083, -1.29, 0.191), Vector3(0.055, 0.038, 0.024), Color(0.96, 0.25, 0.13), 1.0)
	_box(swing, Vector3(0, -1.17, 0.19), Vector3(0.14, 0.044, 0.028), Color(0.12, 0.04, 0.06), 0.5)
	track.hide()
	branch.hide()
	swing.hide()
	engine = AudioStreamPlayer3D.new()
	engine.volume_db = -22
	bike.add_child.call_deferred(engine)

func _material(color: Color, glow: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color * glow
	return material

func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color, glow: float) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color, glow)
	model.mesh = mesh
	model.position = at
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
	return model

func _update_engine_sound() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if engine.stream == null:
		const RATE := 11025
		var wave := AudioStreamWAV.new()
		wave.mix_rate = RATE
		wave.format = AudioStreamWAV.FORMAT_16_BITS
		wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wave.loop_end = RATE
		var samples := PackedByteArray()
		samples.resize(2 * RATE)
		for i in RATE:
			var t := float(i) / RATE
			var value := sin(TAU * 42 * t) * (0.68 + 0.32 * cos(TAU * 14 * t)) + 0.21 * sin(TAU * 84 * t)
			samples.encode_s16(i * 2, roundi(11000 * value))
		wave.data = samples
		engine.stream = wave
	if bike.engine_running:
		if not engine.playing:
			engine.play()
		engine.pitch_scale = lerpf(0.76, 1.28, clampf(bike.speed() / bike.max_speed, 0, 1))
	elif engine.playing:
		engine.stop()
