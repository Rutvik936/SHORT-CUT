extends TextureRect
## A dedicated first-person pass keeps the grip clear of walls and the bike.
const Display := preload("res://scripts/ui/call_display.gd")
const Hand := preload("res://scenes/player/first_person_hand.tscn")
const REST := Vector3(.006,.03,-.284)
const POCKET := Vector3(.17,-.37,-.19)
const EAR := Vector3(.198,.01,-.018)
var view := SubViewport.new()
var screen := SubViewport.new()
var display := Display.new()
var grip := Node3D.new()
var rig: Skeleton3D
var motion: Tween
var viewing := false
var age := 0.

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.size = Vector2i(320,672)
	screen.disable_3d = true
	screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(screen)
	screen.add_child(display)
	display.size = screen.size
	view.own_world_3d = true
	view.size = Vector2i(1152,648)
	view.transparent_bg = true
	add_child(view)
	texture = view.get_texture()
	var eye := Camera3D.new()
	eye.near = .008
	eye.fov = 65
	view.add_child(eye)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-32,33,0)
	light.light_color = Color("ffede3")
	light.light_energy = .83
	view.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(15,-58,0)
	fill.light_color = Color("c5ddff")
	fill.light_energy = .43
	view.add_child(fill)
	view.add_child(grip)
	var phone := MeshInstance3D.new()
	phone.mesh = preload("res://assets/parking_call/smartphone.res")
	phone.rotation.x = PI*.5
	phone.position.z = -.0052
	phone.scale = Vector3(.74,.70,.70)
	grip.add_child(phone)
	var glass := MeshInstance3D.new()
	var panel := QuadMesh.new()
	panel.size = Vector2(.069,.145)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = screen.get_texture()
	panel.material = mat
	glass.mesh = panel
	glass.position.z = .00525
	grip.add_child(glass)
	_pose_hand()
	_stow()

func _pose_hand() -> void:
	var arm := Hand.instantiate() as Node3D
	grip.add_child(arm)
	rig = arm.get_node("Skeleton3D")
	# Orient the palm along the rear case. Pivot the forearm about the wrist.
	var flat := Basis(Vector3.DOWN,Vector3.FORWARD,Vector3.RIGHT)
	var palm := Basis(Vector3.BACK,-.44) * flat
	arm.basis = flat * Basis(Vector3.UP,.80) * Basis(Vector3.RIGHT,-.16)
	arm.position = Vector3(.056,-.074,-.024) - arm.basis * rig.get_bone_rest(1).origin
	rig.set_bone_pose_rotation(1,(arm.basis.inverse()*palm).get_rotation_quaternion())
	for digit in 4:
		var first := 2+digit*3
		rig.set_bone_pose_rotation(first,Quaternion(Vector3.RIGHT,[-.24,-.34,-.37,-.38][digit]))
		rig.set_bone_pose_rotation(first+1,Quaternion(Vector3.RIGHT,[-1.14,-1.46,-1.39,-1.21][digit]))
		rig.set_bone_pose_rotation(first+2,Quaternion(Vector3.RIGHT,[-.97,-1.16,-1.14,-1.14][digit]))
	_thumb(0.)

func _thumb(press: float) -> void:
	var thumb := Basis(Vector3.RIGHT,-1.68+press*.11) * Basis(Vector3.UP,-.68-press*.42)
	var middle := Basis(Vector3.RIGHT,-.44+press*.04) * Basis(Vector3.UP,-.45-press*.52)
	rig.set_bone_pose_rotation(14,thumb.get_rotation_quaternion())
	rig.set_bone_pose_rotation(15,(thumb.inverse()*middle).get_rotation_quaternion())
	rig.set_bone_pose_rotation(16,Quaternion(Vector3.RIGHT,.58))

func _status(line: String) -> void:
	display.status = line
	display.queue_redraw()
	screen.render_target_update_mode = SubViewport.UPDATE_ONCE

func raise_phone(callback := false) -> void:
	_status("Calling…" if callback else "Incoming call")
	show()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	age = 0.
	_draw_pose(0.)
	motion = create_tween().set_trans(Tween.TRANS_SINE)
	motion.tween_method(_draw_pose,0.,1.,.74 if callback else 1.04)
	motion.tween_callback(func(): viewing = true)

func _process(delta: float) -> void:
	if viewing:
		age += delta
		grip.position = REST + Vector3(.001*sin(age*1.6),.0018*sin(age*2.3),0.)

func _draw_pose(t: float) -> void:
	grip.position = POCKET.lerp(REST,t) + Vector3(.022,.025,-.047)*sin(PI*t)
	grip.rotation_degrees = Vector3(38,48,-26).lerp(Vector3(-5,-9,6),t)

func answer(callback := false) -> void:
	viewing = false
	motion = create_tween().set_trans(Tween.TRANS_SINE)
	if not callback:
		motion.tween_method(_thumb,0.,1.,.14)
		motion.tween_callback(_status.bind("Connecting…"))
		motion.tween_method(_thumb,1.,0.,.11)
	motion.tween_method(_ear_pose,0.,1.,.45)
	motion.tween_callback(_stow)

func _ear_pose(t: float) -> void:
	grip.position = REST.lerp(EAR,t)
	grip.rotation_degrees = Vector3(-5,-9,6).lerp(Vector3(8,-76,-13),t)

func decline() -> void:
	viewing = false
	_status("Call ended")
	motion = create_tween().set_trans(Tween.TRANS_SINE)
	motion.tween_method(_draw_pose,1.,0.,.77)
	motion.tween_callback(_stow)

func _stow() -> void:
	hide()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED