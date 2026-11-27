extends Node3D

const Temple := preload("res://scripts/chapters/temple_approach.gd")
const Combat := preload("res://scripts/chapters/bhakshi_encounter.gd")
const CP := Temple.Loop.Checkpoints

enum Reveal { WAITING, RUTVIK, APPROACH, BHAKSHI, REACTION, HUNT }
enum State { PATROL, SUSPICIOUS, INVESTIGATING, DETECTED }
enum Strike { IDLE, BUSH_WARNING, ESCAPE, TELEGRAPH }

const APPROACH_LINE := "Bas mandir tak pahunch jaun..."
const BHAKSHI_LINE := "Mandir tak pahunchne nahi dungi tujhe..."
const REACTION_LINE := "Isko bhi pata hai mandir ke baare mein? Lag gaye lode..."
const BUSH_LINE := "Bahar nikal... dekh liya hai maine tujhe."
const LINES := ["Kahan gaya ye...", "Kaun hai wahan?", "Mujhe pata hai tu yahin hai...", "Mil gaya!"]
const PATROL := [Vector2(-24, -1589), Vector2(-18, -1592), Vector2(-10, -1592), Vector2(-16, -1586)]
const SPAWN := Vector2(-25, -1590)
const PATROL_SPEED := 1.8
const PURSUIT_SPEED := 4.7
const VISION_RANGE := 12.0
const VISION_DOT := 0.64278761 # cos(50 degrees)
const SIGHT_TIME := 1.0
const ATTACK_RANGE := 3.25
const ESCAPE_TIME := 1.5
const TELEGRAPH_TIME := 1.5
const COOLDOWN := 4.0
const SOLID_MASK := 1
const FOOTSTEP_SPACING := 0.55

@onready var temple: Temple = $"../TempleApproach"
@onready var safe := temple.safe
@onready var player := safe.player
@onready var combat: Combat = safe.finale.ghost
@onready var actor := combat.ghost
@onready var reveal_marker: Marker3D = temple.get_node("FutureReveal")

var reveal := Reveal.WAITING
var state := State.PATROL
var strike := Strike.IDLE
var visible_for := 0.0
var investigation_left := 0.0
var strike_left := 0.0
var cooldown := 0.0
var last_known := Vector2.ZERO
var patrol_index := 0
var observed_bush: Temple.Bush
var strike_bush: Temple.Bush
var step_audio: AudioStreamPlayer3D
var reveal_left := 0.0
var item_input_before: Callable
var primary_before: Callable
var grid: AStarGrid2D
var navigation_query: PhysicsShapeQueryParameters3D
var path := PackedVector2Array()
var path_goal := Vector2i.ZERO
var escape_update: Callable
var final_pursuit := false
var hunt_finished := false


func _ready() -> void:
	safe.jungle.checkpoint_prepared.connect(_register)
	temple.bell_rang.connect(_on_bell)
	safe.interaction.hiding_entered.connect(_observe_entry)
	step_audio = AudioStreamPlayer3D.new()
	step_audio.stream = temple.loop.ending._step_clip()
	add_child(step_audio)
	step_audio.global_position = _ground(SPAWN) + Vector3.UP * 0.2


func _register(store: CP) -> void:
	store.register_participant(&"silent_hunt", func(): return {}, _restore)


func _restore(_saved: Dictionary) -> void:
	if reveal != Reveal.WAITING:
		actor.hide()
		combat.sound.stop()
		step_audio.stop()
		_cancel_strike()
	if safe.jungle.combat_item_input == _item_input:
		safe.jungle.combat_item_input = item_input_before
	if safe.interaction.encounter_primary == _primary:
		safe.interaction.encounter_primary = primary_before
	combat.silent_hunt_active = false
	final_pursuit = false
	hunt_finished = false
	reveal = Reveal.WAITING
	state = State.PATROL
	visible_for = 0.0
	cooldown = 0.0
	investigation_left = 0.0
	reveal_left = 0.0
	patrol_index = 0
	observed_bush = null
	path.clear()


func _on_bell() -> void:
	if hunt_finished or reveal != Reveal.WAITING or not _may_reveal():
		return
	if player.camera.global_position.distance_to(temple.bell.global_position) >= temple.bell.max_distance:
		return
	reveal = Reveal.RUTVIK
	_line(APPROACH_LINE)


func _may_reveal() -> bool:
	var store := safe.jungle.checkpoint
	var point := _plan(player.global_position)
	return safe.active and temple.loop.onward_seen and not temple.loop.ending.running \
		and store != null and store.has_checkpoint(CP.CP6) and Temple.RESERVE.has_point(point) \
		and point.y <= reveal_marker.position.z and not player.is_hiding()


func _physics_process(delta: float) -> void:
	if hunt_finished or not safe.active or temple.loop.ending.running:
		return
	if escape_update.is_valid():
		escape_update.call()
		if hunt_finished:
			return
	if reveal == Reveal.WAITING:
		if temple.bell.playing:
			_on_bell()
	elif reveal != Reveal.HUNT:
		_tick_reveal(delta)
	else:
		_tick_hunt(delta)


func _tick_reveal(delta: float) -> void:
	match reveal:
		Reveal.RUTVIK:
			if _spoken(APPROACH_LINE):
				combat._cue(Combat.Cue.TWIG)
				if DisplayServer.get_name() != "headless":
					step_audio.play()
				reveal_left = FOOTSTEP_SPACING + step_audio.stream.get_length()
				reveal = Reveal.APPROACH
		Reveal.APPROACH:
			var before := reveal_left
			reveal_left -= delta
			if before > step_audio.stream.get_length() and reveal_left <= step_audio.stream.get_length() \
					and DisplayServer.get_name() != "headless":
				step_audio.play()
			if reveal_left <= 0.0:
				_show_actor()
				_line(BHAKSHI_LINE)
				reveal = Reveal.BHAKSHI
		Reveal.BHAKSHI:
			if _spoken(BHAKSHI_LINE):
				_line(REACTION_LINE)
				reveal = Reveal.REACTION
		Reveal.REACTION:
			if _spoken(REACTION_LINE):
				_enable_hunt()
				_line(LINES[State.PATROL])


func _show_actor() -> void:
	actor.global_position = _ground(SPAWN)
	actor.global_rotation = Vector3.ZERO
	actor.reset_physics_interpolation()
	actor.show()


func _enable_hunt() -> void:
	reveal = Reveal.HUNT
	item_input_before = safe.jungle.combat_item_input
	primary_before = safe.interaction.encounter_primary
	safe.jungle.combat_item_input = _item_input
	safe.interaction.encounter_primary = _primary
	combat.silent_hunt_active = true


func start_final_pursuit() -> void:
	if reveal != Reveal.HUNT:
		if not actor.visible:
			_show_actor()
		step_audio.stop()
		_enable_hunt()
	final_pursuit = true
	_clear_hunt_lines()
	_set_state(State.DETECTED, false)


func finish_at_sanctuary() -> void:
	_cancel_strike()
	_clear_hunt_lines()
	actor.hide()
	step_audio.stop()
	combat.sound.stop()
	combat._pending_items.clear()
	combat._cancel_water()
	combat.silent_hunt_active = false
	if safe.jungle.combat_item_input == _item_input:
		safe.jungle.combat_item_input = item_input_before
	if safe.interaction.encounter_primary == _primary:
		safe.interaction.encounter_primary = primary_before
	observed_bush = null
	final_pursuit = false
	hunt_finished = true


func _clear_hunt_lines() -> void:
	for line: String in [APPROACH_LINE, BHAKSHI_LINE, REACTION_LINE] + LINES:
		safe.pending_lines.erase(line)
		if safe.subtitle.text == line:
			safe.subtitle.clear()


func _tick_hunt(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	if combat.stun_left > 0.0 or combat.stagger_left > 0.0:
		_cancel_strike()
		return
	var point := _plan(player.global_position)
	if not Temple.RESERVE.has_point(point):
		_cancel_strike()
		observed_bush = null
	if strike != Strike.IDLE:
		_tick_strike(delta)
		return
	if final_pursuit and Temple.RESERVE.has_point(point) and not player.is_hiding():
		last_known = point
		state = State.DETECTED
		_pursue(delta)
		return
	var sees := _can_see()
	visible_for = visible_for + delta if sees else 0.0
	if sees:
		last_known = _plan(player.global_position)
		if visible_for + 0.00001 >= SIGHT_TIME:
			_set_state(State.DETECTED)
	elif state == State.DETECTED and observed_bush == null:
		_set_state(State.INVESTIGATING)
	if observed_bush != null:
		_approach_bush(delta)
		return
	if state == State.PATROL and (sees or _hears_motion(_noise_radius())):
		last_known = _plan(player.global_position)
		_set_state(State.SUSPICIOUS)
	match state:
		State.PATROL:
			if _move_toward(PATROL[patrol_index], PATROL_SPEED * delta):
				patrol_index = (patrol_index + 1) % PATROL.size()
		State.SUSPICIOUS:
			_face(last_known)
			if _spoken(LINES[State.SUSPICIOUS]):
				_set_state(State.INVESTIGATING)
		State.INVESTIGATING:
			_move_toward(last_known, PATROL_SPEED * delta)
			investigation_left -= delta
			if investigation_left <= 0.0 and not sees:
				_set_state(State.PATROL)
		State.DETECTED:
			_pursue(delta)


func _pursue(delta: float) -> void:
	if _in_attack_range() and _clear_to(player.camera.global_position):
		_face(last_known)
		if cooldown == 0.0:
			_start_telegraph()
	else:
		_move_toward(last_known, PURSUIT_SPEED * delta)


func _set_state(next: State, announce := true) -> void:
	if state == next:
		return
	state = next
	if announce:
		_line(LINES[next])
	if next == State.INVESTIGATING:
		investigation_left = randf_range(4.0, 6.0)
	elif next == State.DETECTED:
		safe.state.change_meter(&"fear", 10)
		combat._cue(Combat.Cue.SCREAM)


func _can_see() -> bool:
	if player.is_hiding() or not Temple.RESERVE.has_point(_plan(player.global_position)):
		return false
	var target := player.camera.global_position
	var offset := target - _eye()
	var direction := Vector2(offset.x, offset.z)
	var forward := -actor.global_basis.z
	return offset.length() <= VISION_RANGE \
		and Vector2(forward.x, forward.z).dot(direction.normalized()) >= VISION_DOT \
		and _clear_to(target)


func _eye() -> Vector3:
	return actor.global_position + Vector3.UP * 1.6


func _clear_to(target: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(_eye(), target, SOLID_MASK, [player.get_rid()])
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _noise_radius() -> float:
	var speed := player.get_real_velocity().slide(Vector3.UP).length()
	if player.is_hiding() or is_zero_approx(speed):
		return 0.0
	if player.crouched:
		return 1.0
	return 8.0 if speed > player.walk_speed + 0.01 else 3.0


func _hears_motion(radius: float) -> bool:
	return radius > 0.0 and Temple.RESERVE.has_point(_plan(player.global_position)) \
		and _plan(actor.global_position).distance_to(_plan(player.global_position)) <= radius


func _observe_entry(bush: Temple.Bush) -> void:
	if not hunt_finished and reveal == Reveal.HUNT and bush in temple.bushes and _can_see():
		observed_bush = bush
		last_known = _plan(bush.hide_position)
		if state != State.DETECTED:
			_set_state(State.INVESTIGATING)


func _approach_bush(delta: float) -> void:
	if safe.interaction.hiding_spot != observed_bush:
		observed_bush = null
		_set_state(State.INVESTIGATING)
		return
	if _in_attack_range() and _clear_to(player.camera.global_position):
		if cooldown == 0.0:
			strike_bush = observed_bush
			strike = Strike.BUSH_WARNING
			_line(BUSH_LINE)
	else:
		_move_toward(last_known, PURSUIT_SPEED * delta)


func _in_attack_range() -> bool:
	return actor.global_position.distance_to(player.global_position) <= ATTACK_RANGE


func _start_telegraph() -> void:
	strike = Strike.TELEGRAPH
	strike_left = TELEGRAPH_TIME
	combat.warning.text = "Bhakshi is about to strike · Move away or get behind cover"
	combat._cue(Combat.Cue.STRIKE)


func _tick_strike(delta: float) -> void:
	if strike == Strike.BUSH_WARNING:
		if _spoken(BUSH_LINE):
			strike = Strike.ESCAPE
			strike_left = ESCAPE_TIME
		return
	strike_left = maxf(0.0, strike_left - delta)
	if strike_left > 0.00001:
		return
	if strike == Strike.ESCAPE:
		_start_telegraph()
		return
	var exposed: bool = not player.is_hiding() or safe.interaction.hiding_spot == strike_bush
	if exposed and _in_attack_range() and _clear_to(player.camera.global_position):
		combat._cue(Combat.Cue.IMPACT)
		combat._apply_hit(Combat.Attack.DIRECT)
	_cancel_strike()


func _cancel_strike() -> void:
	if strike == Strike.IDLE:
		return
	safe.pending_lines.erase(BUSH_LINE)
	if safe.subtitle.text == BUSH_LINE:
		safe.subtitle.clear()
	combat.warning.text = ""
	strike = Strike.IDLE
	strike_bush = null
	strike_left = 0.0
	cooldown = COOLDOWN


func _item_input(event: InputEventKey) -> bool:
	if Temple.RESERVE.has_point(_plan(player.global_position)):
		if event.physical_keycode == KEY_B and player.is_hiding():
			return true
		if combat._queue_item(event):
			return true
	return item_input_before.is_valid() and item_input_before.call(event)


func _primary(action: StringName) -> bool:
	if Temple.RESERVE.has_point(_plan(player.global_position)):
		return combat._primary(action)
	return primary_before.is_valid() and primary_before.call(action)


func _line(line: String) -> void:
	if safe.subtitle.text != line and not safe.pending_lines.has(line):
		safe.pending_lines.append(line)


func _spoken(line: String) -> bool:
	return safe.subtitle.text != line and not safe.pending_lines.has(line)


func _plan(at: Vector3) -> Vector2:
	var local := temple.to_local(at)
	return Vector2(local.x, local.z)


func _ground(at: Vector2) -> Vector3:
	return temple.to_global(Vector3(at.x, temple.ghat.grade(at), at.y))


func _face(at: Vector2) -> void:
	var direction := at - _plan(actor.global_position)
	if direction.length_squared() > 0.00001:
		actor.global_rotation.y = atan2(-direction.x, -direction.y)


func _build_grid() -> void:
	grid = AStarGrid2D.new()
	grid.region = Rect2i(-28, -1596, 22, 13)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.5
	navigation_query = PhysicsShapeQueryParameters3D.new()
	navigation_query.shape = capsule
	navigation_query.collision_mask = SOLID_MASK
	navigation_query.exclude = [player.get_rid(), safe.bike.get_rid()]
	var space := get_world_3d().direct_space_state
	for x in range(grid.region.position.x, grid.region.end.x):
		for z in range(grid.region.position.y, grid.region.end.y):
			var cell := Vector2i(x, z)
			navigation_query.transform.origin = _ground(Vector2(cell)) + Vector3.UP * 0.98
			grid.set_point_solid(cell, not space.intersect_shape(navigation_query, 1).is_empty())


func _open_cell(at: Vector2) -> Vector2i:
	var center := Vector2i(at.round()).clamp(grid.region.position, grid.region.end - Vector2i.ONE)
	if not grid.is_point_solid(center):
		return center
	var closest := center
	var distance := INF
	for x in range(center.x - 2, center.x + 3):
		for z in range(center.y - 2, center.y + 3):
			var cell := Vector2i(x, z)
			if grid.is_in_boundsv(cell) and not grid.is_point_solid(cell):
				var candidate := at.distance_squared_to(Vector2(cell))
				if candidate < distance:
					closest = cell
					distance = candidate
	return closest


func _move_toward(at: Vector2, step: float) -> bool:
	if grid == null:
		_build_grid()
	var origin := _plan(actor.global_position)
	var target := _open_cell(at)
	if origin.distance_to(Vector2(target)) < 0.02:
		return true
	if path.is_empty() or (path_goal != target and origin.is_equal_approx(origin.round())):
		path_goal = target
		path = grid.get_point_path(_open_cell(origin), target)
		if path.size() > 1 and origin.distance_to(path[0]) < 0.02:
			path.remove_at(0)
	if path.is_empty():
		return false
	var next := origin.move_toward(path[0], step)
	var position_on_ground := _ground(next)
	navigation_query.transform.origin = position_on_ground + Vector3.UP * 0.98
	if not get_world_3d().direct_space_state.intersect_shape(navigation_query, 1).is_empty():
		path.clear()
		return false
	_face(path[0])
	actor.global_position = position_on_ground
	if next.is_equal_approx(path[0]):
		path.remove_at(0)
	return next.distance_to(Vector2(target)) < 0.02
