extends RefCounted

const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const Temple := preload("res://scripts/chapters/temple_approach.gd")
const CP := Temple.Loop.Checkpoints
const RunState := preload("res://scripts/state/run_state.gd")
const Prop := preload("res://scenes/props/carryable_prop.tscn")

var fixture: Fixture
var temple: Temple
var player
var safe
var check: Callable


func run(room: Fixture, report: Callable) -> bool:
	fixture = room
	check = report
	temple = fixture.room.get_node("TempleApproach")
	player = fixture.player
	safe = temple.safe
	safe.jungle._begin({"flags": {}})
	safe.active = true
	safe.bike.fuel = 0.0
	var store: CP = safe.jungle.checkpoint
	await _place(Vector2(-9, -1576.0))
	check.call(store.activate(CP.CP5), "CP5 fixture captured with real chapter participants")
	await _bell()
	await _bush()
	await _crouch()
	store.retry(CP.CP5)
	await fixture.advance(3)
	player.rotation.y = 0.0
	player.camera.rotation = Vector3.ZERO
	Input.action_press("move_forward")
	await fixture.advance(155)
	Input.action_release("move_forward")
	await fixture.advance(4)
	check.call(temple.loop.onward_seen and temple.loop.completed_loops == 0 and store.has_checkpoint(CP.CP6),
		"Continuous zero-loop walk extends the old footpath and reaches CP6",
		str([temple.to_local(player.global_position), player.is_on_floor(), temple.loop.onward_seen]))
	await _checkpoint(store)
	return true


func _bell() -> void:
	check.call(temple.bell is AudioStreamPlayer3D and Vector2(temple.bell.position.x, temple.bell.position.z) == Temple.TEMPLE,
		"Bell emits from the temple")
	await _place(Vector2(24, -1542))
	for loops in range(5):
		temple.loop.completed_loops = loops
		temple._ring()
		check.call(temple.bell.max_distance == Temple.RANGES[loops] and temple.bell.volume_db == Temple.LEVELS[loops]
			and temple.bell_in >= 8.0 and temple.bell_in <= 12.0, "Bell interval and progression tier %d" % loops)
		if loops == 2:
			check.call(not temple.bell_discovered, "Early rings cannot announce discovery at the junction")
	check.call(temple.bell_discovered and safe.pending_lines.count(Temple.DISCOVERY) == 1,
		"Drawable junction guidance queues the approved dialogue once")
	temple.loop.completed_loops = 0
	await _place(Vector2(-9, -1577.0))
	temple.announced = false
	safe.pending_lines.clear()
	temple._ring()
	check.call(safe.pending_lines == [Temple.DISCOVERY], "Zero-loop bell is audible on the local trail")


func _bush() -> void:
	check.call(temple.bushes.size() == 4, "Exactly four usable bushes")
	var prop = Prop.instantiate()
	fixture.room.add_child(prop)
	player.interaction.pick_up(prop)
	for bush in temple.bushes:
		player.rotation.y = 0.0
		player.camera.rotation = Vector3(-0.45, 0.0, 0.0)
		fixture.place_player(bush.exit_position + Vector3(0, 0.065, 0.35))
		await fixture.advance(24)
		Input.action_press("move_forward")
		bush.interact(player.interaction)
		Input.action_release("move_forward")
		check.call(not player.is_hiding(), "Bush rejects movement input")
		player.interaction._interact()
		var hidden_at: Vector3 = player.global_position
		check.call(player.is_hiding() and player.interaction.carried_prop == prop, "E enters bush holding the original prop",
			str([player.interaction._target(), player.is_on_floor(), player.interaction._can_stand_at(bush.hide_position),
				player.interaction._can_stand_at(bush.exit_position), player.global_position, bush.position]))
		Input.action_press("move_forward")
		player.apply_mouse_look(Vector2(75, 30))
		await fixture.advance(8)
		Input.action_release("move_forward")
		check.call(player.global_position.is_equal_approx(hidden_at) and player.camera.rotation.x < -0.45,
			"Bush locks movement and permits mouse look")
		player.interaction._interact()
		check.call(not player.is_hiding() and player.interaction.carried_prop == prop, "E exits with the same held prop")
	player.interaction.clear_carried_prop()
	prop.queue_free()


func _crouch() -> void:
	var center := Vector2(-17.5, -1587.0)
	await _place(center)
	player.rotation.y = 0.0
	var ground: float = temple.ghat.grade(center)
	Input.action_press(player.CROUCH)
	await fixture.advance(4)
	var roof := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.8, 0.3, 2.0)
	collision.shape = shape
	roof.add_child(collision)
	temple.add_child(roof)
	roof.position = Vector3(center.x, ground + 1.53, center.y)
	await fixture.advance(3)
	Input.action_release(player.CROUCH)
	await fixture.advance(4)
	check.call(player.crouched and is_equal_approx(player.camera.position.y, 0.9),
		"Low ceiling blocks standing and keeps crouched eye height")
	var used: float = safe.state.meter_value(&"stamina")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await fixture.advance(6)
	check.call(is_equal_approx(player.velocity.length(), 1.8) and safe.state.meter_value(&"stamina") >= used,
		"Crouched movement is 1.8 m/s with sprint suppressed and no stamina drain")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	roof.queue_free()
	await fixture.advance(5)
	check.call(not player.crouched and player.walk_speed == 3.5 and player.sprint_speed == 6.0,
		"Clearance restores stance and original speed settings")


func _checkpoint(store: CP) -> void:
	# Take a second checkpoint run to verify exact saved values with non-default vitals.
	check.call(store.retry(CP.CP5) and not store.has_checkpoint(CP.CP6), "CP5 Retry invalidates CP6")
	await fixture.advance(3)
	await _place(Vector2(-9, -1578.2))
	check.call(temple.loop.onward_seen, "Genuine route handoff activates again after CP5 Retry")
	safe.state.change_meter(&"health", -23)
	safe.state.change_meter(&"fear", 20)
	safe.state.change_meter(&"stamina", -29)
	safe.state.change_meter(&"bladder", 18)
	safe.state.grant_item(RunState.WATER, 1, &"temple_test")
	safe.state.record_decision(RunState.Decision.GOOD)
	safe.bike.fuel = 0.6
	temple.loop.completed_loops = 3
	temple.bell_discovered = true
	# Put the player into the entry from a stable pose before the physics tick captures CP6.
	var at := Vector2(-10, -1583.3)
	fixture.place_player(temple.to_global(Vector3(at.x, temple.ghat.grade(at) + 0.012, at.y)))
	await fixture.advance(12)
	if not store.has_checkpoint(CP.CP6):
		check.call(false, "Second approach activates CP6")
		return
	var state: Dictionary = store._checkpoints[CP.CP6].run.duplicate(true)
	var player_pose: Transform3D = store._checkpoints[CP.CP6].world.jungle.player
	var bike_pose: Transform3D = store._checkpoints[CP.CP6].world.jungle.bike.pose
	var canister: Dictionary = store._checkpoints[CP.CP6].world.jungle.canister.duplicate(true)
	check.call(state.meters.health == 77 and state.meters.fear == 20 and state.inventory[RunState.WATER] == 1,
		"CP6 saves live vitals and inventory without recovery")
	safe.state.change_meter(&"health", -20)
	safe.state.consume_item(RunState.WATER)
	safe.bike.fuel = 0.0
	safe.bike.global_position += Vector3.RIGHT
	safe.jungle.canister.global_position += Vector3.RIGHT
	temple.loop.completed_loops = 0
	temple.bell_discovered = false
	fixture.place_player(player.global_position + Vector3.RIGHT)
	check.call(safe.jungle.retry_jungle() and safe.state.snapshot() == state
		and player.global_transform.is_equal_approx(player_pose) and safe.bike.global_transform.is_equal_approx(bike_pose)
		and is_equal_approx(safe.bike.fuel, 0.6) and safe.jungle.canister.capture_checkpoint() == canister
		and temple.loop.completed_loops == 3 and temple.bell_discovered and not temple.announced,
		"CP6 Retry exactly restores actors, state, discovery and loop count")
	check.call(store.retry(CP.CP5) and not store.has_checkpoint(CP.CP6) and not store.retry(CP.CP6),
		"CP5 Retry makes the later CP6 snapshot unavailable")


func _place(at: Vector2) -> void:
	fixture.place_player(temple.to_global(Vector3(at.x, temple.ghat.grade(at) + 0.035, at.y)))
	await fixture.advance(8)
