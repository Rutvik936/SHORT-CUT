extends StaticBody3D

signal topic_selected(topic: StringName)

const INTRO: Array[String] = [
	"Pandit ji: Ghabrao mat beta. Ab tum surakshit ho.",
	"Rutvik: Pandit ji... bahar koi hai! Woh mere peeche padi hai!",
	"Pandit ji: Jaanta hoon. Pehle shaant ho jao. Yahan woh tumhara kuch nahi bigaad sakti.",
]
const MAIN: Array[String] = [
	"Rutvik: Pandit ji, aakhir woh hai kya? Kab se mere peeche padi hai!",
	"Pandit ji: Bahut saal pehle yahan ke gaon walon ne ek jadugarni ko zinda jala diya tha. Kehte hain, tab se uski aatma is jungle mein bhatak rahi hai.",
	"Rutvik: Aapko kaise pata?",
	"Pandit ji: Kyunki kabhi main bhi tumhari tarah is jungle mein phas gaya tha. Isi mandir ne meri jaan bachayi thi.",
	"Rutvik: Lekin Pandit ji, mujhe ghar jaana hai. Meri maa ki tabiyat bahut kharab hai.",
	"Pandit ji: Tumhari chinta samajh sakta hoon, beta. Lekin meri baat maano. Suraj nikalne tak mandir ki seema paar mat karna.",
]
const TOPICS: Array[StringName] = [&"seva", &"phone", &"rest", &"distrust"]
const TOILET_TOPIC := &"toilet"
const TOILET_QUESTION := "Pandit ji, yahan toilet hai kya?"
const QUESTIONS: Array[String] = [
	"Pandit ji, main aapki kuch madad kar sakta hoon?",
	"Kya yahan phone karne ki koi vyavastha hai?",
	"Kya main yahan thodi der aaram kar sakta hoon?",
	"Mujhe aapki baaton par bharosa nahi hai.",
]

@onready var choices: PanelContainer = $"../ConversationHUD/Choices"
@onready var interaction_point: CollisionShape3D = $InteractionShape

var safe
var introduction_started := false
var main_started := false
var main_complete := false
var selected_topics: Array[StringName] = []
var follow_up: Callable
var follow_up_prompt: Callable
var morning_farewell: Callable
var morning_prompt: String
var toilet_topic_available := false
var exit_choice: Callable


func configure(chapter) -> void:
	safe = chapter
	_refresh_topics()


func unlock_toilet_topic() -> void:
	toilet_topic_available = true
	if not exit_choice.is_valid():
		_refresh_topics()


func _refresh_topics() -> void:
	var lines := PackedStringArray()
	for i in QUESTIONS.size():
		lines.append("%d  %s" % [i + 1, QUESTIONS[i]])
	if toilet_topic_available:
		lines.append("5  " + TOILET_QUESTION)
	lines.append("Esc  Close")
	choices.get_node("Text").text = "\n".join(lines)


func show_exit_choices(callback: Callable) -> void:
	exit_choice = callback
	choices.get_node("Text").text = "1  Look for a toilet\n2  Try to reach home\n3  Stay inside the temple\nEsc  Cancel"
	choices.show()


func dismiss_exit_choices() -> void:
	if not exit_choice.is_valid():
		return
	exit_choice = Callable()
	choices.hide()
	_refresh_topics()


func begin_introduction() -> void:
	if introduction_started:
		return
	introduction_started = true
	safe.pending_lines.append_array(INTRO)


func interaction_prompt() -> String:
	if get_parent().director.active:
		return get_parent().director.talk_prompt()
	if morning_farewell.is_valid():
		return morning_prompt
	if introduction_started and main_complete and follow_up_prompt.is_valid():
		var prompt: String = follow_up_prompt.call()
		if not prompt.is_empty():
			return prompt
	return "E  Talk to Pandit ji" if introduction_started else ""


func interact(_interaction: Node) -> void:
	if get_parent().director.active:
		get_parent().director.talk()
		return
	if morning_farewell.is_valid():
		morning_farewell.call()
		return
	if not introduction_started:
		return
	if main_complete:
		if follow_up.is_valid() and follow_up.call():
			choices.hide()
			return
		choices.visible = not choices.visible
	elif not main_started:
		main_started = true
		safe.pending_lines.append_array(MAIN)


func _physics_process(_delta: float) -> void:
	if not main_started or exit_choice.is_valid():
		return
	var nearby: bool = safe.player.camera.global_position.distance_to(interaction_point.global_position) \
		<= safe.interaction.interaction_distance
	if not main_complete and safe.subtitle.text != MAIN.back() and not safe.pending_lines.has(MAIN.back()):
		main_complete = true
		choices.visible = nearby
	elif choices.visible and not nearby:
		choices.hide()


func _input(event: InputEvent) -> void:
	if get_parent().director.active:
		return
	if not choices.visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if exit_choice.is_valid():
		var index: int = event.physical_keycode - KEY_1
		if event.is_action_pressed("release_mouse"):
			index = 2
		if index >= 0 and index < 3:
			var callback := exit_choice
			dismiss_exit_choices()
			callback.call(index)
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("release_mouse"):
		choices.hide()
		get_viewport().set_input_as_handled()
		return
	var index: int = event.physical_keycode - KEY_1
	var toilet := index == TOPICS.size() and toilet_topic_available
	if not toilet and (index < 0 or index >= TOPICS.size()):
		return
	var topic := TOILET_TOPIC if toilet else TOPICS[index]
	if not selected_topics.has(topic):
		selected_topics.append(topic)
	choices.hide()
	topic_selected.emit(topic)
	get_viewport().set_input_as_handled()


func reset_conversation() -> void:
	introduction_started = false
	main_started = false
	main_complete = false
	toilet_topic_available = false
	exit_choice = Callable()
	selected_topics.clear()
	choices.hide()
	_refresh_topics()
	for line: String in INTRO + MAIN:
		safe.pending_lines.erase(line)
		if safe.subtitle.text == line:
			safe.subtitle.clear()
