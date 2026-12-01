extends Node3D

signal sanctuary_entered
signal sanctuary_reset

const Hunt := preload("res://scripts/chapters/silent_hunt.gd")
const Temple := Hunt.Temple
const CP := Hunt.CP
const FINAL_SHOUT := "RUKKKK!"
const FINAL_RESPONSE := "Bhenchod! Bhaag!"
const ARRIVAL_LINE := "Hey Bajrangbali... aaj toh bacha liya."
# These coordinates follow the existing cover rock, stair center and doorway.
const COVER_EXIT := -1591.65
const PLACEHOLDER_THRESHOLD := -1597.0
const THRESHOLD := -1597.25
const ARRIVAL_END := -1598.4
const STAIR_HALF_WIDTH := 1.5
const PLATFORM_FRONT := -1596.325
const PLATFORM_HALF_WIDTH := 1.9
const COURTYARD_STAIR_RAMP_START := -1595.75
const COURTYARD_STAIR_RAMP_END := -1596.95
const TERRAIN_SEAM := -1600.0
const TERRAIN_REAR := -1615.25

@onready var hunt: Hunt = $"../SilentHunt"
@onready var temple := hunt.temple
@onready var safe := hunt.safe
@onready var player := hunt.player

var started := false
var arrived := false
var ambient_before := 0.0
var ambience_fade: Tween
var canister_support_before: Callable
var threshold := PLACEHOLDER_THRESHOLD


func _ready() -> void:
	global_transform = temple.global_transform
	hunt.escape_update = _advance
	safe.jungle.checkpoint_prepared.connect(_register)
	canister_support_before = safe.jungle.supports_placed_canister
	safe.jungle.supports_placed_canister = _supports_canister
	if temple.uses_integrated_temple():
		threshold = THRESHOLD
		_build_integrated_approach()
	else:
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
	sanctuary_reset.emit()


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
		and at.z <= COVER_EXIT and at.z >= threshold and at.y >= Temple.STAIR_GROUND - 0.25
	if not started and (after_cover or inside):
		started = true
		hunt.start_final_pursuit()
		safe.subtitle.show_line(FINAL_SHOUT)
		safe.pending_lines.push_front(FINAL_RESPONSE)
	if started and inside:
		_arrive()


func _inside_sanctuary(at: Vector3) -> bool:
	return absf(at.x - Temple.TEMPLE.x) < PLATFORM_HALF_WIDTH \
		and at.z <= threshold and at.z >= ARRIVAL_END and at.y >= Temple.LANDING_HEIGHT - 0.10


func _arrive() -> void:
	arrived = true
	hunt.finish_at_sanctuary()
	temple.loop.set_physics_process(false)
	if temple.uses_integrated_temple():
		temple.stop_navigation_bell()
	else:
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
	sanctuary_entered.emit()


func _supports_canister(point: Vector3) -> bool:
	var at := to_local(point)
	if temple.uses_integrated_temple():
		var lane := absf(at.x - Temple.TEMPLE.x)
		if at.z <= Temple.COURTYARD_FRONT and at.z >= COURTYARD_STAIR_RAMP_START \
				and lane < Temple.PREMISES_HALF_WIDTH and absf(at.y - Temple.COURTYARD_LEVEL) < 1.0:
			return true
		if at.z <= COURTYARD_STAIR_RAMP_START and at.z >= ARRIVAL_END \
				and lane < STAIR_HALF_WIDTH and absf(at.y - _stair_level(at.z)) < 1.0:
			return true
	elif absf(at.x - Temple.TEMPLE.x) < PLATFORM_HALF_WIDTH \
			and at.z <= Temple.STAIR_FOOT and at.z >= ARRIVAL_END:
		var progress := inverse_lerp(Temple.STAIR_FOOT, PLATFORM_FRONT, at.z)
		var floor_height := lerpf(Temple.STAIR_GROUND, Temple.LANDING_HEIGHT, clampf(progress, 0, 1))
		if absf(at.y - floor_height) < 1.0:
			return true
	return canister_support_before.is_valid() and canister_support_before.call(point)


func _build_integrated_approach() -> void:
	var center: float = Temple.TEMPLE.x
	var dirt := StandardMaterial3D.new()
	dirt.vertex_color_use_as_albedo = true
	dirt.roughness = 0.65
	dirt.emission_enabled = true
	dirt.emission = Color(0.04, 0.044, 0.041)

	var ramp_columns := PackedFloat32Array()
	for column in range(-7, 8):
		ramp_columns.append(center + column * 0.5)
	var ramp_rows := PackedFloat32Array([Temple.APPROACH_BLEND_START])
	for row in range(1, 14):
		ramp_rows.append(Temple.APPROACH_BLEND_START - row * 0.25)
	_add_surface("FinalApproachGrade", ramp_columns, ramp_rows, _approach_level, dirt)

	var rear_columns := PackedFloat32Array()
	for column in range(-24, 25):
		rear_columns.append(center + column * 0.5)
	var rear_rows := PackedFloat32Array([TERRAIN_SEAM])
	for row in range(1, 31):
		rear_rows.append(TERRAIN_SEAM - row * 0.5)
	rear_rows.append(TERRAIN_REAR)
	_add_surface("TempleRearTerrain", rear_columns, rear_rows, _rear_level, dirt)


func _approach_level(x: float, z: float) -> float:
	var base: float = temple.ghat.grade(Vector2(x, z))
	var across := 1.0 - smoothstep(1.5, 3.5, absf(x - Temple.TEMPLE.x))
	var forward := smoothstep(-Temple.APPROACH_BLEND_START, -Temple.COURTYARD_FRONT, -z)
	# Sink the edges and the first row into the existing ground to avoid a visible joint.
	return lerpf(base - 0.012, lerpf(Temple.STAIR_GROUND - 0.012, Temple.COURTYARD_LEVEL, forward), across)


func _stair_level(z: float) -> float:
	var rise := clampf(inverse_lerp(COURTYARD_STAIR_RAMP_START, COURTYARD_STAIR_RAMP_END, z), 0.0, 1.0)
	return lerpf(Temple.COURTYARD_LEVEL, Temple.LANDING_HEIGHT, rise)


func _rear_level(x: float, z: float) -> float:
	var seam: float = temple.ghat.grade(Vector2(x, TERRAIN_SEAM))
	var side := 1.0 - smoothstep(Temple.PREMISES_HALF_WIDTH, 12.0, absf(x - Temple.TEMPLE.x))
	var rear := smoothstep(0.0, 2.0, TERRAIN_SEAM - z)
	return lerpf(seam, lerpf(seam - 1.5, Temple.FOUNDATION_LEVEL, side), rear)


func _add_surface(label: String, columns: PackedFloat32Array, rows: PackedFloat32Array,
		level: Callable, material: StandardMaterial3D = null) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rows.size() - 1:
		for column in columns.size() - 1:
			var a := Vector2(columns[column], rows[row])
			var b := Vector2(columns[column + 1], rows[row])
			var c := Vector2(columns[column], rows[row + 1])
			var d := Vector2(columns[column + 1], rows[row + 1])
			for point: Vector2 in [a, c, b, c, d, b]:
				var mottling := 1.0 + sin(point.x * 2.57 + point.y * 1.31) * cos(point.y * 2.19) * 0.095
				tool.set_color(Color(0.125, 0.168, 0.131) * mottling)
				tool.add_vertex(Vector3(point.x, level.call(point.x, point.y), point.y))
	tool.generate_normals()
	var mesh := tool.commit()
	var body := StaticBody3D.new()
	body.name = label
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	if material != null:
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		visual.material_override = material
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(visual)
	add_child(body)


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
		temple._box(Vector3(x, Temple.LANDING_HEIGHT + 0.045, PLACEHOLDER_THRESHOLD), Vector3(0.26, 0.09, 0.22),
			Color(0.44, 0.22, 0.12), false)
		temple.ghat.terrain._box(Vector3(x, Temple.LANDING_HEIGHT + 0.13, PLACEHOLDER_THRESHOLD),
			Vector3(0.065, 0.13, 0.065), flame, false)
