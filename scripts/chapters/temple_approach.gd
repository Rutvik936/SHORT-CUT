extends Node3D

const Loop := preload("res://scripts/chapters/jungle_loop.gd")
const Bush := preload("res://scripts/props/hiding_spot.gd")
const DISCOVERY := "Mandir ki ghanti? Matlab aas-paas koi toh hai!"
const RANGES := [43.0, 43.0, 58.0, 77.0, 100.0]
const LEVELS := [-10.0, -10.0, -8.0, -5.0, -2.0]
const TEMPLE := Vector2(-19.0, -1597.0)
const STAIR_FOOT := -1592.98
const STAIR_GROUND := 15.0
const LANDING_HEIGHT := 16.6
const ENTRY := Rect2(-26.0, -1585.0, 18.5, 2.5)
const RESERVE := Rect2(-29.0, -1600.0, 23.0, 22.5)
const COURTYARD_FRONT := -1589.25
const COURTYARD_LEVEL := 16.0
const PREMISES_HALF_WIDTH := 9.0
const FOUNDATION_LEVEL := 15.68
const APPROACH_BLEND_START := -1586.0

signal bell_rang

@onready var loop: Loop = $"../JungleLoop"
@onready var ghat := loop.ghat
@onready var safe := loop.safe
@onready var player = safe.player

var bell: AudioStreamPlayer3D
var bell_discovered := false
var announced := false
var bell_in := 10.0
var bushes: Array[Bush] = []
var sanctuary_bells := false


func terrain_height(point: Vector2, original: float) -> float:
	if not RESERVE.has_point(point):
		return original
	var depth := -point.y
	var grade := lerpf(11.15, 15.0, clampf((depth - 1578.0) / 9.0, 0.0, 1.0))
	var west := smoothstep(-29.0, -26.0, point.x)
	var east := 1.0 - smoothstep(-8.5, -6.0, point.x)
	var height := lerpf(original, grade, west * east * smoothstep(1577.5, 1580.5, depth))
	if uses_integrated_temple():
		var side := 1.0 - smoothstep(PREMISES_HALF_WIDTH, PREMISES_HALF_WIDTH + 1.0, absf(point.x - TEMPLE.x))
		var approach := smoothstep(-APPROACH_BLEND_START, -COURTYARD_FRONT, depth)
		height = lerpf(height, FOUNDATION_LEVEL, side * approach)
	return height


func uses_integrated_temple() -> bool:
	return get_parent().has_node("IntegratedTemple")


func _on_courtyard(spot: Vector2) -> bool:
	return uses_integrated_temple() and spot.y <= COURTYARD_FRONT \
			and absf(spot.x - TEMPLE.x) < PREMISES_HALF_WIDTH


func _prop_grade(spot: Vector2) -> float:
	if _on_courtyard(spot):
		return COURTYARD_LEVEL
	return ghat.grade(spot)


func _ready() -> void:
	safe.jungle.checkpoint_prepared.connect(_register)
	player.enable_crouch(func(): return safe.active)
	global_position = safe.road.global_position
	safe.jungle.supports_placed_canister = _supports_canister
	_build_approach()


func _register(store: Loop.Checkpoints) -> void:
	store.register_participant(&"temple_approach", _capture, _restore)


func _capture() -> Dictionary:
	var prop = safe.interaction.carried_prop
	var at := to_local(player.global_position)
	var held := NodePath()
	if is_instance_valid(prop) and prop != safe.jungle.canister and ENTRY.has_point(Vector2(at.x, at.z)):
		held = get_path_to(prop)
	return {"discovered": bell_discovered, "bell_in": bell_in, "crouched": player.crouched, "held": held}


func _restore(saved: Dictionary) -> void:
	bell.stop()
	sanctuary_bells = false
	bell_discovered = saved.discovered
	bell_in = saved.bell_in
	announced = false
	player.restore_stance(saved.crouched)
	if not saved.held.is_empty():
		var prop := get_node_or_null(saved.held)
		if prop != null:
			safe.interaction.pick_up(prop)


func _supports_canister(point: Vector3) -> bool:
	var local := to_local(point)
	var plan := Vector2(local.x, local.z)
	return RESERVE.has_point(plan) and absf(local.y - ghat.grade(plan)) < 1.0


func _physics_process(delta: float) -> void:
	if not safe.active or loop.ending.running:
		if bell.playing:
			bell.stop()
		return
	if not sanctuary_bells or not uses_integrated_temple():
		bell_in -= delta
		if bell_in <= 0.0:
			_ring()
		elif bell.playing:
			_notice_bell()
	var store := safe.jungle.checkpoint
	if store == null or not store.has_checkpoint(Loop.Checkpoints.CP5) or store.has_checkpoint(Loop.Checkpoints.CP6):
		return
	var at := to_local(player.global_position)
	if loop.onward_seen and not safe.interaction.has_vehicle() and not player.is_hiding() and player.is_on_floor() \
			and ENTRY.has_point(Vector2(at.x, at.z)) and absf(at.y - ghat.grade(Vector2(at.x, at.z))) < 0.25:
		store.activate(Loop.Checkpoints.CP6)


func _ring() -> void:
	if sanctuary_bells and uses_integrated_temple():
		return
	var tier := 0 if sanctuary_bells else clampi(loop.completed_loops, 0, 4)
	bell.max_distance = RANGES[tier]
	bell.volume_db = LEVELS[tier]
	bell.play()
	bell_in = randf_range(8.0, 12.0)
	if not sanctuary_bells:
		_notice_bell()
		bell_rang.emit()


func stop_navigation_bell() -> void:
	sanctuary_bells = true
	bell.stop()


func _notice_bell() -> void:
	if sanctuary_bells or announced or player.camera.global_position.distance_to(bell.global_position) >= bell.max_distance:
		return
	announced = true
	bell_discovered = true
	safe.pending_lines.append(DISCOVERY)


func _build_approach() -> void:
	var stone := Color(0.36, 0.33, 0.25)
	var rock := Color(0.20, 0.24, 0.21)
	var reveal := Marker3D.new()
	reveal.name = "FutureReveal"
	reveal.position = Vector3(-14, ghat.grade(Vector2(-14, -1585.7)), -1585.7)
	add_child(reveal)
	for index in 10:
		var spot := Vector2(lerpf(-9.0, -11.0, index / 9.0), -1578.0 - index * 0.66)
		_box(Vector3(spot.x, ghat.grade(spot) + 0.018, spot.y), Vector3(1.3, 0.036, 0.48), stone, false)
	for spot: Vector2 in [Vector2(-20.5, -1587.0), Vector2(-20.5, -1590.5), Vector2(-14.8, -1588.5), Vector2(-14.8, -1592.5)]:
		if _on_courtyard(spot):
			continue
		# Keep the full rock and its fern skirt behind the courtyard parapet.
		if uses_integrated_temple():
			spot.y = maxf(spot.y, COURTYARD_FRONT + 1.65)
		var ground := _prop_grade(spot)
		_box(Vector3(spot.x, ground + 0.95, spot.y), Vector3(2.0, 1.9, 2.2), rock)
	for spot: Vector2 in [Vector2(-26, -1586), Vector2(-25, -1591), Vector2(-12, -1588), Vector2(-11, -1594), Vector2(-23, -1594)]:
		if _on_courtyard(spot):
			continue
		var ground := _prop_grade(spot)
		_box(Vector3(spot.x, ground + 1.6, spot.y), Vector3(0.47, 3.2, 0.46), Color(0.25, 0.17, 0.11))
		_box(Vector3(spot.x, ground + 3.1, spot.y), Vector3(2.1, 1.65, 2.0), Color(0.12, 0.25, 0.15), false)
	for spot: Vector2 in [Vector2(-23, -1587.0), Vector2(-23, -1592.1), Vector2(-11.0, -1586.0), Vector2(-12.0, -1590.5)]:
		if not _on_courtyard(spot):
			_add_bush(spot)
	if not uses_integrated_temple():
		_build_placeholder()
	bell = AudioStreamPlayer3D.new()
	bell.position = Vector3(TEMPLE.x, LANDING_HEIGHT + 1.2, TEMPLE.y)
	bell.unit_size = 25.0
	bell.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	bell.stream = _bell_sample()
	add_child(bell)


func _build_placeholder() -> void:
	var stone := Color(0.36, 0.33, 0.25)
	var walkable_arrival := get_parent().has_node("TempleEscape")
	for step in 8:
		var rise := (step + 1) * 0.20
		_box(Vector3(-19, STAIR_GROUND + rise * 0.5, -1593.2 - step * 0.43),
			Vector3(3.0, rise, 0.44), stone, not walkable_arrival)
	var door_height := LANDING_HEIGHT
	_box(Vector3(-19, door_height - 0.14, -1597), Vector3(3.8, 0.28, 1.35), stone)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(-19 + side * 1.35, door_height + 1.2, -1597.25), Vector3(0.48, 2.4, 0.66), stone)
	_box(Vector3(-19, door_height + 2.52, -1597.25), Vector3(3.25, 0.35, 0.75), stone)
	var light := OmniLight3D.new()
	light.position = Vector3(TEMPLE.x, door_height + 1.2, TEMPLE.y)
	light.light_color = Color(1.0, 0.67, 0.34)
	light.light_energy = 0.75
	light.omni_range = 8.0
	add_child(light)


func _add_bush(spot: Vector2) -> void:
	var bush := Bush.new()
	bush.requires_stillness = true
	bush.position = Vector3(spot.x, _prop_grade(spot), spot.y)
	add_child(bush)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.35, 1.22, 0.66)
	collision.shape = shape
	collision.position.y = 0.61
	bush.add_child(collision)
	for side: float in [-0.55, 0.0, 0.55]:
		var model := MeshInstance3D.new()
		var leaves := SphereMesh.new()
		leaves.radial_segments = 7
		leaves.rings = 3
		leaves.radius = 0.64
		leaves.height = 1.26
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.15, 0.29, 0.13)
		leaves.material = material
		model.mesh = leaves
		model.position = Vector3(side, 0.64, 0.0)
		bush.add_child(model)
	for item: Array in [["HidePosition", -1.0], ["ExitPosition", 1.0]]:
		var marker := Marker3D.new()
		marker.name = item[0]
		var offset: float = item[1]
		marker.position = Vector3(0, _prop_grade(spot + Vector2(0, offset)) - bush.position.y + 0.13, offset)
		bush.add_child(marker)
	bushes.append(bush)


func _box(at: Vector3, size: Vector3, color: Color, solid := true) -> void:
	ghat.terrain._box(at, size, ghat.terrain._material(color), solid)


func _bell_sample() -> AudioStreamWAV:
	const RATE := 16000
	var wave := PackedByteArray()
	wave.resize(RATE * 3 * 2)
	for index in RATE * 3:
		var t := float(index) / RATE
		var strike := minf(t * 500.0, 1.0)
		var sample := (0.55 * sin(TAU * 330.0 * t) * exp(-t * 1.55)
			+ 0.27 * sin(TAU * 664.0 * t) * exp(-t * 2.6)
			+ 0.14 * sin(TAU * 1037.0 * t) * exp(-t * 4.2))
		wave.encode_s16(index * 2, int(20000.0 * strike * sample))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = wave
	return stream
