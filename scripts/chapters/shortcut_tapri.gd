extends Node3D

const Opening := preload("res://scripts/chapters/office_traffic.gd")
const RunState := preload("res://scripts/state/run_state.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const Station := preload("res://scripts/chapters/tapri_station.gd")
const MIRROR := preload("res://scenes/chapters/shortcut_mirror.tscn")
const FRONT_WHEEL := Vector3(0.0, 0.0, -0.64)
const CONTACT_RADIUS := 0.09
const CHARM_APPROACH := 2.0
const CRUSHED_TEXTURE := preload("res://assets/environments/tapri/nimbu_mirchi/crushed.png")
enum RoadItem { PENDING, AVOIDED, CRUSHED }
enum Reply { TALK = 0, COMFORT = 1, HUG = 2, ABUSE = 4 }

signal chase_reached(payload: Dictionary)

@export_range(0.0, 100.0, 1.0) var crush_fear := 10.0
@export_range(0.1, 5.0, 0.1) var mirror_seconds := 1.5
@export_range(0.0, 60.0, 0.5) var road_extension := 0.0

@onready var opening: Opening = get_parent()
@onready var marker: Node3D = $NimbooMirchi
@onready var road_decal: MeshInstance3D = $NimbooMirchi/RoadDecal
@onready var crush_sound: AudioStreamPlayer3D = $NimbooMirchi/CrushSound
@onready var seller: StaticBody3D = $Seller
@onready var signal_status: Label = $HUD/Signal
@onready var cue: Label = $HUD/Cue
@onready var gameplay_hud = $HUD/Gameplay
@onready var headlight: SpotLight3D = $Headlight
@onready var shutter: StaticBody3D = $ClosedShutter
@onready var shutter_collision: CollisionShape3D = $ClosedShutter/Collision
@onready var shutter_clearance: CollisionShape3D = $ShutterClearance/Volume
@onready var night_road = get_node_or_null("NightRoad")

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
var production_jungle_exit := false
var finished := false
var _opening_flags: Dictionary
var _mirror: Node3D
var _purchase_serial := 0
var _streetlight_profiles: Array[Vector2] = []
var _previous_wheel_offset := Vector2.INF
var _charm_approach_active := false
var _charm_approach_speed := 0.0


func _ready() -> void:
	road_decal.material_override = road_decal.material_override.duplicate()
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
	if night_road != null:
		world.environment.background_color = Color("#020317")
	opening.objective.text = "Shortcut  •  Follow the road out of the city"
	signal_status.text = "Phone: Connected"
	gameplay_hud.bind_state(opening.run_state, opening.bike)
	# The shared player HUD now draws stamina in the same place on every road.
	gameplay_hud.meter_bars[&"stamina"].get_parent().hide()
	headlight.reparent(opening.bike, false)
	headlight.show()
	_update_lighting(opening.player.global_position.z)


func _physics_process(_delta: float) -> void:
	if not active or finished:
		return
	if night_road != null and night_road.sequence_active:
		night_road.advance(_delta)
		_update_lighting(opening.player.global_position.z)
		return
	if shop_closed and shutter_collision.disabled:
		_try_seal_shutter()
	var z := opening.player.global_position.z
	_update_lighting(z)
	var signal_limit := -57.0 if night_road == null else -33.0 - road_extension
	if not network_lost and z < signal_limit:
		network_lost = true
		signal_status.text = "Phone: No network"
	if road_item == RoadItem.PENDING:
		if night_road == null:
			_update_road_item(z)
		else:
			_advance_mandatory_crush(_delta)
	var mirror_limit := -65.0 if night_road == null else -41.0 - road_extension
	if not production_jungle_exit and not mirror_seen and z < mirror_limit and _riding() and (night_road == null or not night_road.started):
		mirror_seen = true
		_mirror.get_node("Silhouette").show()
		$MirrorTimer.start(mirror_seconds)
	if seller_menu and not _within_reach(seller):
		_close_seller()
	if z < -76.0 - road_extension:
		opening.objective.text = "Chai tapri  •  Stop on the right or continue down the road"
	if z < -103.0 - road_extension:
		if production_jungle_exit or mirror_seen:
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
	if night_road != null and night_road.started:
		var blackout: bool = night_road.broken_count > 0
		world.environment.ambient_light_energy = 0.11 if blackout else 0.30
		directional.light_energy = 0.065 if blackout else 0.19
	if night_road != null:
		var forest_weight := smoothstep(8.0, 16.0, absf(z - seller.global_position.z))
		world.environment.ambient_light_energy *= lerpf(1.0, 0.75, forest_weight)
	for index in _streetlight_profiles.size():
		var lamp: OmniLight3D = $Lights.get_child(index)
		var profile := _streetlight_profiles[index]
		lamp.light_energy = profile.x * fade
		lamp.omni_range = lerpf(3.0, profile.y, fade)
		lamp.visible = night_road == null and fade > 0.005
		var bulb: MeshInstance3D = lamp.get_node("Bulb")
		var material: StandardMaterial3D = bulb.material_override
		material.emission_energy_multiplier = 2.5 * fade
	headlight.light_energy = lerpf(3.2, 0.8, fade) if night_road == null else (6.4 if production_jungle_exit else 3.2)


func _update_road_item(z: float) -> void:
	if _riding():
		var wheel := opening.bike.to_global(FRONT_WHEEL)
		var offset := wheel - marker.global_position
		var contact := Vector2(offset.x, offset.z)
		var closest := contact
		if _previous_wheel_offset.is_finite() and not _previous_wheel_offset.is_equal_approx(contact):
			closest = Geometry2D.get_closest_point_to_segment(Vector2.ZERO, _previous_wheel_offset, contact)
		_previous_wheel_offset = contact
		if closest.length_squared() <= CONTACT_RADIUS * CONTACT_RADIUS:
			_crush_charm()
			return
	else:
		_previous_wheel_offset = Vector2.INF
	if z < marker.global_position.z - 1.6:
		road_item = RoadItem.AVOIDED


func _advance_mandatory_crush(delta: float) -> void:
	var bike := opening.bike
	var contact_pose := marker.global_position - FRONT_WHEEL
	var seated := _riding()
	if not _charm_approach_active:
		var approach_z := bike.to_global(FRONT_WHEEL).z if seated else opening.player.global_position.z
		if approach_z > marker.global_position.z + CHARM_APPROACH:
			return
		_charm_approach_active = true
		_charm_approach_speed = clampf(bike._speed, minf(2.6, bike.max_speed), bike.max_speed)
		if not seated:
			var interaction := opening.interaction
			interaction.clear_carried_prop()
			interaction.detach_for_checkpoint()
			var saved := bike.capture_checkpoint()
			var arrival := Vector3(contact_pose.x, 0.05, contact_pose.z + CHARM_APPROACH)
			saved.pose = Transform3D(Basis.IDENTITY, arrival)
			saved.mode = Motorcycle.Mode.RIDING
			saved.fallen = false
			saved.visual_tilt = 0.0
			bike.restore_checkpoint(saved, interaction)
		bike.set_physics_process(false)
		opening.player.set_physics_process(false)
		opening.player.set_process_unhandled_input(false)
		opening.interaction.set_physics_process(false)
		opening.interaction._pending_actions.clear()

	var remaining := bike.global_position.z - contact_pose.z
	var step := minf(maxf(remaining, 0.0), _charm_approach_speed * delta)
	var alignment := clampf(step / maxf(remaining, 0.001), 0.0, 1.0)
	if remaining <= 0.001:
		alignment = 1.0
	bike.rotation.y = lerp_angle(bike.rotation.y, 0.0, alignment)
	var lateral := (contact_pose.x - bike.global_position.x) * alignment
	bike.velocity = Vector3(lateral / delta, -0.8, -step / delta)
	bike.move_and_slide()
	bike._sync_player()
	var offset := bike.to_global(FRONT_WHEEL) - marker.global_position
	if Vector2(offset.x, offset.z).length_squared() <= 0.001 * 0.001:
		bike._speed = _charm_approach_speed
		_crush_charm()


func _crush_charm() -> void:
	road_item = RoadItem.CRUSHED
	(road_decal.material_override as StandardMaterial3D).albedo_texture = CRUSHED_TEXTURE
	crush_sound.play()
	opening.run_state.change_meter(&"fear", crush_fear)
	if night_road != null:
		mirror_seen = true
		night_road.start(opening.bike, opening.player, opening.interaction)
	else:
		_show_cue("Temporary cue: an eerie whisper.")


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
			opening.interaction.punch_blocked = true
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
	if (not active or finished or (night_road != null and night_road.sequence_active)
			or not event is InputEventKey or not event.pressed or event.echo):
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
	if not active or finished or seller_menu or opening.interaction != interactor or punch_recorded:
		return
	punch_recorded = true
	shop_closed = true
	seller_interacted = true
	_close_seller()
	$TapriLamp.hide()
	$WaterSign.hide()
	$TapriSign.text = "CHAI TAPRI · CLOSED"
	$TapriSign.show()
	var model_sign := find_child("Tapri_Signboard", true, false) as Node3D
	if model_sign != null:
		model_sign.hide()
	# Close interactions now, but leave the visible seller in place for the flinch.
	var feedback = opening.interaction.get_node("PunchFeedback")
	var retreat := create_tween()
	retreat.tween_interval(opening.player.camera.get_node("Hands").hitstop_duration + feedback.stagger_duration)
	retreat.tween_callback(func():
		seller.hide()
		if not shutter_collision.disabled: shutter.show())
	$Water.hide()
	seller.get_node("Collision").set_deferred("disabled", true)
	for child in $Water.get_children():
		if child is CollisionShape3D:
			child.set_deferred("disabled", true)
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
	if not seller.visible: shutter.show()


func _close_seller() -> void:
	if seller_menu: opening.interaction.punch_blocked = false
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
