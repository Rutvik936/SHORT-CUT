extends Node3D

signal topic_completed(topic: StringName)
signal diya_lit(diya: StringName)

const State := preload("res://scripts/state/run_state.gd")
const Interaction := preload("res://scripts/player/player_interaction.gd")
const Target := preload("res://scripts/chapters/temple_religious_target.gd")
const Pandit := preload("res://scripts/chapters/pandit_ji.gd")

const REPLIES := {
	&"seva": "Pandit ji: Haan beta. Pooja ke kamre se tel aur baati le aao. Mandir mein kuch diye jalane baaki hain.",
	&"phone": "Pandit ji: Mere paas ek purana phone hai, beta. Lekin is jungle mein network nahi aata.",
	&"rest": "Pandit ji: Haan beta, bagal wale kamre mein aaram kar lo.",
	&"distrust": "Pandit ji: Koi baat nahi beta. Lekin apni suraksha ke liye meri baat yaad rakhna.",
}
const INITIAL_TAAVIZ := "Pandit ji: Yeh taaviz apne paas rakhna, beta. Musibat mein tumhari raksha karega."
const SEVA_DONE: Array[String] = [
	"Rutvik: Pandit ji, maine saare diye jala diye.",
	"Pandit ji: Bahut achha beta. Hanuman ji tumhari raksha karein. Yeh taaviz bhi apne paas rakh lo.",
]
const COLLECT_SUPPLIES := "Collect oil and wicks from the pooja storage room."
const RETURN := "Return to Pandit ji."
const DIYA_COUNT := 10

enum Reward { UNRESOLVED, PENDING, CLAIMED, WITHHELD }

@onready var escape = $"../TempleEscape"
@onready var sanctuary = $"../SacredSanctuary"
@onready var safe = escape.safe
@onready var objective: Label = $"../HUD/Objective"
@onready var oil: Target = $Oil
@onready var wicks: Target = $Wicks
@onready var phone: Target = $KeypadPhone

var initial_reward := Reward.UNRESOLVED
var seva_reward := Reward.UNRESOLVED
var distrust := false
var accepted := false
var has_oil := false
var has_wicks := false
var phone_available := false
var rest_permitted := false
var completed := false
var selected_queue: Array[StringName] = []
var lit: Dictionary[StringName, bool] = {}
var flames: Dictionary[StringName, MeshInstance3D] = {}
var diya_targets: Array[Target] = []
var previous_objective := ""
var displayed_objective := ""


func _ready() -> void:
	for node in get_children():
		if node is Target and node.action == Target.Action.LIGHT_DIYA:
			diya_targets.append(node)
			var path := NodePath("../TempleLighting/DiyaFlames/" + String(node.name))
			flames[node.name] = get_node(path) as MeshInstance3D
	sanctuary.pandit.topic_selected.connect(_queue_topic)
	sanctuary.pandit.follow_up = _pandit_follow_up
	sanctuary.pandit.follow_up_prompt = _pandit_prompt
	escape.sanctuary_reset.connect(_reset)


func _queue_topic(topic: StringName) -> void:
	if not sanctuary.active or not REPLIES.has(topic) or selected_queue.has(topic):
		return
	selected_queue.append(topic)
	safe.pending_lines.append("Rutvik: " + Pandit.QUESTIONS[Pandit.TOPICS.find(topic)])
	safe.pending_lines.append(REPLIES[topic])


func _physics_process(_delta: float) -> void:
	if selected_queue.is_empty():
		return
	var topic: StringName = selected_queue.front()
	var reply: String = REPLIES[topic]
	if safe.subtitle.text == reply or safe.pending_lines.has(reply):
		return
	selected_queue.pop_front()
	_complete_topic(topic)


func _complete_topic(topic: StringName) -> void:
	match topic:
		&"seva":
			if not accepted:
				accepted = true
				previous_objective = objective.text
				_set_objective(COLLECT_SUPPLIES)
				_set_target(oil, true)
				_set_target(wicks, true)
		&"phone":
			phone_available = true
			_set_target(phone, true)
		&"rest":
			rest_permitted = true
		&"distrust":
			if not distrust:
				distrust = true
				safe.state.record_decision(State.Decision.ABUSE)
			if initial_reward != Reward.CLAIMED:
				initial_reward = Reward.WITHHELD
	if initial_reward == Reward.UNRESOLVED:
		initial_reward = Reward.PENDING
		_claim_initial()
	topic_completed.emit(topic)


func use_target(target: Target) -> void:
	if sanctuary.director.active:
		sanctuary.director.use(target)
		return
	if not sanctuary.protects(safe.player.global_position) or target.collision_layer == 0:
		return
	match target.action:
		Target.Action.PHONE:
			if phone_available:
				_show_status("No Signal")
		Target.Action.OIL:
			has_oil = true
			_set_target(oil, false)
			_supplies_ready()
		Target.Action.WICKS:
			has_wicks = true
			_set_target(wicks, false)
			_supplies_ready()
		Target.Action.LIGHT_DIYA:
			_light_diya(target)


func _supplies_ready() -> void:
	if not has_oil or not has_wicks:
		return
	for target in diya_targets:
		_set_target(target, true)
	_set_objective("Light the diyas — 0/%d" % DIYA_COUNT)


func _light_diya(target: Target) -> void:
	if not has_oil or not has_wicks or lit.has(target.name):
		return
	lit[target.name] = true
	flames[target.name].show()
	_set_target(target, false)
	_set_objective(RETURN if lit.size() == DIYA_COUNT else "Light the diyas — %d/%d" % [lit.size(), DIYA_COUNT])
	diya_lit.emit(target.name)


func _pandit_prompt() -> String:
	if not completed and lit.size() == DIYA_COUNT:
		return "E  Report seva complete"
	if _can_claim():
		return "E  Collect taaviz"
	return ""


func _pandit_follow_up() -> bool:
	if not completed and lit.size() == DIYA_COUNT:
		completed = true
		seva_reward = Reward.PENDING
		safe.pending_lines.append_array(SEVA_DONE)
		safe.state.record_decision(State.Decision.GOOD)
		_claim_seva()
		_clear_objective()
		return true
	if _can_claim():
		if _initial_claimable():
			_claim_initial()
		else:
			_claim_seva()
		return true
	return false


func _can_claim() -> bool:
	# Let a queued distrust reply resolve before collecting a still-pending initial reward.
	return (seva_reward == Reward.PENDING or _initial_claimable()) \
		and safe.state.quantity(State.TAAVIZ) < safe.state.item_capacity(State.TAAVIZ)


func _initial_claimable() -> bool:
	return initial_reward == Reward.PENDING and not selected_queue.has(&"distrust")


func _claim_initial() -> void:
	if safe.state.grant_item(State.TAAVIZ, 1, &"pandit_initial_taaviz"):
		initial_reward = Reward.CLAIMED
		safe.pending_lines.append(INITIAL_TAAVIZ)
	else:
		_show_status("Taaviz inventory full")


func _claim_seva() -> void:
	if safe.state.grant_item(State.TAAVIZ, 1, &"pandit_seva_taaviz"):
		seva_reward = Reward.CLAIMED
	else:
		_show_status("Taaviz inventory full")


func _show_status(line: String) -> void:
	if safe.subtitle.text == line or safe.pending_lines.has(line):
		return
	if safe.subtitle.text.is_empty() and safe.pending_lines.is_empty():
		safe.subtitle.show_line(line)
	else:
		safe.pending_lines.append(line)


func _set_target(target: Target, enabled: bool) -> void:
	target.collision_layer = Interaction.INTERACTION_AREA_LAYER if enabled else 0


func _set_objective(line: String) -> void:
	displayed_objective = line
	objective.text = line


func _clear_objective() -> void:
	if not displayed_objective.is_empty() and objective.text == displayed_objective:
		objective.text = previous_objective
	displayed_objective = ""
	previous_objective = ""


func _reset() -> void:
	initial_reward = Reward.UNRESOLVED
	seva_reward = Reward.UNRESOLVED
	distrust = false
	accepted = false
	has_oil = false
	has_wicks = false
	phone_available = false
	rest_permitted = false
	completed = false
	selected_queue.clear()
	lit.clear()
	_clear_objective()
	for target in diya_targets:
		_set_target(target, false)
		flames[target.name].hide()
	for target in [oil, wicks, phone]:
		_set_target(target, false)
