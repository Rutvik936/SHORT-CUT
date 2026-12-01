extends Node3D

const Audio := preload("res://scripts/chapters/haveli_audio.gd")

enum Event { NONE = -1, FOOTSTEPS, DOOR_SLAM, SILHOUETTE, MOVING_OBJECT, FLICKER }

const SPACING := 8.0
const DURATIONS := [2.0, 0.6, 1.2, 1.4, 2.0]
const REAR_PASSAGE := Rect2(-4.55, 15.0, 9.1, 4.3)
const CENTRAL_HALL := Rect2(-4.75, 4.65, 9.5, 9.5)
const EAST_GALLERY := Rect2(5.52, 9.50, 1.50, 3.0)
const STORAGE := Rect2(5.55, 14.95, 5.87, 4.37)
const UPPER_CORRIDOR := Rect2(-3.2, 14.87, 6.4, 1.47)

var host
var occurred: Dictionary[int, bool] = {}
var current := Event.NONE
var elapsed := 0.0
var rest_left := 0.0
var deferred_inspection := ""
var sound: AudioStreamPlayer3D
var footstep: AudioStreamWAV
var slam: AudioStreamWAV
var scrape: AudioStreamWAV
var silhouette: Node3D
var object_start: Vector3
var silhouette_bounds := BoxShape3D.new()


func build(exploration) -> void:
	host = exploration
	sound = AudioStreamPlayer3D.new()
	sound.name = "HaveliCue"
	sound.max_distance = 12.0
	sound.volume_db = -8.0
	add_child(sound)
	footstep = Audio.cue(2.0, [0.10, 0.67, 1.40], 67.0, 28.0, 12)
	slam = Audio.cue(0.6, [0.03], 88.0, 14.0, 31)
	scrape = Audio.cue(1.4, [0.03, 0.25, 0.48, 0.8], 53.0, 16.0, 45)
	object_start = host.sliding_object.position
	silhouette = Node3D.new()
	silhouette.name = "BhakshiSilhouette"
	silhouette.position = Vector3(-6.18, 3.50, 11.0)
	silhouette.rotation.y = PI / 2.0
	add_child(silhouette)
	silhouette_bounds.size = Vector3(0.88, 1.98, 0.88)
	var shadow := StandardMaterial3D.new()
	shadow.albedo_color = Color(0.066, 0.052, 0.074)
	shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var source: Node3D = host.safe.finale.ghost.ghost
	for original: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		var visual := MeshInstance3D.new()
		visual.name = original.name
		visual.mesh = original.mesh
		visual.material_override = shadow
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.transform = source.global_transform.affine_inverse() * original.global_transform
		silhouette.add_child(visual, true)
	silhouette.hide()


func playing() -> bool:
	return current != Event.NONE


func defer_inspection(description: String) -> void:
	deferred_inspection = description


func reset_attempt() -> void:
	occurred.clear()
	current = Event.NONE
	elapsed = 0.0
	rest_left = 0.0
	deferred_inspection = ""
	sound.stop()
	silhouette.hide()
	host.sliding_object.position = object_start


func tick(delta: float, local: Vector3) -> void:
	if playing():
		_tick_event(delta)
		return
	rest_left = maxf(0.0, rest_left - delta)
	if not deferred_inspection.is_empty() and host.can_present_inspection() \
			and host._subtitle_idle() and not host.first_lighter_queued:
		host.safe.subtitle.show_line(deferred_inspection)
		deferred_inspection = ""
	if rest_left > 0.0 or not host.can_start_event() or not host.player.is_on_floor():
		return
	var plan := Vector2(local.x, local.z)
	if absf(local.y) < 0.25:
		if not occurred.has(Event.FOOTSTEPS) and REAR_PASSAGE.has_point(plan):
			_start(Event.FOOTSTEPS)
		elif not occurred.has(Event.DOOR_SLAM) and CENTRAL_HALL.has_point(plan) \
				and host.bedroom_door.open and host.bedroom_door.can_close():
			_start(Event.DOOR_SLAM)
		elif not occurred.has(Event.MOVING_OBJECT) and STORAGE.has_point(plan):
			_start(Event.MOVING_OBJECT)
	elif absf(local.y - 3.5) < 0.25:
		if not occurred.has(Event.SILHOUETTE) and EAST_GALLERY.has_point(plan) and _silhouette_clear():
			_start(Event.SILHOUETTE)
		elif not occurred.has(Event.FLICKER) and UPPER_CORRIDOR.has_point(plan) and host.emits_light():
			_start(Event.FLICKER)


func _silhouette_clear() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = silhouette_bounds
	query.transform = Transform3D(Basis.IDENTITY, silhouette.global_position + Vector3.UP * 1.05)
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _start(event: Event) -> void:
	current = event
	occurred[event] = true
	elapsed = 0.0
	match event:
		Event.FOOTSTEPS:
			var behind: Vector3 = host.player.global_position + host.player.global_basis.z * 1.7
			var local: Vector3 = host.wada.to_local(behind)
			local = Vector3(clampf(local.x, -4.45, 4.45), 0.19, clampf(local.z, 14.99, 19.46))
			_play(footstep, host.wada.to_global(local))
		Event.DOOR_SLAM:
			host.bedroom_door.set_open(false, 0.16)
			_play(slam, host.bedroom_door.global_position + Vector3.UP)
		Event.SILHOUETTE:
			silhouette.show()
		Event.MOVING_OBJECT:
			_play(scrape, host.sliding_object.global_position)
		Event.FLICKER:
			host.set_interference(true)


func _tick_event(delta: float) -> void:
	elapsed += delta
	var duration: float = DURATIONS[current]
	var ended := elapsed >= duration - 0.00001
	if current == Event.MOVING_OBJECT:
		var progress := clampf(elapsed / duration, 0.0, 1.0)
		host.sliding_object.position = object_start + Vector3(-0.38, 0, -0.07) * smoothstep(0.0, 1.0, progress)
	elif current == Event.FLICKER:
		host.set_interference(not ended and floori(elapsed * 8.0) % 3 != 2)
	if ended:
		silhouette.hide()
		sound.stop()
		current = Event.NONE
		rest_left = SPACING


func _play(clip: AudioStreamWAV, at: Vector3) -> void:
	sound.global_position = at
	sound.stream = clip
	sound.play()
