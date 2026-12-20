extends "res://scripts/traffic/accident_event.gd"
## Production-only animation. The existing dialogue, Karma choices and confrontation follow the shot.

const ExistingAudio := preload("res://scripts/chapters/haveli_audio.gd")
const BIKE_LIFT_SECONDS := 2.0

@onready var movie: AnimationPlayer = $AnimationPlayer
@onready var shot_car: Node3D = $Rig/Car
@onready var shot_bike: Node3D = $Rig/Bullet
@onready var shot_eye: Node3D = $Rig/Eye

var driver_rig: Skeleton3D
var driver_model: Node3D
var started := false
var cinematic_active := false
var cinematic_finished := false
var _previous_x := INF
var _threshold: Marker3D
var _hud_layers: Array[CanvasLayer] = []
var _hud_visibility: Array[bool] = []
var _bike_offset := Vector3.ZERO
var _eye_offset := Vector3.ZERO
var _eye_basis := Quaternion.IDENTITY
var _entry_speed_delta := 0.0
var _camera_local: Transform3D
var _car_layer := 1
var _car_mask := 1
var _spectator: Node
var _bike_lift_elapsed := 0.0


func prepare_movie(threshold: Marker3D, layers: Array[CanvasLayer]) -> void:
	_threshold = threshold
	_hud_layers = layers
	var spot := _shop_root.get_node("RearAlley/ParkingPosition") as Marker3D
	_sedan.global_position = spot.global_position
	_sedan.global_rotation = Vector3.ZERO
	for engine: AudioStreamPlayer3D in [$Rig/Car/Engine, $Rig/Bullet/Engine]:
		var clip := engine.stream.duplicate() as AudioStreamWAV
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		engine.stream = clip


func _physics_process(delta: float) -> void:
	if not started:
		_check_crossing()
		return
	if cinematic_active:
		movie.advance(delta)
		_apply_shot()
		if not movie.is_playing():
			_finish_movie()
		return
	if state==State.CONFRONT or (state==State.COMPLETE and _driver_returning):
		_pose_driver()
	_update_bike_lift(delta)
	# Never run the legacy cruising, impact, oncoming blocker or camera-shake stages here.
	match state:
		State.DIALOGUE:
			_step_dialogue(delta)
		State.KARMA_INTRO:
			_step_karma_intro(delta)
		State.IGNORE_CLEAR:
			_step_ignore_clear(delta)
		State.CONFRONT:
			_step_confront(delta)
	if _sedan_departing:
		_drive_car_away(delta)


func _update_bike_lift(delta: float) -> void:
	var interaction = player.interaction
	if (not bike.fallen or state == State.CHOICE_WAIT or not interaction.is_physics_processing()
			or interaction.has_vehicle() or interaction.is_hiding() or interaction.carried_prop != null
			or not Input.is_action_pressed(&"interact") or interaction._target(-1.0, true) != bike):
		_bike_lift_elapsed = 0.0
		return
	_bike_lift_elapsed += delta
	if _bike_lift_elapsed >= BIKE_LIFT_SECONDS - 0.00001:
		bike.get_node("Visuals").rotation.z = 0.0
		bike.fallen = false
		_bike_lift_elapsed = 0.0


func _check_crossing() -> void:
	if _threshold == null or bike == null:
		return
	var at := bike.global_position
	var crossed := _previous_x > _threshold.global_position.x and at.x <= _threshold.global_position.x
	_previous_x = at.x
	if (crossed and bike.mode == bike.Mode.RIDING and player.interaction.vehicle == bike
			and bike.velocity.x < -0.2 and absf(at.z - _threshold.global_position.z) < 2.8):
		_start_movie()


func _start_movie() -> void:
	started = true
	cinematic_active = true
	var camera: Camera3D = player.camera
	_camera_local = camera.transform
	var real_eye := camera.global_transform
	var real_bike := bike.global_position
	var real_speed := -bike.velocity.x
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	player.interaction.set_physics_process(false)
	player.interaction._pending_actions.clear()
	bike.set_physics_process(false)
	bike.velocity = Vector3.ZERO
	if bike._engine_audio != null:
		bike._engine_audio.stop()
	_spectator = get_parent().get_node_or_null("DevSpectatorCamera")
	if _spectator != null:
		_spectator.set_process_unhandled_input(false)
	_hud_visibility.clear()
	for layer in _hud_layers:
		_hud_visibility.append(layer.visible)
		layer.hide()
	_car_layer = _sedan.collision_layer
	_car_mask = _sedan.collision_mask
	_sedan.collision_layer = 0
	_sedan.collision_mask = 0
	movie.play(&"rear_impact")
	movie.advance(0.0)
	_bike_offset = real_bike - shot_bike.global_position
	_eye_offset = real_eye.origin - shot_eye.global_position
	_eye_basis = real_eye.basis.get_rotation_quaternion()
	_entry_speed_delta = clampf(real_speed - 2.65, -2.65, 5.0)
	_apply_shot()


func _apply_shot() -> void:
	var time := movie.current_animation_position if movie.is_playing() else 10.0
	var blend := smoothstep(0.0, 1.0, time)
	var initial: float = clampf(time, 0.0, 1.0)
	var speed_correction := Vector3.LEFT * (_entry_speed_delta * initial * pow(1.0 - initial, 2.0))
	var previous_car := _sedan.global_position
	_sedan.global_position = shot_car.global_position
	_sedan.global_rotation = shot_car.global_rotation
	_spin_wheels(previous_car.distance_to(_sedan.global_position) * 0.55)
	bike.global_position = shot_bike.global_position + _bike_offset * (1.0 - blend) + speed_correction
	bike.global_rotation = Vector3(0.0, shot_bike.global_rotation.y, 0.0)
	bike.get_node("Visuals").rotation.z = shot_bike.global_rotation.z
	var camera: Camera3D = player.camera
	var eye_at := shot_eye.global_position + _eye_offset * (1.0 - blend) + speed_correction
	var eye_rotation := _eye_basis.slerp(shot_eye.global_basis.get_rotation_quaternion(), blend)
	player.global_position = eye_at - Vector3.UP * _camera_local.origin.y
	player.global_rotation = Vector3(0.0, shot_eye.global_rotation.y, 0.0)
	camera.global_transform = Transform3D(Basis(eye_rotation), eye_at)


func _finish_movie() -> void:
	cinematic_active = false
	cinematic_finished = true
	player.camera.transform = _camera_local
	player.interaction.detach_for_checkpoint()
	player.camera.rotation = Vector3.ZERO
	player.global_rotation = Vector3(0.0, shot_eye.global_rotation.y, 0.0)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	bike.mode = bike.Mode.PARKED
	bike._operator = null
	bike._speed = 0.0
	bike.velocity = Vector3.ZERO
	bike.fallen = true
	bike.engine_running = false
	bike.reset_physics_interpolation()
	_sedan.collision_layer = _car_layer
	_sedan.collision_mask = _car_mask
	for sound in [$Rig/Car/Engine, $Rig/Bullet/Engine, $Rig/Eye/Breath]:
		sound.stop()
	for i in _hud_layers.size():
		_hud_layers[i].visible = _hud_visibility[i]
	if _spectator != null:
		_spectator.set_process_unhandled_input(true)
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)
	player.interaction.set_physics_process(true)
	player.interaction.punch_blocked = true
	bike.set_physics_process(true)
	state = State.DIALOGUE
	_state_timer = 0.0
	_driver.show()
	_say("Abe! Dekh ke nahi chala sakta kya?")


func _drive_car_away(delta: float) -> void:
	# Follow the road into the main branch after the existing dialogue choices.
	_sedan_speed = move_toward(_sedan_speed, 4.6, 2.5 * delta)
	var at := _sedan.global_position
	at.x -= _sedan_speed * delta
	var t := smoothstep(-477.0 + 216.36, -516.0 + 216.36, at.x)
	var z := lerpf(18.34, 38.7, t)
	_sedan.global_rotation.y = atan2(at.z - z, at.x - _sedan.global_position.x)
	at.z = z
	_sedan.global_position = at
	_spin_wheels(_sedan_speed * delta)
	if at.x < -455.0 and player.global_position.distance_to(at) > 110.0:
		_sedan.queue_free()
		_sedan_departing = false


func _movie_bullet_engine() -> void:
	$Rig/Bullet/Engine.play()


func _movie_car_engine() -> void:
	$Rig/Car/Engine.play()


func _movie_tyres() -> void:
	$Rig/Car/Tyres.play()


func _movie_impact() -> void:
	$Rig/Bullet/Impact.play()


func _movie_scrape() -> void:
	$Rig/Bullet/Scrape.play()


func _movie_ground() -> void:
	$Rig/Bullet/Ground.play()
	$Rig/Bullet/Engine.stop()


func _movie_breath() -> void:
	$Rig/Eye/Breath.stream = ExistingAudio.cue(1.65, [0.04, 0.66, 1.18], 74, 3, 43)
	$Rig/Eye/Breath.play()


func _movie_effort() -> void:
	$Rig/Eye/Breath.stream = ExistingAudio.cue(0.68, [0.04], 74, 3, 43)
	$Rig/Eye/Breath.play()

# The production sedan uses the fleet's identical 4.15 x 1.44 x 1.68 m body.
# Keep the existing door hinge, glass tween, punch anchors and motion tracks.
func _build_faulty_sedan() -> void:
	var built:=preload("res://scripts/traffic/traffic_vehicles.gd").create_vehicle("sedan",Color.WHITE)
	_sedan=built.node
	_sedan.name="FaultySedan"
	add_child(_sedan)
	_all_wheels.assign(built.wheels)
	_brake_mat=built.brake_mat
	_left_ind_mat=built.left_ind_mat
	_right_ind_mat=built.right_ind_mat
	var body:MeshInstance3D=_sedan.find_child("Mesh",true,false)
	var paint:=ShaderMaterial.new()
	paint.shader=preload("res://scenes/city/sedan.gdshader")
	paint.set_shader_parameter("atlas",body.material_override.albedo_texture)
	body.material_override=paint
	_door_pivot=Node3D.new()
	_sedan.add_child(_door_pivot)
	_door_pivot.position=Vector3(.68,0.,-.82)
	var door:=MeshInstance3D.new()
	door.mesh=body.mesh
	door.material_override=paint.duplicate()
	door.material_override.set_shader_parameter("door_panel",true)
	_door_pivot.add_child(door)
	door.transform=_door_pivot.transform.affine_inverse()*body.get_parent().transform*body.transform
	var glass:=_mat(Color(.07,.11,.16,.48),.22)
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_window_glass=_box(Vector3(.81,.38,.018),Vector3(-.51,1.02,.138),glass)
	_window_glass.rotation.x=.28
	_door_pivot.add_child(_window_glass)
	_driver=Node3D.new()
	_driver.name="AngryDriver"
	_driver.position=Vector3(.08,-.26,-.32)
	_driver.scale=Vector3(1.,.78,1.)
	_sedan.add_child(_driver)
	_driver.rotation.y=-PI*.5
	_driver_arm_l=Node3D.new()
	_driver_arm_r=Node3D.new()
	_driver.add_child(_driver_arm_l)
	_driver.add_child(_driver_arm_r)
	var actor:=preload("res://assets/street/accident_driver.scn").instantiate()
	driver_model=actor
	_driver.add_child(actor)
	actor.rotation.y=PI
	actor.scale=Vector3.ONE*.576
	driver_rig=actor.find_children("*","Skeleton3D",true,false)[0]
	for part:MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end=43.
	_pose_driver()

# Pose the supplied Mixamo skeleton in model space. Keep the existing animated
# exit/return parent and query-only hit volumes in control of world movement.
func _pose_driver() -> void:
	if not is_instance_valid(driver_rig): return
	var seated:=1.-smoothstep(.02,.93,(-_driver.position.z-.32)/1.13)
	if _driver_returning and seated>.99: _driver.rotation.y=-PI*.5
	var guard:=clampf(absf(_driver_arm_l.rotation.x),0.,1.)*(1.-seated)
	driver_model.position.y=lerpf(.146,.115,seated)
	for side in [1.,-1.]:
		var left:bool=side>0.
		var leg:=63 if left else 58
		var arm:=11 if left else 35
		_aim(leg,Vector3(.11*side,-1.,.03).lerp(Vector3(.12*side,-.06,1.),seated))
		_aim(leg+1,Vector3(.09*side,-1.,-.06).lerp(Vector3(.12*side,-1.,.59),seated))
		var upper:=Vector3(.3*side,-1.,.04).lerp(Vector3(.1*side,-.65,.77),seated)
		var lower:=Vector3(.07*side,-1.,.31).lerp(Vector3(-.08*side,.24,1.),seated)
		_aim(arm,upper.lerp(Vector3(.26*side,-.61,.75),guard))
		_aim(arm+1,lower.lerp(Vector3(-.48*side,.92,.17),guard))

func _aim(index:int,axis:Vector3) -> void:
	var rest:=driver_rig.get_bone_global_rest(index)
	var initial:=driver_rig.get_bone_global_rest(index+1).origin-rest.origin
	var swing:=Basis(Quaternion(initial.normalized(),axis.normalized()))
	var parent:=driver_rig.get_bone_global_pose(driver_rig.get_bone_parent(index))
	var local:Basis=parent.basis.inverse()*swing*rest.basis
	driver_rig.set_bone_pose_rotation(index,local.orthonormalized().get_rotation_quaternion())
