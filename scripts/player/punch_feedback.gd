extends Node3D
## World-space effects shared by both hands. Gameplay decides whether a hit landed.
const Recoil := preload("res://scripts/player/punch_target_recoil.gd")
const Edge := preload("res://scripts/player/punch_outline.gdshader")
@export var outline_colour := Color("#ffdf58")
@export_range(.5, 3., .1) var outline_thickness := 1.6
@export_range(.01, .5, .01) var outline_duration := .18
@export_range(1, 24) var blood_particle_quantity := 10
@export_range(.05, .8, .01) var blood_particle_lifetime := .45
## Visual recovery only. The encounter owns stun and vulnerability windows.
@export_range(.1, 1., .01) var stagger_duration := .55

var _edges: Array[ShaderMaterial] = []
var _parts: Array[Dictionary] = []
var _recoil: SkeletonModifier3D
var _time := 0.
var _impact_frame := -1
var _delay := 0.
var _direction := Vector3.ZERO
var _spray := CPUParticles3D.new()
var _dust := CPUParticles3D.new()

func _ready() -> void:
	for box in [false, true]:
		var mat := ShaderMaterial.new()
		mat.shader = Edge
		mat.set_shader_parameter("box", box)
		mat.set_shader_parameter("edge", outline_colour)
		mat.set_shader_parameter("pixels", outline_thickness)
		_edges.append(mat)
	for burst in [_spray, _dust]:
		burst.emitting = false
		burst.one_shot = true
		burst.explosiveness = 1.
		burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		burst.local_coords = false
		burst.spread = 47.
		burst.scale_amount_min = .45
		burst.scale_amount_max = 1.1
		var drop := SphereMesh.new()
		drop.radial_segments = 6
		drop.rings = 2
		drop.radius = .006
		drop.height = .019
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		drop.material = mat
		burst.mesh = drop
		burst.particle_flag_align_y = true
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0., .45, 1.])
		ramp.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1,1,1,0)])
		burst.color_ramp = ramp
		add_child(burst)
	_spray.amount = blood_particle_quantity
	_spray.lifetime = blood_particle_lifetime
	_dust.amount = 6
	_dust.lifetime = .26
	set_physics_process(false)

func surface(hit: Dictionary) -> void:
	_emit(_dust, hit, hit.normal, Color(.45,.4,.32,.6), .7, -3.)

func _emit(burst: CPUParticles3D, hit: Dictionary, axis: Vector3, tint: Color, speed: float, gravity: float) -> void:
	burst.global_position = hit.position + axis.normalized() * .012
	burst.direction = axis.normalized()
	burst.color = tint
	burst.initial_velocity_min = speed * .46
	burst.initial_velocity_max = speed
	burst.gravity = Vector3.UP * gravity
	burst.restart()
	burst.emitting = true

func impact(hit: Dictionary, target: Node3D, spirit: bool, direction: Vector3, delay: float) -> void:
	_restore()
	_time = 0.
	_impact_frame = Engine.get_physics_frames()
	_delay = delay
	_direction = direction.normalized()
	var normal: Vector3 = hit.normal
	if normal.is_zero_approx(): normal = -_direction
	var scatter := normal + Vector3.UP * .46 + _direction.cross(Vector3.UP) * .4
	if spirit:
		_emit(_spray, hit, scatter, Color(.085,.042,.108,.92), .92, .6)
	else:
		_emit(_spray, hit, scatter, Color(.39,.027,.021,.94), 1.25, -7.)
	for mat in _edges: mat.set_shader_parameter("fade", 1.)
	var rigs := target.find_children("*", "Skeleton3D", true, false)
	if not rigs.is_empty():
		var rig := rigs[0] as Skeleton3D
		var modifier := Recoil.new()
		modifier.direction = (rig.global_basis.inverse() * Vector3.UP.cross(_direction)).normalized()
		modifier.delay = delay
		modifier.duration = stagger_duration
		rig.add_child(modifier)
		_recoil = modifier
	for part: MeshInstance3D in target.find_children("*", "MeshInstance3D", true, false):
		if not part.mesh or not part.is_visible_in_tree(): continue
		var overlay := _edges[int(part.mesh is BoxMesh)]
		var offset := Vector3.ZERO
		if rigs.is_empty():
			var height := clampf(part.global_position.y - target.global_position.y, 0., 1.65)
			offset = part.get_parent_node_3d().global_basis.inverse() * _direction * (.038 + height * .078)
		_parts.append({"part":part, "prior":part.material_overlay, "overlay":overlay,
			"offset":offset, "applied":Vector3.ZERO})
		part.material_overlay = overlay
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	if Engine.get_physics_frames() == _impact_frame: return
	_time += delta
	var fade := 1. - smoothstep(.02 * outline_duration, outline_duration, _time)
	for mat in _edges: mat.set_shader_parameter("fade", fade)
	var t := clampf((_time - _delay) / stagger_duration, 0., 1.)
	var weight := smoothstep(0., .19, t) * (1. - smoothstep(.19, 1., t))
	for entry in _parts:
		if not is_instance_valid(entry.part): continue
		var part: MeshInstance3D = entry.part
		if fade <= 0. and part.material_overlay == entry.overlay: part.material_overlay = entry.prior
		var offset: Vector3 = entry.offset * weight
		part.position += offset - entry.applied
		entry.applied = offset
	if t >= 1. and fade <= 0.: _restore()

func _restore() -> void:
	for entry in _parts:
		if not is_instance_valid(entry.part): continue
		var part: MeshInstance3D = entry.part
		if part.material_overlay == entry.overlay: part.material_overlay = entry.prior
		part.position -= entry.applied
	_parts.clear()
	if is_instance_valid(_recoil): _recoil.queue_free()
	set_physics_process(false)

func _exit_tree() -> void:
	_restore()
