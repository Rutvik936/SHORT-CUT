extends Node3D
## Shared by the opening and pursuit. Follow the current pose even in slow motion.
var halo := MeshInstance3D.new()
var red := OmniLight3D.new()
var dye := ShaderMaterial.new()

func _ready():
	var quad := QuadMesh.new()
	quad.size=Vector2(2.45,2.78)
	halo.mesh=quad
	halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dye.shader=preload("res://scripts/chapters/teleport_aura.gdshader")
	halo.material_override=dye
	add_child(halo)
	red.light_color=Color(1.,.055,.086)
	red.light_specular=.08
	red.omni_range=2.7
	red.shadow_enabled=false
	add_child(red)

func follow(actor, camera:Camera3D, age:float, duration:float, inverted:=false):
	if age<0. or age>=duration or not actor.is_visible_in_tree():
		hide()
		return
	var center:Vector3=actor.face if inverted else actor.global_position.lerp(actor.face,.73)
	var toward:=center.direction_to(camera.global_position)
	var strength:=smoothstep(0.,.06,age)*(1.-smoothstep(duration*.39,duration,age))
	var radius:=.48 if inverted else 1.
	global_position=center
	halo.global_position=center-toward*.38*radius
	halo.global_basis=camera.global_basis.scaled(Vector3.ONE*radius)
	dye.set_shader_parameter("age",.15*strength)
	red.global_position=center+(toward*.38-camera.global_basis.x*.31)*radius
	red.light_energy=strength*(.28 if inverted else 1.45)
	show()

