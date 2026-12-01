extends Node3D

const RunState := preload("res://scripts/state/run_state.gd")
const Interaction := preload("res://scripts/player/player_interaction.gd")
const Target := preload("res://scripts/chapters/temple_religious_target.gd")
const PRAYER_LINE := "Hey Bajrangbali, bas meri maa ko theek kar dena."
const TULSI_LINE := "Maa bhi roz subah Tulsi ko paani deti hai..."
const VIBHUTI_SOURCE := &"temple_pooja_vibhuti"

@onready var escape = $"../TempleEscape"
@onready var sanctuary = $"../SacredSanctuary"
@onready var safe = escape.safe
@onready var bell: AudioStreamPlayer3D = $LocalBell
@onready var vibhuti: Target = $PoojaVibhuti

var prayed := false


func _ready() -> void:
	bell.stream = escape.temple.bell.stream
	escape.sanctuary_entered.connect(_enable_targets)
	escape.sanctuary_reset.connect(_reset)


func _enable_targets() -> void:
	safe.interaction.interaction_area_mask = Interaction.INTERACTION_AREA_LAYER
	for node in get_children():
		if node is Target:
			node.collision_layer = Interaction.INTERACTION_AREA_LAYER
	if not vibhuti.visible:
		vibhuti.collision_layer = 0


func _reset() -> void:
	safe.interaction.interaction_area_mask = 0
	prayed = false
	bell.stop()
	vibhuti.show()
	for node in get_children():
		if node is Target:
			node.collision_layer = 0


func use_target(target: Target) -> void:
	if not sanctuary.protects(safe.player.global_position):
		return
	match target.action:
		Target.Action.PRAY:
			if not prayed:
				prayed = true
				safe.state.change_meter(&"fear", -15.0)
			_present(PRAYER_LINE)
		Target.Action.BELL:
			if not bell.playing:
				bell.global_position = target.global_position
				bell.play()
		Target.Action.OFFER_WATER:
			_present(TULSI_LINE)
		Target.Action.INSPECT:
			_present(target.identification)
		Target.Action.COLLECT:
			_collect_vibhuti()


func _collect_vibhuti() -> void:
	if not vibhuti.visible:
		return
	if safe.state.grant_item(RunState.VIBHUTI, 1, VIBHUTI_SOURCE):
		vibhuti.hide()
		vibhuti.collision_layer = 0
		_present("Vibhuti collected")
	elif safe.state.quantity(RunState.VIBHUTI) >= safe.state.item_capacity(RunState.VIBHUTI):
		_present("Vibhuti inventory full")


func _present(line: String) -> void:
	if safe.subtitle.text == line or safe.pending_lines.has(line):
		return
	if safe.subtitle.text.is_empty() and safe.pending_lines.is_empty():
		safe.subtitle.show_line(line)
	else:
		safe.pending_lines.append(line)
