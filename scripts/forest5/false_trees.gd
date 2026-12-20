extends RefCounted
## Three static growth patterns shared between the banks and the observation site.
## Branch collars, tapered splits and trailing vines break up the tree line.
static func mesh(kind:int,weight:float=1.) -> ArrayMesh:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top=[-.28,.26,-.16][kind]
	_taper(st,[Vector3(0,-.63,0),Vector3.ZERO,Vector3(.07,.68,0),Vector3(top*.52,1.52,.06),Vector3(top,2.14,0),Vector3(top*.56,3.1,.07),Vector3(.26,4.6,.31),Vector3(-.23,6.9,1.)],[.42,.39,.25,.22,.16,.14,.083,.014],weight)
	for i in 5:
		var n=Vector3.FORWARD.rotated(Vector3.UP,i*2.41)
		_taper(st,[Vector3.UP*.64,n*.33+Vector3.UP*.17,n*.74+Vector3.DOWN*.02,n+Vector3.DOWN*.28],[.118,.142,.073,.01],weight)
	for s in [-1.,1.]:
		var elbow=Vector3(.53*s,1.79+.32*s,0)
		if kind==2:elbow.y+=.76
		var end=Vector3(1.23*s,2.51+s*.34,-.27)
		_taper(st,[Vector3(top*.56,1.45,.03),elbow,end,end+Vector3(.57*s,1.,.39)],[.109,.084,.043,.006],weight)
		_taper(st,[elbow,elbow+Vector3(.21*s,.51,.21),elbow+Vector3(.12*s,1.32,.54)],[.051,.03,.004],weight)
		if kind==1:
			_taper(st,[Vector3(.35*s,-.32,0),Vector3(.36*s,.76,.05),elbow,end],[.14,.104,.074,.009],weight)
		else:
			for j in range(3+kind):
				var a=elbow.lerp(end,.16*j)
				var b=a+Vector3(-.086*s,-.37,0.)
				var c=b+Vector3(.08*sin(j),-.42-.3*cos(j*3.),.091)
				_taper(st,[a,b,c,c+Vector3(-.08,-.19,-.04)],[.022,.016,.009,.001],1.)
	var mat=StandardMaterial3D.new()
	mat.albedo_texture=preload("res://assets/ui/menu/environment/textures/island_tree_01_diff_1k.jpg")
	mat.albedo_color=Color(.49,.45,.39)
	mat.roughness=.98
	mat.metallic_specular=.1
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	st.index()
	return st.commit()

static func _taper(st,path,radii,weight):
	var prev=[]
	for i in path.size():
		var d=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var x=d.cross(Vector3.BACK).normalized()
		var ring=[]
		for j in 11:
			var n=x.rotated(d,j*TAU/10.)
			var point=path[i]+n*radii[i]*weight*(1.+.054*cos(j*PI*.8))
			ring.append([point,n,Vector2(j*.1,path[i].y*.52)])
			if i>0 and j>0:
				for vert in [prev[j-1],ring[j-1],ring[j],prev[j-1],ring[j],prev[j]]:
					st.set_uv(vert[2])
					st.set_normal(vert[1])
					st.add_vertex(vert[0])
		prev=ring

# Jagged crown on the first snag, broken-off perch on the second.
static func snag(perched:bool)->ArrayMesh:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_taper(st,[Vector3(.02,-.36,0),Vector3.ZERO,Vector3(-.046,.43,.05),Vector3(.048,.88,0),Vector3(-.012,1.22,.02),Vector3(.016,1.41,.015)],[.32,.285,.191,.151,.19,.095],1.)
	if not perched:
		_taper(st,[Vector3(.0,1.28,0),Vector3(.037,1.51,.01),Vector3(.067,1.66,-.03),Vector3(.052,1.73,-.03)],[.16,.155,.118,.045],1.)
		for j in 5:
			_taper(st,[Vector3(.02,1.62,.03),Vector3(.036*j-.04,1.71+.051*sin(j*2.),.033*cos(j))],[.042,.005],1.)
	else:
		_taper(st,[Vector3(-.09,1.33,0),Vector3(.15,1.37,.044),Vector3(.33,1.37,.07),Vector3(.5,1.43,.03)],[.092,.067,.045,.008],1.)
	for s in [-1.,1.]:
		var elbow=Vector3(s*.287,1.16+.038*s,.004)
		var tip=Vector3(s*.36,.69-.084*s,.09)
		_taper(st,[Vector3(0,1.27,.01),elbow,Vector3(.365*s,.94,.03),tip,tip+Vector3(.12*s,-.08,-.09)],[.156,.083,.055,.038,.007],1.)
		for j in 10:
			var a=Vector3(s*.098,1.32+.03*cos(j),0)
			var b=elbow+Vector3(.052*cos(1.4*j),.134*sin(.84*j),.126*sin(j))
			var c=b+Vector3(-.05*s,-.17,.029)
			_taper(st,[a,b,c,c+Vector3(.062*sin(j),-.33-.29*cos(j*3.),-.022)],[.045,.029,.018,.002],1.)
		for j in 4:
			var root=Vector3(.39*s,.07,.22*j-.33)
			_taper(st,[Vector3(0,.57,0),root,root*1.7-Vector3.UP*.29],[.11,.069,.003],1.)
	var bark=StandardMaterial3D.new()
	bark.albedo_texture=preload("res://assets/ui/menu/environment/textures/island_tree_01_diff_1k.jpg")
	bark.albedo_color=Color(.38,.35,.31)
	bark.cull_mode=BaseMaterial3D.CULL_DISABLED
	bark.roughness=1.
	bark.metallic_specular=.06
	st.set_material(bark)
	st.index()
	return st.commit()
