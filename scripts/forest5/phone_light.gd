extends SpotLight3D
## Rutvik's existing L light control. The phone LED sits below the eye line,
## clear of the near plane, with a small amount of wrist lag on turns.
var forest
var probe := PhysicsRayQueryParameters3D.new()
var stride := 0.0
var sway := 0.0

func bind(pass_node):
	forest = pass_node
	probe.collision_mask = 1
	name = "PhoneLED"
	hide()
	light_color = Color(.96, .977, 1.)
	light_energy = 5.4
	light_specular = .13
	spot_range = 15.5
	spot_angle = 38.0
	spot_angle_attenuation = 3.95
	spot_attenuation = .68
	shadow_enabled = true
	shadow_bias = .31
	shadow_normal_bias = 1.35
	shadow_opacity = .86
	process_priority = 20
	set_process(false)

func _available() -> bool:
	return forest.open and forest.safe.active and not forest.loop.ending.running \
		and forest.cam.current and forest.safe.bike.mode == forest.safe.bike.Mode.PARKED \
		and forest.safe.player.is_processing_unhandled_input() and (forest.examine.active or forest.encounters.active or not forest.safe.player.encounter_motion_locked)

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo \
			and (event.physical_keycode == KEY_L or event.keycode == KEY_L) and _available():
		if visible:
			off()
		else:
			probe.exclude = [forest.safe.player.get_rid()]
			stride = 0.
			sway = 0.
			global_transform = forest.cam.global_transform
			_process(0.)
			reset_physics_interpolation()
			show()
			set_process(true)
		get_viewport().set_input_as_handled()

func off():
	hide()
	set_process(false)

func _process(delta):
	if not _available():
		off()
		return
	var eye: Transform3D = forest.cam.global_transform
	var speed: float = forest.safe.player.get_real_velocity().slide(Vector3.UP).length()
	sway = lerpf(sway, clampf(speed / 5., 0., 1.), 1. - exp(-9. * delta))
	stride = fmod(stride + delta * (4. + speed * 1.15), TAU)
	var offset := Vector3(-.12, -.137, -.09)
	offset += Vector3(.016 * sin(stride), .012 * sin(stride * 2.), 0.) * sway
	var aim := Vector3(.017 + sway * .014 * sin(2. * stride - .45), -.019 + sway * .012 * sin(stride), 0.)
	var desired := eye.basis.orthonormalized() * Basis.from_euler(aim)
	var blend := 1. - exp(-19. * delta)
	var pose := global_basis.orthonormalized().slerp(desired, blend)
	global_transform = Transform3D(pose, eye * offset)
	# Ease the intensity at arm's length to keep detail on pale objects.
	var space := get_world_3d().direct_space_state
	probe.from = global_position
	probe.to = global_position - pose.z * 3.85
	var hit := space.intersect_ray(probe)
	var distance := 3.85 if hit.is_empty() else global_position.distance_to(hit.position)
	var energy := lerpf(.58, 5.4, smoothstep(.32, 3.85, distance))
	light_energy = lerpf(light_energy, energy, 1. if delta == 0. else 1. - exp(-14. * delta))
