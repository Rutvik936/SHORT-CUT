extends Node3D
## Local staging for the approved rig. The shrine interaction body owns its exact home transform.
const BEDSIDE = Vector3(6.27,.6,-1.46)
const DOOR = Vector3(4.52,.6,-1.64)
const OCCLUDED = Vector3(4.5,.6,-4.3)
const WALK = 6.3
@onready var actor = get_parent()
@onready var home = actor.transform
@onready var rig: Skeleton3D = find_children("*","Skeleton3D",true,false)[0]
@onready var clips: AnimationPlayer = find_children("*","AnimationPlayer",true,false)[0]
@onready var skin: MeshInstance3D = rig.get_child(0)
var motion = ShaderMaterial.new()
var phase = 0.
var idle = true

func _ready():
	var source=skin.mesh.surface_get_material(0)
	motion.shader=preload("res://scripts/chapters/sanctuary/steps.gdshader")
	motion.set_shader_parameter("skin",source.albedo_texture)
	motion.set_shader_parameter("detail",source.normal_texture)
	motion.set_shader_parameter("rough",source.roughness_texture)
	rest()

func rest():
	idle=true
	actor.transform=home
	position=Vector3.ZERO
	skin.set_surface_override_material(0,null)
	rig.reset_bone_poses()
	clips.play("Idle_Breathing")
	actor.reset_physics_interpolation()

func speak():
	idle=false
	clips.stop()
	rig.reset_bone_poses()
	skin.set_surface_override_material(0,motion)

func bedside():
	speak()
	actor.position=BEDSIDE
	actor.rotation=Vector3(0,2.21,0)
	actor.reset_physics_interpolation()

func pose(dt,talk:bool,lean:float,serious:float,hand:float,turn:float,walk:float):
	phase+=dt
	var breath=sin(phase*1.72)
	var stride=smoothstep(.6,1.25,walk)*(1.-smoothstep(WALK-.53,WALK,walk))
	var swing=sin((walk-.83)*TAU*1.09)*stride
	var lift=cos((walk-.83)*TAU*1.09)*stride
	if walk>=0.:
		var f=clampf((walk-.8)/2.2,0.,1.)
		actor.position=BEDSIDE.lerp(DOOR,f).lerp(OCCLUDED,clampf((walk-3.18)/3.12,0.,1.))
		actor.rotation.y=lerpf(2.21,4.61,smoothstep(0.,.94,walk))-1.47*smoothstep(2.62,3.52,walk)
	else:
		actor.rotation.y=home.basis.get_euler().y+turn
	position.y=.012*absf(swing)
	motion.set_shader_parameter("step_pair",Vector2(swing,lift))
	motion.set_shader_parameter("voice",(.54+.32*sin(phase*24.)+.14*sin(phase*34.)) if talk else 0.)
	rig.set_bone_pose_rotation(3,Quaternion(Vector3.BACK,.012*breath+.12*lean+.04*serious))
	var gaze=(.405+.095*lean) if actor.position.distance_to(BEDSIDE)<.05 else .0
	if walk>=0.:gaze=.405*(1.-smoothstep(.0,.86,walk))
	rig.set_bone_pose_rotation(4,Quaternion(Vector3.BACK,.43*gaze))
	rig.set_bone_pose_rotation(5,Quaternion.from_euler(Vector3(.03*breath,.048*breath,.57*gaze+.021*breath+.12*lean+.16*serious+(.025*sin(phase*6.) if talk else 0.))))
	rig.set_bone_pose_rotation(6,Quaternion(Vector3.BACK,-.26*hand+.17*swing))
	rig.set_bone_pose_rotation(7,Quaternion(Vector3.BACK,-1.17*hand-.14))
	rig.set_bone_pose_rotation(9,Quaternion(Vector3.BACK,-.17*swing-.04))
