extends RefCounted
## Tree inspection has its own moving camera and shoulder brace.
var origin
var hide
var view
var yaw
var pitch

func enter(g):
	origin=g.player.position
	yaw=g.player.rotation.y
	pitch=g.eye.rotation.x
	view=g.eye.global_transform
	hide=g.grove.trail.get_node("CoverTree").position
	g._lock()
	g.body.set_process(false)
	g.body.rig.get_node("OfficeShirt").show()
	g.body.gait=0.
	g.body.panic_lean=0.

func sample(g,t,dt):
	var h=g.watcher
	var body=g.body
	var hero=g.player
	# Cross to the blind side before she passes the rim. Only risk a look
	# once her retreating footsteps are well beyond the far side.
	var settle=smoothstep(.04,1.26,t)
	var retreat=smoothstep(4.44,5.51,t)
	var danger=smoothstep(1.14,2.77,t)*(1.-retreat)
	var exit=smoothstep(7.21,8.39,t)
	var peek=smoothstep(5.85,7.23,t)*(1.-exit)
	var angle=-.31-.105*danger+.93*peek+.45*exit
	var radial=Vector3(sin(angle),0,cos(angle))
	var p=hide+radial*(1.64+.2*exit)+Vector3.UP*origin.y
	hero.position=origin.lerp(p,settle)
	hero.rotation.y=lerp_angle(yaw,1.2-.34*danger-1.52*peek,settle*(1.-exit))
	g.eye.rotation.x=lerpf(pitch,-.025,settle)
	hero.velocity=Vector3.ZERO
	body._process(dt)
	var sk=body.rig
	var breathe=sin(3.1*t)*(.012-.01*danger)
	var tilt=Basis.from_euler(Vector3(-.25-.19*danger+breathe,-.18*peek,.09*danger))
	sk.set_bone_pose_rotation(1,tilt.get_rotation_quaternion())
	sk.set_bone_pose_rotation(2,Quaternion.from_euler(Vector3(-.13+.14*peek,-.56-.25*danger+.24*peek,.07)))
	# One palm stays on the bark. The other suppresses his breathing when
	# she stops to listen. Solve both hands relative to the moving rig.
	for i in 2:
		var arm=body._arms[i]
		var shoulder=sk.get_bone_global_pose(arm).origin
		var point=sk.get_bone_global_pose(arm+2).origin
		var brace=hide+radial*1.268+Vector3(.048*sin(t),.95-.17*danger+.12*peek,0)
		var hand=sk.to_local(g.to_global(brace))
		var weight=settle*(1.-exit)
		if i==0:
			hand=sk.get_bone_global_pose(2)*Vector3(-.054,.02,-.147)
			weight*=smoothstep(1.02,1.71,t)*(1.-smoothstep(4.94,5.97,t))
		var pole=Vector3(2.*i-1.,-.7,.12)
		var target=Transform3D(Basis(Vector3.RIGHT,1.32),point.lerp(hand,weight))
		body._solve(arm,shoulder,target,pole,Vector3.RIGHT,tilt,body.ARM)
		body._fingers(arm+3,2.*i-1.,.28+.17*danger+.05*sin(4.7*t),0.,0.)

	# Keep Bhakshi on the far/right side. She investigates a twig on that
	# side, touches the bark, listens, then turns away along the same lane.
	var near=hide+Vector3(1.66,0,-.52)
	var goal=near.lerp(hide+Vector3(1.59,0,.24),smoothstep(1.4,3.21,t))
	var listen=smoothstep(2.14,3.48,t)-smoothstep(4.18,4.91,t)
	if t>4.44:goal=g.grove.trail.get_node("WhisperBush").position+Vector3(1.65,0,-1.)
	var dist=h.at.distance_to(goal)
	h.walk(goal if dist>.035 else h.at,1.72 if t<4.44 else 2.26,.2*sin(t*1.72))
	if listen>0.:
		h.gaze=lerpf(h.gaze,-.81+.22*sin(t*3.1)+1.85*smoothstep(3.81,4.29,t),listen)
	h.pose()
	if listen>0.:
		var a=g.actor
		var wrist=a._pose("hand.R").origin
		var bark=a.sk.to_local(g.to_global(hide+Vector3(1.245,1.25-.13*listen,.18)))
		a._chain("upper_arm.R","forearm.R","hand.R",wrist.lerp(bark,listen),Vector3(-1.,-.52,-.14))
		a._fingers(".R",.17)
	if g._at(.82):g.sound("cloth",p,-13.)
	if g._at(1.48) or g._at(6.23):g.sound("soft",p,-13.)
	if g._at(2.46) or g._at(3.32):g.sound("pulse",p,-14.)
	if g._at(3.89):g.sound("twig",hide+Vector3(3.8,0,-2.5),-11.)
	var press=smoothstep(.96,3.72,t)-smoothstep(4.31,6.39,t)
	var lens=hide+Vector3(1.85+.52*press+.51*peek,1.46-.31*press,4.04-.62*press-.69*peek)
	var focus=hide+Vector3(.72+.26*press+.72*peek,1.01,1.02-.24*press-1.72*peek)
	g._look(lens,focus,58.-7.*press)
	var blend=smoothstep(0.,.98,t)*(1.-exit)
	var eyes=view if t<1. else g.eye.global_transform
	g.shot.global_transform=eyes.interpolate_with(g.shot.global_transform,blend)
	g.shot.fov=lerpf(g.base_fov,g.shot.fov,blend)
	sk.visible=blend>.26
	g.shot.set_cull_mask_value(19,blend>.36)
