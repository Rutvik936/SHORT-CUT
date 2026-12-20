extends Node3D

signal completed(kind: StringName)
signal travel_cut(kind: StringName)

const SoulScene := preload("res://scenes/chapters/perfect_soul_liberation.tscn")
const Hospital := preload("res://scenes/chapters/perfect_hospital_epilogue.tscn")
const Shrine := preload("res://scenes/chapters/perfect_neighborhood_temple.tscn")
const UI := preload("res://scenes/ui/perfect_ending_ui.tscn")
const SOUL_TIME := 33.40
const SUNRISE_TIME := 6.80
const TEMPLE_TRAVEL := 12.00
const TAPRI_TRAVEL := 18.00
const PANDIT_TIME := 13.30
const SELLER_HUG := 14.45
const SELLER_NO_HUG := 13.55
const APOLOGY_TIME := 4.30
const RIDE_FADE := 2.40
const CARD_TIME := 6.0
const CREDITS_TIME := 14.0
const HOSPITAL_TIME := 17.60
const SHRINE_TIME := 12.0
const END_TIME := RIDE_FADE + CARD_TIME + CREDITS_TIME + HOSPITAL_TIME + SHRINE_TIME
const SKIP_HOLD := 0.75
const GOLD := Color(1.0, 0.63, 0.20)
const SOUL_STILL := Color(0.71, 0.75, 0.65)
const FATHER_LINES := [
	"Father: Beta, tumne aaj hum sabko azaad kar diya.",
	"Rutvik: Aap kaun ho?",
	"Father: Jungle ke bahar jo chai ki tapri hai na... woh mera beta chalata hai.",
	"Father: Mere bete se kehna ki ab mera intezaar na kare. Main sukoon mein hoon.",
	"Rutvik: Main bata dunga, uncle.",
]
const PANDIT_LINES := [
	"Pandit ji: Beta! Tum theek toh ho?",
	"Rutvik: Haan Pandit ji... ab woh kisi ko pareshan nahi karegi. Sab khatam ho gaya.",
	"Pandit ji: Bajrangbali ki kripa bani rahe tum par.",
]
const SELLER_LINES := [
	"Rutvik: Bhai... main tumhare papa se mila tha.",
	"Tea seller: Mere... papa?",
	"Rutvik: Unhone kaha hai ki ab unka intezaar mat karna. Woh sukoon mein hain.",
]
const SKIP_LINE := "Rutvik: Bhai, tum mujhe nahi jaante... lekin main tumhare papa se mila tha."
const APOLOGY := "Rutvik: Bhai, raat ko jo bhi hua... uske liye maaf karna."
const HOSPITAL_LINES := [
	"Mother: Ye tujhe itni chot kaise lagi?",
	"Rutvik: Arey maa, mera toh roz ka hai.",
	"Mother: Zyada hero mat ban, samjha!",
]
const CREDITS := "SHORT CUT\n\nCreated and Developed by: Rutvik\nStory and Game Design: Rutvik\n\nAI-assisted Development: OpenAI Codex\nGame Engine: Godot\n3D Modelling: Blender\n\nThank you for playing!"

static var seen: Dictionary = {}

var safe
var player: CharacterBody3D
var bike: CharacterBody3D
var hands
var shot: Camera3D
var kind: StringName = &""
var duration := 0.0
var elapsed := 0.0
var hold := 0.0
var focus_paused := false
var data: Dictionary
var lease: Dictionary = {}
var layers: CanvasLayer
var curtain: ColorRect
var card: Label
var hint: Label
var music: AudioStreamPlayer
var birds: AudioStreamPlayer
var motor: AudioStreamPlayer
var bell: AudioStreamPlayer
var stage_set: Node3D
var group: MultiMesh
var father: MeshInstance3D
var father_color: StandardMaterial3D
var father_smile: Node3D
var wide_pose := Transform3D.IDENTITY
var saved_eye := Transform3D.IDENTITY
var father_close: Dictionary = {}
var region := &""
var travel_applied := false
var gesture: Node3D
var visual_actor: Node3D
var hidden_actor_parts: Array[MeshInstance3D] = []


func configure(chapter) -> void:
	safe = chapter
	player = safe.player
	bike = safe.bike
	hands = safe.interaction
	layers = UI.instantiate()
	add_child(layers)
	curtain = layers.get_node("Curtain")
	card = layers.get_node("Card")
	hint = layers.get_node("Hint")
	layers.hide()
	shot = Camera3D.new()
	shot.fov = 60
	add_child(shot)
	music = _audio(-20.0, &"EndingMusic")
	birds = _audio(-26.0, &"EndingBirds")
	motor = _audio(-25.0)
	bell = _audio(-16.0)
	set_physics_process(false)


func _audio(volume: float, channel_name := &"") -> AudioStreamPlayer:
	var node := AudioStreamPlayer.new()
	if channel_name != &"":
		node.name = channel_name
	node.volume_db = volume
	add_child(node)
	return node


func _sample(is_birds: bool) -> AudioStreamWAV:
	const RATE := 11025
	const LENGTH := 8
	var bytes := PackedByteArray()
	bytes.resize(RATE * LENGTH * 2)
	var melody := [261.63, 329.63, 392.00, 440.0, 392.0, 329.63, 293.66, 329.63]
	for i in range(RATE * LENGTH):
		var t := float(i) / RATE
		var local := fposmod(t, 1.0)
		var sample := 0.0
		if is_birds:
			if int(t) in [0, 3, 6] and local < 0.54:
				var beat := fposmod(local, 0.18) / 0.18
				var pitch := 2020.0 + float(int(t)) * 85.0
				sample = 0.42 * sin(TAU * (pitch * local + 130.0 * local * local)) * pow(sin(PI * beat), 3.0)
		else:
			var pitch: float = melody[int(t)]
			var envelope := smoothstep(0.0, 0.04, local) * (1.0 - smoothstep(0.25, 1.0, local))
			sample = (sin(TAU * pitch * local) * 0.31 + sin(TAU * pitch * 2.0 * local) * 0.05) * envelope
			sample += 0.07 * sin(TAU * 130.75 * t)
		bytes.encode_s16(i * 2, roundi(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = RATE * LENGTH
	return stream


func morning_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if music.stream == null:
		music.stream = _sample(false)
		birds.stream = _sample(true)
	if not music.playing:
		music.play()
	if not birds.playing:
		birds.play()


func quiet() -> void:
	for audio in [music, birds, motor, bell]:
		audio.stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		focus_paused = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		hold = 0
		if is_instance_valid(music):
			for audio in [music, birds, motor, bell]:
				audio.stream_paused = focus_paused


func begin(sequence: StringName, parameters := {}) -> void:
	if kind != &"":
		return
	data = parameters
	kind = sequence
	elapsed = 0.0
	hold = 0.0
	travel_applied = false
	region = &""
	saved_eye = player.camera.global_transform
	duration = _duration(sequence)
	_take_control()
	shot.global_transform = saved_eye
	shot.make_current()
	layers.show()
	if sequence == &"souls":
		_silhouettes(data.wada)
	elif sequence in [&"sunrise", &"temple_travel", &"tapri_travel"]:
		var existing: AudioStreamPlayer3D = safe.finale.engine
		if existing != null and existing.stream != null and DisplayServer.get_name() != "headless":
			motor.stream = existing.stream
			motor.play()
	elif sequence == &"pandit":
		_prepare_farewell(data.actor, false)
	elif sequence == &"seller":
		_prepare_farewell(data.actor, true)
	_draw()
	set_physics_process(true)


func _duration(sequence: StringName) -> float:
	match sequence:
		&"souls": return SOUL_TIME
		&"sunrise": return SUNRISE_TIME
		&"temple_travel": return TEMPLE_TRAVEL
		&"tapri_travel": return TAPRI_TRAVEL
		&"pandit": return PANDIT_TIME
		&"seller": return (SELLER_HUG if data.hug else SELLER_NO_HUG) + (APOLOGY_TIME if data.apology else 0.0)
		&"ending": return END_TIME
	return 0.0


func _take_control() -> void:
	var prior: Array[Node] = [player, bike, hands, safe.state]
	var hud_nodes: Array[Node] = [hands.get_node("HUD"), safe.jungle.tapri.gameplay_hud,
		safe.jungle.tapri.get_node("HUD/Signal"), safe.jungle.opening.objective]
	var previous_hud: Array[bool] = []
	for node in hud_nodes:
		previous_hud.append(node.visible)
		node.hide()
	lease = {"previous_camera": get_viewport().get_camera_3d(), "physics": prior.map(func(node): return node.is_physics_processing()),
		"player_input": player.is_processing_unhandled_input(), "mouse": Input.mouse_mode,
		"hud": hud_nodes, "visible": previous_hud, "nodes": prior, "jungle_input": safe.jungle.is_processing_unhandled_key_input()}
	for node in prior:
		node.set_physics_process(false)
	player.set_process_unhandled_input(false)
	safe.jungle.set_process_unhandled_key_input(false)
	hands._pending_actions.clear()
	safe.pending_lines.clear()
	safe.subtitle.clear()
	Input.flush_buffered_events()


func cancel() -> void:
	if kind == &"":
		return
	set_physics_process(false)
	motor.stop()
	bell.stop()
	for part in hidden_actor_parts:
		if is_instance_valid(part):
			part.show()
	hidden_actor_parts.clear()
	if is_instance_valid(stage_set):
		stage_set.hide()
		stage_set.queue_free()
	stage_set = null
	gesture = null
	visual_actor = null
	father = null
	group = null
	father_close = {}
	for i in lease.nodes.size():
		if is_instance_valid(lease.nodes[i]):
			lease.nodes[i].set_physics_process(lease.physics[i])
	for i in lease.hud.size():
		if is_instance_valid(lease.hud[i]):
			lease.hud[i].visible = lease.visible[i]
	hands._pending_actions.clear()
	safe.subtitle.clear()
	player.set_process_unhandled_input(lease.player_input)
	safe.jungle.set_process_unhandled_key_input(lease.jungle_input)
	if is_instance_valid(lease.previous_camera):
		lease.previous_camera.make_current()
	Input.mouse_mode = lease.mouse
	Input.flush_buffered_events()
	lease.clear()
	layers.hide()
	kind = &""


func _physics_process(delta: float) -> void:
	if focus_paused:
		return
	var skip := seen.has(kind) and Input.is_physical_key_pressed(KEY_ENTER)
	if hold >= SKIP_HOLD:
		_finish()
		return
	hold = hold + delta if skip else 0.0
	if hold >= SKIP_HOLD:
		curtain.color.a = 1.0
		return
	elapsed = minf(elapsed + delta, duration)
	_draw()
	if elapsed + 0.00001 >= duration:
		_finish()


func _finish() -> void:
	var complete := kind
	# The same cut is used when the entire travel sequence is skipped.
	_cut_once()
	seen[complete] = true
	cancel()
	completed.emit(complete)


func _cut_once() -> void:
	if not travel_applied and kind in [&"temple_travel", &"tapri_travel"]:
		travel_applied = true
		travel_cut.emit(kind)


func _draw() -> void:
	safe.subtitle.text = ""
	card.text = ""
	curtain.color.a = 0.0
	hint.text = "Hold Enter to skip" if seen.has(kind) else ""
	if kind == &"ending":
		hint.text += "   R  Retry" if not hint.text.is_empty() else "R  Retry"
	match kind:
		&"souls": _draw_souls()
		&"sunrise":
			shot.global_transform = saved_eye
			shot.rotate_object_local(Vector3.RIGHT, 0.11 * smoothstep(0, 1.2, elapsed))
			if elapsed >= 1.20 and elapsed < 4.80:
				safe.subtitle.text = "Rutvik: Chal meri jaan... ab ghar chalte hain."
			if elapsed >= 4.80:
				morning_audio()
		&"temple_travel", &"tapri_travel": _draw_travel()
		&"pandit": _draw_pandit()
		&"seller": _draw_seller()
		&"ending": _draw_ending()


func _silhouettes(wada: Node3D) -> void:
	stage_set = SoulScene.instantiate()
	wada.add_child(stage_set)
	var mesh := _soul_mesh()
	group = MultiMesh.new()
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.use_colors = true
	group.mesh = mesh
	group.instance_count = 98
	var batch := MultiMeshInstance3D.new()
	batch.name = "NinetyEightSouls"
	batch.multimesh = group
	batch.material_override = _spectral_material(true)
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage_set.add_child(batch)
	father = MeshInstance3D.new()
	father.name = "Father"
	father.mesh = mesh
	father_color = _spectral_material(false)
	father.material_override = father_color
	father.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage_set.add_child(father)
	father_smile = Node3D.new()
	father.add_child(father_smile)
	for i in range(3):
		var mouth := _box(father_smile, Vector3((i - 1) * 0.026, 0.517 if i == 1 else 0.524, -0.097),
			Vector3(0.027, 0.009, 0.012), Color(0.17, 0.10, 0.05))
		mouth.rotation.z = deg_to_rad(float(i - 1) * 24)
	father_smile.hide()
	var origin: Node3D = stage_set.get_node("WideOrigin")
	var aim: Node3D = stage_set.get_node("WideAim")
	wide_pose = Transform3D(Basis.looking_at(aim.global_position - origin.global_position), origin.global_position)
	father_close = _find_father(wada)


func _soul_mesh() -> ArrayMesh:
	var vertices := SurfaceTool.new()
	vertices.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [
		[Vector3(0, 0.51, 0), Vector3(0.21, 0.24, 0.21)],
		[Vector3(0, 0.12, 0), Vector3(0.23, 0.58, 0.18)],
		[Vector3(-0.13, 0.12, 0), Vector3(0.10, 0.48, 0.12)],
		[Vector3(0.13, 0.12, 0), Vector3(0.10, 0.48, 0.12)],
		[Vector3(-0.062, -0.39, 0), Vector3(0.106, 0.56, 0.14)],
		[Vector3(0.062, -0.39, 0), Vector3(0.106, 0.56, 0.14)],
	]:
		var part_mesh := SphereMesh.new()
		part_mesh.radial_segments = 6
		part_mesh.rings = 2
		part_mesh.radius = 0.5
		part_mesh.height = 1.0
		vertices.append_from(part_mesh, 0, Transform3D(Basis.from_scale(part[1]), part[0]))
	return vertices.commit()


func _spectral_material(instance_color: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = instance_color
	return material


func _find_father(wada: Node3D) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var at := saved_eye.origin
	var filter: Array[RID] = [player.get_rid(), bike.get_rid()]
	var eye_shape := SphereShape3D.new()
	eye_shape.radius = 0.10
	if not space.intersect_shape(hands._shape_query(eye_shape, saved_eye, 1, filter), 1).is_empty():
		return {}
	var toward := wada.to_global(Vector3(0, 0, 9.4)) - at
	toward.y = 0
	for metres: float in [2.15, 2.55]:
		for degrees: float in [0, 30, -30, 60, -60, 90, -90, 180]:
			var sample := at + toward.normalized().rotated(Vector3.UP, deg_to_rad(degrees)) * metres
			var feet_y := player.global_position.y
			sample.y = feet_y
			var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(sample + Vector3.UP * 0.2,
				sample - Vector3.UP * 0.3, 1, filter))
			if ground.is_empty() or ground.normal.y < 0.8:
				continue
			var feet: Vector3 = ground.position
			var hull := CapsuleShape3D.new()
			hull.radius = 0.22
			hull.height = 1.34
			var point := feet + Vector3.UP * 0.75
			var target := feet + Vector3.UP * 1.28
			if space.intersect_shape(hands._shape_query(hull, Transform3D(Basis.IDENTITY, point), 1, filter), 1).is_empty() \
					and space.intersect_ray(PhysicsRayQueryParameters3D.create(at, target, 1, filter)).is_empty():
				return {"point": point, "pose": Transform3D(Basis.looking_at(target - at), at)}
	return {}


func _draw_souls() -> void:
	var fade_in := smoothstep(0.0, 1.20, elapsed)
	for row in range(7):
		var lift := smoothstep(1.20 + row * 1.30, 2.50 + row * 1.30, elapsed)
		var color := SOUL_STILL.lerp(GOLD, minf(lift * 2.8, 1.0))
		color.a = fade_in * (1.0 - smoothstep(0.4, 1.0, lift))
		for column in range(14):
			group.set_instance_transform(row * 14 + column,
				Transform3D(Basis.from_scale(Vector3.ONE * (1.0 - 0.32 * lift)),
					Vector3((column - 6.5) * 0.53, 0.75 + lift * 0.56, 6.40 + row * 0.92)))
			group.set_instance_color(row * 14 + column, color)
	var wide_position: Vector3 = stage_set.get_node("FatherFeet").global_position + Vector3.UP * 0.75
	var close := elapsed >= 11.20 and not father_close.is_empty()
	shot.global_transform = father_close.pose if close else wide_pose
	var lift := smoothstep(31.0, 33.40, elapsed)
	father.global_position = (father_close.point if close else wide_position) + Vector3.UP * 0.62 * lift
	var to_camera := shot.global_position
	to_camera.y = father.global_position.y
	father.look_at(to_camera)
	father.scale = Vector3.ONE * (1.0 - 0.38 * lift)
	var color := SOUL_STILL.lerp(GOLD, minf(lift * 2.8, 1.0))
	color.a = fade_in * (1.0 - lift)
	father_color.albedo_color = color
	father_smile.visible = elapsed >= 30.10 and elapsed < 31.75
	if not father_close.is_empty():
		curtain.color.a = smoothstep(10.30, 11.14, elapsed) * (1.0 - smoothstep(11.2, 11.6, elapsed))
	_lines(elapsed, [[11.20, 14.80, FATHER_LINES[0]], [14.80, 16.70, FATHER_LINES[1]],
		[16.70, 21.40, FATHER_LINES[2]], [22.90, 27.90, FATHER_LINES[3]], [27.90, 30.10, FATHER_LINES[4]]])


func _draw_travel() -> void:
	if elapsed < 2.0:
		shot.global_transform = saved_eye
		curtain.color.a = smoothstep(0.0, 2.0, elapsed)
		return
	# A camera-only insert over the verified road represents elapsed travel. Only the black cut
	# near the end moves the gameplay motorcycle.
	var arrival: Vector3 = data.arrival
	var direction: Vector3 = data.direction
	if elapsed < duration - 2.60:
		var road_shot := smoothstep(2.0, duration - 2.60, elapsed)
		shot.global_position = arrival + Vector3.UP * 1.63 + direction * (0.22 + road_shot * 2.65)
		shot.look_at(shot.global_position + direction * 4.0)
		curtain.color.a = maxf(1.0 - smoothstep(2.0, 3.25, elapsed),
			smoothstep(duration - 4.1, duration - 2.75, elapsed))
	else:
		curtain.color.a = 1.0 - smoothstep(duration - 1.8, duration, elapsed)
		_cut_once()
		shot.global_position = player.camera.global_position
		shot.look_at(shot.global_position + direction)


func _prepare_farewell(actor: Node3D, is_seller: bool) -> void:
	stage_set = Node3D.new()
	add_child(stage_set)
	visual_actor = Node3D.new()
	stage_set.add_child(visual_actor)
	visual_actor.global_transform = actor.global_transform
	if is_seller:
		for child in actor.get_children():
			if child is MeshInstance3D and child.visible:
				visual_actor.add_child(child.duplicate())
				hidden_actor_parts.append(child)
				child.hide()
	gesture = Node3D.new()
	stage_set.add_child(gesture)
	var skin := Color(0.63, 0.39, 0.25)
	_box(gesture, Vector3(-0.090, -0.02, 0), Vector3(0.15, 0.055, 0.06), skin)
	_box(gesture, Vector3(0.090, -0.02, 0), Vector3(0.15, 0.055, 0.06), skin)
	gesture.hide()


func _draw_pandit() -> void:
	_lines(elapsed, [[0.60, 3.0, PANDIT_LINES[0]], [3.0, 7.4, PANDIT_LINES[1]], [7.4, 10.6, PANDIT_LINES[2]]])
	shot.look_at(data.actor.global_position + Vector3.UP * 0.95)
	var join := elapsed >= 10.60 and elapsed < 12.70
	gesture.visible = join
	gesture.global_transform = shot.global_transform.translated_local(Vector3(0, -0.27, -0.49))
	for i in gesture.get_child_count():
		var hand: Node3D = gesture.get_child(i)
		hand.rotation.z = deg_to_rad(67 if i == 0 else -67)


func _draw_seller() -> void:
	var extra := APOLOGY_TIME if data.apology else 0.0
	var opening: String = SKIP_LINE if data.skip else SELLER_LINES[0]
	_lines(elapsed, [[0.90, extra, APOLOGY], [extra, extra + 3.10, opening],
		[extra + 3.10, extra + 4.80, SELLER_LINES[1]], [extra + 4.80, extra + 9.70, SELLER_LINES[2]]])
	var face: Vector3 = data.actor.global_position + Vector3.UP * 0.57
	shot.look_at(face)
	var approach := smoothstep(extra + 9.70, extra + 11.6, elapsed)
	var release := smoothstep(duration - 0.95, duration, elapsed)
	var reaction := smoothstep(0.0, 0.45, elapsed) * (1.0 - smoothstep(extra - 1.2, extra, elapsed)) if data.apology else 0.0
	visual_actor.global_position = data.actor.global_position + shot.global_basis.z * (0.66 * approach * (1.0 - release) if data.hug else 0.0) \
		- shot.global_basis.z * reaction * (0.26 if data.frightened else 0.12)
	visual_actor.rotation.x = lerpf(-0.10 * reaction, 0.15 * approach, approach)
	gesture.visible = data.hug and approach > 0.13 and release < 0.99
	gesture.global_transform = shot.global_transform.translated_local(Vector3(0, -0.31, -0.66))
	for i in gesture.get_child_count():
		var hand: Node3D = gesture.get_child(i)
		hand.position.x = lerpf(-0.22 if i == 0 else 0.22, -0.075 if i == 0 else 0.075, approach)


func _lines(t: float, entries: Array) -> void:
	for item in entries:
		if t >= item[0] and t < item[1]:
			safe.subtitle.text = item[2]
			return


func _draw_ending() -> void:
	var t := elapsed
	if t < RIDE_FADE:
		curtain.color.a = smoothstep(0, RIDE_FADE, t)
		return
	t -= RIDE_FADE
	if t < CARD_TIME:
		curtain.color.a = 1
		card.add_theme_font_size_override("font_size", 34)
		card.text = "PERFECT ENDING\n\n99 souls freed. The curse is broken."
		return
	t -= CARD_TIME
	if t < CREDITS_TIME:
		curtain.color.a = 1
		card.add_theme_font_size_override("font_size", 24)
		card.text = CREDITS
		return
	t -= CREDITS_TIME
	if t < HOSPITAL_TIME:
		_hospital(t)
	else:
		_shrine(t - HOSPITAL_TIME)


func _epilogue_set(scene: PackedScene, label: StringName) -> bool:
	if region == label:
		return false
	if is_instance_valid(stage_set):
		stage_set.hide()
		stage_set.queue_free()
	stage_set = scene.instantiate()
	add_child(stage_set)
	stage_set.global_position = Vector3(260, 32, 0)
	region = label
	return true


func _frame(from: String, toward: String) -> void:
	shot.global_position = stage_set.get_node(from).global_position
	shot.look_at(stage_set.get_node(toward).global_position)


func _hospital(t: float) -> void:
	if _epilogue_set(Hospital, &"hospital"):
		_build_hospital()
	_frame("Hands" if t >= 12.3 else "Wide", "HandsAim" if t >= 12.3 else "WideAim")
	card.add_theme_font_size_override("font_size", 30)
	if t < 2.50:
		card.text = "TWO DAYS LATER"
	curtain.color.a = maxf(1.0 - smoothstep(2.50, 3.50, t), smoothstep(16.10, 17.60, t))
	_lines(t, [[3.50, 6.70, HOSPITAL_LINES[0]], [6.70, 9.50, HOSPITAL_LINES[1]], [9.50, 12.30, HOSPITAL_LINES[2]]])
	var holding := smoothstep(12.30, 13.15, t)
	stage_set.get_node("RutvikHand").position.x = lerpf(0.77, 0.46, holding)
	stage_set.get_node("MotherHand").position.x = lerpf(0.28, 0.40, holding)
	stage_set.get_node("MotherSmile").visible = t >= 12.30
	stage_set.get_node("RutvikSmile").visible = t >= 12.30


func _shrine(t: float) -> void:
	if _epilogue_set(Shrine, &"shrine"):
		_build_shrine()
	var idol := t >= 7.0
	_frame("Idol" if idol else "Prayer", "IdolAim" if idol else "PrayerAim")
	if t < 2.0:
		card.text = "A FEW WEEKS LATER"
	if idol and not stage_set.has_meta("bell_started"):
		stage_set.set_meta("bell_started", true)
		var existing: AudioStreamPlayer3D = safe.finale.get_parent().get_node("TempleApproach").bell
		if existing.stream != null and DisplayServer.get_name() != "headless":
			bell.stream = existing.stream
			bell.play()
	curtain.color.a = maxf(1.0 - smoothstep(2.0, 4.0, t), smoothstep(9.5, 12.0, t))


func _build_hospital() -> void:
	var room := Color(0.69, 0.75, 0.69)
	var linen := Color(0.84, 0.86, 0.77)
	var skin := Color(0.60, 0.35, 0.24)
	_box(stage_set, Vector3(0, -0.06, 0), Vector3(6.6, 0.12, 5.5), Color(0.56, 0.60, 0.52))
	_box(stage_set, Vector3(0, 1.5, -2.65), Vector3(6.6, 3.0, 0.12), room)
	_box(stage_set, Vector3(-3.24, 1.5, 0), Vector3(0.12, 3.0, 5.5), room)
	_box(stage_set, Vector3(-0.42, 0.62, -0.36), Vector3(1.30, 0.26, 2.45), linen)
	_box(stage_set, Vector3(-0.42, 0.86, -1.26), Vector3(0.64, 0.19, 0.51), linen)
	_box(stage_set, Vector3(-0.42, 0.87, -0.09), Vector3(0.86, 0.23, 1.55), Color(0.68, 0.76, 0.71))
	_capsule(stage_set, Vector3(-0.42, 0.93, -0.80), 0.30, 0.59, Color(0.46, 0.66, 0.67))
	_capsule(stage_set, Vector3(-0.42, 1.10, -1.18), 0.14, 0.30, skin)
	_box(stage_set, Vector3(0.79, 0.42, -0.03), Vector3(0.52, 0.22, 0.49), Color(0.34, 0.39, 0.31))
	_capsule(stage_set, Vector3(0.76, 1.01, -0.25), 0.22, 0.68, Color(0.28, 0.38, 0.36))
	_capsule(stage_set, Vector3(0.74, 1.51, -0.25), 0.15, 0.33, skin)
	_box(stage_set, Vector3(0.71, 1.60, -0.10), Vector3(0.20, 0.050, 0.027), linen)
	_box(stage_set, Vector3(0.82, 1.51, -0.107), Vector3(0.060, 0.040, 0.016), Color(0.38, 0.23, 0.28))
	_box(stage_set, Vector3(0.77, 0.99, -0.18), Vector3(0.24, 0.09, 0.088), linen).name = "RutvikHand"
	_box(stage_set, Vector3(0.28, 0.99, -0.18), Vector3(0.17, 0.066, 0.082), skin).name = "MotherHand"
	_box(stage_set, Vector3(-0.425, 1.085, -1.048), Vector3(0.062, 0.012, 0.022), Color(0.18, 0.08, 0.07)).name = "MotherSmile"
	_box(stage_set, Vector3(0.73, 1.469, -0.104), Vector3(0.062, 0.012, 0.022), Color(0.18, 0.08, 0.07)).name = "RutvikSmile"
	_lamp(stage_set, Vector3(0.4, 2.7, 0.15), Color(0.87, 0.93, 1.0))


func _build_shrine() -> void:
	var sand := Color(0.56, 0.42, 0.25)
	var stone := Color(0.33, 0.23, 0.16)
	_box(stage_set, Vector3(0, -0.06, 0), Vector3(6.0, 0.12, 7.0), sand)
	_box(stage_set, Vector3(0, 1.53, -3.1), Vector3(6.0, 3.06, 0.23), sand)
	for x: float in [-1.27, 1.27]:
		_box(stage_set, Vector3(x, 1.44, -2.55), Vector3(0.33, 2.88, 0.41), stone)
	_box(stage_set, Vector3(0, 2.87, -2.55), Vector3(2.9, 0.32, 0.45), stone)
	_box(stage_set, Vector3(0, 0.39, -2.20), Vector3(1.36, 0.78, 0.88), stone)
	# Separate temporary idol with mukut and gada. Architecture and the original jungle shrine are untouched.
	_capsule(stage_set, Vector3(0, 1.05, -2.17), 0.24, 0.57, Color(0.82, 0.27, 0.06))
	_capsule(stage_set, Vector3(0, 1.45, -2.16), 0.15, 0.35, Color(0.89, 0.31, 0.07))
	_capsule(stage_set, Vector3(0, 1.66, -2.16), 0.135, 0.22, Color(0.76, 0.52, 0.19))
	_capsule(stage_set, Vector3(0.37, 1.14, -2.19), 0.045, 0.65, Color(0.71, 0.49, 0.18))
	_capsule(stage_set, Vector3(0.37, 1.51, -2.19), 0.13, 0.26, Color(0.79, 0.55, 0.19))
	_capsule(stage_set, Vector3(-0.26, 1.36, -2.13), 0.045, 0.19, Color(0.83, 0.29, 0.07))
	for index in range(2):
		var x := -0.66 if index == 0 else 0.56
		var z := -0.05
		var skin := Color(0.61, 0.39, 0.28)
		_capsule(stage_set, Vector3(x, 0.75, z), 0.22, 1.49,
			Color(0.30, 0.43, 0.34) if index == 0 else Color(0.51, 0.23, 0.18))
		_capsule(stage_set, Vector3(x, 1.56, z - 0.02), 0.138, 0.30, skin)
		_box(stage_set, Vector3(x - 0.034, 1.11, z - 0.28), Vector3(0.064, 0.20, 0.072), skin).rotation.z = -0.18
		_box(stage_set, Vector3(x + 0.034, 1.11, z - 0.28), Vector3(0.064, 0.20, 0.072), skin).rotation.z = 0.18
	_lamp(stage_set, Vector3(0, 2.61, -1.08), Color(1.0, 0.81, 0.50))


func _lamp(parent: Node3D, at: Vector3, tint: Color) -> void:
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 1.3
	light.omni_range = 7
	parent.add_child(light)
	light.position = at


func _box(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, at, mesh, tint)


func _capsule(parent: Node3D, at: Vector3, radius: float, height: float, tint: Color) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 4
	return _part(parent, at, mesh, tint)


func _part(parent: Node3D, at: Vector3, mesh: PrimitiveMesh, tint: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	parent.add_child(part)
	part.position = at
	return part

