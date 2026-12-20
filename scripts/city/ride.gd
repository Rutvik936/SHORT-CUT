extends Node
## Scoped to ProductionParking. Motorcycle owns collisions, fuel, reverse and scripted motion.
@export_range(1.,1.3,.01) var speed_multiplier := 1.18
@export_range(1.,8.,.1) var launch_acceleration := 4.4
@export_range(4.,14.,.1) var full_brake := 9.6
@export_range(.5,1.,.01) var fast_steering := .74
@export_range(0.,6.,.1) var extra_fov := 4.
@export_range(0.,6.,.1) var bank_degrees := 3.8
@export_range(-50.,-12.,1.) var wind_db := -27.
var bike
var eye: Camera3D
var road_air := AudioStreamPlayer.new()
var base: Vector4
var initial_fov: float
var initial_pos: Vector3
var initial_roll: float
var active := false
var rush := 0.
var bank := 0.
var dive := 0.
var clock := 0.
var last_y := 0.
var bounce := 0.
var brake_pressure := 0.

func setup(scene) -> void:
	bike=scene.bike
	eye=scene.player.interaction.camera
	base=Vector4(bike.max_speed,bike.acceleration,bike.brake_rate,bike.steering_rate)
	road_air.stream=preload("res://scripts/city/sound.gd")._wav("air")
	road_air.bus="Sound Effects"
	road_air.name="Wind"
	add_child(road_air)
	process_physics_priority=-1

func _physics_process(delta:float) -> void:
	if not bike: return
	var riding:bool=bike.mode==bike.Mode.RIDING and not bike.cinematic_drive and not bike.petrol_check and bike.is_physics_processing() and not bike.fallen
	if not riding or (bike.global_position.z < 10. and bike.global_position.x > -240.) or get_parent().accident.cinematic_active:
		if active: _restore()
		return
	if not active:
		initial_fov=eye.fov
		initial_pos=eye.position
		initial_roll=eye.rotation.z
		last_y=bike.global_position.y
		active=true
	var speed:float=maxf(0.,bike._speed)
	var fraction:=clampf(speed/(base.x*speed_multiplier),0.,1.)
	var braking:=Input.get_action_strength("move_back") if speed>.01 else 0.
	brake_pressure=move_toward(brake_pressure,braking,delta*7.)
	bike.max_speed=base.x*speed_multiplier
	bike.acceleration=launch_acceleration*(1.-.55*fraction*fraction)
	bike.brake_rate=lerpf(full_brake*.52,full_brake,brake_pressure)*lerpf(.72,1.,smoothstep(0.,1.3,speed))
	bike.steering_rate=base.w*lerpf(1.,fast_steering,smoothstep(.1,.96,fraction))
	rush=lerpf(rush,fraction,1.-exp(-4.5*delta))
	if rush<.002 and speed==0.: rush=0.
	bank=lerpf(bank,-Input.get_axis("move_left","move_right")*fraction,1.-exp(-12.*delta))
	dive=lerpf(dive,braking*smoothstep(0.,1.6,speed),1.-exp(-13.*delta))
	clock+=delta
	bounce=clampf(bounce*exp(-12.*delta)+last_y-bike.global_position.y,-.026,.026)
	last_y=bike.global_position.y
	var motion:=0.
	if get_node("/root/InterfaceSettings").values.camera_shake:
		motion=bounce+.003*rush*sin(clock*12.)+(.0008*sin(clock*71.) if bike.engine_running else 0.)
	eye.fov=initial_fov+extra_fov*rush
	eye.rotation.z=initial_roll+deg_to_rad(bank_degrees)*bank
	eye.position=initial_pos+Vector3(-bank*.042,motion-.013*dive,-.047*dive)
	if rush>.31:
		road_air.volume_db=wind_db+linear_to_db(maxf(.001,smoothstep(.31,1.,rush)))
		road_air.pitch_scale=.74+.39*rush
		if not road_air.playing: road_air.play()
	elif road_air.playing: road_air.stop()

func _restore() -> void:
	bike.max_speed=base.x
	bike.acceleration=base.y
	bike.brake_rate=base.z
	bike.steering_rate=base.w
	eye.fov=initial_fov
	eye.rotation.z=initial_roll
	if bike.mode==bike.Mode.RIDING: eye.position=initial_pos
	road_air.stop()
	active=false
	bank=0.
	rush=0.
	bounce=0.
	dive=0.
	brake_pressure=0.
