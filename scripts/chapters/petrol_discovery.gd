extends AnimationPlayer

const EMPTY_LINE := "Shit yaar! Petrol khatam ho gaya."
const LIGHT_LINE := "Arey... waha pe light dikh rahi hai. Jaake dekhta hoon, shayad koi madad mil jaaye."

# Both clips animate these channels. Keep the sightline relative to the actual
# stopping pose so braking early or arriving off-centre doesn't change the cue.
var pitch := 0.0
var glance := 0.0
var press := 0.0
var rock := 0.0
var lean_in := 0.0
var turn := 0.0
var release := 0.0
var step_off := 0.0
var elapsed := 0.0
var running := false
var _start_view: Vector3
var _seated: Vector3
var _exit := Vector3.INF
var _lamp_start: Transform3D
var _prompt_visible: bool
var _objective_visible: bool
var _sputter_volume: float
var _spectator: DevSpectatorCamera

@onready var jungle = get_parent()
@onready var chapter = jungle.get_parent()
@onready var rider = $"../../Motorcycle/Rider"
@onready var bike = $"../../Motorcycle"
@onready var player = $"../../Player"
@onready var interaction = player.interaction
@onready var eye: Camera3D = player.camera

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Compile the clearing and close-up Compatibility variants during loading.
	# The one-frame viewports share the world, never the player's camera.
	_prime_view(jungle.to_global(Vector3(0, 1.405, -401.4)), jungle.get_node("Jeep").global_position + Vector3.UP)
	_prime_view(bike.to_global(Vector3(0, 1.405, 0.16)), bike.to_global(Vector3(0, 0.92, -0.24)))

func _prime_view(at: Vector3, target: Vector3) -> void:
	var preview := SubViewport.new()
	preview.size = Vector2i(64, 36)
	preview.render_target_update_mode = SubViewport.UPDATE_ONCE
	preview.world_3d = jungle.get_world_3d()
	add_child(preview)
	var view := Camera3D.new()
	preview.add_child(view)
	view.fov = eye.fov
	view.global_position = at
	view.look_at(target)
	RenderingServer.frame_post_draw.connect(preview.queue_free, CONNECT_ONE_SHOT)

func begin() -> void:
	running = true
	elapsed = 0.0
	turn = 0.0
	release = 0.0
	step_off = 0.0
	_exit = Vector3.INF
	_start_view = eye.rotation
	_seated = eye.position
	_lamp_start = chapter.tapri.headlight.transform
	_prompt_visible = interaction.prompt.visible
	_objective_visible = chapter.objective.visible
	_sputter_volume = jungle.sputter.volume_db
	bike.petrol_check = true
	for child in chapter.get_children():
		if child is DevSpectatorCamera and child.is_processing_unhandled_input():
			_spectator = child
			_spectator.set_process_unhandled_input(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	interaction.set_physics_process(false)
	interaction._pending_actions.clear()
	interaction.prompt.hide()
	chapter.objective.hide()
	chapter.get_node("HUD/OptionalSubtitle").clear()
	if jungle.sputter.stream:
		jungle.sputter.play()
	play(&"PetrolCheck")
	advance(0.0)

func tick(delta: float) -> void:
	var last := elapsed
	elapsed = minf(elapsed + delta, 12.0)
	if last < 7.0 and elapsed >= 7.0:
		play(&"LightDiscovery")
		press = 0.0
		advance(elapsed - 7.0)
	else:
		advance(elapsed - last)
	if last < 2.27 and elapsed >= 2.27 and jungle.sputter.stream:
		jungle.sputter.pitch_scale = 0.84
		jungle.sputter.play(0.22)
	if elapsed >= 2.94 and elapsed < 3.5:
		jungle.sputter.volume_db = _sputter_volume - 48.0 * smoothstep(2.94, 3.36, elapsed)
	if last < 3.5 and elapsed >= 3.5:
		jungle.sputter.stop()
	if last < 5.18 and elapsed >= 5.18:
		jungle._subtitle(EMPTY_LINE)
	if last < 7.92 and elapsed >= 7.92:
		jungle._subtitle(LIGHT_LINE)
	if last < 10.5 and elapsed >= 10.5:
		# Validate the regular capsule sweep before moving the rider off the seat.
		for marker in bike.exits.get_children():
			_exit = interaction.vehicle_exit_at(marker.global_position)
			if _exit.is_finite():
				break
	_pose()
	if elapsed >= 12.0:
		if _exit.is_finite():
			bike._try_leave()
		finish()

func _pose() -> void:
	var tilt := clampf(rock, -0.145, 0.145)
	var stepping := clampf(step_off, 0.0, 1.0) if _exit.is_finite() else 0.0
	var yaw_weight := clampf(turn, 0.0, 1.0)
	var swing := sin(PI * stepping)
	# Visual pivot is on the tyre contact line. The physics capsule stays upright.
	bike.get_node("Visuals").rotation.z = tilt
	chapter.tapri.headlight.transform = _lamp_start.rotated(Vector3.BACK, tilt)
	rider.ignition = clampf(press, 0.0, 1.0)
	rider.release = clampf(release, 0.0, 1.0)
	if stepping > 0.0:
		bike.ride_pose.position = bike.to_local(_exit) * stepping
		bike._sync_player()
	var seat := _seated + Vector3(-tilt * 0.66 - 0.084 * yaw_weight, -lean_in * 0.48, -lean_in)
	eye.position = seat.lerp(interaction._standing_eye, stepping)
	eye.position.y += swing * 0.078
	var to_jeep: Vector3 = player.to_local(jungle.jeep.global_position + Vector3(1.37, 0.88, 0)) - eye.position
	var yaw := atan2(-to_jeep.x, -to_jeep.z)
	var nod := 0.006 * sin(elapsed * 5.6) * (1.0 - stepping)
	var target := Vector3(pitch + nod, glance + yaw * yaw_weight, tilt * 0.42 * (1.0 - stepping) + swing * 0.032)
	var ease := smoothstep(0.0, 1.15, elapsed)
	eye.rotation = Vector3(lerpf(_start_view.x, target.x, ease), lerp_angle(_start_view.y, target.y, ease), lerpf(_start_view.z, target.z, ease))

func finish() -> void:
	if not running:
		return
	stop(true)
	running = false
	if is_instance_valid(_spectator):
		_spectator.set_process_unhandled_input(true)
		_spectator = null
	bike.petrol_check = false
	bike.ride_pose.position = Vector3.ZERO
	rider.release = 0.0
	rider.ignition = 0.0
	if bike.mode != bike.Mode.PARKED:
		bike.get_node("Visuals").rotation.z = 0.0
		eye.position = _seated
		bike._sync_player()
	eye.rotation.z = 0.0
	chapter.tapri.headlight.transform = _lamp_start
	jungle.sputter.stop()
	jungle.sputter.pitch_scale = 1.0
	jungle.sputter.volume_db = _sputter_volume
	chapter.get_node("HUD/OptionalSubtitle").clear()
	interaction.prompt.visible = _prompt_visible
	chapter.objective.visible = _objective_visible
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)
	interaction.set_physics_process(true)
