extends Node3D

const RunState := preload("res://scripts/state/run_state.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

signal shortcut_reached(payload: Dictionary)

enum Stage { OFFICE, CALL, PARKING, ROAD, RESPONSE, CHOICE, LOOP, HANDOFF }
enum Phone { NONE, FIRST, WAITING, SECOND, TEXT, ANSWERED, CALLBACK }

const EMERGENCY := "Rutvik’s sister says their mother is critically ill and wants to see him."
@export_range(0.05, 60.0, 0.05) var ring_duration := 6.0
@export_range(0.05, 60.0, 0.05) var retry_delay := 3.0

@onready var run_state: RunState = $RunState
@onready var player: CharacterBody3D = $Player
@onready var bike: Motorcycle = $Motorcycle
@onready var interaction: Node = $Player/Interaction
@onready var driver: Node3D = $Driver
@onready var objective: Label = $HUD/Objective
@onready var subtitle: Label = $HUD/Subtitle
@onready var choices: Label = $HUD/Choices
@onready var karma: Label = $HUD/Karma
@onready var gate_parking: StaticBody3D = $ParkingGate
@onready var gate_traffic: StaticBody3D = $TrafficGate
@onready var gate_shortcut: StaticBody3D = $ShortcutGate
@onready var gate_loop: StaticBody3D = $LoopGate

var stage: Stage = Stage.OFFICE
var call_triggered := false
var emergency_known := false
var phone: Phone = Phone.NONE
var calls_received := 0
var departed := false
var encounter_triggered := false
var response: int = -1
var refusals := 0
var completed_detours := 0
var shortcut_accepted := false
var _loop_leg := 0
var _phone_time := 0.0


func _ready() -> void:
	run_state.karma_notice.connect(_show_karma_notice)
	run_state.dialogue_requested.connect($HUD/OptionalSubtitle.show_line)
	run_state.run_started.connect($HUD/OptionalSubtitle.clear)
	$HUD/NoticeTimer.timeout.connect(karma.set_text.bind(""))
	_set_stage(Stage.OFFICE)


func _physics_process(delta: float) -> void:
	match stage:
		Stage.OFFICE:
			if _at($Zones/Parking):
				call_triggered = true
				_set_stage(Stage.CALL)
				_ring(Phone.FIRST)
		Stage.CALL:
			_phone_time -= delta
			if _phone_time <= 0.0:
				if phone == Phone.WAITING:
					_ring(Phone.SECOND)
				else:
					_miss_call()
		Stage.PARKING:
			if _riding() and _at($Zones/Departure):
				departed = true
				_set_stage(Stage.ROAD)
		Stage.ROAD:
			if _riding() and _at($Zones/Traffic):
				encounter_triggered = true
				_play_bump()
				_set_stage(Stage.RESPONSE)
		Stage.CHOICE:
			if _riding() and _at($Zones/LoopEntry):
				refusals += 1
				_loop_leg = 1
				_set_stage(Stage.LOOP)
			elif _riding() and _at($Zones/Handoff):
				shortcut_accepted = true
				bike.fuel_consumption_enabled = true
				_set_stage(Stage.HANDOFF)
				shortcut_reached.emit(handoff_payload())
		Stage.LOOP:
			_advance_loop()
	bike.allow_pull_humor = (stage == Stage.CHOICE or stage == Stage.LOOP) and subtitle.text.is_empty()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var choice: int = event.physical_keycode - KEY_1
	if choice >= 0 and choice < 4 and choose(choice):
		get_viewport().set_input_as_handled()


func choose(choice: int) -> bool:
	match stage:
		Stage.CALL:
			if phone != Phone.FIRST and phone != Phone.SECOND:
				return false
			if choice == 0:
				_receive_emergency(Phone.ANSWERED)
				return true
			if choice == 1 or choice == 2:
				_miss_call()
				return true
		Stage.PARKING, Stage.ROAD:
			if phone == Phone.TEXT and choice == 0:
				phone = Phone.CALLBACK
				_show_emergency()
				return true
		Stage.RESPONSE:
			if choice < 0 or choice > 3:
				return false
			if choice == RunState.Decision.PUNCH:
				if interaction.has_vehicle() or not _at($Zones/DriverReach):
					subtitle.text = "Stop, dismount, and approach the designated driver to choose this response."
					return true
			response = choice
			_set_gate(gate_traffic, false)
			_set_stage(Stage.CHOICE)
			if choice == RunState.Decision.PUNCH:
				subtitle.text = "Temporary subtitle: Rutvik punches the driver."
			run_state.record_decision(choice as RunState.Decision)
			return true
	return false


func _ring(attempt: Phone) -> void:
	phone = attempt
	calls_received += 1
	_phone_time = ring_duration
	subtitle.text = "Incoming call from Rutvik’s sister (%d/2)." % calls_received
	choices.text = "1  Answer  ·  2  Reject  ·  3  Ignore"


func _miss_call() -> void:
	if phone == Phone.FIRST:
		phone = Phone.WAITING
		_phone_time = retry_delay
		subtitle.text = "Missed call."
		choices.text = ""
	elif phone == Phone.SECOND:
		_receive_emergency(Phone.TEXT)


func _receive_emergency(result: Phone) -> void:
	phone = result
	emergency_known = true
	_set_stage(Stage.PARKING)


func _show_emergency() -> void:
	match phone:
		Phone.TEXT:
			subtitle.text = "Temporary emergency text: " + EMERGENCY
			choices.text = "1  Call back"
		Phone.ANSWERED:
			subtitle.text = "Temporary answered-call subtitle: " + EMERGENCY
		Phone.CALLBACK:
			subtitle.text = "Temporary callback subtitle: " + EMERGENCY
			choices.text = ""


func handoff_payload() -> Dictionary:
	return {
		"run": run_state.snapshot(),
		"player_position": player.global_position,
		"bike_transform": bike.global_transform,
		"bike_fuel": bike.fuel,
		"bike_mode": bike.mode,
		"engine_running": bike.engine_running,
		"flags": {
			"call_triggered": call_triggered,
			"emergency_known": emergency_known,
			"calls_received": calls_received,
			"phone": phone,
			"departed": departed,
			"encounter_triggered": encounter_triggered,
			"response": response,
			"refusals": refusals,
			"completed_detours": completed_detours,
			"shortcut_accepted": shortcut_accepted,
		},
	}


func _riding() -> bool:
	return interaction.vehicle == bike and bike.mode == Motorcycle.Mode.RIDING


func _at(zone: Area3D) -> bool:
	return zone.overlaps_body(bike if interaction.vehicle == bike else player)


func _advance_loop() -> void:
	if not _riding():
		return
	if _loop_leg == 1 and _at($Zones/LoopReturn):
		_loop_leg = 2
	elif _loop_leg == 2 and _at($Zones/Junction):
		completed_detours += 1
		_set_stage(Stage.CHOICE)


func _play_bump() -> void:
	# The light bump is a staged visual cue. The existing bike physics stay in control.
	var panel: Node3D = $Driver/Mesh
	var rest := panel.position
	var approach := maxf(0.0, driver.global_position.x - bike.global_position.x - 1.2)
	var tween := create_tween()
	tween.tween_property(panel, "position", rest + Vector3.LEFT * approach, 0.2)
	tween.tween_property(panel, "position", rest, 0.3)


func _show_karma_notice(improved: bool) -> void:
	karma.text = "Karma improved" if improved else "Karma worsened"
	$HUD/NoticeTimer.start()


func _set_gate(gate: StaticBody3D, closed: bool) -> void:
	gate.get_node("Collision").set_deferred("disabled", not closed)
	gate.get_node("Mesh").visible = closed


func _set_stage(next: Stage) -> void:
	stage = next
	bike.allow_pull_humor = false
	$HUD/OptionalSubtitle.clear()
	subtitle.text = ""
	choices.text = ""
	match stage:
		Stage.OFFICE:
			objective.text = "Office  •  Follow the corridor to parking"
		Stage.CALL:
			objective.text = "Parking  •  Incoming call"
		Stage.PARKING:
			objective.text = "Parking  •  E Mount  ·  F Start  ·  W Ride to the road"
			_set_gate(gate_parking, false)
			_show_emergency()
		Stage.ROAD:
			objective.text = "Traffic  •  Ride toward the queue"
			_show_emergency()
		Stage.RESPONSE:
			objective.text = "Traffic  •  Brake and respond"
			subtitle.text = "Temporary subtitle: A driver bumps the bike and blames Rutvik."
			choices.text = "1  Calm  ·  2  Ignore  ·  3  Abuse  ·  4  Dismount and punch"
		Stage.CHOICE:
			objective.text = "Junction  •  Shortcut straight  ·  Main traffic road right"
			_set_gate(gate_loop, false)
			_set_gate(gate_shortcut, false)
			if completed_detours >= 2:
				subtitle.text = "Temporary subtitle: Rutvik grows frustrated. His mother is still waiting."
		Stage.LOOP:
			objective.text = "Main road detour  •  Follow the traffic lane back to the junction"
			_set_gate(gate_shortcut, true)
		Stage.HANDOFF:
			objective.text = "Shortcut entrance  •  End of the B06 prototype"
