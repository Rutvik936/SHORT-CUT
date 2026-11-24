extends Node3D

const RunState := preload("res://scripts/state/run_state.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

signal shortcut_reached(payload: Dictionary)

enum Stage { OFFICE, CALL, PARKING, ROAD, RESPONSE, CHOICE, LOOP, SHORTCUT_OPEN, HANDOFF }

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
var call_acknowledged := false
var departed := false
var encounter_triggered := false
var response: int = -1
var refusals := 0
var shortcut_accepted := false
var _loop_leg := 0


func _ready() -> void:
	run_state.karma_notice.connect(_show_karma_notice)
	$HUD/NoticeTimer.timeout.connect(karma.set_text.bind(""))
	_set_stage(Stage.OFFICE)


func _physics_process(_delta: float) -> void:
	match stage:
		Stage.OFFICE:
			if _at($Zones/Parking):
				call_triggered = true
				_set_stage(Stage.CALL)
		Stage.PARKING:
			if _riding() and _at($Zones/Departure):
				departed = true
				_set_stage(Stage.ROAD)
		Stage.ROAD:
			if _riding() and _at($Zones/Traffic):
				encounter_triggered = true
				_play_bump()
				_set_stage(Stage.RESPONSE)
		Stage.LOOP:
			_advance_loop()
		Stage.SHORTCUT_OPEN:
			if _at($Zones/Handoff):
				_set_stage(Stage.HANDOFF)
				shortcut_reached.emit(handoff_payload())


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var choice: int = event.physical_keycode - KEY_1
	if choice >= 0 and choice < 4 and choose(choice):
		get_viewport().set_input_as_handled()


func choose(choice: int) -> bool:
	match stage:
		Stage.CALL:
			if choice == 0:
				call_acknowledged = true
				_set_stage(Stage.PARKING)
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
		Stage.CHOICE:
			if choice == 0:
				shortcut_accepted = true
				_set_stage(Stage.SHORTCUT_OPEN)
				return true
			if choice == 1:
				refusals += 1
				_loop_leg = 0
				_set_stage(Stage.LOOP)
				return true
	return false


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
			"call_acknowledged": call_acknowledged,
			"departed": departed,
			"encounter_triggered": encounter_triggered,
			"response": response,
			"refusals": refusals,
			"shortcut_accepted": shortcut_accepted,
		},
	}


func _riding() -> bool:
	return interaction.vehicle == bike and bike.mode == Motorcycle.Mode.RIDING


func _at(zone: Area3D) -> bool:
	return zone.overlaps_body(bike if interaction.vehicle == bike else player)


func _advance_loop() -> void:
	if _loop_leg == 0 and _at($Zones/LoopEntry):
		_loop_leg = 1
	elif _loop_leg == 1 and _at($Zones/LoopReturn):
		_loop_leg = 2
	elif _loop_leg == 2 and _at($Zones/Junction):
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
	subtitle.text = ""
	choices.text = ""
	match stage:
		Stage.OFFICE:
			objective.text = "Office  •  Follow the corridor to parking"
		Stage.CALL:
			objective.text = "Parking  •  Incoming call"
			subtitle.text = "Temporary call subtitle: Rutvik’s sister says their mother is critically ill and wants to see him."
			choices.text = "1  Continue"
		Stage.PARKING:
			objective.text = "Parking  •  E Mount  ·  F Start  ·  W Ride to the road"
			_set_gate(gate_parking, false)
		Stage.ROAD:
			objective.text = "Traffic  •  Ride toward the queue"
		Stage.RESPONSE:
			objective.text = "Traffic  •  Brake and respond"
			subtitle.text = "Temporary subtitle: A driver bumps the bike and blames Rutvik."
			choices.text = "1  Calm  ·  2  Ignore  ·  3  Abuse  ·  4  Dismount and punch"
		Stage.CHOICE:
			objective.text = "Junction  •  A deserted shortcut opens up"
			choices.text = "1  Take the shortcut  ·  2  Stay on the traffic route"
			_set_gate(gate_loop, true)
		Stage.LOOP:
			objective.text = "Traffic loop  •  Follow the right lane back to the main road"
			_set_gate(gate_loop, false)
		Stage.SHORTCUT_OPEN:
			objective.text = "Shortcut  •  Continue straight through the junction"
			_set_gate(gate_shortcut, false)
		Stage.HANDOFF:
			objective.text = "Shortcut entrance  •  End of the B06 prototype"
