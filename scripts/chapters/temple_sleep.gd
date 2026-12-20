extends Node3D

signal haveli_route_selected(route: StringName)
signal dawn_transition(progress: float)
signal dawn_reached

const Interaction := preload("res://scripts/player/player_interaction.gd")
const Pandit := preload("res://scripts/chapters/pandit_ji.gd")
const Mother := preload("res://scripts/chapters/temple_mother_illusion.gd")
const DURATION := 10.0
const FADE_TIME := 1.0
const HIGH_PRESSURE := 60.0
const TOILET_ROUTE := &"toilet_trap"
const HOME_ROUTE := &"fake_escape"
const TOILET_REPLY := "Pandit ji: Mandir ke andar toilet nahi hai, beta. Lekin raat ko bahar jaana theek nahi hoga. Ho sake toh subah tak ruk jao."
const CONCERN := "Pata nahi maa kaisi hogi... Main yahan subah tak kaise ruk sakta hoon?"
const BLADDER_LINES: Array[String] = [
	"Yaar... susu aa rahi hai. Chalo, thodi der aur so jaata hoon.",
	"Ab toh zyada zor se aa rahi hai.",
	"Pandit ji se poochna padega, yahan toilet hai kya?",
	"Yaar, aise toh neend hi nahi aayegi.",
	"Bas subah tak kisi tarah control karna padega.",
]

enum Outcome { BLADDER, CONCERN, DAWN }

@onready var escape = $"../TempleEscape"
@onready var sanctuary = $"../SacredSanctuary"
@onready var seva = $"../TempleSeva"
@onready var mother = $"../TempleMotherIllusion"
@onready var safe = escape.safe
@onready var player = escape.player
@onready var mattress: Area3D = $Mattress
@onready var wake_point: Marker3D = $WakePoint
@onready var blackout: ColorRect = $SleepHUD/Blackout

var sleeping := false
var bladder_interruptions := 0
var concern_interrupted := false
var toilet_pending := false
var toilet_asked := false
var dawn_ready := false
var selected_haveli_route: StringName = &""

var elapsed := 0.0
var outcome := Outcome.DAWN
var wake_position := Vector3.ZERO
var wake_placed := false
var restore_player_physics := true
var restore_player_input := true
var restore_interaction_physics := true
var previous_feet := Vector3.ZERO
var exit_offered := false
var armed_route: StringName = &""


func _ready() -> void:
	seva.topic_completed.connect(_topic_completed)
	sanctuary.pandit.topic_selected.connect(_topic_selected)
	escape.sanctuary_entered.connect(_track_feet)
	escape.sanctuary_reset.connect(_reset)


func _topic_completed(topic: StringName) -> void:
	if topic == &"rest":
		_update_mattress()


func _topic_selected(topic: StringName) -> void:
	if topic != Pandit.TOILET_TOPIC or bladder_interruptions == 0 or toilet_pending:
		return
	toilet_pending = true
	safe.pending_lines.append("Rutvik: " + Pandit.TOILET_QUESTION)
	safe.pending_lines.append(TOILET_REPLY)


func _update_mattress() -> void:
	mattress.collision_layer = Interaction.INTERACTION_AREA_LAYER \
		if sanctuary.active and seva.rest_permitted and not sleeping and not dawn_ready else 0


func use_target(target: Area3D) -> void:
	if sanctuary.director.active:
		if target == mattress and mattress.collision_layer != 0 and sanctuary.protects(player.global_position) and player.is_on_floor():
			var sequence = sanctuary.director
			if sequence.stage == sequence.Stage.REST and not sequence.locked:
				sequence._lock()
				sequence._change(sequence.Stage.LIE_DOWN)
		return
	if target != mattress or mattress.collision_layer == 0 or sleeping or dawn_ready or not seva.rest_permitted \
			or not sanctuary.protects(player.global_position) or not player.is_on_floor():
		return
	wake_position = wake_point.global_position
	if not _standing_at(wake_position):
		wake_position = player.global_position + Vector3.UP * 0.01
		if not _standing_at(wake_position):
			return
	outcome = _sleep_outcome()
	elapsed = 0.0
	wake_placed = false
	sleeping = true
	restore_player_physics = player.is_physics_processing()
	restore_player_input = player.is_processing_unhandled_input()
	restore_interaction_physics = safe.interaction.is_physics_processing()
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	safe.interaction.set_physics_process(false)
	safe.interaction.prompt.text = ""
	_update_mattress()
	blackout.color.a = 0.0
	blackout.show()


func _standing_at(point: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = player.standing_shape
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * player.standing_collision_height)
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	var ground := PhysicsRayQueryParameters3D.create(point, point - Vector3.UP * 0.10, player.collision_mask, query.exclude)
	var hit := space.intersect_ray(ground)
	return not hit.is_empty() and hit.normal.dot(Vector3.UP) >= cos(player.floor_max_angle)


func _sleep_outcome() -> Outcome:
	if bladder_interruptions >= BLADDER_LINES.size():
		return Outcome.DAWN
	if safe.state.meter_value(&"bladder") >= HIGH_PRESSURE:
		return Outcome.BLADDER
	return Outcome.DAWN if concern_interrupted else Outcome.CONCERN


func _input(_event: InputEvent) -> void:
	if sleeping:
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if sleeping:
		_tick_sleep(delta)
		return
	if not sanctuary.active or dawn_ready:
		return
	if toilet_pending and safe.subtitle.text != TOILET_REPLY and not safe.pending_lines.has(TOILET_REPLY):
		toilet_pending = false
		toilet_asked = true
	_track_exit()


func _tick_sleep(delta: float) -> void:
	elapsed += delta
	blackout.color.a = clampf(minf(elapsed, DURATION - elapsed) / FADE_TIME, 0.0, 1.0)
	if outcome == Outcome.DAWN and elapsed >= DURATION - FADE_TIME:
		dawn_transition.emit(clampf((elapsed - DURATION + FADE_TIME) / FADE_TIME, 0.0, 1.0))
	if not wake_placed and elapsed >= DURATION - FADE_TIME:
		wake_placed = true
		player.global_position = wake_position
		player.restore_stance(false)
		player.reset_physics_interpolation()
	if elapsed + 0.00001 < DURATION:
		return
	elapsed = DURATION
	match outcome:
		Outcome.BLADDER:
			_present(BLADDER_LINES[bladder_interruptions])
			bladder_interruptions += 1
			if bladder_interruptions == 1:
				sanctuary.pandit.unlock_toilet_topic()
		Outcome.CONCERN:
			concern_interrupted = true
			_present(CONCERN)
		Outcome.DAWN:
			dawn_ready = true
			_clear_exit_offer()
	_release_controls()
	_update_mattress()
	_track_feet()
	if dawn_ready:
		dawn_reached.emit()


func _present(line: String) -> void:
	if safe.subtitle.text.is_empty() and safe.pending_lines.is_empty():
		safe.subtitle.show_line(line)
	else:
		safe.pending_lines.append(line)


func _release_controls() -> void:
	if sleeping:
		player.set_physics_process(restore_player_physics)
		player.set_process_unhandled_input(restore_player_input)
		safe.interaction.set_physics_process(restore_interaction_physics)
	sleeping = false
	blackout.color.a = 0.0
	blackout.hide()


func _track_feet() -> void:
	previous_feet = sanctuary.bounds.to_local(player.global_position)


func get_selected_haveli_route() -> StringName:
	if dawn_ready:
		return &""
	if mother.selected_haveli_route != &"":
		return mother.selected_haveli_route
	return selected_haveli_route


func _track_exit() -> void:
	var feet: Vector3 = sanctuary.bounds.to_local(player.global_position)
	var before := previous_feet
	previous_feet = feet
	var front: float = sanctuary.bounds.shape.size.z * 0.5
	var inside_before: bool = sanctuary.contains_point(sanctuary.bounds.to_global(before))
	var inside: bool = sanctuary.protects(player.global_position)
	if (inside and feet.z < front - Mother.RESPONSE_DEPTH - 0.5) or (inside and not inside_before):
		_clear_exit_offer()
	if mother.illusion_active or get_selected_haveli_route() != &"":
		sanctuary.pandit.dismiss_exit_choices()
		return
	if not toilet_asked and not concern_interrupted:
		return
	if inside_before and feet.z > front and feet.z > before.z:
		var crossing := before.lerp(feet, inverse_lerp(before.z, feet.z, front))
		sanctuary.pandit.dismiss_exit_choices()
		if absf(crossing.x) > Mother.GATE_HALF_WIDTH:
			return
		if toilet_asked and concern_interrupted:
			_record_route(armed_route)
		else:
			_record_route(TOILET_ROUTE if toilet_asked else HOME_ROUTE)
		return
	if not inside:
		if inside_before:
			_clear_exit_offer()
		return
	var approaching := absf(feet.x) <= Mother.GATE_HALF_WIDTH and feet.z >= front - Mother.RESPONSE_DEPTH \
		and feet.z > before.z + 0.002
	if toilet_asked and concern_interrupted and not exit_offered and approaching:
		exit_offered = true
		sanctuary.pandit.show_exit_choices(_choose_exit)


func _choose_exit(index: int) -> void:
	armed_route = [TOILET_ROUTE, HOME_ROUTE, &""][index]


func _record_route(route: StringName) -> void:
	if route == &"":
		return
	selected_haveli_route = route
	haveli_route_selected.emit(route)


func _clear_exit_offer() -> void:
	exit_offered = false
	armed_route = &""
	sanctuary.pandit.dismiss_exit_choices()


func _reset() -> void:
	_release_controls()
	elapsed = 0.0
	bladder_interruptions = 0
	concern_interrupted = false
	toilet_pending = false
	toilet_asked = false
	dawn_ready = false
	selected_haveli_route = &""
	previous_feet = Vector3.ZERO
	_clear_exit_offer()
	_update_mattress()
