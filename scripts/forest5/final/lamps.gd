extends Node3D
## FinalForest only. Keep the shared temple and its daylight rigs intact.
var lamps=[]
var original=[]

func _halo(at,size,strength):
	var quad=QuadMesh.new()
	quad.size=size
	var haze=ShaderMaterial.new()
	haze.shader=preload("res://scripts/forest5/final/diya_halo.gdshader")
	haze.set_shader_parameter("strength",strength)
	haze.set_shader_parameter("tint",Color(1.,.452,.123))
	var bloom=MeshInstance3D.new()
	bloom.mesh=quad
	bloom.material_override=haze
	bloom.position=at
	bloom.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bloom.visibility_range_end=69.
	add_child(bloom)

func _pool(light,power,radius,amber):
	original.append([light,light.light_color,light.light_energy,light.omni_range,light.omni_attenuation,light.light_specular,amber,radius])
	lamps.append([light,power])

func _ready():
	var brass=Color(1.,.565,.23)
	var gold=Color(1.,.701,.346)
	var pools=get_parent().get_node("Diyas/WarmLights")
	_pool(pools.get_node("ShrineKey"),3.65,5.6,gold)
	_pool(pools.get_node("MandapRear"),1.92,5.5,brass)
	_pool(pools.get_node("MandapFront"),2.48,5.3,gold)
	_pool(pools.get_node("EntranceWarmPool"),3.82,5.85,brass)
	_pool(pools.get_node("DeepstambhWarmPool"),2.28,4.42,brass)
	_pool(pools.get_node("TulsiWarmPool"),1.93,4.71,brass)
	for source in get_children():
		if source is OmniLight3D:_pool(source,source.light_energy,source.omni_range,brass)
	_halo(Vector3(0,1.9,.45),Vector2(5.2,5.5),.18)
	_halo(Vector3(0,1.99,-10.51),Vector2(2.95,3.8),.29)
	_halo(Vector3(-5.57,1.98,4.58),Vector2(2.42,3.19),.17)
	for flame in get_parent().get_node("Diyas/DiyaFlames").get_children():
		if flame.visible:_halo(flame.position,Vector2(.6,.79),.41)
	visibility_changed.connect(func():set_process(is_visible_in_tree()))
	illuminate(false)

func illuminate(enabled):
	visible=enabled
	set_process(is_visible_in_tree())
	for i in original.size():
		var saved=original[i]
		var light=saved[0]
		light.light_color=saved[6] if enabled else saved[1]
		light.light_energy=lamps[i][1] if enabled else saved[2]
		light.omni_range=saved[7] if enabled else saved[3]
		light.omni_attenuation=1.27 if enabled else saved[4]
		light.light_specular=.18 if enabled else saved[5]

var clock=0.
func _process(dt):
	clock+=dt
	for i in lamps.size():
		var lamp=lamps[i]
		var phase=clock+i*3.48
		lamp[0].light_energy=lamp[1]*(1.+.037*sin(phase*5.7)+.018*sin(phase*11.3))
