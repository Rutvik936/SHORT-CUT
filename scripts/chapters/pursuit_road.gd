extends Node3D

const Terrain := preload("res://scripts/chapters/jungle_terrain.gd")
const COVER := preload("res://scenes/props/hiding_spot.tscn")
@export var end_depth := 1380.0
@export var safe_shoulder := Rect2()
@export var shoulder_openings: Array[Vector2] = []
@export var left_opening := Vector2.ZERO
@export var open_terrain_connection := false

@onready var terrain: Terrain = $"../JungleEntry/Terrain"
@onready var trunk: StaticBody3D = $Tree
@onready var rain: CPUParticles3D = $Rain
@onready var lightning: DirectionalLight3D = $Lightning
var flash_left := 0.0
var intensity := 0

func _ready() -> void:
	global_position = terrain.global_position
	var soil := terrain._material(Color(0.22, 0.19, 0.14))
	var bank := terrain._material(Color(0.14, 0.21, 0.15))
	var area := Rect2(-8, -end_depth, 16, end_depth - 430)
	terrain._walkable.append(area)
	terrain._add_ground(area, soil)
	for side: float in [-1, 1]:
		if side > 0 and safe_shoulder.has_area():
			_add_shoulder(soil, bank)
		elif side < 0 and left_opening != Vector2.ZERO:
			terrain._bank(Vector2(-8.15, -430), Vector2(-8.15, left_opening.y), bank)
			terrain._bank(Vector2(-8.15, left_opening.x), Vector2(-8.15, -end_depth), bank)
		else:
			terrain._bank(Vector2(side * 8.15, -430), Vector2(side * 8.15, -end_depth), bank)
		terrain._bank(Vector2(side * 6.4, -430), Vector2(side * 8.15, -430), bank)
	if not open_terrain_connection:
		terrain._bank(Vector2(-8, -end_depth), Vector2(8, -end_depth), bank)
	var rng := RandomNumberGenerator.new()
	rng.seed = 805
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var stones: Array[Transform3D] = []
	for depth in range(432, int(end_depth), 5):
		for side: float in [-1, 1]:
			var x := side * rng.randf_range(8.5, 13)
			if safe_shoulder.has_point(Vector2(x, -depth)):
				x += safe_shoulder.size.x + 0.5
			if side > 0 and not shoulder_openings.is_empty() and safe_shoulder.has_point(Vector2(9, -depth)):
				# The loop geometry owns the shoulder openings in its composed scene.
				continue
			if side < 0 and -depth > left_opening.x and -depth < left_opening.y:
				continue
			terrain._tree(Vector3(x, 0, -depth), rng, trunks, crowns)
			if depth % 4 == 0:
				stones.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.35, 0.23, 0.6)),
					Vector3(side * 6.8, 0.12, -depth)))
	terrain._batch(trunks, terrain._material(Color(0.20, 0.15, 0.10)))
	terrain._batch(crowns, bank)
	var stone := terrain._material(Color(0.52, 0.49, 0.40))
	stone.emission_enabled = true
	stone.emission = Color(0.13, 0.12, 0.09)
	terrain._batch(stones, stone)
	for depth in [630, 870, 1080]:
		var cover := COVER.instantiate() as Node3D
		cover.name = "Cover%d" % depth
		cover.position = Vector3(-6.4, 0, -depth)
		add_child(cover)
	set_route_open(false)

func _add_shoulder(soil: StandardMaterial3D, bank: StandardMaterial3D) -> void:
	terrain._walkable.append(safe_shoulder)
	terrain._add_ground(safe_shoulder, soil)
	var near := safe_shoulder.end.y
	var far := safe_shoulder.position.y
	var edge := safe_shoulder.end.x + 0.15
	terrain._bank(Vector2(8.15, -430), Vector2(8.15, near), bank)
	terrain._bank(Vector2(8.15, near), Vector2(edge, near), bank)
	var previous := near
	for opening in shoulder_openings:
		terrain._bank(Vector2(edge, previous), Vector2(edge, opening.y), bank)
		previous = opening.x
	terrain._bank(Vector2(edge, previous), Vector2(edge, far), bank)
	terrain._bank(Vector2(edge, far), Vector2(8.15, far), bank)
	terrain._bank(Vector2(8.15, far), Vector2(8.15, -end_depth), bank)

func set_route_open(enabled: bool) -> void:
	terrain.road_end.visible = not enabled
	terrain.road_end.collision_layer = 0 if enabled else 1
	trunk.visible = enabled
	trunk.collision_layer = 1 if enabled else 0
	if not enabled:
		set_weather(0)
		flash_left = 0
		lightning.hide()

func set_tree(depth: float, fraction: float) -> void:
	trunk.position = Vector3(-6.4, 0.50, -depth)
	trunk.rotation.z = -PI * 0.5 * smoothstep(0.0, 1.0, fraction)

func set_weather(level: int) -> void:
	intensity = level
	rain.emitting = level > 0
	rain.amount = maxi(1, level * 20)

func fade_drizzle(fraction: float) -> void:
	var drops := roundi(20.0 * fraction)
	if drops != rain.amount:
		rain.amount = maxi(1, drops)
	rain.emitting = drops > 0
	if not rain.emitting:
		intensity = 0

func tick_weather(point: Vector3, delta: float) -> void:
	rain.global_position = point + Vector3.UP * 4.2
	flash_left = maxf(0, flash_left - delta)
	lightning.visible = flash_left > 0
	lightning.light_energy = 0.42 * sin(PI * clampf(flash_left / 0.8, 0, 1))
