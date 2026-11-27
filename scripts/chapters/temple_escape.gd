extends Node3D

const Hunt := preload("res://scripts/chapters/silent_hunt.gd")
const Temple := Hunt.Temple
const CP := Hunt.CP
const FINAL_SHOUT := "RUKKKK!"
const FINAL_RESPONSE := "Bhenchod! Bhaag!"
const ARRIVAL_LINE := "Hey Bajrangbali... aaj toh bacha liya."
# These coordinates follow the existing cover rock, stair center and doorway.
const COVER_EXIT := -1591.65
const THRESHOLD := -1597.0
const ARRIVAL_END := -1598.4
const STAIR_HALF_WIDTH := 1.5
const PLATFORM_FRONT := -1596.325
const PLATFORM_HALF_WIDTH := 1.9

@onready var hunt: Hunt = $"../SilentHunt"
@onready var temple := hunt.temple
@onready var safe := hunt.safe
@onready var player := hunt.player

var started := false
var arrived := false
var ambient_before := 0.0
var ambience_fade: Tween
var canister_support_before: Callable


func _ready() -> void:
	global_transform = temple.global_transform
	hunt.escape_update = _advance
	safe.jungle.checkpoint_prepared.connect(_register)
	canister_support_before = safe.jungle.supports_placed_canister
	safe.jungle.supports_placed_canister = _supports_canister
	_build_arrival()


func _register(store: CP) -> void:
	store.register_participant(&"temple_escape", func(): return {}, _restore)


func _restore(_saved: Dictionary) -> void:
	if arrived:
		ambience_fade.kill()
		safe.jungle.ambience.volume_db = ambient_before
		temple.loop.set_physics_process(true)
	started = false
	arrived = false


func _advance() -> void:
	var store := safe.jungle.checkpoint
	if arrived or store == null or not store.has_checkpoint(CP.CP6) or not temple.loop.onward_seen \
			or safe.interaction.has_vehicle() or player.is_hiding():
		return
	if safe.state.meter_value(&"health") <= safe.state.meter_bounds(&"health").x:
		return
	var at := to_local(player.global_position)
	var inside := _inside_sanctuary(at)
	var after_cover := absf(at.x - Temple.TEMPLE.x) < STAIR_HALF_WIDTH \
		and at.z <= COVER_EXIT and at.z >= THRESHOLD and at.y >= Temple.STAIR_GROUND - 0.25
	if not started and (after_cover or inside):
		started = true
		hunt.start_final_pursuit()
		safe.subtitle.show_line(FINAL_SHOUT)
		safe.pending_lines.push_front(FINAL_RESPONSE)
	if started and inside:
		_arrive()


func _inside_sanctuary(at: Vector3) -> bool:
	return absf(at.x - Temple.TEMPLE.x) < PLATFORM_HALF_WIDTH \
		and at.z <= THRESHOLD and at.z >= ARRIVAL_END and at.y >= Temple.LANDING_HEIGHT - 0.10


func _arrive() -> void:
	arrived = true
	hunt.finish_at_sanctuary()
	temple.loop.set_physics_process(false)
	temple.sanctuary_bells = true
	temple._ring()
	ambient_before = safe.jungle.ambience.volume_db
	ambience_fade = create_tween()
	ambience_fade.tween_property(safe.jungle.ambience, "volume_db", ambient_before - 6.0,
		temple.bell.stream.get_length())
	if safe.pending_lines.has(FINAL_RESPONSE):
		safe.pending_lines.insert(safe.pending_lines.find(FINAL_RESPONSE) + 1, ARRIVAL_LINE)
	else:
		safe.pending_lines.push_front(ARRIVAL_LINE)


func _supports_canister(point: Vector3) -> bool:
	var at := to_local(point)
	if absf(at.x - Temple.TEMPLE.x) < PLATFORM_HALF_WIDTH \
			and at.z <= Temple.STAIR_FOOT and at.z >= ARRIVAL_END:
		var progress := inverse_lerp(Temple.STAIR_FOOT, PLATFORM_FRONT, at.z)
		var floor_height := lerpf(Temple.STAIR_GROUND, Temple.LANDING_HEIGHT, clampf(progress, 0, 1))
		if absf(at.y - floor_height) < 1.0:
			return true
	return canister_support_before.is_valid() and canister_support_before.call(point)


func _build_arrival() -> void:
	# The authored risers remain visible. The continuous collision slope makes them walkable.
	var ramp := StaticBody3D.new()
	ramp.name = "StairCollision"
	var collision := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for side: float in [-STAIR_HALF_WIDTH, STAIR_HALF_WIDTH]:
		var x := Temple.TEMPLE.x + side
		points.append(Vector3(x, Temple.STAIR_GROUND - 0.3, Temple.STAIR_FOOT))
		points.append(Vector3(x, Temple.STAIR_GROUND - 0.3, PLATFORM_FRONT))
		points.append(Vector3(x, Temple.STAIR_GROUND, Temple.STAIR_FOOT))
		points.append(Vector3(x, Temple.LANDING_HEIGHT, PLATFORM_FRONT))
	shape.points = points
	collision.shape = shape
	ramp.add_child(collision)
	add_child(ramp)
	var back_start := Temple.TEMPLE.y - 0.675
	temple._box(Vector3(Temple.TEMPLE.x, Temple.LANDING_HEIGHT - 0.14, (back_start + ARRIVAL_END) * 0.5),
		Vector3(PLATFORM_HALF_WIDTH * 2, 0.28, back_start - ARRIVAL_END + 0.02), Color(0.36, 0.33, 0.25))
	var flame := StandardMaterial3D.new()
	flame.albedo_color = Color(1.0, 0.63, 0.25)
	flame.emission_enabled = true
	flame.emission = flame.albedo_color
	for side: float in [-1.0, 1.0]:
		var x := Temple.TEMPLE.x + side * 1.62
		temple._box(Vector3(x, Temple.LANDING_HEIGHT + 0.045, THRESHOLD), Vector3(0.26, 0.09, 0.22),
			Color(0.44, 0.22, 0.12), false)
		temple.ghat.terrain._box(Vector3(x, Temple.LANDING_HEIGHT + 0.13, THRESHOLD),
			Vector3(0.065, 0.13, 0.065), flame, false)
