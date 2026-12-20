extends MultiMeshInstance3D
## Ankle, sari, wrist and shoulder flames travel with the existing skin.
## One additive draw with a small shadowless bounce. Clocked by the director.
const JOINTS=["pelvis","spine_01","spine_03","hand.L","hand.R","shin.L","shin.R","upper_arm.L","upper_arm.R"]
var fire=ShaderMaterial.new()
var bounce=OmniLight3D.new()
var level=0.

func _ready():
	hide()
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.shader=preload("res://scripts/forest5/final/ward_fire.gdshader")
	material_override=fire
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=QuadMesh.new()
	batch.instance_count=JOINTS.size()*3
	for i in batch.instance_count:
		var hand=i%JOINTS.size() in [3,4,7,8]
		var seed=fmod(.618034*i,1.)
		batch.set_instance_custom_data(i,Color(seed,.25 if hand else .44,(.36 if hand else .66)+.22*seed,1.))
	multimesh=batch
	custom_aabb=AABB(Vector3(-2.,-1.,-2.),Vector3(4.,4.,4.))
	bounce.light_color=Color(1.,.31,.064)
	bounce.omni_range=3.45
	bounce.light_specular=.19
	bounce.shadow_enabled=false
	add_child(bounce)

func follow(actor,t,weight):
	level=weight
	visible=level>.001
	if not visible:return
	global_position=actor.global_position
	fire.set_shader_parameter("time",t)
	fire.set_shader_parameter("heat",weight)
	bounce.position=Vector3(0,1.07,-.49)
	bounce.light_energy=weight*(2.3+.23*sin(t*34.)+.24*cos(t*18.))
	for i in JOINTS.size():
		var origin=actor._pose(JOINTS[i]).origin
		for j in 3:
			var a=j*TAU/3.+i*1.7
			var radius=.087 if i in [3,4,7,8] else .215
			var local=origin+Vector3(cos(a)*radius,-.135+.07*sin(a),sin(a)*radius)
			multimesh.set_instance_transform(i+j*JOINTS.size(),Transform3D(Basis.IDENTITY,to_local(actor.sk.to_global(local))))
