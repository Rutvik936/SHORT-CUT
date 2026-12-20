extends Node3D
## World-space remnant of the shadow beside the Bullet. Age comes from the cinematic.
const AURA = preload("res://scripts/chapters/teleport_aura.gdshader")
const ASH = preload("res://scripts/chapters/teleport_ash.gdshader")
const EMBERS = preload("res://scripts/chapters/teleport_embers.gdshader")
var glow := OmniLight3D.new()
var halo := MeshInstance3D.new()
var ring := MeshInstance3D.new()
var sparks := MultiMeshInstance3D.new()
var ember_material := ShaderMaterial.new()
var ash := {}
var parts := []
var applied := false

func setup(actor):
	hide()
	for plane in [halo,ring]:
		var quad := QuadMesh.new()
		quad.size = Vector2(4.45,4.9) if plane==halo else Vector2(2.35,2.35)
		plane.mesh=quad
		plane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader=AURA
		mat.set_shader_parameter("ring",plane==ring)
		plane.material_override=mat
		add_child(plane)
	ring.rotation.x=-PI*.5
	ring.position.y=.055
	glow.light_color=Color(1.,.098,.16)
	glow.omni_range=6.4
	glow.omni_attenuation=1.1
	glow.shadow_enabled=false
	glow.light_specular=.15
	add_child(glow)
	# A single GPU batch. Analytic paths allow exact seek/reset without a simulation.
	var batch := MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=QuadMesh.new()
	batch.instance_count=32
	var rng := RandomNumberGenerator.new()
	rng.seed=3902
	for i in batch.instance_count:
		var start=rng.randf_range(.01,.07) if i<4 else rng.randf_range(.08,.205)
		var height=-.24-i*.095 if i<3 else rng.randf()
		batch.set_instance_transform(i,Transform3D.IDENTITY)
		batch.set_instance_custom_data(i,Color(start,rng.randf(),height,rng.randf()))
	sparks.multimesh=batch
	sparks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ember_material.shader=EMBERS
	sparks.material_override=ember_material
	add_child(sparks)
	# Keep the actor's own texture, alpha cutout and colour until each strand burns away.
	for m in actor.find_children("*","MeshInstance3D",true,false):
		for i in m.mesh.get_surface_count():
			var src=m.mesh.surface_get_material(i)
			if not ash.has(src):
				var mat := ShaderMaterial.new()
				mat.shader=ASH
				mat.set_shader_parameter("dye",src.albedo_texture)
				mat.set_shader_parameter("tint",src.albedo_color)
				ash[src]=mat
			parts.append([m,i,ash[src],m.get_surface_override_material(i)])

func clear_ash():
	if applied:
		for part in parts:part[0].set_surface_override_material(part[1],part[3])
		applied=false

func reset():
	clear_ash()
	hide()

func begin_at(point:Vector3,eye_position:Vector3):
	global_position=point
	var eye=eye_position-point
	halo.position=Vector3.UP*.89-eye.normalized()*.37
	halo.look_at(eye_position)
	glow.position=Vector3.UP*.77+eye.normalized()*.49
	ember_material.set_shader_parameter("eye",eye)
	ember_material.set_shader_parameter("right_dir",Vector3.UP.cross(eye).normalized())
	sparks.custom_aabb=AABB(Vector3(-3,-1,-3),Vector3(6,7,6)).expand(eye).grow(1.)
	show()

func sample_at(seconds:float):
	# 150 ms ignition, one second of erosion and 300 ms of ember decay.
	var age=remap(seconds,0.,.15,0.,.25)
	if seconds>=.15:age=remap(seconds,.15,1.15,.25,.45)
	if seconds>=1.15:age=remap(seconds,1.15,1.45,.45,.70)
	if seconds>=1.45:
		reset()
		return
	halo.material_override.set_shader_parameter("age",age)
	ring.material_override.set_shader_parameter("age",age)
	ember_material.set_shader_parameter("age",seconds*.70/1.45)
	glow.light_energy=(.13*smoothstep(0.,.08,age)+2.25*smoothstep(.08,.145,age))*(1.-smoothstep(.245,.62,age))
	if seconds>=.15 and seconds<1.15:
		if not applied:
			for part in parts:part[0].set_surface_override_material(part[1],part[2])
			applied=true
		for mat in ash.values():mat.set_shader_parameter("dissolve",seconds-.15)
	else:clear_ash()

