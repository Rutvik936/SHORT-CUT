extends RefCounted

const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const Opening := preload("res://scripts/chapters/office_traffic.gd")
const TapriChapter := preload("res://scripts/chapters/shortcut_tapri.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const RunState := preload("res://scripts/state/run_state.gd")
const PROP := preload("res://scenes/props/carryable_prop.tscn")
const HIDING_SPOT := preload("res://scenes/props/hiding_spot.tscn")

var fixture: Fixture
var opening: Opening
var chapter: TapriChapter
var state: RunState
var check: Callable


func run(scene_fixture: Fixture, assertion: Callable) -> bool:
	fixture = scene_fixture
	check = assertion
	await _enter_from_opening()
	await _check_lighting_and_hud()
	await _check_road(true)
	await _check_tapri()
	await _check_handoff(false)
	await fixture.cleanup()
	fixture.setup()
	await _enter_from_opening()
	await _check_road(false)
	await _check_handoff(true)
	await fixture.cleanup()
	fixture.setup()
	await _enter_from_opening()
	await _check_punch()
	await _check_reward_paths()
	await _check_shutter_clearance()
	return true


func _enter_from_opening() -> void:
	opening = fixture.room
	opening.conversation_seconds = 0.05
	chapter = opening.get_node("ShortcutTapri")
	state = opening.run_state
	fixture.place_player(Vector3(0, 0.05, -3.55))
	await fixture.advance(18)
	opening.choose(0)
	await fixture.advance(50)
	_bike_key(KEY_E)
	await fixture.advance(5)
	await _ride_to(Vector3(0, 0.05, -11.7))
	await _ride_to(Vector3(0, 0.05, -20.1))
	opening.choose(0)
	state.grant_item(RunState.WATER, 1, &"test_before_shortcut")
	state.change_meter(&"health", -40.0)
	state.change_meter(&"fear", 25.0)
	state.change_meter(&"bladder", 35.0)
	state.change_meter(&"stamina", -13.0)
	opening.bike.drain_fuel(4.0)
	state.request_dialogue_once(&"test_prior_dialogue", "Prior event")
	var transferred: Array[Dictionary] = []
	opening.shortcut_reached.connect(func(payload): transferred.append(payload))
	await _ride_to(Vector3(0, 0.05, -36.5))
	check.call(chapter.active and opening.stage == Opening.Stage.HANDOFF and transferred.size() == 1
		and opening.interaction.vehicle == opening.bike and opening.bike.fuel == 16.0,
		"B06 handoff activates B07 with the same rider, motorcycle and remaining fuel")
	check.call(state.quantity(RunState.WATER) == 1 and state.snapshot().karma == 1
		and state.meter_value(&"health") == 60 and state.meter_value(&"fear") == 25
		and state.meter_value(&"bladder") == 35 and state.meter_value(&"stamina") < 100
		and state.snapshot().played_dialogue.has(&"test_prior_dialogue")
		and chapter.handoff_payload().flags.emergency_known and chapter.handoff_payload().flags.encounter_triggered,
		"Player meters, inventory, karma, one-shot history, and B06 flags carry into B07")
	check.call(opening.get_node("HandoffEnd/Collision").disabled and opening.bike.fuel_consumption_enabled,
		"Physical exit opens and normal burn is enabled")
	var fuel := opening.bike.fuel
	_bike_key(KEY_F)
	Input.action_press("move_forward")
	await fixture.advance(75)
	Input.action_release("move_forward")
	check.call(opening.bike.fuel < fuel and opening.bike.position.z < -38.5, "Riding crosses the road seam and consumes fuel")
	_bike_key(KEY_F)
	await fixture.advance(180)


func _check_lighting_and_hud() -> void:
	await _ride_to(Vector3(0, 0.05, -45))
	var lamp: OmniLight3D = chapter.get_node("Lights/Street0")
	var bulb: MeshInstance3D = lamp.get_node("Bulb")
	var material: StandardMaterial3D = bulb.material_override
	check.call(lamp.visible and lamp.light_energy >= 2.8 and lamp.omni_range >= 11.0
		and not lamp.shadow_enabled, "Entrance has configured local streetlight coverage")
	check.call(material.emission_enabled and material.emission_energy_multiplier > 1.0 and bulb.is_visible_in_tree(),
		"Entrance bulb has visible emissive geometry")
	for meter: StringName in RunState.METERS:
		var previous := state.meter_value(meter)
		var change := -3.0 if previous > 90.0 else 3.0
		state.change_meter(meter, change)
		var current := state.meter_value(meter)
		check.call(is_equal_approx(chapter.gameplay_hud.meter_bars[meter].value, current)
			and chapter.gameplay_hud.meter_labels[meter].text.contains("%.0f / 100" % current),
			"HUD immediately updates " + String(meter))
		state.change_meter(meter, -change)
	check.call(chapter.gameplay_hud.inventory.text.contains("Water  1 / 4")
		and chapter.gameplay_hud.inventory.text.contains("Taaviz  0 / 2")
		and chapter.gameplay_hud.inventory.text.contains("Vibhuti  0 / 3")
		and chapter.gameplay_hud.inventory.text.contains("Sticker  None"), "HUD displays quantities, capacities and sticker state")
	check.call(chapter.gameplay_hud.bike_status.text.contains("Fuel")
		and chapter.gameplay_hud.bike_status.text.contains("Speed")
		and not chapter.gameplay_hud.inventory.text.contains("Karma"), "HUD displays bike data without numerical karma")


func _check_road(crush: bool) -> void:
	var initial_karma: int = state.snapshot().karma
	if crush:
		await _ride_to(Vector3(0, 0.05, -53.36))
		var decal := chapter.road_decal
		var material := decal.material_override as StandardMaterial3D
		check.call(chapter.road_item == TapriChapter.RoadItem.CRUSHED and state.meter_value(&"fear") == 35
			and chapter.cue.text.contains("whisper") and decal.is_visible_in_tree()
			and material.albedo_texture == TapriChapter.CRUSHED_TEXTURE,
			"Wheel contact leaves the crushed charm on the road and applies fear and whisper")
		await fixture.advance(185)
		await _ride_to(Vector3(0, 0.05, -53.36))
		await _ride_to(Vector3(0, 0.05, -53.36))
		check.call(state.meter_value(&"fear") == 35 and not chapter.cue.text.contains("whisper"),
			"Revisiting the crushed charm cannot reapply fear or replay the whisper")
	else:
		await _ride_to(Vector3(2.3, 0.05, -56))
		check.call(chapter.road_item == TapriChapter.RoadItem.AVOIDED and state.meter_value(&"fear") == 25
			and not chapter.cue.text.contains("whisper"), "Avoiding the charm carries no penalty")
		await _ride_to(Vector3(0, 0.05, -53.36))
		check.call(chapter.road_item == TapriChapter.RoadItem.AVOIDED, "Avoid outcome remains latched on return")
	await _ride_to(Vector3(0, 0.05, -61))
	var lamp: OmniLight3D = chapter.get_node("Lights/Street0")
	check.call(lamp.visible and lamp.light_energy > 0.0 and lamp.light_energy < 2.0
		and lamp.omni_range < 12.0, "Isolation progressively reduces lamp intensity and range")
	var camera: Camera3D = opening.player.get_node("Camera3D")
	var look := camera.rotation
	await _ride_to(Vector3(0, 0.05, -67))
	check.call(chapter.network_lost and chapter.signal_status.text == "Phone: No network"
		and opening.bike.get_node("Mirror/Silhouette").visible and chapter.mirror_seen,
		"Network drops and both routes trigger the brief mirror silhouette")
	check.call(state.snapshot().karma == initial_karma and state.meter_value(&"health") == 60
		and camera.rotation.is_equal_approx(look), "Road encounters leave health, karma and camera untouched")
	await fixture.advance(96)
	await _ride_to(Vector3(0, 0.05, -65))
	await _ride_to(Vector3(0, 0.05, -67))
	check.call(not opening.bike.get_node("Mirror/Silhouette").visible, "Mirror expires and cannot replay")
	await _ride_to(Vector3(0, 0.05, -73))
	check.call(not lamp.visible and lamp.light_energy == 0.0, "Streetlight coverage ends before tapri")
	check.call(chapter.headlight.get_parent() == opening.bike and chapter.headlight.visible
		and chapter.headlight.spot_range >= 15.0 and chapter.headlight.light_energy > 2.0
		and not chapter.headlight.shadow_enabled, "Dark approach uses a bike-mounted headlight")
	var tapri_lamp: OmniLight3D = chapter.get_node("TapriLamp")
	var restroom_lamp: OmniLight3D = chapter.get_node("RestroomLamp")
	check.call(tapri_lamp.light_color.b < tapri_lamp.light_color.g and tapri_lamp.light_energy > 1.0
		and restroom_lamp.light_color.b < restroom_lamp.light_color.g,
		"Tapri and restroom retain warm local illumination")


func _check_tapri() -> void:
	await _ride_to(Vector3(0, 0.05, -82))
	_bike_key(KEY_E)
	await fixture.advance()
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	check.call(chapter.seller_menu and opening.choices.text.contains("Talk")
		and opening.choices.text.contains("Abuse") and not opening.choices.text.contains("Punch"),
		"Existing E interaction opens seller choices without a punch option")
	_choice(KEY_2)
	_choice(KEY_3)
	check.call(not opening.choices.text.contains("Comfort") and not opening.choices.text.contains("Hug")
		and not chapter.positive_claimed and not chapter.seller_hugged, "Comfort and hug are unavailable before talk")
	_choice(KEY_1)
	check.call(state.snapshot().karma == 1 and chapter.seller_interacted and opening.subtitle.text.contains("papa ka"),
		"Conversation reveals the missing father and is neutral")
	_choice(KEY_3)
	check.call(opening.choices.text.contains("Comfort") and not opening.choices.text.contains("Hug")
		and not chapter.seller_hugged, "Hug remains unavailable after talk alone")
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	_choice(KEY_4)
	check.call(chapter.seller_menu and not opening.choices.text.contains("Ignore") and state.snapshot().karma == 1,
		"Ignore option is absent and key 4 has no effect")
	_choice(KEY_6)
	check.call(not chapter.seller_menu and state.snapshot().karma == 1 and not chapter.positive_claimed,
		"Leave is neutral and permits a return")
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	fixture.place_player(Vector3(0, 0.05, -81))
	await fixture.advance()
	check.call(not chapter.seller_menu and state.snapshot().karma == 1, "Walking away closes interaction without penalty")
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	_choice(KEY_2)
	check.call(state.snapshot().karma == 2 and state.quantity(RunState.TAAVIZ) == 1
		and state.quantity(RunState.STICKER) == 1 and state.quantity(RunState.VIBHUTI) == 2,
		"Comfort after leaving grants karma and all three rewards without a hug")
	check.call(chapter.gameplay_hud.inventory.text.contains("Taaviz  1 / 2")
		and chapter.gameplay_hud.inventory.text.contains("Vibhuti  2 / 3")
		and chapter.gameplay_hud.inventory.text.contains("Sticker  Fitted")
		and opening.karma.text == "Karma improved", "Rewards and qualitative karma update without exposing a score")
	check.call(opening.subtitle.text.contains("himmat") and opening.choices.text.contains("Hug")
		and not opening.choices.text.contains("Comfort"), "Comfort displays the temporary line and unlocks optional hug")
	_choice(KEY_6)
	check.call(not chapter.seller_menu and not chapter.seller_hugged and chapter.positive_claimed
		and state.quantity(RunState.TAAVIZ) == 1, "Player can end the conversation and keep rewards without hugging")
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	_choice(KEY_2)
	_choice(KEY_3)
	check.call(state.snapshot().karma == 2 and state.quantity(RunState.TAAVIZ) == 1
		and state.quantity(RunState.VIBHUTI) == 2 and chapter.seller_hugged
		and chapter.cue.text.contains("returns the hug"), "Optional hug produces a reaction without another reward")
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	_choice(KEY_3)
	check.call(not opening.choices.text.contains("Hug") and state.snapshot().karma == 2
		and state.quantity(RunState.STICKER) == 1, "Repeat inputs cannot farm comfort or hug")
	for attempt in range(2):
		await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
		_choice(KEY_5)
	check.call(state.snapshot().karma == 1 and state.quantity(RunState.TAAVIZ) == 1,
		"Abuse applies one provisional negative change without duplicating or removing rewards")

	await _aim_and_interact(chapter.get_node("Water"), Vector3(4.95, 0.05, -82.4))
	check.call(chapter.get_node("WaterSign").text.contains("INR 20")
		and chapter.cue.text.contains("INR 20 paid") and chapter.gameplay_hud.inventory.text.contains("Water  2 / 4"),
		"Water marker, paid feedback and immediate purchase HUD")
	for attempt in range(3):
		await _aim_and_interact(chapter.get_node("Water"), Vector3(4.95, 0.05, -82.4))
	check.call(state.quantity(RunState.WATER) == 4 and state.meter_value(&"health") == 60
		and state.meter_value(&"fear") == 35 and state.meter_value(&"bladder") == 35,
		"Water purchase adds inventory up to capacity without drinking")
	check.call(chapter.cue.text.contains("inventory is full") and chapter.gameplay_hud.inventory.text.contains("Water  4 / 4"),
		"Full inventory rejects purchase and reports the limit")
	_choice(KEY_U)
	check.call(state.quantity(RunState.WATER) == 3 and state.meter_value(&"health") == 80
		and state.meter_value(&"fear") == 20 and state.meter_value(&"bladder") == 60,
		"Separate drink applies the existing configured effects")
	check.call(chapter.gameplay_hud.inventory.text.contains("Water  3 / 4")
		and chapter.gameplay_hud.meter_bars[&"health"].value == 80
		and chapter.gameplay_hud.meter_bars[&"fear"].value == 20
		and chapter.gameplay_hud.meter_bars[&"bladder"].value == 60, "Drinking updates all affected HUD values")
	await _aim_and_interact(chapter.get_node("RestroomMarker"), Vector3(4.75, 0.05, -89.2))
	check.call(chapter.restroom_used and state.meter_value(&"bladder") == 0 and state.quantity(RunState.WATER) == 3
		and state.meter_value(&"health") == 80 and not chapter.finished, "Restroom resets bladder and retains inventory and health")
	check.call(chapter.cue.text.contains("Used the tapri restroom")
		and chapter.gameplay_hud.meter_bars[&"bladder"].value == 0
		and chapter.gameplay_hud.inventory.text.contains("Water  3 / 4"), "Restroom feedback and HUD reflect bladder reset")
	await _aim_player(chapter.seller.global_position + Vector3.UP * 0.45, Vector3(3.65, 0.05, -83.55))
	# Finish the water hand animation before making an empty-hand attack.
	await fixture.advance(60)
	await _primary()
	check.call(chapter.punch_recorded and state.quantity(RunState.TAAVIZ) == 1
		and state.quantity(RunState.STICKER) == 1 and state.quantity(RunState.VIBHUTI) == 2,
		"Punching after comfort preserves already earned rewards")
	await _check_closed_shop()


func _check_punch() -> void:
	await _ride_to(Vector3(0, 0.05, -67))
	await _ride_to(Vector3(0, 0.05, -82))
	await _primary()
	check.call(not chapter.punch_recorded and opening.bike.mode == Motorcycle.Mode.RIDING,
		"Mounted left-click does not punch")
	_bike_key(KEY_E)
	await fixture.advance()
	check.call(opening.bike.begin_use(opening.interaction, true), "Fixture attaches to push or pull")
	await _primary()
	check.call(not chapter.punch_recorded and opening.bike.mode == Motorcycle.Mode.PUSHING,
		"Attached push or pull left-click does not punch")
	_bike_key(KEY_G)
	await fixture.advance()

	var chest := chapter.seller.global_position + Vector3.UP * 0.45
	await _aim_player(chest, Vector3(3.65, 0.05, -82.6))
	await _primary()
	check.call(not chapter.punch_recorded and not chapter.cue.text.contains("Punch landed"),
		"A punch miss respects range and gives no landed feedback")
	var close_position := Vector3(3.65, 0.05, -83.48)
	await _aim_player(chest, close_position)
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.65, 2.0, 0.15)
	collider.shape = box
	wall.add_child(collider)
	wall.position = Vector3(3.65, 1.0, -84.12)
	fixture.room.add_child(wall)
	await fixture.advance()
	await _primary()
	check.call(not chapter.punch_recorded and not chapter.cue.text.contains("Punch landed"),
		"An occluder blocks the seller and landed feedback")
	wall.queue_free()
	await fixture.advance()

	var spot := HIDING_SPOT.instantiate()
	spot.position = Vector3(-3.0, 0.0, -90.0)
	fixture.room.add_child(spot)
	opening.interaction.hiding_spot = spot
	await _primary()
	check.call(not chapter.punch_recorded, "Left-click cannot punch from hiding")
	opening.interaction.hiding_spot = null
	spot.queue_free()

	var prop := PROP.instantiate()
	prop.position = Vector3(0.0, 0.4, -82.0)
	fixture.room.add_child(prop)
	opening.interaction.pick_up(prop)
	await fixture.advance()
	await _primary()
	check.call(not chapter.punch_recorded and not prop.is_carried and not prop.freeze,
		"Held-object left-click throws and cannot punch")
	prop.queue_free()
	await fixture.advance()

	# The headless display cannot hold a physical capture state. Exercise the same
	# routing with the observed mode supplied explicitly.
	var recapture_handled: bool = opening.player._handle_gameplay_input(_click(), false)
	await fixture.advance()
	check.call(recapture_handled and not chapter.punch_recorded,
		"First click recaptures the mouse without punching")
	opening.player._handle_gameplay_input(_click(), true)
	await fixture.advance(5)
	check.call(not chapter.punch_recorded, "Windup cannot apply early karma")
	await fixture.advance(7)
	check.call(chapter.punch_recorded and state.snapshot().karma == -1
		and chapter.cue.text.contains("frightened") and chapter.cue.text.contains("Punch landed"),
		"Captured left-click punches once and displays landed feedback and frightened reaction")
	await _primary()
	check.call(chapter.punch_recorded and state.snapshot().karma == -1 and not chapter.positive_claimed
		and state.quantity(RunState.TAAVIZ) == 0 and state.quantity(RunState.STICKER) == 0
		and state.quantity(RunState.VIBHUTI) == 0, "Repeat punches give no additional karma or protective rewards")
	await _check_closed_shop()
	await _check_shop_collision()
	await _check_handoff(false, true)
	check.call(chapter.finished and chapter.handoff_payload().flags.shortcut.punch_recorded,
		"Punch-only route can still progress and carries its story flag")


func _check_closed_shop() -> void:
	var inventory: Dictionary = state.snapshot().inventory
	var water: Node3D = chapter.get_node("Water")
	check.call(chapter.shop_closed and chapter.get_node("ClosedShutter").visible
		and not chapter.get_node("TapriLamp").visible and chapter.get_node("RestroomLamp").visible
		and chapter.cue.text.contains("Bhaiya, please chale jao... maine aapka kya bigada hai?"),
		"Punch closes the stall, turns off the shop light and shows the approved line")
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	await _aim_and_interact(water, Vector3(4.95, 0.05, -82.4))
	check.call(not chapter.seller_menu and chapter.seller.interaction_prompt() == ""
		and water.interaction_prompt() == "" and state.snapshot().inventory == inventory
		and chapter.handoff_payload().flags.shortcut.shop_closed,
		"Closed stall blocks seller choices and purchases and retains closure in the handoff")
	state.change_meter(&"bladder", 40.0)
	await _aim_and_interact(chapter.get_node("RestroomMarker"), Vector3(4.75, 0.05, -89.2))
	check.call(chapter.restroom_used and state.meter_value(&"bladder") == 0.0,
		"External restroom still works after the stall closes")


func _check_shop_collision() -> void:
	var front := Vector3(3.65, 0.05, -82.7)
	await _move_at_shop(front, Vector3.FORWARD)
	check.call(opening.player.position.z > -83.8, "Closed shop front blocks walking", opening.player.position)
	await _move_at_shop(front, Vector3.FORWARD, true)
	check.call(opening.player.position.z > -83.8, "Closed shop front blocks sprinting", opening.player.position)
	var lifted := await _move_at_shop(front, Vector3.FORWARD, true, true)
	check.call(lifted and opening.player.position.z > -83.8, "Closed shop front blocks a running jump",
		opening.player.position)
	await _move_at_shop(Vector3(1.7, 0.05, -85.45), Vector3.RIGHT)
	check.call(opening.player.position.x < 2.8, "Closed shop road-side wall blocks entry", opening.player.position)
	await _move_at_shop(Vector3(3.65, 0.05, -87.4), Vector3.BACK)
	check.call(opening.player.position.z < -86.3, "Closed shop rear wall blocks entry", opening.player.position)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(4.5, 1.4, -85.55), Vector3(6.13, 1.4, -85.55))
	var hit := opening.get_world_3d().direct_space_state.intersect_ray(ray)
	check.call(hit.get("collider") == chapter.get_node("StallFarSide"),
		"Closed shop far wall has a solid face before the road boundary")
	await _move_at_shop(Vector3(2.0, 0.05, -82.4), Vector3.FORWARD, true, false, 69)
	check.call(opening.player.position.z < -89.0, "Road shoulder remains clear past the closed stall",
		opening.player.position)


func _move_at_shop(start: Vector3, direction: Vector3, sprint := false, jump := false, ticks := 36) -> bool:
	await _aim_player(start + direction * 3.0, start)
	await fixture.advance(5)
	Input.action_press("move_forward")
	if sprint:
		Input.action_press("sprint")
	if jump:
		Input.action_press("jump")
	await fixture.advance(8)
	var lifted := opening.player.position.y > 0.15
	Input.action_release("jump")
	await fixture.advance(ticks - 8)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	return lifted


func _check_shutter_clearance() -> void:
	await _fresh_tapri()
	var doorway := Vector3(3.65, 0.05, -83.93)
	await _aim_player(chapter.seller.global_position + Vector3.UP * 0.45, doorway)
	await fixture.advance(12)
	var before := opening.player.position
	await _primary()
	await fixture.advance(2)
	check.call(chapter.shop_closed and chapter.shutter_collision.disabled and not chapter.shutter.visible
		and opening.player.position.is_equal_approx(before),
		"Punch from the threshold closes interactions without inserting collision into the player",
		{"closed": chapter.shop_closed, "shutter_disabled": chapter.shutter_collision.disabled,
			"before": before, "after": opening.player.position})
	Input.action_press("move_back")
	await fixture.advance(20)
	Input.action_release("move_back")
	check.call(opening.player.position.z > -83.4 and not chapter.shutter_collision.disabled and chapter.shutter.visible,
		"Player can back out through the doorway before the shutter seals", opening.player.position)
	await _move_at_shop(Vector3(3.65, 0.05, -82.7), Vector3.FORWARD)
	check.call(opening.player.position.z > -83.8, "Shutter blocks re-entry after the player clears the doorway",
		opening.player.position)


func _check_reward_paths() -> void:
	for choice in [KEY_1, KEY_5, KEY_6]:
		await _fresh_tapri()
		await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
		_choice(choice)
		var polite: bool = choice == KEY_1
		var expected_karma := -1 if choice == KEY_5 else 0
		check.call(state.quantity(RunState.VIBHUTI) == 1 and state.quantity(RunState.TAAVIZ) == 0
			and state.quantity(RunState.STICKER) == int(polite) and state.snapshot().karma == expected_karma,
			"Standalone reward and karma for tapri option " + OS.get_keycode_string(choice))
		state.consume_item(RunState.VIBHUTI)
		await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
		_choice(choice)
		check.call(state.quantity(RunState.VIBHUTI) == 0 and state.snapshot().karma == expected_karma,
			"Repeating the option after spending its vibhuti cannot farm it")
		if not polite:
			await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
			_choice(KEY_1)
		_choice(KEY_2)
		check.call(state.quantity(RunState.VIBHUTI) == 1 and state.quantity(RunState.TAAVIZ) == 1
			and state.quantity(RunState.STICKER) == 1 and state.snapshot().karma == expected_karma + 1,
			"Comfort adds only the remaining cumulative entitlement after the first unit was spent")

	await _fresh_tapri()
	state.grant_item(RunState.VIBHUTI, 3, &"other_vibhuti")
	state.grant_item(RunState.TAAVIZ, 2, &"other_taaviz")
	state.grant_item(RunState.STICKER, 1, &"other_sticker")
	await _aim_and_interact(chapter.seller, Vector3(3.65, 0.05, -82.9))
	_choice(KEY_1)
	_choice(KEY_2)
	check.call(state.quantity(RunState.VIBHUTI) == 3 and state.quantity(RunState.TAAVIZ) == 2
		and state.quantity(RunState.STICKER) == 1 and state.snapshot().karma == 1,
		"Talk and comfort respect full inventory without blocking or repeating comfort karma")
	state.consume_item(RunState.VIBHUTI, 2)
	state.consume_item(RunState.TAAVIZ)
	_choice(KEY_1)
	check.call(state.quantity(RunState.VIBHUTI) == 3 and state.quantity(RunState.TAAVIZ) == 2
		and state.snapshot().karma == 1, "Revisiting Talk can grant previously capacity-blocked rewards")


func _fresh_tapri() -> void:
	await fixture.cleanup()
	fixture.setup()
	opening = fixture.room
	chapter = opening.get_node("ShortcutTapri")
	state = opening.run_state
	chapter._begin(opening.handoff_payload())


func _check_handoff(skipped: bool, walk_to_boundary := false) -> void:
	var received: Array[Dictionary] = []
	chapter.chase_reached.connect(func(payload): received.append(payload))
	var before := state.snapshot()
	var fuel := opening.bike.fuel
	if skipped:
		await _ride_to(Vector3(2, 0.05, -104))
		check.call(state.quantity(RunState.TAAVIZ) == 0 and state.quantity(RunState.STICKER) == 0
			and state.quantity(RunState.VIBHUTI) == 0, "Skipping the tapri grants no protective rewards")
	elif walk_to_boundary:
		await _move_at_shop(Vector3(0, 0.05, -89.0), Vector3.FORWARD, false, false, 262)
	else:
		fixture.place_player(Vector3(0, 0.05, -104))
		await fixture.advance(6)
	check.call(chapter.finished and received.size() == 1 and chapter.seller_interacted != skipped,
		"Tapri can be skipped or visited before B08 handoff")
	if received.size() != 1:
		return
	var result := received[0]
	check.call(result.run.inventory == before.inventory and result.run.karma == before.karma
		and result.bike_fuel == fuel and result.flags.shortcut_accepted
		and result.flags.shortcut.mirror_seen and result.flags.shortcut.completed
		and result.flags.shortcut.seller_interacted != skipped, "B08 payload retains run, bike fuel and story flags")
	await fixture.advance(8)
	check.call(received.size() == 1, "B08 handoff emits once")


func _ride_to(position: Vector3) -> void:
	opening.bike.global_position = position
	await fixture.advance(6)


func _aim_and_interact(target: Node3D, at: Vector3) -> void:
	await _aim_player(target.global_position, at)
	_bike_key(KEY_E)
	await fixture.advance()


func _aim_player(target: Vector3, at: Vector3) -> void:
	fixture.place_player(at)
	await fixture.advance()
	var camera: Camera3D = opening.player.get_node("Camera3D")
	var aim := camera.global_position.direction_to(target)
	opening.player.rotation.y = atan2(-aim.x, -aim.z)
	camera.rotation.x = asin(aim.y)


func _primary() -> void:
	opening.interaction.queue_input(_click())
	# Let the real two-hand swing and cooldown finish before repositioning the fixture.
	await fixture.advance(48)


func _click() -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	return click


func _choice(code: Key) -> void:
	chapter._unhandled_key_input(_key(code))


func _bike_key(code: Key) -> void:
	opening.interaction.queue_input(_key(code))


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event
