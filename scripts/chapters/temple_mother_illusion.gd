extends Node3D

signal haveli_route_selected(route: StringName)

const MOTHER_ROUTE := &"mother_illusion"
const MOTHER_LINE := "Mother illusion: Rutvik beta... idhar aa na. Dekh, main tujhse milne aayi hoon. Aaja mere bachche..."
const RUTVIK_LINE := "Rutvik: Meri maa mujhe itne pyaar se nahi bulati. Ab tak toh nalayak bolke chaar gaali de chuki hoti. Kisi aur ko chutiya bana!"
const BHAKSHI_LINE := "Bhakshi: Kab tak chhupega? Kabhi toh bahar aayega."
const COURTYARD_DIYAS: Array[StringName] = [&"TulsiDiya", &"DeepstambhMiddle2", &"DeepstambhMiddle4", &"DeepstambhMiddle6"]
# The front opening is 3.1 m wide. Stay inside its piers and leave room for the capsule.
const GATE_HALF_WIDTH := 1.20
const RESPONSE_DEPTH := 1.15

@onready var escape = $"../TempleEscape"
@onready var sanctuary = $"../SacredSanctuary"
@onready var seva = $"../TempleSeva"
@onready var religious = $"../TempleReligiousInteractions"
@onready var safe = escape.safe
@onready var figure: Node3D = $MotherSilhouette

var available := false
var triggered := false
var initial_dialogue_played := false
var illusion_active := false
var player_response_played := false
var dismissed := false
var selected_haveli_route: StringName = &""

var courtyard_diya_lit := false
var topic_resolved := false
var approach_requested := false
var previous_feet := Vector3.ZERO


func _ready() -> void:
	seva.diya_lit.connect(_on_diya_lit)
	seva.topic_completed.connect(_on_topic_completed)
	escape.sanctuary_reset.connect(_reset)


func _on_diya_lit(diya: StringName) -> void:
	if not sanctuary.director.active and COURTYARD_DIYAS.has(diya):
		courtyard_diya_lit = true


func _on_topic_completed(_topic: StringName) -> void:
	topic_resolved = true


func _physics_process(_delta: float) -> void:
	if sanctuary.director.active or not sanctuary.active or dismissed:
		return
	var player_point: Vector3 = safe.player.global_position
	var feet: Vector3 = sanctuary.bounds.to_local(player_point)
	var front: float = sanctuary.bounds.shape.size.z * 0.5
	if not triggered:
		available = courtyard_diya_lit or (topic_resolved and not seva.accepted)
		var local := to_local(player_point)
		if available and sanctuary.protects(player_point) and local.z > 0.0 and local.y <= 0.65 and _dialogue_idle():
			_show_illusion(feet)
		return

	var advancing := feet.z > previous_feet.z + 0.002
	if advancing and feet.z > front and sanctuary.contains_point(sanctuary.bounds.to_global(previous_feet)):
		var crossing := previous_feet.lerp(feet, inverse_lerp(previous_feet.z, feet.z, front))
		if absf(crossing.x) <= GATE_HALF_WIDTH:
			_follow()
			return
	var near_gate: bool = sanctuary.protects(player_point) and absf(feet.x) <= GATE_HALF_WIDTH \
		and feet.z >= front - RESPONSE_DEPTH and feet.z <= front
	approach_requested = near_gate and (approach_requested or advancing)
	if not player_response_played and approach_requested and _dialogue_idle():
		player_response_played = true
		safe.pending_lines.append(RUTVIK_LINE)
		safe.pending_lines.append(BHAKSHI_LINE)
	elif player_response_played and not _line_pending(BHAKSHI_LINE):
		_dismiss()
	previous_feet = feet


func _dialogue_idle() -> bool:
	return safe.subtitle.text.is_empty() and safe.pending_lines.is_empty() \
		and not sanctuary.pandit.choices.visible and seva.selected_queue.is_empty() and not religious.bell.playing


func _line_pending(line: String) -> bool:
	return safe.subtitle.text == line or safe.pending_lines.has(line)


func _show_illusion(feet: Vector3) -> void:
	# Use the existing terrain surface at the authored X/Z location.
	var point := figure.global_position
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2.0,
		point - Vector3.UP * 3.0, 1, [safe.player.get_rid()])
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not floor_hit.is_empty():
		figure.global_position.y = floor_hit.position.y + 0.01
	figure.show()
	triggered = true
	illusion_active = true
	initial_dialogue_played = true
	previous_feet = feet
	safe.subtitle.show_line(MOTHER_LINE)


func _follow() -> void:
	selected_haveli_route = MOTHER_ROUTE
	_remove_response()
	_dismiss()
	haveli_route_selected.emit(selected_haveli_route)


func _dismiss() -> void:
	dismissed = true
	illusion_active = false
	figure.hide()


func _remove_response() -> void:
	for line in [RUTVIK_LINE, BHAKSHI_LINE]:
		safe.pending_lines.erase(line)
		if safe.subtitle.text == line:
			safe.subtitle.clear()


func _reset() -> void:
	available = false
	triggered = false
	initial_dialogue_played = false
	illusion_active = false
	player_response_played = false
	dismissed = false
	selected_haveli_route = &""
	courtyard_diya_lit = false
	topic_resolved = false
	approach_requested = false
	previous_feet = Vector3.ZERO
	figure.hide()
	_remove_response()
	safe.pending_lines.erase(MOTHER_LINE)
	if safe.subtitle.text == MOTHER_LINE:
		safe.subtitle.clear()
