extends MeshInstance3D
## Helix, concha and antihelix in the existing head bone's frame, in metres.
func _init():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bands=[.012,.21,.38,.54,.68,.77,.88,.96,1.]
	var depth=[.078,.079,.087,.09,.086,.095,.098,.091,.074]
	var tint=[.33,.48,.72,.96,.77,.96,1.,.96,.72]
	for i in bands.size()-1:
		for j in 32:
			for delta in [Vector2i(0,0),Vector2i(0,1),Vector2i(1,1),Vector2i(0,0),Vector2i(1,1),Vector2i(1,0)]:
				var k=i+delta.x
				var a=TAU*(j+delta.y)/32.
				var y=cos(a)*bands[k]
				var z=sin(a)*bands[k]
				var lobe=smoothstep(.48,.95,-y)
				var x=depth[k]+.005*lobe-.007*smoothstep(.35,.93,-z)
				x+=.006*exp(-21.*((y+.18)*(y+.18)+(z+.48)*(z+.48)))
				st.set_color(Color(.56,.32,.21)*tint[k])
				st.add_vertex(Vector3(x,.065+.034*y,.012+.017*z*(1.+.2*y)+.006*y))
	st.generate_normals()
	st.index()
	mesh=st.commit()
	var mat=StandardMaterial3D.new()
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.roughness=.89
	material_override=mat
	layers=1<<18
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()
