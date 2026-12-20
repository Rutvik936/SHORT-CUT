extends Node3D

const Escape := preload("res://scripts/chapters/temple_escape.gd")
const Sleep := preload("res://scripts/chapters/temple_sleep.gd")
const Mother := preload("res://scripts/chapters/temple_mother_illusion.gd")
const HaveliApproach := preload("res://scripts/chapters/haveli_approach.gd")
const Exploration := preload("res://scripts/chapters/haveli_exploration.gd")
const Audio := preload("res://scripts/chapters/haveli_audio.gd")
const Checkpoints := Escape.CP
const ROUTES := [Mother.MOTHER_ROUTE, Sleep.TOILET_ROUTE, Sleep.HOME_ROUTE]
const APPROACH := [Vector2(-19, -1589.15), Vector2(-19, -1586.25), Vector2(-16, -1585),
	Vector2(-12, -1584), Vector2(-10.25, -1582.3), Vector2(-9.7, -1580.2)]
const MAIN_ARRIVAL := 3.50
const TOILET_DOOR := 3.40
const CORRIDOR_ARRIVAL := 5.70
const REVEAL_DISTANCE := 11.0
const FLICKER_TIME := 0.85
const BLACKOUT_IN := 0.45
const WAKE_REVEAL := 1.05
const WAKE_END := 2.10
const MAIN_ENTRY := Rect2(5.45, 0.31, 2.10, 1.6)
const SIDE_ENTRY := Rect2(10.0, 7.30, 1.69, 1.80)

signal permanent_defeat(payload: Dictionary)
signal fatal_defeat

class Fixture extends StaticBody3D:
	var prompt := ""
	var action: Callable

	func interaction_prompt() -> String:
		return prompt

	func interact(_interactor: Node) -> void:
		if not prompt.is_empty() and action.is_valid():
			action.call()


@onready var escape: Escape = $"../TempleEscape"
@onready var sleep: Sleep = $"../TempleSleep"
@onready var mother: Mother = $"../TempleMotherIllusion"
@onready var safe := escape.safe
@onready var player := escape.player
@onready var ghat := escape.temple.ghat

var route: StringName = &""
var arrival_reached := false
var completed := false
var stage: Node3D
var room: Node3D
var silhouette: Node3D
var course: Curve3D
var walk_points := PackedVector3Array()
var guide_progress := 0.0
var reveal_at := 0.0
var revealed := false
var toilet_used := false
var exit_open := false
var flicker_left := 0.0
var toilet: Fixture
var door: Fixture
var toilet_light: OmniLight3D
var arrival_gate: StaticBody3D
var wada_approach: HaveliApproach
var exploration: Exploration
var blackout: ColorRect
var blackout_sound: AudioStreamPlayer
var wake_elapsed := -1.0
var wake_placed := false
var restore_player_physics := true
var restore_player_input := true
var restore_interaction_physics := true
var restore_jungle_input := true
var canister_support_before: Callable
var perfect_victory := false
var perfect_exit_open := false


func _ready() -> void:
	global_transform = safe.road.global_transform
	mother.haveli_route_selected.connect(_route_selected)
	sleep.haveli_route_selected.connect(_route_selected)
	sleep.dawn_transition.connect(_cancel_at_dawn)
	safe.jungle.checkpoint_prepared.connect(_register)
	canister_support_before = safe.jungle.supports_placed_canister
	safe.jungle.supports_placed_canister = _supports_canister
	var canvas := CanvasLayer.new()
	canvas.name = "WakeOverlay"
	canvas.layer = 20
	add_child(canvas)
	blackout = ColorRect.new()
	blackout.color = Color(0, 0, 0, 0)
	blackout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blackout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(blackout)
	blackout.hide()
	blackout_sound = AudioStreamPlayer.new()
	blackout_sound.name = "BlackoutCue"
	blackout_sound.volume_db = -12.0
	blackout_sound.stream = Audio.cue(1.0, [0.18], 44.0, 5.0, 54)
	add_child(blackout_sound)


func _register(store: Checkpoints) -> void:
	store.register_participant(&"haveli_arrival", _capture, _restore)


func _route_selected(selected: StringName) -> void:
	if perfect_victory or arrival_reached or not sleep.sanctuary.active or not escape.arrived or _daylight() \
			or selected not in ROUTES or selected != sleep.get_selected_haveli_route():
		return
	if route != &"":
		if selected == route or selected != Mother.MOTHER_ROUTE:
			return
		_clear_route()
	_build_route(selected)


func _daylight() -> bool:
	return sleep.dawn_ready or safe.jungle.daylight_active


func _cancel_at_dawn(_amount: float) -> void:
	if not arrival_reached and route != &"":
		_clear_route()


func _physics_process(delta: float) -> void:
	if route == &"" or completed or _daylight():
		return
	if wake_elapsed >= 0.0:
		_tick_wake(delta)
		return
	if arrival_reached:
		_check_wada_entry()
		return
	if route == Mother.MOTHER_ROUTE and not revealed:
		_advance_guide(delta)
	if flicker_left > 0.0:
		flicker_left = maxf(0.0, flicker_left - delta)
		toilet_light.visible = flicker_left <= 0.0 or int(flicker_left * 13.0) % 2 == 0
		if flicker_left == 0.0:
			door.prompt = "E  Open exit door"
	if not revealed:
		return
	var feet := room.to_local(player.global_position)
	if feet.z >= _arrival_depth() and feet.z < _room_length() - 0.1 \
			and absf(feet.x) < 1.0 and absf(feet.y) < 0.75 and player.is_on_floor() \
			and not safe.interaction.has_vehicle() and not player.is_hiding() \
			and (route != Sleep.TOILET_ROUTE or exit_open):
		arrival_reached = true
		_seal_arrival()


func _advance_guide(delta: float) -> void:
	var ahead := course.get_closest_offset(to_local(player.global_position))
	guide_progress = move_toward(guide_progress, clampf(ahead + 5.0, guide_progress, reveal_at), 3.8 * delta)
	silhouette.position = course.sample_baked(guide_progress)
	if guide_progress >= reveal_at or ahead >= reveal_at:
		silhouette.hide()
		_reveal_room()


func _use_toilet() -> void:
	if route != Sleep.TOILET_ROUTE or _daylight() or toilet_used or completed:
		return
	toilet_used = true
	toilet.prompt = ""
	safe.state.change_meter(&"bladder", -safe.state.meter_value(&"bladder"))
	flicker_left = FLICKER_TIME


func _open_exit() -> void:
	if route != Sleep.TOILET_ROUTE or _daylight() or not toilet_used or exit_open or flicker_left > 0.0 or completed:
		return
	exit_open = true
	door.prompt = ""
	door.hide()
	door.set_deferred("collision_layer", 0)


func _arrival_depth() -> float:
	return CORRIDOR_ARRIVAL if route == Sleep.TOILET_ROUTE else MAIN_ARRIVAL


func _room_length() -> float:
	return 8.1 if route == Sleep.TOILET_ROUTE else 4.2


func _check_wada_entry() -> void:
	var feet := wada_approach.wada.to_local(player.global_position)
	var opening := SIDE_ENTRY if route == Sleep.TOILET_ROUTE else MAIN_ENTRY
	# A jump through the opening must count as entry too.
	if feet.y >= -0.10 and feet.y < 0.70 and opening.has_point(Vector2(feet.x, feet.z)):
		_start_wake()


func _start_wake() -> void:
	wake_elapsed = 0.0
	wake_placed = false
	restore_player_physics = player.is_physics_processing()
	restore_player_input = player.is_processing_unhandled_input()
	restore_interaction_physics = safe.interaction.is_physics_processing()
	restore_jungle_input = safe.jungle.is_processing_unhandled_key_input()
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	safe.interaction.set_physics_process(false)
	safe.jungle.set_process_unhandled_key_input(false)
	safe.interaction.prompt.text = ""
	blackout.show()
	blackout_sound.play()


func _tick_wake(delta: float) -> void:
	wake_elapsed += delta
	blackout.color.a = clampf(minf(wake_elapsed / BLACKOUT_IN,
		(WAKE_END - wake_elapsed) / (WAKE_END - WAKE_REVEAL)), 0.0, 1.0)
	if not wake_placed and wake_elapsed >= BLACKOUT_IN:
		wake_placed = true
		var marker: Marker3D = wada_approach.wada.get_node("ArrivalMarkers/OldBedroom_WakeUp")
		player.restore_stance(false)
		player.global_transform = marker.global_transform.translated(Vector3.UP * 0.025)
		player.camera.rotation = Vector3.ZERO
		player.reset_physics_interpolation()
		if is_instance_valid(safe.interaction.carried_prop):
			safe.interaction._update_carry_pose()
			safe.interaction.carried_prop.reset_physics_interpolation()
	if wake_elapsed < WAKE_END - 0.00001:
		return
	_release_wake_controls()
	exploration.awaken()
	completed = true
	var store := safe.jungle.checkpoint
	if not store.activate(Checkpoints.CP7) and not store.has_checkpoint(Checkpoints.CP7):
		safe.jungle.retry_jungle()


func _release_wake_controls() -> void:
	if wake_elapsed < 0.0:
		return
	wake_elapsed = -1.0
	player.set_physics_process(restore_player_physics)
	player.set_process_unhandled_input(restore_player_input)
	safe.interaction.set_physics_process(restore_interaction_physics)
	safe.jungle.set_process_unhandled_key_input(restore_jungle_input)
	blackout.hide()
	blackout.color.a = 0.0
	blackout_sound.stop()


func _seal_arrival() -> void:
	if not is_instance_valid(arrival_gate):
		var seal := TOILET_DOOR if route == Sleep.TOILET_ROUTE else 0.05
		arrival_gate = _solid(room, "HaveliReturnSeal", Vector3(0.0, 1.43, seal),
			Vector3(2.30, 2.86, 0.19), Color(0.19, 0.13, 0.09))
	escape.hunt.finish_at_sanctuary()
	escape.temple.loop.set_physics_process(false)
	escape.temple.stop_navigation_bell()
	safe.jungle.opening.objective.text = "Haveli"
	if not is_instance_valid(wada_approach):
		_connect_wada()


func _connect_wada() -> void:
	var is_toilet := route == Sleep.TOILET_ROUTE
	var opening: StaticBody3D = room.get_node("NorthWall" if is_toilet else "RearWall")
	opening.hide()
	opening.set_deferred("collision_layer", 0)
	if is_toilet:
		# Keep the original corridor and seal. Open the side wall beyond the CP7 threshold.
		var jamb := 24.75 - HaveliApproach.HALF_WIDTH - room.position.x
		_solid(room, "SideCorridorJamb", Vector3(-1.24, 1.45, jamb * 0.5),
			Vector3(0.26, 2.9, jamb), Color(0.71, 0.69, 0.52))
		_solid(room, "SideCorridorEndJamb", Vector3(-1.24, 1.45, (_room_length() + jamb + 2.1) * 0.5),
			Vector3(0.26, 2.9, _room_length() - jamb - 2.1), Color(0.71, 0.69, 0.52))
	wada_approach = HaveliApproach.new()
	wada_approach.name = "HaveliApproach"
	stage.add_child(wada_approach)
	wada_approach.build(is_toilet, room.position.y, ghat)
	exploration = Exploration.new()
	exploration.name = "HaveliExploration"
	wada_approach.wada.add_child(exploration)
	exploration.build(safe)
	exploration.final_confrontation.final_confrontation_complete.connect(permanent_defeat.emit)
	exploration.boss.fatal_defeat.connect(fatal_defeat.emit)


func set_perfect_victory(value: bool, exit_opened := false) -> void:
	perfect_victory = value
	perfect_exit_open = value and exit_opened
	if is_instance_valid(arrival_gate):
		arrival_gate.visible = not perfect_exit_open
		arrival_gate.collision_layer = 0 if perfect_exit_open else 1
	if is_instance_valid(wada_approach):
		wada_approach.set_perfect_guard(perfect_exit_open and route != Sleep.TOILET_ROUTE)
	if value and is_instance_valid(exploration):
		exploration.enter_peace(perfect_exit_open)


func _supports_canister(point: Vector3) -> bool:
	if is_instance_valid(stage) and arrival_reached:
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.05, point + Vector3.DOWN * 0.85,
			1, [safe.jungle.canister.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.has("collider") and stage.is_ancestor_of(hit.collider):
			return true
	return canister_support_before.is_valid() and canister_support_before.call(point)


func _capture() -> Dictionary:
	if not completed:
		return {}
	var held: Node = safe.interaction.carried_prop
	var held_path := NodePath()
	if is_instance_valid(held):
		held_path = get_path_to(held)
	var snapshot := {"route": route, "held": held_path, "crouched": player.crouched,
		"perfect_victory": perfect_victory, "perfect_exit_open": perfect_exit_open}
	if exploration.investigation.complete:
		snapshot["progress"] = exploration.capture_investigation()
	if exploration.confrontation.boss_ready:
		snapshot["confrontation"] = exploration.confrontation.capture()
		snapshot["boss"] = exploration.boss.capture()
		var final_entry := exploration.final_confrontation.capture_entry()
		if not final_entry.is_empty():
			snapshot["final_entry"] = final_entry
	return snapshot


func _restore(saved: Dictionary) -> void:
	if saved.is_empty():
		if arrival_reached:
			escape.temple.loop.set_physics_process(true)
		_clear_route()
		return
	if saved.route != route or not is_instance_valid(room):
		_clear_route()
		_build_route(saved.route)
		_reveal_room()
	arrival_reached = true
	completed = true
	if is_instance_valid(silhouette):
		silhouette.hide()
	if route == Sleep.TOILET_ROUTE:
		toilet_used = true
		exit_open = true
		flicker_left = 0.0
		toilet.prompt = ""
		door.prompt = ""
		door.hide()
		door.set_deferred("collision_layer", 0)
		toilet_light.show()
	_seal_arrival()
	var progress: Dictionary = saved.get("progress", {})
	var cinematic: Dictionary = saved.get("confrontation", {})
	if saved.get("perfect_victory", false):
		player.restore_stance(saved.crouched)
		exploration.restore_peace(progress, saved.get("boss", {}))
		set_perfect_victory(true, saved.get("perfect_exit_open", false))
		return
	set_perfect_victory(false)
	exploration.leave_peace()
	exploration.final_confrontation.reset()
	exploration.confrontation.cancel()
	exploration.awaken(progress)
	if not progress.is_empty() and cinematic.is_empty():
		player.global_transform = exploration.investigation.retry_pose()
		player.camera.rotation = Vector3.ZERO
		player.reset_physics_interpolation()
	player.restore_stance(saved.crouched)
	if not cinematic.is_empty():
		exploration.confrontation.restore(cinematic)
	exploration.boss.restore(saved.get("boss", {}))
	if not saved.held.is_empty():
		var held := get_node_or_null(saved.held)
		if held != null and safe.interaction.carried_prop != held:
			safe.interaction.pick_up(held)
	if is_instance_valid(safe.interaction.carried_prop):
		safe.interaction._update_carry_pose()
	exploration.final_confrontation.restore_entry(saved.get("final_entry", {}))


func _clear_route() -> void:
	_release_wake_controls()
	if is_instance_valid(exploration):
		exploration.close()
	if is_instance_valid(stage):
		stage.hide()
		stage.process_mode = Node.PROCESS_MODE_DISABLED
		stage.queue_free()
	stage = null
	room = null
	silhouette = null
	door = null
	toilet = null
	toilet_light = null
	arrival_gate = null
	wada_approach = null
	exploration = null
	route = &""
	arrival_reached = false
	completed = false
	perfect_victory = false
	perfect_exit_open = false
	revealed = false
	toilet_used = false
	exit_open = false
	flicker_left = 0.0
	walk_points.clear()


func _build_route(selected: StringName) -> void:
	route = selected
	stage = Node3D.new()
	stage.name = "HaveliTransition"
	add_child(stage)
	var target_x := 17.85 if selected == Sleep.TOILET_ROUTE else 20.3
	var target_z := -1545.55 if selected == Sleep.TOILET_ROUTE else -1544.0
	var center := Vector2(target_x, target_z)
	room = Node3D.new()
	room.name = "PublicToiletAndCorridor" if selected == Sleep.TOILET_ROUTE else "HaveliMainEntrance"
	stage.add_child(room)
	room.rotation.y = PI / 2.0
	var floor := ghat.grade(center)
	var length := _room_length() + 0.1
	for step in range(ceili(length * 2.0) + 1):
		for offset in [-1.2, 0.0, 1.2]:
			floor = maxf(floor, ghat.grade(center + Vector2(step * 0.5, offset)))
	room.position = Vector3(center.x, floor + 0.03, center.y)
	room.hide()
	_make_course(center)
	if selected == Mother.MOTHER_ROUTE:
		silhouette = mother.figure.duplicate()
		silhouette.name = "MovingMotherSilhouette"
		stage.add_child(silhouette)
		guide_progress = 4.0
		reveal_at = course.get_baked_length() - REVEAL_DISTANCE
		silhouette.position = course.sample_baked(guide_progress)
		silhouette.show()
	else:
		var label := "Public Toilet" if selected == Sleep.TOILET_ROUTE else "Main Road"
		for offset in [5.0, 18.0, 37.0, 54.0]:
			_sign(label + (" →" if offset == 5.0 else ""), course.sample_baked(offset) + Vector3(0, 1.65, 0))
		_reveal_room()


func _make_course(center: Vector2) -> void:
	course = Curve3D.new()
	for point: Vector2 in APPROACH:
		walk_points.append(ghat.standing_position(point))
	var path: PackedVector3Array = ghat.roads[4]
	for index in range(path.size() - 1, -1, -1):
		var point := path[index]
		if point.x >= center.x - 2.8:
			break
		if walk_points[-1].distance_to(point) >= 0.85:
			walk_points.append(ghat.standing_position(Vector2(point.x, point.z)))
	var apron := center - Vector2(2.65, 0.0)
	walk_points.append(ghat.standing_position(apron))
	walk_points.append(room.position)
	for point in walk_points:
		course.add_point(point)


func _reveal_room() -> void:
	if revealed:
		return
	revealed = true
	room.show()
	var stone := Color(0.42, 0.35, 0.27)
	var is_toilet := route == Sleep.TOILET_ROUTE
	var room_length := _room_length()
	var wall := Color(0.71, 0.69, 0.52) if is_toilet else stone
	_add_ramp()
	_solid(room, "Floor", Vector3(0, -0.14, room_length * 0.5), Vector3(2.85, 0.28, room_length), stone)
	# The front threshold stays open until the Haveli arrival has been saved.
	for side in [-1.0, 1.0]:
		_solid(room, "NorthWall" if side < 0.0 else "SouthWall",
			Vector3(side * 1.24, 1.45, room_length * 0.5), Vector3(0.26, 2.9, room_length), wall)
		_solid(room, "EntranceJamb", Vector3(side * 1.19, 1.41, 0), Vector3(0.34, 2.82, 0.29), wall)
	_solid(room, "EntranceLintel", Vector3(0, 2.65, 0.0), Vector3(2.83, 0.46, 0.29), wall)
	_solid(room, "Roof", Vector3(0, 2.92, room_length * 0.5), Vector3(2.9, 0.24, room_length + 0.24), stone)
	_solid(room, "RearWall", Vector3(0, 1.42, room_length), Vector3(2.85, 2.84, 0.26), stone)
	if is_toilet:
		_sign("Public Toilet", room.position + Vector3(-0.3, 2.98, 0))
		toilet = Fixture.new()
		toilet.prompt = "E  Use toilet"
		toilet.action = _use_toilet
		_solid(room, "Toilet", Vector3(-0.80, 0.57, 2.25), Vector3(0.46, 1.12, 0.57), Color(0.78, 0.77, 0.66), toilet)
		door = Fixture.new()
		door.action = _open_exit
		_solid(room, "ToiletExitDoor", Vector3(0, 1.44, TOILET_DOOR), Vector3(2.26, 2.88, 0.14), Color(0.26, 0.27, 0.19), door)
		toilet_light = _lamp(Vector3(0, 2.62, 1.6), Color(0.89, 0.94, 0.75), 1.25, 4.6)
		_lamp(Vector3(0, 2.6, 6.4), Color(1.0, 0.72, 0.45), 0.9, 4.1)
	else:
		_sign("Haveli", room.position + Vector3(-0.42, 2.98, 0))
		_lamp(Vector3(0, 2.34, 0.85), Color(1.0, 0.70, 0.42), 1.15, 6.0)


func _add_ramp() -> void:
	var start_x := room.position.x - 2.65
	var start_y := ghat.grade(Vector2(start_x, room.position.z)) - room.position.y - 0.035
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-1.27, start_y, -2.65)
	var b := Vector3(1.27, start_y, -2.65)
	var c := Vector3(-1.27, 0.0, 0.03)
	var d := Vector3(1.27, 0.0, 0.03)
	for vertex in [a, b, c, b, d, c]:
		tool.add_vertex(vertex)
	tool.generate_normals()
	var mesh := tool.commit()
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = _material(Color(0.37, 0.33, 0.25))
	var body := StaticBody3D.new()
	body.name = "GroundedEntranceApproach"
	room.add_child(body)
	body.add_child(visual)
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	body.add_child(collider)


func _solid(parent: Node3D, label: String, at: Vector3, size: Vector3, color: Color,
		body: StaticBody3D = null) -> StaticBody3D:
	if body == null:
		body = StaticBody3D.new()
	body.name = label
	parent.add_child(body, true)
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = _material(color)
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(visual)
	return body


func _material(color: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.92
	return result


func _sign(message: String, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = message
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 36
	label.pixel_size = 0.008
	label.modulate = Color(0.96, 0.83, 0.57)
	stage.add_child(label)
	label.position = at


func _lamp(at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	room.add_child(lamp)
	lamp.position = at
	return lamp
