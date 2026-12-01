extends Node3D

signal confrontation_available

const Fixture := preload("res://scripts/chapters/haveli_fixture.gd")
const Attacks := preload("res://scripts/chapters/haveli_attacks.gd")
const CP := preload("res://scripts/state/checkpoint_store.gd")
const REACTION := "Ek baaki hai?... Toh kya woh main hoon?"
const REQUIRED := [&"clue", &"diary_1", &"diary_2", &"record"]
const PAGES := {
	&"clue": ["Handwritten note",
		"अमरता पाने के अनुष्ठान का विवरण मेरे अध्ययन-कक्ष की डायरी में है। बलियों का हिसाब बंद कमरे में है। उसकी चाबी यहीं है।",
		"The diary in my study records the ritual for immortality. The tally of sacrifices is in the locked room. Its key is here."],
	&"diary_1": ["Diary · Page 1", "अमर होने के लिए १०० मनुष्यों की बलि देनी होगी।",
		"To attain immortality, one hundred human sacrifices must be made."],
	&"diary_2": ["Diary · Page 2", "गाँव वालों ने मेरे शरीर को जला दिया, लेकिन मेरी आत्मा को नहीं।",
		"The villagers burned my body, but not my soul."],
	&"record": ["Sacrifice record · Page 3", "९९ बलि पूरी हो चुकी हैं। अब सिर्फ़ एक बाकी है।",
		"Ninety-nine sacrifices are complete. Only one remains."],
	&"ritual": ["Ritual markings", "", "Scored lines surround the offering bowl."],
}
const PAPER := Color(0.79, 0.65, 0.45)
const WOOD := Color(0.23, 0.135, 0.084)
const KEY_COLOR := Color(0.74, 0.59, 0.29)
const FONT_PATH := "res://assets/fonts/kalam/Kalam-Regular.ttf"

var host
var attacks: Attacks
var cupboard: Fixture
var doors: Array[Fixture] = []
var pickups: Array[Fixture] = []
var notes: Dictionary[StringName, Fixture] = {}
var collected: Array[bool] = [false, false]
var unlocked: Array[bool] = [false, false]
var read: Dictionary[StringName, bool] = {}
var panel: Control
var title: Label
var hindi: Label
var english: Label
var page: StringName = &""
var marker: Marker3D
var completing := false
var complete := false
var reaction_started := false
var reaction_left := 0.0
var prior_physics := true
var prior_look := true
var prior_interaction := true


func build(exploration) -> void:
	host = exploration
	marker = host.wada.get_node("ArrivalMarkers/FutureLockedRoom")
	_build_fixtures()
	_build_panel()
	attacks = Attacks.new()
	attacks.name = "PostDiaryAttacks"
	add_child(attacks)
	attacks.build(host)


func diary_read() -> bool:
	return read.has(&"diary_1") and read.has(&"diary_2")


func is_reading() -> bool:
	return page != &""


func tick(delta: float, local: Vector3) -> void:
	attacks.tick(delta, local, diary_read(), is_reading(), completing)
	if not completing or is_reading() or host.events.playing():
		return
	if not reaction_started:
		if not host._subtitle_idle() or host.first_lighter_queued:
			return
		reaction_started = true
		reaction_left = host.safe.subtitle.duration
		host.safe.subtitle.show_line(REACTION)
		return
	reaction_left = maxf(0.0, reaction_left - delta)
	if reaction_left > 0.0 or host.safe.subtitle.text == REACTION or not host.player.is_on_floor() or not _safe_floor():
		return
	var store: CP = host.safe.jungle.checkpoint
	complete = true
	if not store.activate(CP.CP8):
		complete = false
		return
	completing = false
	_update_objective()
	confrontation_available.emit()


func capture() -> Dictionary:
	return {"collected": collected.duplicate(), "unlocked": unlocked.duplicate(),
		"read": read.duplicate(), "attacks": attacks.capture()}


func reset_attempt(saved: Dictionary = {}) -> void:
	_close_page(false)
	completing = false
	complete = not saved.is_empty()
	reaction_started = complete
	reaction_left = 0.0
	read.clear()
	read.merge(saved.get("read", {}))
	for i in collected.size():
		collected[i] = saved.get("collected", [false, false])[i]
		unlocked[i] = saved.get("unlocked", [false, false])[i]
	sync_pickups()
	attacks.reset_attempt(saved.get("attacks", {}))
	_update_objective()


func retry_pose() -> Transform3D:
	return Transform3D(host.wada.global_basis * Basis(Vector3.UP, -PI / 2.0), marker.global_position)


func _safe_floor() -> bool:
	var point := marker.global_position
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.10, point + Vector3.DOWN * 0.12, 1,
		[host.player.get_rid()])
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or absf(hit.position.y - point.y) > 0.025 or hit.normal.dot(Vector3.UP) < 0.95:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = host.player.standing_shape
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * (host.player.standing_collision_height + 0.035))
	query.collision_mask = 1
	query.exclude = [host.player.get_rid()]
	return space.intersect_shape(query, 1).is_empty()


func _update_objective() -> void:
	if complete:
		host.safe.jungle.opening.objective.text = "Haveli · Investigation complete"


func sync_pickups() -> void:
	for i in pickups.size():
		var available: bool = host.active and not collected[i] and (i != 0 or cupboard.open)
		pickups[i].visible = available
		pickups[i].set_available(available)


func _collect(_node: Fixture, _interaction: Node, index: int) -> void:
	if collected[index] or (index == 0 and (not cupboard.open or cupboard.moving())):
		return
	collected[index] = true
	sync_pickups()
	host._mark_interaction()
	_notice("Key %d collected." % (index + 1))


func _door_prompt(index: int) -> String:
	if unlocked[index]:
		return ""
	return "E  Unlock with Key %d" % (index + 1) if collected[index] else "Locked · Key %d required" % (index + 1)


func _allow_door(index: int) -> bool:
	if unlocked[index]:
		return true
	host._mark_interaction()
	if collected[index]:
		unlocked[index] = true
		_notice("Door unlocked.")
	else:
		_notice("Locked · Key %d required" % (index + 1))
	return false


func _notice(line: String) -> void:
	if host.can_present_inspection() and not host.events.playing() and host._subtitle_idle():
		host.safe.subtitle.show_line(line)


func _cupboard_changed() -> void:
	host._mark_interaction()
	sync_pickups()


func _build_fixtures() -> void:
	cupboard = host._target("StorageKeyCupboard", self, Vector3(7.64, 1.03, 18.90), Vector3(0.34, 1.68, 0.30))
	cupboard.prompt_closed = "E  Open storage cupboard"
	cupboard.prompt_open = "E  Close storage cupboard"
	cupboard.open_yaw = PI / 2.0
	cupboard.leaf = host._pivot(cupboard, "Leaf", Vector3.ZERO)
	cupboard.changed = _cupboard_changed
	host._mesh_box(cupboard.leaf, Vector3(0.57, 0, 0.0), Vector3(1.17, 1.74, 0.09), WOOD)
	var cabinet: Node3D = host._pivot(self, "KeyCupboardCabinet", Vector3(8.21, 0, 19.23))
	for side in [-0.62, 0.62]:
		host._box_body(cabinet, Vector3(side, 1.06, 0), Vector3(0.10, 1.85, 0.62), WOOD)
	for y in [0.13, 0.90, 1.98]:
		host._box_body(cabinet, Vector3(0, y, 0), Vector3(1.25, 0.09, 0.62), WOOD)
	host._box_body(cabinet, Vector3(0, 1.05, 0.29), Vector3(1.25, 1.86, 0.08), WOOD)
	_build_key(self, Vector3(8.24, 1.01, 19.08), 0)

	var bhakshi: Fixture = host._door("BhakshiRoomDoor", Vector3(5.31, 3.5, 16.73), 1.38, -PI / 2.0)
	bhakshi.rotation.y = PI / 2.0
	var locked: Fixture = host._door("SacrificeRoomDoor", Vector3(7.41, 3.5, 7.46), 1.38, PI / 2.0)
	doors.assign([bhakshi, locked])
	for i in doors.size():
		var item := doors[i]
		item.initially_open = false
		item.reset()
		item.prompt_override = _door_prompt.bind(i)
		item.allow_interaction = _allow_door.bind(i)

	host._box_body(self, Vector3(8.91, 3.88, 19.21), Vector3(2.15, 0.76, 0.62), WOOD)
	_note(&"clue", Vector3(8.24, 4.31, 19.03))
	_build_key(self, Vector3(9.64, 4.33, 19.04), 1)
	_note(&"diary_1", Vector3(-9.69, 4.30, 19.02))
	_note(&"diary_2", Vector3(-8.99, 4.30, 19.02))
	host._box_body(self, Vector3(11.31, 3.96, 9.55), Vector3(0.69, 0.92, 1.58), WOOD)
	_note(&"record", Vector3(11.16, 4.46, 9.55))
	_build_locked_evidence()
	_note(&"ritual", Vector3(-8.5, 0.48, 17.6))


func _build_key(parent: Node3D, at: Vector3, index: int) -> void:
	var item: Fixture = host._target("Key%d" % (index + 1), parent, at, Vector3(0.29, 0.20, 0.23))
	item.prompt_closed = "E  Collect Key %d" % (index + 1)
	item.action = _collect.bind(index)
	pickups.append(item)
	host._mesh_box(item, Vector3(0, 0, 0), Vector3(0.19, 0.024, 0.039), KEY_COLOR)
	host._mesh_box(item, Vector3(-0.09, 0, 0), Vector3(0.055, 0.025, 0.095), KEY_COLOR)
	host._mesh_box(item, Vector3(0.074, 0, 0.034), Vector3(0.037, 0.024, 0.052), KEY_COLOR)


func _note(id: StringName, at: Vector3) -> void:
	var item: Fixture = host._target(String(id), self, at, Vector3(0.47, 0.25, 0.42))
	item.prompt_closed = "E  Inspect " + String(PAGES[id][0]).to_lower()
	item.action = _inspect.bind(id)
	notes[id] = item
	if id == &"ritual":
		host._mesh_box(item, Vector3(0, -0.38, 0), Vector3(0.34, 0.11, 0.34), Color(0.48, 0.29, 0.17))
		for i in 8:
			var angle := TAU * float(i) / 8.0
			host._mesh_box(item, Vector3(cos(angle) * 0.40, -0.46, sin(angle) * 0.40),
				Vector3(0.09, 0.025, 0.11), KEY_COLOR)
	else:
		host._mesh_box(item, Vector3(0, -0.035, 0), Vector3(0.37, 0.023, 0.30), PAPER)
		for i in 4:
			host._mesh_box(item, Vector3(0, -0.021, -0.08 + float(i) * 0.046), Vector3(0.25, 0.006, 0.014), WOOD)


func _build_locked_evidence() -> void:
	for i in 3:
		var z := 11.02 + float(i) * 0.38
		host._mesh_box(self, Vector3(11.31, 3.59, z), Vector3(0.43, 0.17, 0.25), WOOD.lightened(float(i) * 0.08))
		var bone: MeshInstance3D = host._mesh_box(self, Vector3(10.99, 3.54, z + 0.20),
			Vector3(0.29, 0.035, 0.048), Color(0.68, 0.61, 0.47))
		bone.rotation.y = float(i) * 0.8
		for end in [-0.14, 0.14]:
			host._mesh_box(bone, Vector3(end, 0, 0), Vector3(0.064, 0.052, 0.077), Color(0.68, 0.61, 0.47))
	for i in 5:
		var mark: MeshInstance3D = host._mesh_box(self, Vector3(11.65, 4.74, 9.98 + float(i) * 0.07),
			Vector3(0.013, 0.17, 0.023), Color(0.44, 0.23, 0.16))
		mark.rotation.x = PI / 3.0 if i == 0 else 0.0


func _inspect(_item: Fixture, _interaction: Node, id: StringName) -> void:
	if is_reading() or completing:
		return
	attacks.cancel()
	page = id
	var contents: Array = PAGES[id]
	title.text = contents[0]
	hindi.text = contents[1]
	hindi.visible = not hindi.text.is_empty()
	english.text = contents[2]
	prior_physics = host.player.is_physics_processing()
	prior_look = host.player.is_processing_unhandled_input()
	prior_interaction = host.safe.interaction.is_physics_processing()
	host.player.velocity = Vector3.ZERO
	host.player.set_physics_process(false)
	host.player.set_process_unhandled_input(false)
	host.safe.interaction.set_physics_process(false)
	host.safe.interaction.prompt.text = ""
	panel.show()


func _input(event: InputEvent) -> void:
	if not is_reading():
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("release_mouse"):
		_close_page(true)
	get_viewport().set_input_as_handled()


func _close_page(acknowledged: bool) -> void:
	if not is_reading():
		return
	var previous := page
	page = &""
	panel.hide()
	host.player.set_physics_process(prior_physics)
	host.player.set_process_unhandled_input(prior_look)
	host.safe.interaction.set_physics_process(prior_interaction)
	if acknowledged:
		host._mark_interaction()
		if previous in REQUIRED:
			read[previous] = true
		if read.size() == REQUIRED.size() and not complete:
			completing = true
			attacks.cancel()


func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var center := CenterContainer.new()
	layer.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = center
	panel.hide()
	var paper := PanelContainer.new()
	center.add_child(paper)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.88, 0.80, 0.65)
	style.set_content_margin_all(32)
	style.set_border_width_all(2)
	style.border_color = Color(0.54, 0.42, 0.28)
	style.set_corner_radius_all(8)
	paper.add_theme_stylebox_override("panel", style)
	paper.custom_minimum_size.x = 690
	var column := VBoxContainer.new()
	paper.add_child(column)
	column.add_theme_constant_override("separation", 18)
	title = _label(column, 21)
	hindi = _label(column, 32)
	hindi.language = "hi"
	var font: Font
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH)
	else:
		var raw := FontFile.new()
		if raw.load_dynamic_font(FONT_PATH) == OK:
			font = raw
	if font != null:
		hindi.add_theme_font_override("font", font)
	english = _label(column, 22)
	_label(column, 16).text = "E / Esc  Close"


func _label(parent: Control, size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color(0.225, 0.145, 0.10))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label
