extends Node3D

const Audio := preload("res://scripts/chapters/haveli_audio.gd")
const CONTACT_KEY := .16
const END_KEY := .34
const WINDUP := .055
const CONTACT_TIME := .14
@export_range(.35, 1.5, .01) var punch_cooldown := .6
@export_range(0., .10, .005) var hitstop_duration := .05
@export_range(0., 1.) var camera_motion := 1.
@export_range(0., .03, .001) var camera_shake_intensity := .008
@export_range(.01, .3, .01) var camera_shake_duration := .15
@export_range(0., .08, .001) var camera_recoil_intensity := .032
@export var motion_blur := true
@export var vibration := true

var trails := []
@onready var right: AnimationPlayer = $Right/AnimationPlayer
@onready var left: AnimationPlayer = $Left/AnimationPlayer
@onready var camera := get_parent() as Camera3D
@onready var interaction := get_node("../../Interaction")
var elapsed := 0.
var next_left := false
var strike_left := false
var _cooldown := 0.
var _strike: Callable
var _resolved := false
var _contact_tick := false
var _hit_age := -1.
var _offset := Vector3.ZERO
var _back := Vector3.ZERO
var _roll := 0.
var _clips: Array[AudioStreamWAV] = []
var _variation := 0
var _random := RandomNumberGenerator.new()

func _ready() -> void:
	right.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	left.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	$Swing.stream = Audio.cue(.10, [0.0], 85.0, 19.0, 52)
	# Vary the short attack layer over the existing thump.
	_clips = [Audio.cue(.13,[0.,.016],115.,31.,53), Audio.cue(.15,[0.,.009],96.,27.,61),
		Audio.cue(.12,[0.,.02],132.,36.,77)]
	for voice in [$Swing, $Contact, $Thump]:
		voice.bus = &"Sound Effects"
	for arm in [$Right, $Left]:
		var model: MeshInstance3D = arm.find_children("*","MeshInstance3D",true,false)[0]
		var passes := []
		for i in model.mesh.get_surface_count():
			var base: StandardMaterial3D = model.get_active_material(i).duplicate()
			model.set_surface_override_material(i,base)
			var tail: Material = base
			for distance in [1.0,2.0]:
				var blur := ShaderMaterial.new()
				blur.shader = preload("res://scripts/player/punch_blur.gdshader")
				blur.set_shader_parameter("skin",base.albedo_texture)
				blur.set_shader_parameter("tint",base.albedo_color)
				blur.set_shader_parameter("side",1.0 if arm == $Right else -1.0)
				blur.set_shader_parameter("sample_distance",distance)
				if tail != base: tail.next_pass = blur
				passes.append([base,blur,distance])
				tail = blur
		trails.append(passes)

	set_physics_process(false)

func contact(hit: Dictionary, actor: bool, visual: Node3D = null, spirit := false) -> void:
	if not _contact_tick or _hit_age >= 0.: return
	_hit_age = 0.
	var feedback = interaction.get_node("PunchFeedback")
	if actor:
		var side := -1. if strike_left else 1.
		var axis := -camera.global_basis.z + camera.global_basis.x * side * -.21
		feedback.impact(hit, visual if visual else hit.collider, spirit, axis, hitstop_duration)
	else:
		feedback.surface(hit)
	_variation = (_variation + _random.randi_range(1,2)) % _clips.size()
	$Thump.pitch_scale = [0.83,0.92,0.88][_variation] if actor else 1.04
	$Contact.stream = _clips[_variation]
	$Contact.pitch_scale = .92 if actor else 1.15
	$Thump.play()
	$Contact.play()
	if vibration and not Input.get_connected_joypads().is_empty():
		Input.start_joy_vibration(Input.get_connected_joypads()[0],.18,.32,.085)

func _trail(weight: float) -> void:
	for item in trails[int(strike_left)]:
		if item[2] == 1.0:
			item[0].next_pass = item[1] if weight > 0 else null
		item[1].set_shader_parameter("weight",weight)


func available() -> bool:
	var player := camera.get_parent()
	var holding := player.get_node_or_null("Rutvik/Hold")
	return camera.current and not interaction.punch_blocked and interaction.is_physics_processing() and player.is_physics_processing() \
		and player.is_processing_unhandled_input() and not player.encounter_motion_locked \
		and not interaction.has_vehicle() and not interaction.is_hiding() and not is_instance_valid(interaction.carried_prop) \
		and not (holding and (holding.weight > 0. or holding.sequence)) and not get_tree().paused

func start(strike := Callable(), interval := -1.) -> bool:
	if is_physics_processing() or not available(): return false
	_strike = strike
	_cooldown = interval if interval > 0. else punch_cooldown
	elapsed = 0.
	_hit_age = -1.
	_resolved = false
	strike_left = next_left
	next_left = not next_left
	right.play("Guard" if strike_left else "Punch")
	left.play("Punch" if strike_left else "Guard")
	right.advance(0)
	left.advance(0)
	show()
	set_physics_process(true)
	return true

func _clear_motion() -> void:
	camera.h_offset -= _offset.x
	camera.v_offset -= _offset.y
	camera.position -= _back
	_back = Vector3.ZERO
	camera.rotation.z -= _roll
	_roll = 0.
	_offset = Vector3.ZERO
	position = Vector3.ZERO

func _physics_process(delta: float) -> void:
	var previous := elapsed
	elapsed += delta
	if not visible:
		set_physics_process(elapsed + .00001 < _cooldown)
		return
	_clear_motion()
	if not available():
		_finish()
		return
	if previous < WINDUP and elapsed >= WINDUP: $Swing.play()
	if _hit_age >= 0.: _hit_age += delta
	var reach := elapsed / CONTACT_TIME
	var pose := CONTACT_KEY * minf(1., reach)
	if _resolved:
		var recovery := _hit_age - hitstop_duration if _hit_age >= 0. else elapsed - CONTACT_TIME
		pose += maxf(0., recovery) * 1.2
	right.seek(pose, true)
	left.seek(pose, true)
	# Drive both hands to the exact extension key before the one and only trace.
	if not _resolved and reach >= 1.:
		_resolved = true
		_contact_tick = true
		if _strike.is_null():
			interaction.resolve_punch()
		elif _strike.is_valid():
			_strike.call()
		_contact_tick = false
		_strike = Callable()
	var side := -1. if strike_left else 1.
	var thrust := smoothstep(.055, CONTACT_KEY, pose) * (1. - smoothstep(CONTACT_KEY, .30, pose))
	var guard := $Right if strike_left else $Left
	guard.position.y += .085 * thrust
	guard.position.x += .018 * side * thrust
	var strike := $Left if strike_left else $Right
	strike.position += Vector3(-side*.025,.034,-.037) * thrust
	_roll = -side * .007 * thrust * camera_motion
	if _hit_age >= 0.:
		var shake := camera_shake_intensity * camera_motion * pow(1. - minf(1.,_hit_age/camera_shake_duration),2.)
		var back := camera_recoil_intensity * camera_motion * smoothstep(0.,.032,_hit_age) * (1.-smoothstep(.032,.20,_hit_age))
		_offset = Vector3(-side*cos(106.*_hit_age)*shake, cos(84.*_hit_age)*shake, back)
		_roll -= side * shake
		camera.h_offset += _offset.x
		camera.v_offset += _offset.y
		_back = camera.basis.z * back
		camera.position += _back
		position = Vector3(_offset.x,_offset.y,0.)
	camera.rotation.z += _roll
	_trail(smoothstep(.09,.133,pose)*(1.-smoothstep(.135,.16,pose)) if motion_blur else 0.)
	if pose + .00001 >= END_KEY: _finish()

func _finish() -> void:
	_clear_motion()
	_trail(0.)
	_strike = Callable()
	right.stop()
	left.stop()
	hide()
	set_physics_process(elapsed + .00001 < _cooldown)
