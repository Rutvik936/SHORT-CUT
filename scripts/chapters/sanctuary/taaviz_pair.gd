extends Node3D
## Two bundled prayer cords with capped brass amulet cases. All dimensions in metres.
func _init():
	var brass=StandardMaterial3D.new()
	brass.albedo_color=Color("#e6b35a")
	brass.metallic=.54
	brass.roughness=.36
	var cord=StandardMaterial3D.new()
	cord.albedo_color=Color("#922e18")
	cord.roughness=.94
	for side in [-1.,1.]:
		var bundle=Node3D.new()
		add_child(bundle)
		bundle.position=Vector3(.006*side,.014*side,side*.005)
		bundle.rotation.z=.12*side
		var loop=TorusMesh.new()
		loop.rings=22
		loop.ring_segments=6
		loop.inner_radius=.015
		loop.outer_radius=.0185
		loop.material=cord
		var thread=part(bundle,loop,Vector3(0,.011,-.002))
		thread.rotation.x=PI*.5
		thread.scale.x=1.28
		for k in range(-1,2):
			var tube=CylinderMesh.new()
			tube.radial_segments=12
			tube.rings=1
			tube.top_radius=.006 if k==0 else .0078
			tube.bottom_radius=tube.top_radius
			tube.height=.032 if k==0 else .003
			tube.material=brass
			part(bundle,tube,Vector3(k*.015,0.,0.)).rotation.z=PI*.5

func part(parent,mesh,at):
	var piece=MeshInstance3D.new()
	piece.mesh=mesh
	piece.position=at
	piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)
	return piece
