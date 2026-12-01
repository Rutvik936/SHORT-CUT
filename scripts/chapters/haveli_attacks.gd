extends Node3D

const Audio := preload("res://scripts/chapters/haveli_audio.gd")
const State := preload("res://scripts/state/run_state.gd")
const Cues := preload("res://scripts/chapters/haveli_events.gd")

enum Attack { NONE = -1, SHADOW, TIMBER }
const HALL := Rect2(-2.9, 6.6, 5.8, 5.5)
const PASSAGE := Rect2(-3.0, 16.2, 6.0, 1.9)
const SHADOW_RADIUS := 1.25
const TIMBER_HALF_SIZE := Vector2(0.75, 1.25)
const WARNINGS := [1.6, 2.0]
const DAMAGE := [Vector2(10, 8), Vector2(8, 6)]
const ATTACK_SPACING := 20.0
const APPARITION_LAYER := 16

var host
var current := Attack.NONE
var resolved: Dictionary[int, bool] = {}
var elapsed := 0.0
var ready_in := 0.0
var cue_gap := 0.0
var impact := Vector2.ZERO
var keys: Array[Key] = []
var warning: Label
var sound: AudioStreamPlayer3D
var shadow_cue: AudioStreamWAV
var timber_cue: AudioStreamWAV
var circle: MeshInstance3D
var strip: MeshInstance3D
var timber: MeshInstance3D
var apparition: Node3D
var target: Area3D


func build(exploration) -> void:
	host = exploration
	sound = AudioStreamPlayer3D.new()
	sound.volume_db = -9.0
	sound.max_distance = 12.0
	add_child(sound)
	shadow_cue = Audio.cue(1.45, [0.04, 0.8], 55.0, 11.0, 81)
	timber_cue = Audio.cue(1.8, [0.04, 0.37, 0.9], 78.0, 14.0, 83)
	var mesh := CylinderMesh.new()
	mesh.top_radius = SHADOW_RADIUS
	mesh.bottom_radius = SHADOW_RADIUS
	mesh.height = 0.016
	mesh.radial_segments = 32
	circle = _visual(mesh, Color(0.73, 0.33, 0.16, 0.48))
	var patch := BoxMesh.new()
	patch.size = Vector3(TIMBER_HALF_SIZE.x * 2.0, 0.016, TIMBER_HALF_SIZE.y * 2.0)
	strip = _visual(patch, Color(0.78, 0.43, 0.18, 0.52))
	var beam := BoxMesh.new()
	beam.size = Vector3(1.40, 0.17, 0.22)
	timber = _visual(beam, Color(0.36, 0.21, 0.13, 1.0))
	apparition = host.events.silhouette.duplicate(0)
	apparition.name = "ShadowStrikeApparition"
	apparition.rotation = Vector3.ZERO
	add_child(apparition)
	target = Area3D.new()
	target.collision_layer = 0
	target.collision_mask = 0
	target.monitoring = false
	apparition.add_child(target)
	host._box_shape(target, Vector3.UP, Vector3(0.86, 1.92, 0.86))
	var canvas := CanvasLayer.new()
	canvas.layer = 14
	add_child(canvas)
	warning = Label.new()
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warning.add_theme_constant_override("outline_size", 6)
	warning.add_theme_font_size_override("font_size", 26)
	canvas.add_child(warning)
	warning.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	warning.grow_horizontal = Control.GROW_DIRECTION_BOTH
	warning.offset_top = 44
	reset_attempt()


func _visual(mesh: Mesh, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	return visual


func playing() -> bool:
	return current != Attack.NONE


func capture() -> Dictionary:
	return {"resolved": resolved.duplicate(), "ready_in": ready_in, "cue_gap": cue_gap}


func reset_attempt(saved: Dictionary = {}) -> void:
	_clear_presentation()
	resolved.clear()
	resolved.merge(saved.get("resolved", {}))
	ready_in = maxf(Cues.SPACING, saved.get("ready_in", 0.0)) if not saved.is_empty() else 0.0
	cue_gap = saved.get("cue_gap", 0.0)
	keys.clear()


func cancel() -> void:
	if playing():
		_end(false)


func tick(delta: float, local: Vector3, enabled: bool, reading: bool, completing: bool) -> void:
	ready_in = maxf(0.0, ready_in - delta)
	cue_gap = maxf(0.0, cue_gap - delta)
	if not enabled:
		keys.clear()
		return
	if reading or completing:
		keys.clear()
		cancel()
		return
	_use_items()
	if playing():
		if not host._subtitle_idle() or host.interaction_quiet_left > 0.0:
			cancel()
			return
		elapsed += delta
		var duration: float = WARNINGS[current]
		if current == Attack.TIMBER:
			timber.position.z = impact.y + lerpf(-1.25, 1.25, clampf(elapsed / duration, 0, 1))
		if elapsed + 0.00001 >= duration:
			_resolve(local)
		return
	if ready_in > 0.0 or host.events.playing() or host.events.rest_left > 0.0 \
			or not host.can_start_event() or absf(local.y) > 0.23 or not host.player.is_on_floor():
		return
	var plan := Vector2(local.x, local.z)
	if HALL.has_point(plan) and not resolved.has(Attack.SHADOW):
		_start(Attack.SHADOW, plan)
	elif PASSAGE.has_point(plan) and not resolved.has(Attack.TIMBER):
		_start(Attack.TIMBER, plan)


func _start(kind: Attack, plan: Vector2) -> void:
	current = kind
	elapsed = 0.0
	impact = plan
	var at := Vector3(plan.x, 0.025, plan.y)
	sound.position = at
	if kind == Attack.SHADOW:
		circle.position = at
		circle.show()
		apparition.position = at + Vector3(2.0 if plan.x < 0.0 else -2.0, 0, 0)
		apparition.look_at(to_global(at), Vector3.UP)
		apparition.show()
		target.collision_layer = APPARITION_LAYER
		warning.text = "Shadow strike · Leave the marked area"
		sound.stream = shadow_cue
	else:
		strip.position = at
		strip.show()
		timber.position = at + Vector3(0, 0.09, -1.25)
		timber.show()
		warning.text = "Sliding timber · Leave the marked area"
		sound.stream = timber_cue
	warning.show()
	sound.play()


func _resolve(local: Vector3) -> void:
	var offset := Vector2(local.x, local.z) - impact
	var in_mark := offset.length_squared() <= SHADOW_RADIUS * SHADOW_RADIUS if current == Attack.SHADOW \
		else absf(offset.x) <= TIMBER_HALF_SIZE.x and absf(offset.y) <= TIMBER_HALF_SIZE.y
	var values: Vector2 = DAMAGE[current]
	_end(true)
	if in_mark and local.y > -0.25 and local.y < 0.75:
		host.safe.state.apply_damage(values.x, true)
		host.safe.state.change_meter(&"fear", values.y)


func _use_items() -> void:
	for key in keys:
		if is_instance_valid(host.safe.interaction.carried_prop) or host.player.encounter_motion_locked:
			continue
		if key == KEY_V:
			host.safe.state.apply_vibhuti()
		elif key == KEY_B:
			if _aim_hits_apparition():
				if host.safe.state.throw_vibhuti():
					_end(true)
			else:
				host.safe.state.consume_item(State.VIBHUTI)
	keys.clear()


func _aim_hits_apparition() -> bool:
	if current != Attack.SHADOW or not apparition.visible:
		return false
	var camera: Camera3D = host.camera
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position,
		camera.global_position - camera.global_basis.z * 10.0, 1 | APPARITION_LAYER, [host.player.get_rid()])
	ray.collide_with_areas = true
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == target


func _end(consumed: bool) -> void:
	if consumed:
		resolved[current] = true
	_clear_presentation()
	ready_in = ATTACK_SPACING
	cue_gap = Cues.SPACING


func _clear_presentation() -> void:
	current = Attack.NONE
	circle.hide()
	strip.hide()
	timber.hide()
	apparition.hide()
	target.collision_layer = 0
	warning.hide()
	sound.stop()
