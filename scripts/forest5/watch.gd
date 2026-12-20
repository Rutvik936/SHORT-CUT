extends Node3D
## The three sightings share one gaze, a single actor and a single input window.
const Growth=preload("res://scripts/forest5/false_trees.gd")
const BREATH=preload("res://assets/audio/breathing/strain1.res")
const SCREAM=preload("res://assets/audio/return/bhakshi_lunge.res")
var q
var land
var actor
var player
var eye
var shot=Camera3D.new()
var prompt=preload("res://scripts/forest5/hide_prompt.gd").new()
var marks={}
var saved={}
var scope=Node3D.new()
var staged=false
var covered=false
var look:Vector3
var facing:Basis
var floor_y:float
var led=false
var crouch_rule:Callable
var normal_breath
var inhale=AudioStreamPlayer.new()
var departure
var sound=preload("res://scripts/forest5/watcher_sound.gd").new()
var breath=preload("res://scripts/forest5/breath_test.gd").new()
var caught=-1.
var escaped=-1.
var rest_yaw=0.
var refuge_side:Vector3
var near_point:Vector3
var exit_point:Vector3
var still_basis:Basis
var twig=AudioStreamPlayer3D.new()
var last=-1.
var head_angle=0.
var dry=StandardMaterial3D.new()
var hidden_ui=[]
var prior_y=0.
var timer=0.
var site
var original_fov=75.
var decision=0
var resolved_at=-1.
var hidden_at=-1.
var perch:Vector3
var owl_rig:Skeleton3D
var plumage=[]

var bed=AudioStreamPlayer.new()
var momentum=0.

func bind(owner_node):
	add_child(bed)
	bed.stream=preload("res://assets/audio/forest/night0.ogg")
	bed.bus=&"Sound Effects"
	q=owner_node
	actor=q.spirit
	departure=actor.get_parent().departure
	player=q.player
	eye=q.cam
	normal_breath=actor.get_node("../Breathing")
	owl_rig=q.owl.find_children("*","Skeleton3D",true,false)[0]
	for part in q.owl.find_children("*","MeshInstance3D",true,false):
		plumage.append(part.material_override)
	for node in [shot,scope,twig,inhale]:add_child(node)
	var layer=CanvasLayer.new()
	layer.layer=12
	add_child(layer)
	add_child(sound)
	layer.add_child(breath)
	breath.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shot.name="SurveillanceLens"
	shot.near=.045
	shot.current=false
	twig.stream=q.Clips.snap
	twig.unit_size=9.
	twig.max_distance=46.
	twig.volume_db=-3.
	twig.bus=&"Sound Effects"
	inhale.stream=BREATH
	inhale.volume_db=-9.
	inhale.bus=twig.bus
	dry.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	dry.disable_fog=true
	dry.albedo_color=Color(.003,.004,.004)
	dry.cull_mode=BaseMaterial3D.CULL_DISABLED
	for label in ["Trigger","Concealment","Watcher","CoverTree","TwigRight","Shoulder","ReturnEye","ConcealedExit","ShoulderTarget","Twist"]:
		var marker=Marker3D.new()
		marker.name=label
		add_child(marker)
		marks[label]=marker

func _floor_at(p):
	return land.standing_position(Vector2(p.x,p.z))

func _blackout():
	for part in actor.find_children("*","MeshInstance3D",true,false):
		saved[part]=part.material_override
		var hair=part.name=="V05Mantle" or part.name=="V05Fringe"
		if hair:
			var mat=dry.duplicate()
			var original=part.mesh.surface_get_material(0)
			if original is BaseMaterial3D and original.albedo_texture:
				mat.albedo_texture=original.albedo_texture
				mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold=.4
			part.material_override=mat
		else:part.material_override=dry

func _cover(at,scale_factor,angle):
	if not land.cover_mesh:return
	var fern=MeshInstance3D.new()
	fern.mesh=land.cover_mesh
	fern.material_override=land.cover_mat
	fern.position=_floor_at(at)+Vector3.UP*scale_factor*.31
	fern.rotation.y=angle
	fern.scale=Vector3(1.14,1.,1.14)*scale_factor
	fern.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scope.add_child(fern)

func stage(plan):
	site=plan
	land=q.land
	staged=true
	caught=-1.
	escaped=-1.
	last=-1.
	timer=0.
	covered=false
	decision=0
	head_angle=0.
	resolved_at=-1.
	hidden_at=-1.
	original_fov=eye.fov
	led=q.world.phone.visible
	var safe=q.world.safe
	for item in [safe.jungle.tapri.gameplay_hud,safe.jungle.tapri.signal_status,safe.interaction.get_node("HUD"),safe.jungle.opening.objective]:
		if item.visible:
			hidden_ui.append(item)
			item.hide()
	normal_breath.stream_paused=true
	normal_breath.set_process(false)
	if not player.crouch_shape:player.enable_crouch(func():return safe.active and not q.world.loop.ending.running)
	crouch_rule=player.crouch_allowed
	player.crouch_allowed=Callable()
	prior_y=q.eye.origin.y
	floor_y=player.standing_camera_height-(player.standing_shape.height-player.CROUCH_HEIGHT)
	marks.Trigger.position=land.standing_position(site.stance)
	var bush=land.standing_position(site.bush)
	marks.Concealment.position=bush
	var spot=_floor_at(bush+(land.standing_position(site.third)-bush).slide(Vector3.UP).normalized()*5.86)
	marks.Watcher.position=spot
	look=(spot-bush).slide(Vector3.UP).normalized()
	var right=look.cross(Vector3.UP)
	facing=Basis.looking_at((spot-marks.Trigger.position).slide(Vector3.UP).normalized(),Vector3.UP,true)
	# Put the trunk on the far side of the hiding pocket, clear of the throw.
	refuge_side=-right
	var shelter=MeshInstance3D.new()
	shelter.mesh=Growth.mesh(2,1.52)
	shelter.position=_floor_at(bush+refuge_side*.536+look*.56)
	shelter.rotation.y=atan2(-look.z,look.x)
	scope.add_child(shelter)
	_cover(bush-refuge_side*.48+look*.31,.74,1.65)
	_cover(bush+refuge_side*.61+look*.56,.71,.46)
	var tree_at=_floor_at(spot+look*.93+right*2.05)
	marks.CoverTree.position=tree_at
	var trunk=MeshInstance3D.new()
	trunk.mesh=Growth.mesh(2,2.26)
	trunk.position=tree_at
	trunk.rotation.y=atan2(look.x,look.z)
	scope.add_child(trunk)
	_cover(tree_at+right*.6,1.56,2.61)
	_cover(tree_at-right*.6,1.18,.92)
	marks.TwigRight.position=_floor_at(spot+right*6.+look*1.5)+Vector3.UP*.12
	twig.position=marks.TwigRight.position
	# Ferns open along the line of sight. The central fronds stay below eye level.
	for j in 9:
		var a=j*TAU/9.
		var at=bush+right*.61*cos(a)+look*.55*sin(a)
		# Lower the rear fronds in the narrow shoulder-camera lane, retaining
		# the bank of leaves between the crouching body and the watcher.
		var size=1.61+.16*cos(2.*a+.5) if absf(cos(a))>.54 else .92
		if sin(a)<-.18:size=.34
		if sin(a)>.15:
			size=.575 if absf(cos(a))<.55 else .72
			at+=right*cos(a)*.52
		_cover(at,size,a+.41)
	perch=land.standing_position(site.perch)+Vector3.UP*1.535
	q.owl.show()
	shade(0.)
	sit(0.)
	q.owl.reset_physics_interpolation()

# Local light response on the two timber snags. The same bark/feathers
# catch the beam during the lean, with no swap of either mesh.
func shade(t):
	var catch=smoothstep(4.11,5.77,t)
	var seen=smoothstep(10.67,12.36,t)
	site.wood[0].albedo_color=Color(.065,.061,.056).lerp(Color(.63,.56,.48),catch)
	site.wood[1].albedo_color=Color(.065,.061,.056).lerp(Color(.55,.49,.42),seen)
	for mat in plumage:mat.albedo_color=Color(.043,.042,.04).lerp(Color(.68,.65,.61),seen)

func sit(t):
	# Tuck the primary flight feathers on the existing rig, then unfold them
	# into the authored takeoff. The disc swivels independently of the breast.
	var tuck=1.-smoothstep(13.66,13.96,t)
	var glance=smoothstep(9.69,10.28,t)-smoothstep(11.16,12.08,t)
	var face=(q.home-perch).slide(Vector3.UP).normalized()
	q.owl.transform=Transform3D(Basis.looking_at(face,Vector3.UP,true)*Basis(Vector3.RIGHT,-.55*tuck),perch)
	var i=owl_rig.find_bone("Disc")
	var rest=owl_rig.get_bone_rest(i).basis
	owl_rig.set_bone_pose_rotation(i,(Basis(Vector3.UP,glance*1.03)*Basis(Vector3.RIGHT,.43*tuck)*rest).get_rotation_quaternion())
	for side in [-1.,1.]:
		for k in 3:
			i=owl_rig.find_bone(("L" if side>0. else "R")+str(k))
			rest=owl_rig.get_bone_rest(i).basis
			var fold=Basis(Vector3.UP,side*[1.31,.34,-.32][k]*tuck)
			owl_rig.set_bone_pose_rotation(i,(fold*rest).get_rotation_quaternion())

func reveal_shadow():
	actor.perform(global_transform*Transform3D(facing,marks.Watcher.position),"shadow",0.,{"turn":0.})
	_blackout()
	actor.reset_physics_interpolation()

func _part_hair(amount):
	for s in [-1.,1.]:
		var lock=actor.ids["CurtainL" if s<0 else "CurtainR"]
		actor.sk.set_bone_pose_rotation(lock,Quaternion(Vector3.BACK,s*lerpf(-.39,.054,amount))*Quaternion(Vector3.RIGHT,-.035))

func restore_materials():
	for part in saved:part.material_override=saved[part]
	saved.clear()

func impact():
	sound.position=marks.Watcher.position

func line(angry):
	inhale.stream=preload("res://assets/forest5/enough.res") if angry else preload("res://assets/forest5/oh_no.res")
	inhale.volume_db=-4. if angry else -11.
	inhale.play()
	q.world.chase.encounter._talk("Arey, bahut ho gaya!" if angry else "Oh no...",1.76 if angry else 1.2)

func _cue(t):
	return last<t and timer>=t

func _shoulder():
	rest_yaw=player.rotation.y
	var base=to_local(player.global_position)
	var eye_at=base+Vector3.UP*floor_y
	marks.ReturnEye.position=eye_at
	near_point=marks.Watcher.position
	# The distraction comes from the side, just beyond the right verge.
	var away=(refuge_side+look*.31).normalized()
	twig.position=_floor_at(near_point+away*5.8)+Vector3.UP*.2
	exit_point=_floor_at(near_point+away*1.51)
	bed.volume_db=-34.
	bed.play()
	var target=marks.Watcher.position+Vector3.UP*1.31
	var dolly=target-look*1.17+look.cross(Vector3.UP)*.16
	dolly.y=maxf(_floor_at(dolly).y+1.02,target.y+.18)
	marks.Twist.position=dolly
	shot.environment=eye.environment
	shot.cull_mask=eye.cull_mask
	shot.position=to_local(eye.global_position)
	shot.global_basis=eye.global_basis
	shot.fov=eye.fov
	shot.make_current()
	shot.reset_physics_interpolation()

func _stride(distance,span):
	var phase=PI*distance/.63
	var weight=smoothstep(0.,.38,distance)*(1.-smoothstep(span-.45,span,distance))
	for s in [-1.,1.]:
		var suffix=".L" if s>0 else ".R"
		var reach=sin(phase)*s*weight
		var step=Vector3(s*.138,.106+.09*maxf(0.,cos(phase)*s)*weight,.026+.29*reach)
		actor._chain("thigh"+suffix,"shin"+suffix,"foot"+suffix,step,Vector3(.35*s,.32,1.))
		actor._rotate("upper_arm"+suffix,Basis(Vector3.RIGHT,.22*reach))
	if weight>.13:sound.step(int((phase+PI*.5)/PI))

func _stalk(spot,t):
	# Turn the shoulders under the already reversed head, then advance.
	
	var twist=smoothstep(1.9,5.9,t)
	var pivot=smoothstep(6.42,8.22,t)
	var target=marks.ReturnEye.position
	var dir=(-look*.44+look.cross(Vector3.UP)*.90).normalized()
	var basis=Basis.looking_at(dir.normalized(),Vector3.UP,true)
	var yaw=facing.z.signed_angle_to(basis.z,Vector3.UP)
	if yaw<0.:yaw+=TAU
	var travel=smoothstep(7.28,12.85,t)
	var path=spot
	var leave=t-escaped if escaped>=0. else -1.
	var move=smoothstep(4.07,5.91,leave)
	var walk=(exit_point-near_point).slide(Vector3.UP)
	var arc=dir.signed_angle_to(walk,Vector3.UP)
	var body=smoothstep(3.8,4.64,leave)
	# Search along the trail beyond the bush, never face the concealed eye.
	var scan=smoothstep(9.,13.,t)*(-.24+.34*sin(t*1.51)+.12*sin(t*2.83))
	var head=lerpf(scan,arc,smoothstep(1.1,1.8,leave))
	# Hold the profile from 1.80 to 3.80. Counter-rotate as the body follows.
	head_angle=PI*(twist-pivot)+head*pivot-arc*body
	if leave>=0.:path=_floor_at(near_point.lerp(exit_point,move))
	actor.global_transform=global_transform*Transform3D(Basis(Vector3.UP,yaw*pivot+arc*body)*facing,path)
	if leave>=0.:_stride(walk.length()*move,walk.length())
	else:_stride(0.,1.)
	_part_hair(smoothstep(.17,.88,twist))
	var lean=.095+.017*sin(3.7*t)+.13*travel*(1.-body)
	actor._rotate("spine_03",Basis(Vector3.RIGHT,lean))
	var pitch=.27-.33*twist+travel*(.23+.04*sin(3.*t))*(1.-body)
	actor._rotate("head",Basis(Vector3.UP,head_angle)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,.097*sin(1.78*t)*twist))
	actor._expression(.88-.82*twist,.06*twist,.58*twist,0.)
	# Crouched eye stays on the sheltered side of the tree.
	var lean_out=smoothstep(.0,1.56,t)
	var check=smoothstep(9.5,10.36,leave)
	var rise=smoothstep(10.41,11.45,leave)
	var run=smoothstep(11.31,11.82,leave)
	var close=smoothstep(1.5,3.31,t)-smoothstep(6.,8.36,t)
	var pulse=(.004*sin(t*2.12)+.002*sin(t*3.8))*(.15 if breath.active else 1.)
	var base=to_local(player.global_position)
	var eye_at=base+Vector3.UP*(lerpf(floor_y,player.standing_camera_height,rise)+pulse)
	var right=look.cross(Vector3.UP)
	var offset=right*(.10*lean_out+.12*check)+Vector3.UP*.085*lean_out
	shot.position=(eye_at+offset*(1.-rise)).lerp(marks.Twist.position,close)
	shot.fov=lerpf(lerpf(eye.fov,53.,lean_out-rise),37.,close)
	var center=path+Vector3.UP*.79-right*.95
	var aim=(spot+Vector3.UP*1.27).lerp(center,lean_out)
	aim=aim.lerp(spot+Vector3.UP*1.493,close)
	var view=Basis.looking_at(aim-shot.position)
	var trail=(site.forward+(marks.Trigger.position-marks.Concealment.position).normalized()*.34).slide(Vector3.UP).normalized()
	var travel_basis=Basis.looking_at(trail)
	shot.basis=view.slerp(travel_basis,smoothstep(10.38,11.52,leave))
	var heading=shot.global_rotation.y
	player.rotation.y=lerp_angle(rest_yaw,heading,lean_out)
	if rise>0. and player.crouched and player._standing_clear():player.restore_stance(false)
	if run>0.:
		player.haveli_pull_velocity=global_basis*trail*player.sprint_speed*run
		eye.position.y=shot.position.y-base.y
		eye.rotation=Vector3(shot.global_rotation.x,0,0)
	bed.volume_db=-34.-10.*smoothstep(12.,14.,t)+10.*smoothstep(0.,2.,leave)-36.*rise
	sound.position=path
	sound.twist(last,t)
	if _cue(8.97) or _cue(11.78) or _cue(14.12) or _cue(16.34) or _cue(18.28):sound.breathe(int(t*1.5))
	if escaped>=0.:
		if _cue(escaped+1.):twig.play()
		if _cue(escaped+4.19):q._sound("bush",near_point,-11.,0)
		if _cue(escaped+5.91):departure.begin_at(actor.global_position,shot.global_position)
		if departure.visible:
			if leave>=6.83:
				actor.hide()
				covered=true
			departure.sample_at((leave-5.91)*1.25)
	# Light remains on the camera side and attenuates in the near field.
	q.ember.position=path-look*.67+Vector3.UP*1.63
	q.ember.light_energy*=lerpf(1.,.84,travel)*(1.-smoothstep(5.91,6.77,leave))
	return leave>=12.05

func advance(age):
	var spot=marks.Watcher.position
	var sway=.015*sin(age*2.67)+.006*sin(age*5.27)
	actor._rotate("spine_03",Basis(Vector3.RIGHT,.095+sway*(1.-smoothstep(6.68,6.8,age)+smoothstep(7.48,8.42,age))))
	if q.stone_hit_at<0.:return false
	if q._at(7.):restore_materials()
	q.ember.light_energy=smoothstep(7.,10.,age)*(.54+.024*sin(age*5.))
	if age<10.:
		sound.rise(age-7.)
		if q._at(8.17):line(false)
		return false
	if q._at(10.):
		sound.stop()
		prompt.open(eye,actor.global_position)
	if not decision:
		decision=prompt.resolve()
		if decision:
			resolved_at=age
			if decision>0:
				q.hold.sequence=null
				q.hold.weight=0.
				q.hold.curl=0.
				q._sound("leaves",marks.Concealment.position,-9.,0)
			else:_scream()
		else:return false
	var t=age-resolved_at
	if decision<0:
		_capture(t)
		return false
	if hidden_at<0.:
		var down=smoothstep(.04,.91,t)
		var bush=marks.Concealment.position
		q._walk_to(bush,2.84)
		eye.position.y=lerpf(prior_y,floor_y,down)
		q._aim(spot+Vector3.UP*1.27,1.,-.033*sin(down*PI))
		if down>=1. and (to_local(player.global_position)-bush).slide(Vector3.UP).length()<.17:
			player.restore_stance(true)
			player.haveli_pull_velocity=Vector3.ZERO
			hidden_at=age
			_shoulder()
		return false
	if caught>=0.:
		_close_attack(age-caught)
		return false
	timer=maxf(0.,age-maxf(hidden_at,15.))
	if _stalk(spot,timer):
		q.eye=eye.transform
		q.bearing=player.rotation.y
		finish(true)
		return true
	if timer>=10.4 and escaped<0.:
		if not breath.prepared:
			breath.prepare()
		var result=breath.update_test(timer-last,14.28-timer)
		if result:
			breath.cancel()
			if result<0:
				caught=age
				still_basis=actor.global_basis
				sound.stop()
				_scream()
			else:escaped=timer
	last=timer
	return false

func _scream():
	inhale.stream=SCREAM
	inhale.volume_db=-4.
	inhale.play()

func _close_attack(t):
	var rush=smoothstep(.035,.42,t)
	var target=shot.position
	var dir=(near_point-target).slide(Vector3.UP).normalized()
	var goal=target+dir*.47-Vector3.UP*1.53
	actor.global_position=to_global(near_point.lerp(goal,rush))
	actor.global_basis=still_basis.slerp(global_basis*Basis.looking_at(-dir,Vector3.UP,true),rush)
	actor._rotate("head",Basis(Vector3.UP,head_angle*(1.-rush)))
	actor._expression(.04,rush,.96,0.)
	for side in [-1.,1.]:
		var suffix=".L" if side>0 else ".R"
		actor._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,Vector3(.295*side,.827,.124).lerp(Vector3(.27*side,1.45,.46),rush),Vector3(.64*side,1.25,.01))
	shot.look_at(to_global(near_point+refuge_side*.95+Vector3.UP*.79).lerp(to_global(target+dir),rush))
	q.ember.position=to_local(actor.global_position)-dir*.36+Vector3.UP*1.59
	q.ember.light_energy=1.-.72*rush
	if t>=.81:
		q._clear()
		q.world.loop.ending.show_capture(q.world.safe)

func _capture(t):
	var turn=smoothstep(0.,.23,t)
	var rush=pow(smoothstep(.08,.68,t),2.)
	var aim=to_local(eye.global_position)
	var path=marks.Watcher.position.lerp(aim+facing.z*.48-Vector3.UP*1.53,rush)
	path.y+=.56*sin(PI*rush)
	var basis=facing*Basis(Vector3.UP,PI*turn)
	actor.global_transform=global_transform*Transform3D(basis,path)
	actor._rotate("head",Basis(Vector3.RIGHT,.27-.31*turn))
	_part_hair(turn)
	actor._expression(.04,turn,.96,0.)
	for s in [-1.,1.]:
		var suffix=".L" if s>0 else ".R"
		actor._chain("upper_arm"+suffix,"forearm"+suffix,"hand"+suffix,Vector3(.295*s,.827,.124).lerp(Vector3(.27*s,1.45,.46),turn),Vector3(.64*s,1.25,.01))
		actor._fingers(suffix,.21+.53*turn)
	q.ember.position=path-facing.z*.48+Vector3.UP*1.55
	q.ember.light_energy=1.94-1.21*rush
	q._aim(path+Vector3.UP*1.56,smoothstep(0.,.22,t),.032*sin(t*64.)*rush*eye.get_node("Hands").camera_motion)
	if t>=.98:
		q._clear()
		q.world.loop.ending.show_capture(q.world.safe)

# Release movement as the shoulder shot ends. Blend from the low eye point unless
# the player holds crouch. Keep standing checks in the player controller.
func handoff(dt):
	if momentum>0.:
		momentum=maxf(0.,momentum-dt)
		var free=Input.get_vector("move_left","move_right","move_forward","move_back").is_zero_approx()
		player.haveli_pull_velocity=-player.global_basis.z*player.sprint_speed*smoothstep(0.,.19,momentum) if free else Vector3.ZERO

func finish(completed=false):
	if not staged:return
	if hidden_at>=0.:departure.reset()
	breath.cancel()
	bed.stop()
	momentum=0.
	sound.stop()
	actor.hide()
	shade(15.)
	restore_materials()
	prompt.cancel()
	eye.make_current()
	eye.fov=original_fov
	for item in hidden_ui:item.show()
	hidden_ui.clear()
	player.crouch_allowed=crouch_rule
	if completed:momentum=.19
	else:player.restore_stance(false)
	if led and completed:
		q.world.phone.global_transform=eye.global_transform
		q.world.phone.show()
		q.world.phone.set_process(true)
	normal_breath.stream_paused=false
	normal_breath.set_process(true)
	normal_breath.rest=4.
	inhale.stop()
	twig.stop()
	if not completed:
		for node in scope.get_children():node.queue_free()
	staged=false
