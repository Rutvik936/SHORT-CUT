extends Node3D

const Opening := preload("res://scripts/chapters/office_traffic.gd")
const RunState := preload("res://scripts/state/run_state.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const Station := preload("res://scripts/chapters/tapri_station.gd")
const MIRROR := preload("res://scenes/chapters/shortcut_mirror.tscn")
const FRONT_WHEEL := Vector3(0.0, 0.0, -0.64)
const CONTACT_RADIUS := 0.35
enum RoadItem { PENDING, AVOIDED, CRUSHED }
enum Reply { TALK = 0, COMFORT = 1, HUG = 2, ABUSE = 4 }

signal chase_reached(payload: Dictionary)

@export_range(0.0, 100.0, 1.0) var crush_fear := 10.0
@export_range(0.1, 5.0, 0.1) var mirror_seconds := 1.5

@onready var opening: Opening = get_parent()
@onready var marker: Node3D = $NimbooMirchi
@onready var seller: StaticBody3D = $Seller
@onready var signal_status: Label = $HUD/Signal
@onready var cue: Label = $HUD/Cue
@onready var gameplay_hud = $HUD/Gameplay
@onready var headlight: SpotLight3D = $Headlight
@onready var shutter: StaticBody3D = $ClosedShutter
@onready var shutter_collision: CollisionShape3D = $ClosedShutter/Collision
@onready var shutter_clearance: CollisionShape3D = $ShutterClearance/Volume

var active := false
var road_item: RoadItem = RoadItem.PENDING
var network_lost := false
var mirror_seen := false
var seller_menu := false
var seller_interacted := false
var seller_conversation := false
var seller_hugged := false
var positive_claimed := false
var abuse_recorded := false
var punch_recorded := false
var shop_closed := false
var restroom_used := false
var finished := false
var _opening_flags: Dictionary
var _mirror: Node3D
var _purchase_serial := 0
var _streetlight_profiles: Array[Vector2] = []


func _ready() -> void:
	# Child readiness precedes the inherited opening's onready assignments.
	opening.shortcut_reached.connect(_begin)
	$MirrorTimer.timeout.connect(_hide_silhouette)
	$CueTimer.timeout.connect(cue.set_text.bind(""))
	for lamp: OmniLight3D in $Lights.get_children():
		_streetlight_profiles.append(Vector2(lamp.light_energy, lamp.omni_range))
		var bulb: MeshInstance3D = lamp.get_node("Bulb")
		bulb.material_override = bulb.material_override.duplicate()


func _begin(payload: Dictionary) -> void:
	if active:
		return
	active = true
	_opening_flags = payload.flags.duplicate(true)
	opening.get_node("HandoffEnd/Collision").set_deferred("disabled", true)
	opening.get_node("HandoffEnd/Mesh").hide()
	_mirror = MIRROR.instantiate()
	opening.bike.add_child(_mirror)
	var world: WorldEnvironment = opening.get_node("WorldEnvironment")
	world.environment = world.environment.duplicate()
	opening.objective.text = "Shortcut  •  Follow the road out of the city"
	signal_status.text = "Phone: Connected"
	gameplay_hud.bind_state(opening.run_state, opening.bike)
	headlight.reparent(opening.bike, false)
	headlight.show()
	_update_lighting(opening.player.global_position.z)


func _physics_process(_delta: float) -> void:
	if not active or finished:
		return
	if shop_closed and shutter_collision.disabled:
		_try_seal_shutter()
	var z := opening.player.global_position.z
	_update_lighting(z)
	if not network_lost and z < -57.0:
		network_lost = true
		signal_status.text = "Phone: No network"
	if road_item == RoadItem.PENDING:
		_update_road_item(z)
	if not mirror_seen and z < -65.0 and _riding():
		mirror_seen = true
		_mirror.get_node("Silhouette").show()
		$MirrorTimer.start(mirror_seconds)
	if seller_menu and not _within_reach(seller):
		_close_seller()
	if z < -76.0:
		opening.objective.text = "Chai tapri  •  Stop on the right or continue down the road"
	if z < -103.0:
		if mirror_seen:
			_close_seller()
			finished = true
			opening.objective.text = "Jungle approach  •  End of B07 prototype"
			chase_reached.emit(handoff_payload())
		else:
			opening.objective.text = "Return to the motorcycle before continuing"


func _update_lighting(z: float) -> void:
	var fade := smoothstep(-72.0, -46.0, z)
	var world: WorldEnvironment = opening.get_node("WorldEnvironment")
	var directional: DirectionalLight3D = opening.get_node("NightLight")
	world.environment.ambient_light_energy = lerpf(0.24, 0.44, fade)
	directional.light_energy = lerpf(0.14, 0.32, fade)
	for index in _streetlight_profiles.size():
		var lamp: OmniLight3D = $Lights.get_child(index)
		var profile := _streetlight_profiles[index]
		lamp.light_energy = profile.x * fade
		lamp.omni_range = lerpf(3.0, profile.y, fade)
		lamp.visible = fade > 0.005
		var bulb: MeshInstance3D = lamp.get_node("Bulb")
		var material: StandardMaterial3D = bulb.material_override
		material.emission_energy_multiplier = 2.5 * fade
	headlight.light_energy = lerpf(3.2, 0.8, fade)


func _update_road_item(z: float) -> void:
	if _riding():
		var wheel := opening.bike.to_global(FRONT_WHEEL)
		var offset := wheel - marker.global_position
		if Vector2(offset.x, offset.z).length() <= CONTACT_RADIUS:
			road_item = RoadItem.CRUSHED
			marker.hide()
			opening.run_state.change_meter(&"fear", crush_fear)
			_show_cue("Temporary cue: an eerie whisper.")
			return
	if z < marker.global_position.z - 1.6:
		road_item = RoadItem.AVOIDED


func _riding() -> bool:
	return opening.interaction.vehicle == opening.bike and opening.bike.mode == Motorcycle.Mode.RIDING


func _within_reach(station: StaticBody3D) -> bool:
	return not opening.interaction.has_vehicle() and opening.player.global_position.distance_to(
		station.global_position) <= opening.interaction.interaction_distance + 0.6


func use_station(kind: Station.Kind, interactor: Node) -> void:
	if not active or finished or opening.interaction != interactor:
		return
	if shop_closed and kind != Station.Kind.RESTROOM:
		return
	var state := opening.run_state
	match kind:
		Station.Kind.SELLER:
			seller_menu = true
			opening.subtitle.text = "Temporary subtitle: The tea seller looks worried."
			_refresh_seller_choices()
		Station.Kind.WATER:
			var source := StringName("tapri_water_%d" % _purchase_serial)
			if state.grant_item(RunState.WATER, 1, source):
				_purchase_serial += 1
				_show_cue("INR 20 paid (simulated). Water added. U to drink.")
			else:
				_show_cue("Water inventory is full.")
		Station.Kind.RESTROOM:
			state.change_meter(&"bladder", -state.meter_value(&"bladder"))
			restroom_used = true
			_show_cue("Used the tapri restroom.")


func _unhandled_key_input(event: InputEvent) -> void:
	if not active or finished or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_U:
		if opening.run_state.drink_water():
			_show_cue("Drank water.")
		get_viewport().set_input_as_handled()
	elif seller_menu and _within_reach(seller):
		var choice: int = event.physical_keycode - KEY_1
		if choice in [Reply.TALK, Reply.COMFORT, Reply.HUG, Reply.ABUSE, 5]:
			if choice == 5:
				if not seller_conversation:
					seller_interacted = true
					_grant_first_vibhuti()
				_close_seller()
			elif _reply_available(choice):
				_reply(choice as Reply)
			get_viewport().set_input_as_handled()


func _reply_available(reply: int) -> bool:
	match reply:
		Reply.COMFORT: return seller_conversation and not positive_claimed
		Reply.HUG: return positive_claimed and not seller_hugged
	return true


func _refresh_seller_choices() -> void:
	var options: PackedStringArray = ["1  Talk"]
	if _reply_available(Reply.COMFORT):
		options.append("2  Comfort")
	if _reply_available(Reply.HUG):
		options.append("3  Hug")
	options.append_array(["5  Abuse", "6  Leave"])
	opening.choices.text = "  ·  ".join(options)


func _reply(reply: Reply) -> void:
	seller_interacted = true
	var state := opening.run_state
	match reply:
		Reply.TALK:
			seller_conversation = true
			_grant_talk_rewards()
			if positive_claimed:
				_grant_comfort_rewards()
			opening.subtitle.text = "Tea seller: Bhaiya, papa ka kuch pata nahi chal raha... ab main akela kya karunga?"
			_refresh_seller_choices()
			return
		Reply.COMFORT:
			positive_claimed = true
			state.record_decision(RunState.Decision.GOOD)
			_grant_talk_rewards()
			_grant_comfort_rewards()
			opening.subtitle.text = "Rutvik: Tu himmat mat haar bhai. Apna khayal rakh, sab theek ho jaaye yahi dua karunga."
			_refresh_seller_choices()
			return
		Reply.HUG:
			seller_hugged = true
			_show_cue("Temporary reaction: The tea seller takes a shaky breath and returns the hug.")
		Reply.ABUSE:
			_grant_first_vibhuti()
			_show_cue("Temporary subtitle: Rutvik snaps at the tea seller.")
			if not abuse_recorded:
				abuse_recorded = true
				state.record_decision(RunState.Decision.ABUSE)
	_close_seller()


func _grant_first_vibhuti() -> void:
	opening.run_state.grant_item(RunState.VIBHUTI, 1, &"tapri_vibhuti")


func _grant_talk_rewards() -> void:
	_grant_first_vibhuti()
	opening.run_state.grant_item(RunState.STICKER, 1, &"tapri_sticker")


func _grant_comfort_rewards() -> void:
	opening.run_state.grant_item(RunState.VIBHUTI, 1, &"tapri_comfort_vibhuti")
	opening.run_state.grant_item(RunState.TAAVIZ, 1, &"tapri_taaviz")


func punch_seller(interactor: Node) -> void:
	if not active or finished or opening.interaction != interactor or punch_recorded:
		return
	punch_recorded = true
	shop_closed = true
	seller_interacted = true
	_close_seller()
	$TapriLamp.hide()
	$WaterSign.hide()
	$TapriSign.text = "CHAI TAPRI · CLOSED"
	seller.hide()
	$Water.hide()
	seller.get_node("Collision").set_deferred("disabled", true)
	$Water/Collision.set_deferred("disabled", true)
	_show_cue("Punch landed. The tea seller flinches and backs away, frightened.\nBhaiya, please chale jao... maine aapka kya bigada hai?")
	opening.run_state.record_decision(RunState.Decision.PUNCH)


func _try_seal_shutter() -> void:
	# Shop interactions close immediately. Keep the doorway clear until both actors can leave.
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shutter_clearance.shape
	query.transform = shutter_clearance.global_transform
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		if hit.collider == opening.player or hit.collider == opening.bike:
			return
	shutter_collision.disabled = false
	shutter.show()


func _close_seller() -> void:
	seller_menu = false
	opening.subtitle.text = ""
	opening.choices.text = ""


func _hide_silhouette() -> void:
	_mirror.get_node("Silhouette").hide()


func _show_cue(line: String) -> void:
	cue.text = line
	$CueTimer.start()


func handoff_payload() -> Dictionary:
	var payload := opening.handoff_payload()
	payload.flags = _opening_flags.duplicate(true)
	payload.flags.shortcut = {
		"road_item": road_item, "network_lost": network_lost, "mirror_seen": mirror_seen,
		"seller_interacted": seller_interacted, "seller_conversation": seller_conversation,
		"positive_claimed": positive_claimed, "shop_closed": shop_closed,
		"seller_hugged": seller_hugged, "abuse_recorded": abuse_recorded, "punch_recorded": punch_recorded,
		"restroom_used": restroom_used, "completed": finished,
	}
	return payload
