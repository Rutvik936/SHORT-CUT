extends Node3D

const Fixture := preload("res://scripts/chapters/haveli_fixture.gd")
const Events := preload("res://scripts/chapters/haveli_events.gd")
const Investigation := preload("res://scripts/chapters/haveli_investigation.gd")
const Confrontation := preload("res://scripts/chapters/haveli_confrontation.gd")
const Boss := preload("res://scripts/chapters/haveli_boss.gd")
const Final := preload("res://scripts/chapters/haveli_final_confrontation.gd")
const Interaction := preload("res://scripts/player/player_interaction.gd")
const LIGHTER_LINE := "Rutvik: Aag se khelne ka shauk tha mujhe... ab lagta hai koi mere saath khel raha hai."
const DARK_GRACE := 5.0
const DARK_RATE := 0.5
const LIGHT_SAMPLE_INTERVAL := 0.15
const LIGHT_THRESHOLD := 0.075
const WOOD := Color(0.28, 0.17, 0.10)
const DARK_WOOD := Color(0.19, 0.105, 0.065)
const METAL := Color(0.26, 0.27, 0.25)

var safe
var wada: Node3D
var player: CharacterBody3D
var camera: Camera3D
var events: Events
var investigation: Investigation
var confrontation: Confrontation
var boss: Boss
var final_confrontation: Final
var targets: Array[Fixture] = []
var environmental_lamps: Array[OmniLight3D] = []
var bedroom_door: Fixture
var storage_door: Fixture
var drawer: Fixture
var cupboard: Fixture
var inspectable: Fixture
var flashlight_pickup: Fixture
var sliding_object: Node3D
var rig: Node3D
var lighter: OmniLight3D
var flashlight: SpotLight3D
var lighter_model: Node3D
var lighter_flame: MeshInstance3D
var flashlight_model: Node3D
var active := false
var peaceful := false
var flashlight_collected := false
var flashlight_selected := false
var switched_on := false
var interference := false
var first_lighter_queued := false
var first_lighter_spoken := false
var dark_time := 0.0
var light_sample_left := 0.0
var environmentally_lit := false
var interaction_quiet_left := 0.0


func build(context) -> void:
	safe = context
	wada = get_parent()
	player = safe.player
	camera = safe.player.camera
	for lamp in wada.get_node("Lighting").get_children():
		if lamp is OmniLight3D:
			environmental_lamps.append(lamp)
	_build_furniture()
	events = Events.new()
	events.name = "ExplorationEvents"
	add_child(events)
	events.build(self)
	investigation = Investigation.new()
	investigation.name = "HaveliInvestigation"
	add_child(investigation)
	investigation.build(self)
	confrontation = Confrontation.new()
	confrontation.name = "HaveliConfrontation"
	add_child(confrontation)
	confrontation.build(self)
	boss = Boss.new()
	boss.name = "HaveliBoss"
	add_child(boss)
	boss.build(self)
	final_confrontation = Final.new()
	final_confrontation.name = "HaveliFinalConfrontation"
	add_child(final_confrontation)
	final_confrontation.build(self)
	boss.final_confrontation_pending.connect(final_confrontation.accept_handoff)
	set_process_unhandled_key_input(false)


func awaken(saved: Dictionary = {}) -> void:
	peaceful = false
	active = true
	reset_attempt(saved)
	safe.interaction.interaction_area_mask |= Interaction.INTERACTION_AREA_LAYER
	set_process_unhandled_key_input(true)


func enter_peace(unlock_doors: bool) -> void:
	peaceful = true
	first_lighter_queued = false
	set_interference(false)
	boss.mic.stop()
	boss.hud.get_node("Prayer").hide()
	boss.hud.get_node("Microphone").hide()
	boss.actor_target.collision_layer = 0
	if is_instance_valid(final_confrontation.actor):
		final_confrontation.actor.hide()
	if is_instance_valid(confrontation.aftermath_actor):
		confrontation.aftermath_actor.hide()
	investigation.attacks.cancel()
	investigation.attacks.keys.clear()
	events.sound.stop()
	events.silhouette.hide()
	if unlock_doors:
		investigation.unlocked.assign([true, true])


func restore_peace(progress: Dictionary, arena: Dictionary) -> void:
	active = true
	reset_attempt(progress)
	boss.restore(arena)
	final_confrontation.stage = Final.Stage.DEFEATED


func leave_peace() -> void:
	peaceful = false


func close() -> void:
	if not active:
		return
	final_confrontation.reset()
	confrontation.cancel()
	boss.restore({})
	active = false
	set_process_unhandled_key_input(false)
	reset_attempt()
	if is_instance_valid(rig):
		rig.queue_free()
		rig = null


func capture_investigation() -> Dictionary:
	return {"investigation": investigation.capture(), "flashlight_collected": flashlight_collected,
		"flashlight_selected": flashlight_selected, "switched_on": switched_on,
		"first_lighter_spoken": first_lighter_spoken, "furniture": targets.map(func(target): return target.open),
		"cues": events.occurred.duplicate(), "cue_spacing": events.rest_left, "tin": sliding_object.position}


func reset_attempt(saved: Dictionary = {}) -> void:
	flashlight_collected = saved.get("flashlight_collected", false)
	flashlight_selected = saved.get("flashlight_selected", false)
	switched_on = saved.get("switched_on", false)
	interference = false
	first_lighter_queued = false
	first_lighter_spoken = saved.get("first_lighter_spoken", false)
	dark_time = 0.0
	light_sample_left = 0.0
	environmentally_lit = false
	interaction_quiet_left = 0.0
	var furniture: Array = saved.get("furniture", [])
	for i in targets.size():
		targets[i].restore_open(furniture[i] if i < furniture.size() else targets[i].initially_open)
		targets[i].set_available(active)
	flashlight_pickup.visible = not flashlight_collected
	flashlight_pickup.set_available(active and not flashlight_collected)
	events.reset_attempt()
	events.occurred.merge(saved.get("cues", {}))
	events.rest_left = saved.get("cue_spacing", 0.0)
	sliding_object.position = saved.get("tin", events.object_start)
	if active and not is_instance_valid(rig):
		_build_equipment()
	if is_instance_valid(rig):
		_update_equipment()
	if active:
		safe.jungle.opening.objective.text = "Haveli · L  Light  ·  T  Switch" if flashlight_collected else "Haveli · L  Lighter"
	investigation.reset_attempt(saved.get("investigation", {}))


func _exit_tree() -> void:
	if is_instance_valid(rig):
		rig.queue_free()


func _unhandled_key_input(event: InputEvent) -> void:
	if not active or not event is InputEventKey or not event.pressed or event.echo:
		return
	if not peaceful and event.physical_keycode == KEY_ESCAPE and boss.toggle_settings():
		get_viewport().set_input_as_handled()
		return
	if final_confrontation.controls_are_locked():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
		return
	match event.physical_keycode:
		KEY_V, KEY_B:
			if peaceful:
				return
			if final_confrontation.owns_attempt():
				get_viewport().set_input_as_handled()
				return
			if boss.queue_item(event.physical_keycode):
				get_viewport().set_input_as_handled()
			elif investigation.diary_read():
				investigation.attacks.keys.append(event.physical_keycode)
				get_viewport().set_input_as_handled()
			return
		KEY_L:
			switched_on = not switched_on
			if switched_on and not flashlight_selected and not first_lighter_spoken:
				first_lighter_queued = true
		KEY_T:
			if not flashlight_collected:
				return
			flashlight_selected = not flashlight_selected
			if switched_on and not flashlight_selected and not first_lighter_spoken:
				first_lighter_queued = true
		_:
			return
	_update_equipment()
	_present_first_lighter()
	get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not active:
		return
	if peaceful:
		return
	var local := wada.to_local(player.global_position)
	var cinematic_was_playing := confrontation.playing()
	confrontation.tick(delta, local)
	if cinematic_was_playing or confrontation.playing():
		return
	interaction_quiet_left = maxf(0.0, interaction_quiet_left - delta)
	_present_first_lighter()
	if not final_confrontation.owns_attempt():
		_update_darkness(delta, local)
	if confrontation.boss_ready:
		if safe.jungle.checkpoint.has_checkpoint(Boss.CP.CP9):
			boss.start()
			boss.tick(delta)
			final_confrontation.tick(delta)
		return
	events.tick(delta, local)
	investigation.tick(delta, local)


func _present_first_lighter() -> void:
	if peaceful:
		return
	if first_lighter_queued and not events.playing() and not investigation.is_reading() \
			and not investigation.attacks.playing() and _subtitle_idle():
		first_lighter_queued = false
		first_lighter_spoken = true
		safe.subtitle.show_line(LIGHTER_LINE)


func _subtitle_idle() -> bool:
	return safe.subtitle.text.is_empty() and safe.pending_lines.is_empty()


func can_start_event() -> bool:
	if not can_present_inspection() or investigation.attacks.cue_gap > 0.0 \
			or first_lighter_queued or not _subtitle_idle() or interaction_quiet_left > 0.0 \
			or Input.is_action_pressed("interact") or not safe.interaction._pending_actions.is_empty():
		return false
	for target in targets:
		if target.moving():
			return false
	return true


func can_present_inspection() -> bool:
	return not investigation.is_reading() and not investigation.completing and not investigation.attacks.playing()


func emits_light() -> bool:
	return switched_on and not interference


func set_interference(value: bool) -> void:
	interference = value
	_update_equipment()


func _update_equipment() -> void:
	lighter.visible = emits_light() and not flashlight_selected
	flashlight.visible = emits_light() and flashlight_selected
	lighter_model.visible = switched_on and not flashlight_selected
	lighter_flame.visible = lighter.visible
	flashlight_model.visible = flashlight_collected and switched_on and flashlight_selected
	if emits_light():
		dark_time = 0.0


func _update_darkness(delta: float, local: Vector3) -> void:
	if not _inside(local) or emits_light():
		dark_time = 0.0
		light_sample_left = 0.0
		return
	light_sample_left -= delta
	if light_sample_left <= 0.0:
		environmentally_lit = _light_at_player()
		light_sample_left = LIGHT_SAMPLE_INTERVAL
	if environmentally_lit:
		dark_time = 0.0
		return
	var previous := dark_time
	dark_time += delta
	var exposed := maxf(0, dark_time - DARK_GRACE) - maxf(0, previous - DARK_GRACE)
	if exposed > 0.0:
		safe.state.change_meter(&"fear", DARK_RATE * exposed)


func _inside(local: Vector3) -> bool:
	return absf(local.x) < 11.76 and local.z > 0.24 and local.z < 19.76 \
		and local.y >= -0.1 and local.y < 6.63


func _light_at_player() -> bool:
	var origin := camera.global_position
	var exclude: Array[RID] = [player.get_rid()]
	if is_instance_valid(safe.interaction.carried_prop):
		exclude.append(safe.interaction.carried_prop.get_rid())
	var total := 0.0
	for lamp in environmental_lamps:
		if not lamp.is_visible_in_tree():
			continue
		var within := 1.0 - origin.distance_to(lamp.global_position) / lamp.omni_range
		if within <= 0.0:
			continue
		var weight := lamp.light_energy * pow(within, lamp.omni_attenuation)
		var query := PhysicsRayQueryParameters3D.create(origin, lamp.global_position, 1, exclude)
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			total += weight
			if total >= LIGHT_THRESHOLD:
				return true
	return false


func _build_equipment() -> void:
	rig = Node3D.new()
	rig.name = "HaveliHandheldLight"
	camera.add_child(rig)
	# Equipment renders on the left, leaving the existing right-side carry pose free.
	lighter_model = _pivot(rig, "LighterModel", Vector3(-0.22, -0.16, -0.38))
	_mesh_box(lighter_model, Vector3.ZERO, Vector3(0.048, 0.072, 0.038), Color(0.43, 0.23, 0.105))
	_mesh_box(lighter_model, Vector3.UP * 0.046, Vector3(0.048, 0.020, 0.038), METAL)
	lighter_flame = _mesh_box(lighter_model, Vector3.UP * 0.069, Vector3(0.013, 0.026, 0.012), Color(1.0, 0.65, 0.21))
	lighter_flame.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lighter = OmniLight3D.new()
	lighter.name = "Lighter"
	lighter.position = Vector3(-0.21, -0.08, -0.32)
	lighter.light_color = Color(1.0, 0.66, 0.33)
	lighter.light_energy = 1.15
	lighter.omni_range = 4.2
	lighter.omni_attenuation = 1.45
	rig.add_child(lighter)
	flashlight_model = _pivot(rig, "FlashlightModel", Vector3(-0.24, -0.17, -0.41))
	_flashlight_mesh(flashlight_model)
	flashlight = SpotLight3D.new()
	flashlight.name = "Flashlight"
	flashlight.position = Vector3(-0.20, -0.11, -0.48)
	flashlight.light_color = Color(0.88, 0.93, 1.0)
	flashlight.light_energy = 1.8
	flashlight.spot_range = 12.0
	flashlight.spot_angle = 29.0
	rig.add_child(flashlight)


func _build_furniture() -> void:
	bedroom_door = _door("OldBedroomDoor", Vector3(-5.1, 0, 7.41), 1.38, -PI / 2.0)
	storage_door = _door("StorageDoor", Vector3(5.1, 0, 16.65), 1.30, PI / 2.0)
	var old_bedroom := _pivot(self, "OldBedroomFurniture", Vector3(-10.85, 0, 12.1))
	_box_body(old_bedroom, Vector3(0, 0.90, 0), Vector3(1.18, 1.8, 0.60), DARK_WOOD)
	cupboard = _target("Cupboard", old_bedroom, Vector3(-0.56, 0.92, -0.37),
		Vector3(1.18, 1.68, 0.30), Vector3(0.56, 0, 0))
	cupboard.prompt_closed = "E  Open cupboard"
	cupboard.prompt_open = "E  Close cupboard"
	cupboard.leaf = _pivot(cupboard, "Leaf", Vector3.ZERO)
	cupboard.open_yaw = PI / 2.0
	_mesh_box(cupboard.leaf, Vector3(0.56, 0, 0.03), Vector3(1.12, 1.65, 0.10), WOOD)

	var study := _pivot(self, "StudyFurniture", Vector3(-9.35, 3.5, 19.12))
	_box_body(study, Vector3(0, 0.37, 0), Vector3(1.50, 0.74, 0.72), DARK_WOOD)
	drawer = _target("Drawer", study, Vector3(0, 0.58, -0.39), Vector3(1.35, 0.38, 0.38))
	drawer.prompt_closed = "E  Open drawer"
	drawer.prompt_open = "E  Close drawer"
	drawer.open_travel = Vector3(0, 0, -0.33)
	drawer.leaf = _pivot(drawer, "DrawerFront", Vector3.ZERO)
	_mesh_box(drawer.leaf, Vector3(0, 0, 0.06), Vector3(1.29, 0.25, 0.19), WOOD)

	var shelf := _pivot(self, "StorageShelf", Vector3(10.60, 0, 19.19))
	_box_body(shelf, Vector3(0, 0.47, 0), Vector3(1.78, 0.94, 0.60), DARK_WOOD)
	flashlight_pickup = _target("FlashlightPickup", shelf, Vector3(-0.45, 1.04, -0.15), Vector3(0.32, 0.27, 0.35))
	flashlight_pickup.prompt_closed = "E  Collect flashlight"
	flashlight_pickup.action = _collect_flashlight
	_flashlight_mesh(flashlight_pickup)
	sliding_object = _pivot(shelf, "StorageTin", Vector3(0.48, 1.04, -0.12))
	_mesh_box(sliding_object, Vector3.ZERO, Vector3(0.22, 0.20, 0.20), METAL)

	var stand := _pivot(self, "BedroomStand", Vector3(-11.03, 0, 10.18))
	_box_body(stand, Vector3(0, 0.39, 0), Vector3(0.65, 0.78, 0.63), DARK_WOOD)
	inspectable = _target("EarthenBowl", stand, Vector3(0, 0.87, 0), Vector3(0.34, 0.26, 0.34))
	inspectable.prompt_closed = "E  Inspect earthen bowl"
	inspectable.action = _inspect_bowl
	_mesh_box(inspectable, Vector3.ZERO, Vector3(0.25, 0.12, 0.25), Color(0.51, 0.33, 0.22))
	_pivot(drawer, "FutureDiaryInteraction", Vector3(0, 0.15, -0.02))
	_pivot(cupboard, "FutureKeyInteraction", Vector3(0.56, 0.16, 0.15))


func _door(label: String, at: Vector3, width: float, angle: float) -> Fixture:
	var item := _target(label, self, at, Vector3(0.25, 2.29, width + 0.04), Vector3(0, 1.18, width * 0.5))
	item.prompt_closed = "E  Open door"
	item.prompt_open = "E  Close door"
	item.open_yaw = angle
	item.leaf = _pivot(item, "Leaf", Vector3.ZERO)
	var center := Vector3(0, 1.18, width * 0.5)
	var size := Vector3(0.095, 2.27, width)
	_mesh_box(item.leaf, center, size, WOOD)
	item.solid_leaf = StaticBody3D.new()
	item.solid_leaf.name = "ClosedDoorCollision"
	item.add_child(item.solid_leaf)
	var collider := _box_shape(item.solid_leaf, center, size)
	item.leaf_shape = collider.shape
	item.closed_pose = collider.transform
	item.initially_open = true
	item.reset()
	return item


func _collect_flashlight(target: Fixture, _interaction: Node) -> void:
	if flashlight_collected:
		return
	flashlight_collected = true
	target.hide()
	target.set_available(false)
	_mark_interaction()
	safe.jungle.opening.objective.text = "Haveli · L  Light  ·  T  Switch"


func _inspect_bowl(_target_node: Fixture, _interaction: Node) -> void:
	_mark_interaction()
	const DESCRIPTION := "An empty earthen bowl."
	if can_present_inspection() and _subtitle_idle() and not events.playing():
		safe.subtitle.show_line(DESCRIPTION)
	elif safe.subtitle.text != DESCRIPTION and not safe.pending_lines.has(DESCRIPTION):
		# The fixture remains usable while a cue finishes.
		events.defer_inspection(DESCRIPTION)


func _mark_interaction() -> void:
	interaction_quiet_left = 0.30


func _target(label: String, parent: Node3D, at: Vector3, size: Vector3, offset := Vector3.ZERO) -> Fixture:
	var item := Fixture.new()
	item.name = label
	item.position = at
	item.collision_mask = 0
	item.monitoring = false
	item.set_available(false)
	parent.add_child(item)
	item.target_shape = _box_shape(item, offset, size)
	item.changed = _mark_interaction
	targets.append(item)
	return item


func _pivot(parent: Node3D, label: String, at: Vector3) -> Node3D:
	var item := Node3D.new()
	item.name = label
	item.position = at
	parent.add_child(item)
	return item


func _box_body(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	var collider := StaticBody3D.new()
	parent.add_child(collider)
	_box_shape(collider, at, size)
	_mesh_box(parent, at, size, color)


func _box_shape(parent: Node3D, at: Vector3, size: Vector3) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = at
	parent.add_child(collision)
	return collision


func _mesh_box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance


func _flashlight_mesh(parent: Node3D) -> void:
	_mesh_box(parent, Vector3.ZERO, Vector3(0.056, 0.059, 0.17), METAL)
	_mesh_box(parent, Vector3(0, 0, -0.09), Vector3(0.081, 0.078, 0.04), Color(0.52, 0.55, 0.52))
