extends RefCounted
## Temporary, local facial morphs for Rutvik's skinned cinematic head.
## Keep the UVs and rest topology intact and release the copy on leaving the shot.
var head
var original

func _init(rig):
	head=rig.get_node("HeadAndNeck")
	original=head.mesh
	var mesh=ArrayMesh.new()
	mesh.add_blend_shape("Speech")
	mesh.add_blend_shape("Doubt")
	mesh.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for i in original.get_surface_count():
		var a=original.surface_get_arrays(i)
		var poses=[]
		for shape in 2:
			var morph=[]
			morph.resize(Mesh.ARRAY_MAX)
			var v=a[Mesh.ARRAY_VERTEX].duplicate()
			if i<=1:
				for j in v.size():
					var p=v[j]
					var front=(1.-smoothstep(-.115,-.077,p.z))*(1.-smoothstep(.036,.058,absf(p.x)))
					if shape==0:
						p.y-=.009*front*(1.-smoothstep(1.547,1.58,p.y))
					else:
						var lip=1.-smoothstep(.006,.026,absf(p.y-1.562))
						var brow=1.-smoothstep(.008,.032,absf(p.y-1.646))
						p.y+=front*(.004*lip*smoothstep(.005,.023,absf(p.x))+.0035*brow*signf(p.x))
					v[j]=p
			morph[Mesh.ARRAY_VERTEX]=v
			morph[Mesh.ARRAY_NORMAL]=a[Mesh.ARRAY_NORMAL]
			morph[Mesh.ARRAY_TANGENT]=a[Mesh.ARRAY_TANGENT]
			poses.append(morph)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,poses)
		mesh.surface_set_material(i,original.surface_get_material(i))
	head.mesh=mesh

func act(t,talk,doubt,fear):
	var jaw=.41+.23*sin(t*22.)+.13*sin(t*31.) if talk else 0.
	head.set_blend_shape_value(0,maxf(jaw,.95*fear))
	head.set_blend_shape_value(1,doubt)

func restore():
	head.mesh=original
