extends Node3D

signal final_confrontation_complete(payload: Dictionary)
signal presentation_beat(sequence: StringName, beat: int)

const CP := preload("res://scripts/state/checkpoint_store.gd")
const Boss := preload("res://scripts/chapters/haveli_boss.gd")
const Prayer := preload("res://scripts/chapters/haveli_chalisa.gd")
const Path := preload("res://scripts/chapters/haveli_throw_path.gd")
const Audio := preload("res://scripts/chapters/haveli_audio.gd")
const Player := preload("res://scripts/player/first_person_controller.gd")
const Interaction := preload("res://scripts/player/player_interaction.gd")
const Presentation := preload("res://scenes/chapters/haveli_final_presentation.tscn")
const MOTHER_LINE := "Beta, bas kar... mujhe bahut dard ho raha hai."
const RUTVIK_LINE := "Seriously? Tereko pehle hi bola tha na, mere pe ye sab kaam nahi karta!"
const MOTHER_BEATS := [0.0, 0.8, 4.2, 8.8, 9.5]
const LAUGH_BEATS := [0.0, 1.65, 6.50]
const DESTRUCTION_BEATS := [0.0, 0.75, 1.80, 2.35, 3.40, 4.30, 6.55, 7.0]
const THROAT := 1.38
const MIN_GRIP := 0.95
const MAX_GRIP := 1.40
const EYE_RAY := 1.45
const ASH_COUNT := 32
const WEAK_ANCHORS := [
	Vector3(0.0, 0.0, 9.40), Vector3(-1.35, 0.0, 9.40), Vector3(1.35, 0.0, 9.40),
	Vector3(0.0, 0.0, 8.05), Vector3(0.0, 0.0, 10.75),
]

enum Stage {
	INACTIVE, AWAIT_SAFE_CP12, AWAIT_MOTHER_FRAMING, MOTHER_ILLUSION, MOBILE_PRAYER,
	AWAIT_GRAB, GRIP_ALIGN, LAUGHTER, GRIP_PRAYER, CLOSING_DOHA, DESTRUCTION, DEFEATED, LOST,
}

var host
var wada: Node3D
var player: Player
var interaction: Interaction
var boss: Boss
var camera: Camera3D
var view: Node3D
var actor: Node3D
var actor_basis := Basis.IDENTITY
var actor_hull := BoxShape3D.new()
var arm_hull := SphereShape3D.new()
var _camera_hull := SphereShape3D.new()
var _camera_signature := Vector4.ZERO
var stage := Stage.INACTIVE
var stage_time := 0.0
var fixed_seconds := 0.0
var beat_index := -1
var laughter_completed := false
var weak_anchor := Vector3.INF
var completion_payload: Dictionary = {}

var _pose_start := Vector3.ZERO
var _pose_finish := Vector3.ZERO
var _mother_from := Basis.IDENTITY
var _mother_towards := Basis.IDENTITY
var _mother_elapsed := 0.0
var _mother_beat := -1
var _grip_basis := Basis.IDENTITY
var _look_delta := Vector2.ZERO
var _lease: Dictionary = {}
var _entry_armed := false
var _action_before: Callable
var _outside := false
var _anchor_wait := 0.0
var _hint := ""
var _hint_left := 0.0
var _unsafe_release_logged := false
var _health_before := 0.0
var _resistance_time := 0.0
var _last_scream_verse := -1
var _lamp_energy: Dictionary[Light3D, float] = {}
var _mesh_origins: Dictionary[MeshInstance3D, Vector3] = {}
var _ambience_prior: Variant = null
var _audio_actor: AudioStreamPlayer3D
var _audio_player: AudioStreamPlayer3D
var _laugh_alone: AudioStreamWAV
var _laugh_shared: AudioStreamWAV
var _scream: AudioStreamWAV


func build(exploration) -> void:
	host = exploration
	wada = host.wada
	player = host.player
	camera = player.camera
	interaction = host.safe.interaction
	boss = host.boss
	actor_hull.size = Vector3(0.88, 1.98, 0.88)
	arm_hull.radius = 0.09
	view = Presentation.instantiate()
	add_child(view)
	view.top_level = true
	view.get_node("Ash").multimesh.instance_count = ASH_COUNT
	_audio_actor = _speaker()
	_audio_player = _speaker()
	_laugh_alone = Audio.cue(1.65, [0.0, 0.34, 0.69, 1.04, 1.38], 148.0, 9.0, 63)
	_laugh_shared = Audio.cue(4.85, [0.0, 0.46, 1.08, 1.52, 2.14, 2.8, 3.4, 4.08, 4.50], 116.0, 6.0, 64)
	_scream = Audio.cue(0.90, [0.015, 0.14, 0.33, 0.58], 252.0, 8.0, 65)
	host.safe.state.meter_changed.connect(_meter_changed)


func _speaker() -> AudioStreamPlayer3D:
	var sound := AudioStreamPlayer3D.new()
	sound.volume_db = -15.0
	sound.max_distance = 16.0
	add_child(sound)
	return sound


func owns_attempt() -> bool:
	return stage != Stage.INACTIVE


func controls_are_locked() -> bool:
	return not _lease.is_empty()


func accept_handoff(payload: Dictionary) -> void:
	if owns_attempt() or boss.stage != Boss.Stage.HANDOFF:
		return
	if payload.get("completed_chaupais") != 36 or payload.get("completed_dohas") != 2 or payload.get("attack_active"):
		return
	_begin_attempt(Stage.AWAIT_SAFE_CP12)


func _begin_attempt(first_stage: Stage) -> void:
	actor = boss.actor
	if not is_instance_valid(actor):
		return
	actor_basis = actor.global_basis
	host.safe.jungle.boss_defeat = boss.handle_defeat
	_health_before = host.safe.state.meter_value(&"health")
	host.safe.jungle.final_debug_blocked = true
	_action_before = interaction.encounter_action
	interaction.encounter_action = _encounter_action
	host.safe.jungle.opening.objective.text = "Haveli · Final confrontation"
	_enter(first_stage)


func can_claim_loss() -> bool:
	return stage not in [Stage.INACTIVE, Stage.DEFEATED, Stage.LOST] and _inside(player.global_position)


func suspend_for_loss() -> void:
	if not can_claim_loss():
		return
	stage = Stage.LOST
	boss.final_mic_settings = false
	_release_lease()
	_unhook_interaction()
	_stop_resistance()
	_stop_mic()
	_audio_player.stop()
	_clear_subtitle()
	for node in view.get_children():
		node.hide()


func capture_entry() -> Dictionary:
	if not _entry_armed:
		return {}
	return {"completed_chaupais": 36, "completed_opening_dohas": 2, "next_chaupai_index": 36, "verse_fraction": 0.0}


func restore_entry(saved: Dictionary) -> void:
	if saved.is_empty():
		return
	boss.prayer.restore(int(saved.completed_chaupais))
	_begin_attempt(Stage.AWAIT_MOTHER_FRAMING)


func tick(delta: float) -> void:
	if stage in [Stage.INACTIVE, Stage.DEFEATED, Stage.LOST] or host.safe.state.meter_value(&"health") <= 0.0:
		return
	_hint_left = maxf(0.0, _hint_left - delta)
	if stage in [Stage.MOBILE_PRAYER, Stage.AWAIT_GRAB]:
		if not _inside(player.global_position):
			if not _outside:
				_outside = true
				_stop_resistance()
				_stop_mic()
			_update_hud("Return to the Central Hall")
			return
		if _outside:
			_outside = false
			_anchor_wait = 0.0
			boss.final_mic_settings = _can_use_prayer_settings()
	if _can_use_prayer_settings():
		# In mic mode resistance has the same visual cues without a competing audio source.
		if stage == Stage.MOBILE_PRAYER and boss.mic.enabled() and _audio_actor.playing:
			_audio_actor.stop()
			_flush_capture()
		boss.mic.update(delta, false)
		boss._update_mic_status()
	match stage:
		Stage.AWAIT_SAFE_CP12:
			_try_save()
		Stage.AWAIT_MOTHER_FRAMING:
			_try_mother()
		Stage.MOTHER_ILLUSION:
			_mother(delta)
		Stage.MOBILE_PRAYER:
			_mobile(delta)
		Stage.AWAIT_GRAB:
			_search_weak_anchor(delta)
		Stage.GRIP_ALIGN:
			_align(delta)
		Stage.LAUGHTER:
			_laughter(delta)
		Stage.GRIP_PRAYER, Stage.CLOSING_DOHA:
			_held_prayer(delta)
		Stage.DESTRUCTION:
			_destruction(delta)
	if stage != Stage.DEFEATED:
		_update_hud()


func _enter(next: Stage, elapsed := 0.0) -> void:
	stage = next
	stage_time = elapsed
	beat_index = -1
	boss.final_mic_settings = _can_use_prayer_settings()
	if not boss.final_mic_settings:
		var settings: Control = boss.hud.get_node("Microphone")
		if settings.visible:
			settings.hide()
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _can_use_prayer_settings() -> bool:
	return not _outside and stage in [Stage.MOBILE_PRAYER, Stage.GRIP_PRAYER, Stage.CLOSING_DOHA]


func _prayer_requested() -> bool:
	if boss.hud.get_node("Microphone").visible:
		return false
	if DisplayServer.get_name() != "headless" and not get_window().has_focus():
		return false
	return Input.is_action_pressed(Prayer.ACTION) or boss.mic.audible


func active_prayer_seconds() -> float:
	return (boss.prayer.completed - 36) * Prayer.VERSE_SECONDS + boss.prayer.elapsed + boss.prayer.doha_elapsed


func _try_save() -> void:
	if not player.is_on_floor() or not _standing_here() or not _held_fit():
		return
	if not boss.airborne.is_empty() or not boss.settling.is_empty() or not player.haveli_pull_velocity.is_zero_approx():
		return
	for body in boss.furniture:
		if body != interaction.carried_prop and not boss._settled(body):
			return
	for object in [boss.branch, host.safe.jungle.canister]:
		if is_instance_valid(object) and object != interaction.carried_prop \
				and _inside(object.global_position, 1.80) and not boss._settled(object):
			return
	_entry_armed = true
	var saved: bool = host.safe.jungle.checkpoint.activate(CP.CP12)
	_entry_armed = false
	if saved:
		_enter(Stage.AWAIT_MOTHER_FRAMING)


func _try_mother() -> void:
	if not player.is_on_floor() or not _standing_here() or not _held_fit():
		return
	var at := _mother_candidate()
	if not at.is_finite():
		return
	_place_actor(at)
	_mother_from = camera.global_basis
	_mother_towards = Basis.looking_at(_mother_focus(at) - camera.global_position, Vector3.UP)
	_acquire_lease()
	_enter(Stage.MOTHER_ILLUSION, _mother_elapsed)
	beat_index = _mother_beat
	if beat_index >= 0:
		_show_mother_form(stage_time)
		if beat_index == 1:
			_subtitle(MOTHER_LINE)
		elif beat_index == 2:
			_subtitle(RUTVIK_LINE)


func _mother_candidate() -> Vector3:
	var current := actor.global_position
	var distance := _flat(current - player.global_position).length()
	if distance >= 1.45 and distance <= 3.4 and _mother_clear(current):
		return current
	var feet := _floor_point(player.global_position)
	var facing := _flat(-camera.global_basis.z).normalized()
	for meters in [2.15, 2.55]:
		for sector in 16:
			var turn := (sector + 1) / 2.0
			var step := int(turn) * (1.0 if sector % 2 == 1 else -1.0)
			var point := feet + facing.rotated(Vector3.UP, step * TAU / 16.0) * float(meters)
			if _mother_clear(point):
				return point
	return Vector3.INF


func _mother_focus(at: Vector3) -> Vector3:
	return at + Vector3.UP * 1.45


func _mother_clear(at: Vector3) -> bool:
	var eye_at := camera.global_position
	var toward := (_mother_focus(at) - eye_at).normalized()
	var forward := -camera.global_basis.z
	var a := _flat(forward).normalized()
	var b := _flat(toward).normalized()
	if a.dot(b) < cos(deg_to_rad(60.0)) or absf(asin(forward.y) - asin(toward.y)) > deg_to_rad(20.0):
		return false
	return _actor_clear(at) and _ray(eye_at, _mother_focus(at)) and _held_fit(_mother_focus(at))


func _mother(delta: float) -> void:
	if not _standing_here() or not _actor_clear(actor.global_position) \
			or not _ray(camera.global_position, _mother_focus(actor.global_position)) \
			or not _held_fit(_mother_focus(actor.global_position)):
		_mother_elapsed = stage_time
		_mother_beat = beat_index
		_clear_subtitle()
		_release_lease()
		_enter(Stage.AWAIT_MOTHER_FRAMING)
		return
	_step_fixed(delta, 10.80)
	var basis := _mother_from.slerp(_mother_towards, smoothstep(0.0, 0.80, stage_time))
	_set_view_basis(basis)
	_show_mother_form(stage_time)
	_cross_beats(&"mother", MOTHER_BEATS)
	if stage_time >= 10.80:
		_clear_subtitle()
		actor.show()
		view.get_node("Mother").hide()
		_release_lease()
		_flush_capture()
		_enter(Stage.MOBILE_PRAYER)


func _show_mother_form(time: float) -> void:
	var mother: Node3D = view.get_node("Mother")
	mother.visible = time >= 0.40 and time < 9.50
	actor.visible = not mother.visible
	mother.scale = Vector3.ONE * lerpf(0.92, 1.0, smoothstep(0.4, 0.8, time))
	view.get_node("FaceEffects").visible = time >= 9.50


func _mobile(delta: float) -> void:
	_resistance_time += delta
	_resistance_effects()
	if boss.prayer.advance(delta, _prayer_requested(), 39) and boss.prayer.completed == 39:
		_stop_resistance()
		_stop_mic()
		_anchor_wait = 0.0
		_enter(Stage.AWAIT_GRAB)


func _resistance_effects() -> void:
	if _last_scream_verse != boss.prayer.completed:
		_last_scream_verse = boss.prayer.completed
		if not boss.mic.enabled():
			_play(_audio_actor, _scream, actor.global_position + Vector3.UP * THROAT)
	var cycle := fmod(_resistance_time, 4.0)
	var dip := smoothstep(0.0, 0.35, cycle) * (1.0 - smoothstep(0.70, 1.10, cycle))
	for light_name in ["Hall", "RearPassage"]:
		var light := wada.get_node_or_null("Lighting/" + light_name) as Light3D
		if light == null:
			continue
		if not _lamp_energy.has(light):
			_lamp_energy[light] = light.light_energy
		light.light_energy = _lamp_energy[light] * (1.0 - dip * 0.28)
	for body in boss.furniture:
		for child in body.get_children():
			var mesh := child as MeshInstance3D
			if mesh == null:
				continue
			if not _mesh_origins.has(mesh):
				_mesh_origins[mesh] = mesh.position
			mesh.position = _mesh_origins[mesh] + Vector3(sin(_resistance_time * 33.0) * 0.012 * dip, 0, 0)
	var mouth: Node3D = view.get_node("FaceEffects/Mouth")
	view.get_node("FaceEffects").show()
	mouth.scale.y = lerpf(0.42, 1.34, dip)


func _stop_resistance() -> void:
	for mesh in _mesh_origins:
		if is_instance_valid(mesh):
			mesh.position = _mesh_origins[mesh]
	_mesh_origins.clear()
	for light in _lamp_energy:
		if is_instance_valid(light):
			light.light_energy = _lamp_energy[light]
	_lamp_energy.clear()
	view.get_node("FaceEffects").hide()
	_audio_actor.stop()


func _search_weak_anchor(delta: float) -> void:
	_anchor_wait -= delta
	if _anchor_wait > 0.0:
		return
	_anchor_wait = 0.25
	if weak_anchor.is_finite() and _anchor_approachable(weak_anchor):
		return
	weak_anchor = Vector3.INF
	for local: Vector3 in WEAK_ANCHORS:
		var at := wada.to_global(local)
		if _anchor_approachable(at):
			weak_anchor = at
			break
	if not weak_anchor.is_finite():
		for meters in [2.0, 3.0]:
			for sector in 8:
				var local := WEAK_ANCHORS[0] + _bearing(sector * 2) * float(meters)
				var at := wada.to_global(local)
				if _anchor_approachable(at):
					weak_anchor = at
					break
			if weak_anchor.is_finite():
				break
	if weak_anchor.is_finite():
		_place_actor(weak_anchor)
		actor.scale.y = actor_basis.get_scale().y * 0.94


func _anchor_approachable(at: Vector3) -> bool:
	if not _actor_clear(at):
		return false
	var candidates: Array[Vector3] = []
	for sector in 16:
		var ray := wada.global_basis * _bearing(sector)
		var start := at + ray * MAX_GRIP
		var finish := at + ray * MIN_GRIP
		if _grip_clear(at, start, finish):
			candidates.append(start)
	if candidates.is_empty():
		return false
	var feet := _floor_point(player.global_position)
	for candidate in candidates:
		if _walk(feet, candidate):
			return true
	# A bounded ground-floor search connects the current stance to a clear entry bearing.
	return _connected_to_approach(feet, candidates)


func _connected_to_approach(start: Vector3, candidates: Array[Vector3]) -> bool:
	var local := wada.to_local(start)
	var key := Vector2i(roundi((local.x + 4.50) / 0.50), roundi((local.z - 4.90) / 0.50))
	var queue: Array[Vector2i] = []
	var seen: Dictionary[Vector2i, bool] = {}
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var next := key + Vector2i(dx, dz)
			var mark := _grid_point(next)
			if _walk(start, mark):
				queue.append(next)
				seen[next] = true
	var cursor := 0
	while cursor < queue.size() and cursor < 361:
		var node := queue[cursor]
		cursor += 1
		var world := _grid_point(node)
		for destination in candidates:
			if world.distance_to(destination) <= 0.72 and _walk(world, destination):
				return true
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var adjacent: Vector2i = node + direction
			if adjacent.x < 0 or adjacent.x >= 19 or adjacent.y < 0 or adjacent.y >= 19 or seen.has(adjacent):
				continue
			if _walk(world, _grid_point(adjacent)):
				seen[adjacent] = true
				queue.append(adjacent)
	return false


func _grid_point(point: Vector2i) -> Vector3:
	return wada.to_global(Vector3(-4.50 + point.x * 0.50, 0, 4.90 + point.y * 0.50))


func _encounter_action(action: StringName) -> bool:
	if action == &"interact" and stage == Stage.AWAIT_GRAB and not _outside and weak_anchor.is_finite():
		var throat := weak_anchor + Vector3.UP * THROAT
		var offset := throat - camera.global_position
		var direction := -camera.global_basis.z
		var depth := offset.dot(direction)
		if depth > 0.0 and depth <= 2.5 and (offset - direction * depth).length() <= 0.22:
			var pointed: Object = interaction._target(2.5)
			# Ordinary fixture interaction stays usable in a blocked Hall.
			if pointed == null or not pointed.has_method("interact"):
				try_grab()
				return true
	return _action_before.is_valid() and _action_before.call(action)


func try_grab() -> bool:
	if stage != Stage.AWAIT_GRAB or _outside or not weak_anchor.is_finite():
		return false
	if player.crouched or not player.is_on_floor() or not _standing_here():
		_show_hint("Stand on clear ground to grab")
		return false
	if is_instance_valid(interaction.carried_prop):
		_show_hint("Free your hands before grabbing")
		return false
	var throat := weak_anchor + Vector3.UP * THROAT
	var eye_vector := throat - camera.global_position
	var view_depth := eye_vector.dot(-camera.global_basis.z)
	var horizontal := _flat(player.global_position - weak_anchor)
	if horizontal.length() < MIN_GRIP - 0.002 or horizontal.length() > MAX_GRIP + 0.002 \
			or eye_vector.length() > EYE_RAY or view_depth <= 0.0 \
			or (eye_vector + camera.global_basis.z * view_depth).length() > 0.22:
		_show_hint("Face Bhakshi from grabbing distance")
		return false
	var finish := weak_anchor + horizontal.normalized() * MIN_GRIP
	finish.y = player.global_position.y
	if not _actor_clear(weak_anchor) or not _grip_clear(weak_anchor, player.global_position, finish):
		_show_hint("Find a clear approach to Bhakshi")
		return false
	_pose_start = player.global_position
	_pose_finish = finish
	_grip_basis = Basis.looking_at(throat - (finish + Vector3.UP * camera.position.y), Vector3.UP)
	_mother_from = camera.global_basis
	_place_actor(weak_anchor)
	_acquire_lease()
	_enter(Stage.GRIP_ALIGN)
	return true


func _align(delta: float) -> void:
	var next_time := minf(0.40, stage_time + delta)
	var next := _pose_start.lerp(_pose_finish, smoothstep(0.0, 0.40, next_time))
	if not _actor_clear(weak_anchor) or not _grip_clear(weak_anchor, player.global_position, next):
		_release_obstructed()
		return
	player.global_position = next
	player.force_update_transform()
	_set_view_basis(_mother_from.slerp(_grip_basis, smoothstep(0.0, 0.40, next_time)))
	_pose_grip(smoothstep(0.02, 0.40, next_time))
	_step_fixed(delta, 0.40)
	if stage_time >= 0.40:
		player.reset_physics_interpolation()
		if laughter_completed:
			_begin_held_prayer()
		else:
			_enter(Stage.LAUGHTER)
			_cross_beats(&"laughter", LAUGH_BEATS)


func _laughter(delta: float) -> void:
	if not _grip_valid():
		_release_obstructed()
		return
	_step_fixed(delta, 8.0)
	_cross_beats(&"laughter", LAUGH_BEATS)
	_visual_laugh(stage_time)
	if stage_time >= 8.0:
		laughter_completed = true
		_begin_held_prayer()


func _begin_held_prayer() -> void:
	_audio_actor.stop()
	_audio_player.stop()
	_flush_capture()
	_look_delta = Vector2.ZERO
	_set_view_basis(_grip_basis)
	player.encounter_look = _grip_look
	_enter(Stage.CLOSING_DOHA if boss.prayer.completed == 40 else Stage.GRIP_PRAYER)


func _held_prayer(delta: float) -> void:
	if not _grip_valid():
		_release_obstructed()
		return
	stage_time += delta
	_visual_laugh(stage_time)
	if stage == Stage.GRIP_PRAYER:
		if boss.prayer.advance(delta, _prayer_requested(), 40):
			_enter(Stage.CLOSING_DOHA)
	elif boss.prayer.advance_closing_doha(delta, _prayer_requested()):
		_stop_mic()
		player.encounter_look = _hold_look
		_enter(Stage.DESTRUCTION)
		_cross_beats(&"destruction", DESTRUCTION_BEATS)


func _release_obstructed() -> void:
	_audio_actor.stop()
	_audio_player.stop()
	_stop_mic()
	# Releasing is visual only. The capsule and eye must remain clear at this exact pose.
	if not _standing_here():
		if not _unsafe_release_logged:
			push_warning("B11.6 grip obstruction also covers Rutvik's current capsule or eye. CP12 Retry remains available.")
			_unsafe_release_logged = true
		_show_hint("Obstructed stance · Retry CP12")
		return
	_unsafe_release_logged = false
	view.get_node("RutvikGrip").hide()
	view.get_node("FaceEffects").hide()
	_release_lease()
	_show_hint("Grip released · Find a clear approach and press E")
	_anchor_wait = 0.0
	_enter(Stage.AWAIT_GRAB)


func _grip_valid() -> bool:
	return _actor_clear(weak_anchor) and _grip_clear(weak_anchor, player.global_position, player.global_position)


func _grip_look(motion: Vector2) -> void:
	_look_delta.x = clampf(_look_delta.x - motion.x * player.mouse_sensitivity, -deg_to_rad(12.0), deg_to_rad(12.0))
	_look_delta.y = clampf(_look_delta.y - motion.y * player.mouse_sensitivity, -deg_to_rad(8.0), deg_to_rad(8.0))
	var look := Basis(Vector3.UP, _look_delta.x) * _grip_basis * Basis(Vector3.RIGHT, _look_delta.y)
	_set_view_basis(look)


func _hold_look(_motion: Vector2) -> void:
	pass


func _set_view_basis(look: Basis) -> void:
	# Rotate in place around the eye. The actual capsule and camera origin do not translate.
	var angles := look.get_euler()
	player.global_basis = Basis(Vector3.UP, angles.y)
	camera.rotation = Vector3(angles.x, 0.0, 0.0)


func _acquire_lease() -> void:
	if controls_are_locked():
		return
	_lease = {"move": player.is_physics_processing(), "interact": interaction.is_physics_processing(),
		"state": host.safe.state.is_physics_processing(), "jungle": host.safe.jungle.is_processing_unhandled_key_input(),
		"look": player.encounter_look}
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	player.encounter_look = _hold_look
	interaction._pending_actions.clear()
	interaction.set_physics_process(false)
	host.safe.state.set_physics_process(false)
	host.safe.jungle.set_process_unhandled_key_input(false)


func _release_lease() -> void:
	if _lease.is_empty():
		return
	player.set_physics_process(_lease.move)
	player.encounter_look = _lease.look
	interaction._pending_actions.clear()
	interaction.set_physics_process(_lease.interact)
	host.safe.state.set_physics_process(_lease.state)
	host.safe.jungle.set_process_unhandled_key_input(_lease.jungle)
	_lease.clear()


func _destruction(delta: float) -> void:
	if controls_are_locked() and not _standing_here():
		_show_hint("Stand clear or Retry CP12")
		return
	_step_fixed(delta, 7.40)
	if stage_time < 2.35:
		_pose_grip(1.0 - smoothstep(1.80, 2.35, stage_time))
	else:
		view.get_node("RutvikGrip").hide()
	var kneel := smoothstep(2.35, 3.40, stage_time)
	actor.scale.y = actor_basis.get_scale().y * lerpf(0.94, 0.53, kneel)
	var face: Node3D = view.get_node("FaceEffects")
	face.scale.y = lerpf(0.94, 0.53, kneel)
	face.get_node("Mouth").scale.y = lerpf(0.64, 1.20, smoothstep(0.0, 0.75, stage_time))
	var cracks: Node3D = view.get_node("Cracks")
	cracks.scale.y = face.scale.y
	var fracture_growth := maxf(0.05, smoothstep(0.75, 1.80, stage_time))
	for crack: MeshInstance3D in cracks.get_children():
		crack.scale.y = fracture_growth
	if stage_time >= 4.30 and stage_time < 6.55:
		_ash_at(inverse_lerp(4.30, 6.55, stage_time))
	_cross_beats(&"destruction", DESTRUCTION_BEATS)
	if stage_time >= 7.40:
		_commit_defeat()


func _step_fixed(delta: float, duration: float) -> void:
	var step := minf(delta, maxf(0.0, duration - stage_time))
	stage_time = minf(duration, stage_time + step)
	if duration - stage_time < 0.000001:
		stage_time = duration
	fixed_seconds += step


func _cross_beats(sequence: StringName, times: Array) -> void:
	while beat_index + 1 < times.size() and stage_time + 0.000001 >= float(times[beat_index + 1]):
		beat_index += 1
		match sequence:
			&"mother":
				if beat_index == 1:
					_subtitle(MOTHER_LINE)
				elif beat_index == 2:
					_subtitle(RUTVIK_LINE)
				elif beat_index == 3:
					_clear_subtitle()
			&"laughter":
				if beat_index == 0:
					_play(_audio_player, _laugh_alone, camera.global_position)
				elif beat_index == 1:
					_play(_audio_player, _laugh_shared, camera.global_position)
					_play(_audio_actor, _laugh_shared, weak_anchor + Vector3.UP * THROAT)
				else:
					_audio_player.stop()
					_audio_actor.stop()
			&"destruction":
				match beat_index:
					1: view.get_node("Cracks").show()
					4: _play(_audio_actor, _scream, weak_anchor + Vector3.UP * 0.82)
					5:
						view.get_node("Ash").show()
						actor.hide()
						view.get_node("FaceEffects").hide()
					6: _silence()
					7: _release_lease()
		presentation_beat.emit(sequence, beat_index)


func _silence() -> void:
	_stop_resistance()
	_audio_player.stop()
	_stop_mic()
	view.get_node("Cracks").hide()
	view.get_node("Ash").hide()
	view.get_node("RutvikGrip").hide()
	actor.hide()
	var ambience: AudioStreamPlayer = host.safe.jungle.ambience
	if _ambience_prior == null:
		_ambience_prior = ambience.stream_paused
	ambience.stream_paused = true


func _commit_defeat() -> void:
	if stage in [Stage.DEFEATED, Stage.LOST] or not boss.prayer.closing_doha_completed \
			or host.safe.state.meter_value(&"health") <= host.safe.state.meter_bounds(&"health").x:
		return
	_release_lease()
	host.safe.jungle.checkpoint.lock_final_retry()
	_unhook_interaction()
	_enter(Stage.DEFEATED)
	boss.hud.get_node("Prayer").hide()
	host.safe.jungle.opening.objective.text = "Haveli · Bhakshi defeated"
	var holder := NodePath()
	if is_instance_valid(interaction.carried_prop):
		holder = wada.get_path_to(interaction.carried_prop)
	completion_payload = {
		"completed_chaupais": 40, "completed_opening_dohas": 2, "closing_doha_completed": true,
		"bhakshi_permanently_defeated": true, "curse_broken": true, "controls_restored": true,
		"attack_active": false, "force_active": false, "damage_pending": false, "prayer_active": false,
		"run": host.safe.state.snapshot(), "arena": boss.capture(),
		"player": {"pose": player.global_transform, "view": camera.rotation, "crouched": player.crouched, "held": holder},
	}
	final_confrontation_complete.emit(completion_payload.duplicate(true))


func _place_actor(point: Vector3) -> void:
	actor.global_basis = actor_basis
	actor.global_position = point
	var to := _floor_point(player.global_position)
	to.y = point.y
	if point.distance_squared_to(to) > 0.015:
		actor.look_at(to)
	view.global_transform = Transform3D(actor.global_basis.orthonormalized(), point)


func _pose_grip(weight: float) -> void:
	var hand: Node3D = view.get_node("RutvikGrip")
	hand.visible = weight > 0.001
	if not hand.visible:
		return
	var vector := _flat(weak_anchor - player.global_position).normalized()
	var start := player.global_position + vector * 0.22 + Vector3.UP * 1.34
	var throat := weak_anchor + Vector3.UP * THROAT
	var end := start.lerp(throat, weight)
	var segment := end - start
	var forearm: MeshInstance3D = hand.get_node("Forearm")
	forearm.global_transform = Transform3D(Basis.looking_at(segment, Vector3.UP).scaled_local(
		Vector3(1, 1, segment.length())), (start + end) * 0.5)
	var palm: MeshInstance3D = hand.get_node("Palm")
	palm.global_transform = Transform3D(Basis.looking_at(segment, Vector3.UP), end)


func _visual_laugh(time: float) -> void:
	var face: Node3D = view.get_node("FaceEffects")
	face.show()
	face.scale.y = 0.94
	face.get_node("Mouth").scale.y = 0.63 + 0.23 * sin(time * 12.0)


func _ash_at(progress: float) -> void:
	var batch: MultiMesh = view.get_node("Ash").multimesh
	for index in ASH_COUNT:
		var angle := index * 2.399963
		var radius := (0.12 + float(index % 7) * 0.019) + progress * 0.39
		var spread := Vector3(cos(angle) * radius, 0.18 + float(index % 13) * 0.052 + progress * 0.78, sin(angle) * radius)
		var scale_factor := maxf(0.025, 1.0 - smoothstep(0.40, 1.0, progress))
		batch.set_instance_transform(index, Transform3D(Basis(Vector3.UP, angle + progress).scaled(Vector3.ONE * scale_factor), spread))


func _play(sound: AudioStreamPlayer3D, clip: AudioStreamWAV, at: Vector3) -> void:
	sound.global_position = at
	sound.stream = clip
	sound.play()


func _subtitle(line: String) -> void:
	host.safe.subtitle.show_line(line)
	host.safe.subtitle.get_node("Timer").stop()


func _clear_subtitle() -> void:
	if host.safe.subtitle.text in [MOTHER_LINE, RUTVIK_LINE]:
		host.safe.subtitle.clear()


func _stop_mic() -> void:
	boss.mic.stop()
	boss.final_mic_settings = false
	boss._update_mic_status()
	var settings: Control = boss.hud.get_node("Microphone")
	if settings.visible:
		settings.hide()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _flush_capture() -> void:
	if boss.mic._capture != null:
		boss.mic._capture.clear_buffer()
	boss.mic.feed_level(-80.0, 0.0, true)


func _show_hint(message: String) -> void:
	_hint = message
	_hint_left = 1.25


func _update_hud(override_hint := "") -> void:
	var panel: Control = boss.hud.get_node("Prayer")
	panel.visible = stage in [Stage.AWAIT_SAFE_CP12, Stage.AWAIT_MOTHER_FRAMING, Stage.MOBILE_PRAYER,
		Stage.AWAIT_GRAB, Stage.GRIP_PRAYER, Stage.CLOSING_DOHA]
	if not panel.visible:
		return
	var rows := panel.get_node("Rows")
	var is_doha := stage == Stage.CLOSING_DOHA
	rows.get_node("Text").text = Prayer.CLOSING_DOHA if is_doha else boss.prayer.text(40)
	rows.get_node("Verse").max_value = Prayer.DOHA_SECONDS if is_doha else Prayer.VERSE_SECONDS
	rows.get_node("Verse").value = boss.prayer.doha_elapsed if is_doha else boss.prayer.elapsed
	rows.get_node("Overall").value = boss.prayer.completed + boss.prayer.elapsed / Prayer.VERSE_SECONDS
	var hint := "Hold R to recite   ·   Esc for microphone"
	match stage:
		Stage.AWAIT_SAFE_CP12: hint = "Checkpoint pending · Stand on clear ground"
		Stage.AWAIT_MOTHER_FRAMING: hint = "Look toward clear Hall space"
		Stage.AWAIT_GRAB:
			hint = "Approach Bhakshi and press E" if weak_anchor.is_finite() else "Find a clear approach · Move loose furniture or Retry CP12"
	if _hint_left > 0.0:
		hint = _hint
	if not override_hint.is_empty():
		hint = override_hint
	var count_text := "%d/40" % boss.prayer.completed
	if is_doha:
		count_text = "40/40 · Closing doha"
	rows.get_node("Status").text = count_text + " · " + hint


func _meter_changed(meter: StringName, value: float) -> void:
	if meter != &"health":
		return
	if owns_attempt() and stage != Stage.DEFEATED and value < _health_before \
			and not host.safe.jungle.checkpoint._busy:
		push_warning("B11.6 unexpected external health change. Prayer was preserved.")
	_health_before = value


func _held_fit(sight_end := Vector3.INF) -> bool:
	var held := interaction.carried_prop
	if not is_instance_valid(held):
		return true
	if not held.visible:
		return false
	var pose: Transform3D = held.get_node("Collision").global_transform
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = held.shape
	query.transform = pose
	query.collision_mask = held.saved_mask | player.collision_layer
	query.exclude = [held.get_rid()]
	if not _space().intersect_shape(query, 1).is_empty():
		return false
	var inv := pose.affine_inverse()
	var bounds: AABB = held.shape.get_debug_mesh().get_aabb()
	if bounds.grow(_camera_radius()).has_point(inv * camera.global_position):
		return false
	return not sight_end.is_finite() or bounds.intersects_segment(inv * camera.global_position, inv * sight_end) == null


func _standing_here() -> bool:
	# Respect the current stance at the checkpoint and during the mother shot.
	var feet := player.global_position
	if not _inside(feet) or not _floor_clear(feet):
		return false
	var center := feet + Vector3.UP * (player.capsule.position.y + 0.018)
	return _sweep(player.capsule.shape, center, center) and _eye_route(camera.global_position, camera.global_position)


func _grip_clear(at: Vector3, from: Vector3, to: Vector3) -> bool:
	if not _walk(from, to):
		return false
	var eye_from := from + Vector3.UP * player.standing_camera_height
	var eye_to := to + Vector3.UP * player.standing_camera_height
	var throat := at + Vector3.UP * THROAT
	var reach := _flat(at - to).normalized()
	return _eye_route(eye_from, eye_to) and _ray(eye_from, throat) and _ray(eye_to, throat) \
		and _sweep(arm_hull, to + reach * 0.22 + Vector3.UP * 1.34, throat)


func _walk(from: Vector3, to: Vector3) -> bool:
	if not _floor_clear(from) or not _floor_clear(to):
		return false
	var offset := Vector3.UP * (player.standing_collision_height + 0.018)
	return _sweep(player.standing_shape, from + offset, to + offset)


func _actor_clear(at: Vector3) -> bool:
	var center := at + Vector3.UP * 1.05
	return _floor_clear(at) and _sweep(actor_hull, center, center)


func _floor_clear(at: Vector3) -> bool:
	if not _inside(at, 0.045, 0.39):
		return false
	var hit := _space().intersect_ray(PhysicsRayQueryParameters3D.create(
		at + Vector3.UP * 0.11, at + Vector3.DOWN * 0.12, 1, [player.get_rid()]))
	return not hit.is_empty() and absf(hit.position.y - at.y) <= 0.04 and hit.normal.y > 0.97


func _inside(at: Vector3, elevation := 0.78, margin := 0.0) -> bool:
	var local := wada.to_local(at)
	return absf(local.x) <= 5.0 - margin and local.z >= 4.40 + margin and local.z <= 14.40 - margin \
		and absf(local.y) <= elevation


func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0, vector.z)


func _floor_point(point: Vector3) -> Vector3:
	return Vector3(point.x, wada.global_position.y, point.z)


func _bearing(index: int) -> Vector3:
	var angle := index * TAU / 16.0
	return Vector3(cos(angle), 0, sin(angle))


func _space() -> PhysicsDirectSpaceState3D:
	return wada.get_world_3d().direct_space_state


func _ray(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [player.get_rid()])
	query.hit_from_inside = true
	return _space().intersect_ray(query).is_empty()


func _sweep(shape: Shape3D, start: Vector3, finish: Vector3) -> bool:
	var query := Path.query_for(player, shape)
	query.collision_mask = 1
	query.transform.basis = wada.global_basis
	return Path.sweep(_space(), query, PackedVector3Array([start, finish])).clear


func _camera_radius() -> float:
	var size := camera.get_viewport().get_visible_rect().size
	var signature := Vector4(size.x, size.y, camera.fov, camera.near)
	if _camera_signature != signature:
		_camera_signature = signature
		_camera_hull.radius = maxf(0.10, Path.camera_envelope(camera).radius)
	return _camera_hull.radius


func _eye_route(from: Vector3, to: Vector3) -> bool:
	_camera_radius()
	return _sweep(_camera_hull, from, to)


func _unhook_interaction() -> void:
	if interaction.encounter_action == _encounter_action:
		interaction.encounter_action = _action_before


func reset() -> void:
	if not owns_attempt():
		return
	_release_lease()
	_unhook_interaction()
	_clear_subtitle()
	_stop_mic()
	_stop_resistance()
	_audio_player.stop()
	if _ambience_prior != null:
		host.safe.jungle.ambience.stream_paused = _ambience_prior
		_ambience_prior = null
	host.safe.jungle.final_debug_blocked = false
	if is_instance_valid(actor):
		actor.global_basis = actor_basis
		actor.show()
	for node in view.get_children():
		node.hide()
	view.get_node("FaceEffects").scale = Vector3.ONE
	view.get_node("Cracks").scale = Vector3.ONE
	boss.hud.get_node("Prayer/Rows/Verse").max_value = Prayer.VERSE_SECONDS
	stage = Stage.INACTIVE
	stage_time = 0.0
	fixed_seconds = 0.0
	beat_index = -1
	laughter_completed = false
	weak_anchor = Vector3.INF
	completion_payload.clear()
	_mother_elapsed = 0.0
	_mother_beat = -1
	_outside = false
	_anchor_wait = 0.0
	_hint_left = 0.0
	_unsafe_release_logged = false
	_resistance_time = 0.0
	_last_scream_verse = -1


func _exit_tree() -> void:
	# Explicit route teardown calls reset before freeing. This covers direct scene removal.
	if owns_attempt() and is_instance_valid(boss) and is_instance_valid(player):
		reset()
