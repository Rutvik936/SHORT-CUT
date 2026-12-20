extends Node3D
const TEMPLE=preload("res://glb  files/hemadpanthi_temple_optimized_v1.glb")
var world
var hill=Node3D.new()
# A single full-sized temple on a distant ridge. Only the eye moves.
var target=Vector3(-5.8,17.7,-1509.)
var mat=ShaderMaterial.new()
var surfaces={}
var transition:Environment
var prior:Environment
var forest_bed=AudioStreamPlayer.new()
const BREAKDOWN=10.26
const LINE=preload("res://assets/forest5/helpless.res")
const HEAVE=preload("res://assets/audio/breathing/strain1.res")
const EXHALE=preload("res://assets/audio/breathing/strain2.res")
var breath=AudioStreamPlayer.new()
var ring=BREAKDOWN+LINE.get_length()+4.36
var notice=ring+3.74
const PUSH=7.8
const HOLD=3.5
const PULL=8.2
var depart:float
var arrive:float
var back:float
var settle:float

func bind(pass_node):
	world=pass_node
	add_child(breath)
	depart=notice+world.audio.Lines.question[1].get_length()
	arrive=depart+PUSH
	back=arrive+HOLD
	settle=back+PULL
	forest_bed.stream=preload("res://assets/audio/forest/night0.ogg")
	add_child(forest_bed)
	add_child(hill)
	hill.hide()
	var temple=TEMPLE.instantiate()
	hill.add_child(temple)
	hill.position=target
	
	temple.rotation.y=0.
	mat.shader=preload("res://scripts/forest5/ridge.gdshader")
	for obj in temple.find_children("*","MeshInstance3D",true,false):
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in obj.mesh.get_surface_count():
			var original=obj.get_active_material(i)
			if not surfaces.has(original):
				var stone=mat.duplicate()
				if original is BaseMaterial3D:
					stone.set_shader_parameter("paint",original.albedo_texture)
					stone.set_shader_parameter("tint",original.albedo_color)
				stone.set_shader_parameter("architecture",true)
				stone.set_shader_parameter("depths",preload("res://assets/forest5/threshold.res"))
				surfaces[original]=stone
			obj.set_surface_override_material(i,surfaces[original])
	# A distant silhouette beneath the original temple mesh, only in this shot.
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last
	for i in range(-90,91):
		var x=i*4.
		var h=-.28*absf(x)+minf(1.,absf(x)/40.)*(sin(x*.13)*3.+cos(x*.456)+sin(x*.54)*.5)
		if absf(x)<12.:h=.95-.03*absf(x)
		var pt=Vector3(x,h-1.26,8.35+sin(x*.87)*.31)
		if last!=null:
			for v in [last,pt,pt+Vector3.DOWN*109.,last,pt+Vector3.DOWN*109.,last+Vector3.DOWN*109.]:st.add_vertex(v)
		last=pt
	st.generate_normals()
	var ridge=MeshInstance3D.new()
	ridge.mesh=st.commit()
	mat.set_shader_parameter("basalt",preload("res://assets/forest5/basalt.res"))
	ridge.material_override=mat
	hill.add_child(ridge)

func prepare():
	prior=world.cam.environment if world.cam.environment else world.get_node("../WorldEnvironment").environment
	transition=prior.duplicate()
	for material in surfaces.values()+[mat]:
		material.set_shader_parameter("local_space",hill.global_transform.affine_inverse())
		material.set_shader_parameter("mist",0.)
	hill.show()
	forest_bed.bus=world.chase.jungle.sputter.bus
	forest_bed.volume_db=-65.
	breath.bus=forest_bed.bus
	forest_bed.play()

func view(seq,t,base):
	forest_bed.volume_db=-65.+37.*smoothstep(ring+.5,notice+2.,t)-37.*smoothstep(settle+2.6,settle+3.75,t)
	if t<7.75:return base
	var cam:Camera3D=seq.cam
	var lift=ring+.71
	var reveal=smoothstep(lift,notice-.36,t)
	var slump=smoothstep(7.75,9.65,t)*(1.-smoothstep(lift,lift+1.95,t))
	var sigh=.65*sin((t-7.75)*3.85)+.35*sin(t*5.85)
	if seq._cue(8.04) or seq._cue(BREAKDOWN+LINE.get_length()+.16):
		breath.stream=HEAVE if t<BREAKDOWN else EXHALE
		breath.volume_db=-13.
		breath.pitch_scale=.92
		breath.play()
	if seq._cue(BREAKDOWN):seq._say(LINE,"Ab main kya karu... kaha fas gaya yaar...")
	cam.position+=Vector3(.012*sin(t*1.8),-.091+.015*sigh,-.057)*slump
	var bowed=base.slerp(seq._view(seq.filler.global_position),.74*slump)
	bowed*=Basis(Vector3.RIGHT,.013*sigh*slump)
	if t<lift:
		seq.e.body.panic_lean=(.79+.11*sigh)*slump
		return bowed
	base=bowed
	var reset=smoothstep(settle+1.35,settle+3.7,t)
	var reaction=smoothstep(settle-.8,settle+.63,t)*(1.-reset)
	var out=smoothstep(depart,arrive,t)
	var returning=smoothstep(back,settle,t)
	var travel=out-returning
	# Keep the lens outside the rider's profile when moving between eye and shoulder.
	var shoulder=smoothstep(lift+1.49,notice-.09,t)*(1.-smoothstep(settle+1.42,settle+2.86,t))
	var side=smoothstep(lift+1.08,lift+1.98,t)*(1.-smoothstep(settle+2.46,settle+3.58,t))
	var offset=Vector3(-1.13*side+(.58+.16*returning)*shoulder,-.235*shoulder,shoulder*(1.49-.61*returning))
	var start=to_local(cam.global_position)+offset
	var eye=start.lerp(target+Vector3(0,4.65,14.8),travel)
	eye.y+=sin(PI*travel)*9.2
	cam.global_position=to_global(eye)
	cam.set_cull_mask_value(19,side>.13)
	var focus=target+Vector3(0,3.35-10.2*(1.-travel)*shoulder,-2.)
	var facing=seq._view(to_global(focus))
	var result=Basis.from_euler(Vector3(lerpf(base.get_euler().x,facing.get_euler().x,reveal),facing.get_euler().y*reveal,0.))
	seq.e.body.panic_lean=(.79+.11*sigh)*slump+(.39+.12*sin((t-settle)*3.))*reaction
	result*=Basis(Vector3.RIGHT,.046*sin((t-settle)*2.54)*reaction)
	result=result.slerp(seq._view(to_global(Vector3(-5.76,0,-1440.6))),reset)
	cam.fov=lerpf(seq.c.base_fov,48.,reveal*(1.-reset))
	if t>=settle+1.35:
		# Blend into the existing walking environment during the dismount.
		# Leave both source environments intact for retries.
		cam.environment=transition
		for prop in ["ambient_light_color","ambient_light_energy","fog_light_color","fog_light_energy","fog_depth_begin","fog_depth_end","fog_depth_curve","fog_sky_affect"]:
			transition.set(prop,lerp(prior.get(prop),world.night.get(prop),reset))
		for surface in surfaces.values()+[mat]:
			surface.set_shader_parameter("mist",smoothstep(.18,.81,reset))
	return result

func finish():
	forest_bed.stop()
	breath.stop()
	if transition and world.cam.environment==transition:world.cam.environment=world.previous
	world.cam.set_cull_mask_value(19,false)
	world.chase.encounter.body.panic_lean=0.
	hill.hide()
