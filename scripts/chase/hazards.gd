extends Node3D
## Pooled swept wood and fractured granite. Distances are relative to each
## hazard's crossing, so a rider slowing down keeps their warning distance.
# Signed lane at the end of the wood, measured from the attacking bank.
# The paired roots leave a 3.30 m centre gap. Single roots leave 3.20 m opposite.
const ROOT_TIP={"R01":-.75,"R02":1.65,"R03":-.75}
const ROOT_BASE=5.6
const WOOD_SPAN=6.5
var route
var models={}
var pieces=[]
var bark=StandardMaterial3D.new()
var stone=StandardMaterial3D.new()
var rng=RandomNumberGenerator.new()

func build(terrain):
	route=terrain
	rng.seed=39541
	bark.albedo_texture=preload("res://assets/ui/menu/environment/textures/island_tree_01_diff_1k.jpg")
	bark.normal_enabled=true
	bark.normal_texture=preload("res://assets/ui/menu/environment/textures/island_tree_01_nor_gl_1k.jpg")
	bark.albedo_color=Color(.7,.59,.46)
	bark.roughness=.68
	bark.cull_mode=BaseMaterial3D.CULL_DISABLED
	stone.albedo_texture=preload("res://assets/environments/chase_Diffuse.res")
	stone.normal_enabled=true
	stone.normal_texture=preload("res://assets/environments/chase_nor_gl.res")
	stone.roughness_texture=preload("res://assets/environments/chase_Rough.res")
	stone.uv1_triplanar=true
	stone.uv1_scale=Vector3.ONE*.57
	stone.albedo_color=Color(.69,.73,.78)
	stone.cull_mode=BaseMaterial3D.CULL_DISABLED
	for shape in ["root","arch","branch","tree"]:models[shape]=_wood(shape)
	for i in 3:models["rock"+str(i)]=_granite(i)
	for i in 3:
		var item=MeshInstance3D.new()
		item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(item)
		pieces.append(item)
		item.hide()

func _tube(s,path,radius,tip):
	var dist=0.
	var last=[]
	var ring=10
	for i in path.size():
		var center=path[i]
		var tangent=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var u=tangent.cross(Vector3.BACK).normalized()
		var v=tangent.cross(u)
		var row=[]
		var f=float(i)/(path.size()-1)
		var r=lerpf(radius,tip,f)*(.95+.08*cos(i*2.1))
		var len=0. if i==0 else center.distance_to(path[i-1])
		for j in ring+1:
			var a=TAU*j/ring
			row.append(center+(cos(a)*u+sin(a)*v)*r*(1.+.085*sin(a*3.+i*.51)))
		if i>0:
			for j in ring:
				for k in [0,1,2,1,3,2]:
					var b=j+(k%2)
					s.set_uv(Vector2(float(b)/ring,(dist+(len if k>1 else 0.))*.54))
					s.add_vertex(row[b] if k>1 else last[b])
		dist+=len
		last=row

func _wood(kind):
	var s=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(bark)
	var trunk=kind=="tree"
	var root=kind=="root"
	var main=[]
	for i in 26:
		var f=i/25.
		var y=.072*sin(f*14.) if trunk else .13*sin(f*11.)
		if root:y+=.73*sin(PI*f*.86)+.19*sin(18.*f)
		if kind=="arch":y=.15*sin(PI*f)-1.65*pow(absf(f*2.-1.),14.)
		main.append(Vector3(-f*(7.08 if trunk else WOOD_SPAN),y,.17*sin(13.*f+.3)))
	_tube(s,main,.53 if trunk else .31,.15 if trunk else .071)
	for j in 12:
		var n=3+j*2 if j<11 else 22
		var p=main[n]
		var d=Vector3(-rng.randf_range(.23,.88),rng.randf_range(.15,.86),rng.randf_range(.41,1.4)*(-1 if j%2 else 1))
		if root:d.y=-p.y-.16
		if root or kind=="arch":
			# Keep the lateral forks inside the same boundary as the main tip.
			d.x=maxf(d.x,(-WOOD_SPAN-p.x)/1.18)
		if trunk:d*=1.3
		var mid=p+d*.6+Vector3(.085,.13,-.05)
		_tube(s,[p,p+d*.27,mid,p+d,p+d*1.18+Vector3(.04,.12,0)],.138 if trunk else .082,.009)
		_tube(s,[mid,mid+Vector3(.14,.18,.11),mid+Vector3(.085,.26,.22)],.047,.003)
	if trunk:
		for i in 11:
			var ray=Vector3(.59+.19*sin(i*2.3),cos(i*2.4),sin(i*2.4))
			_tube(s,[main[0],ray*.44,ray*.83+Vector3(.11,.15,0),ray*1.14],.17,.028)
	s.generate_normals()
	s.generate_tangents()
	return s.commit()

# The duck-only limb grows from the nearest left trunk. Bend the base into
# the crossing plane before reaching the asphalt, even on a curved section.
const DUCK_TIP=5.15
const DUCK_FRACTION=.61
const DUCK_UNDERSIDE=1.36
var duck_base=Vector3.ZERO

func prepare_duck(d):
	var row=route.trunks[0]
	var index=clampi(row.bsearch(Vector2(d,-INF)),0,row.size()-1)
	if index>0 and absf(row[index-1].x-d)<absf(row[index].x-d):index-=1
	var tree=row[index]
	duck_base=route.point(tree.x,tree.y)-route.point(d)
	duck_base.y=0.
	var s=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(bark)
	var main=[]
	var count=32
	for i in count+1:
		var f=float(i)/count
		var x=lerpf(duck_base.x,DUCK_TIP,f)
		var span=smoothstep(duck_base.x,-4.3,x)
		var z=span*(-duck_base.z+.09*sin(12.*f))
		# Taper from the trunk while keeping the lower edge at the duck clearance.
		var y=lerpf(.25,.103,f)+.018*sin(15.*f)
		main.append(Vector3(x-duck_base.x,y,z))
	_tube(s,main,.25,.103)
	for i in [5,9,14,18,21,25,29]:
		var p=main[i]
		var fork=Vector3(.52+.22*cos(i),.52+.24*sin(i),.73*sin(i*1.7))
		var joint=p+fork*.55+Vector3.UP*.08
		_tube(s,[p,joint,p+fork,p+fork*1.32+Vector3(.09,.12,.08)],.079,.012)
		_tube(s,[joint,joint+Vector3(.11,.21,-.13),joint+Vector3(.28,.39,-.2)],.042,.007)
	s.generate_normals()
	s.generate_tangents()
	models["duck"]=s.commit()

func duck_hit(lane,crouch):
	# As with the other chase hazards, use the scripted crossing test so
	# the motorcycle's tall riding collider can pass under the limb.
	return lane>=duck_base.x and lane<=DUCK_TIP and crouch<DUCK_FRACTION

func _granite(seed_value):
	var s=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(stone)
	var last=[]
	for i in 15:
		var phi=(i/14.-.5)*PI
		var row=[]
		for j in 25:
			var a=(j%24)*TAU/24.
			var p=Vector3(cos(phi)*cos(a),sin(phi),cos(phi)*sin(a))
			var d=p*(1.+.083*sin(7.*p.x+2.*p.y+seed_value)+.063*cos(11.*p.z+4.*p.y)+.036*sin(21.*p.y-9.*p.x))
			d.y=clampf(d.y,-.73,.88)
			d.x=clampf(d.x+.14*d.y,-.96,.96)
			row.append(d)
		if i>0:
			for j in 24:
				for k in [0,2,1,1,2,3]:
					var b=j+k%2
					var p=row[b] if k>1 else last[b]
					s.set_uv(Vector2(float(b)/24.,(i-(0 if k>1 else 1))/14.))
					s.set_normal(p.normalized())
					s.add_vertex(p)
		last=row
	s.generate_tangents()
	return s.commit()

func clear():
	for item in pieces:item.hide()

func display(slot,kind,d,side,age):
	var item=pieces[slot]
	var rock=kind.begins_with("S")
	var tree=kind=="T01"
	var root=kind.begins_with("R")
	var key="rock"+str(slot) if rock else ("tree" if tree else ("root" if root else "branch"))
	if kind=="B01":
		item.mesh=models["duck"]
		item.show()
		var height=lerpf(5.9,DUCK_UNDERSIDE,age*age)
		item.transform=Transform3D(Basis(Vector3.BACK,.52*(1.-age)),route.point(d,0.,height)+duck_base)
		return
	if kind=="R03":key="arch"
	item.mesh=models[key]
	item.show()
	if tree or kind=="S03":
		_hurl(item,tree,d,side,age)
		return
	var x=5.6
	var a=0.
	var y=0.
	var width=1.
	var yaw=0.
	if rock:
		var size=1.68
		x=1.33
		y=size*.68+10.*(1.-age*age)
		item.transform=Transform3D(Basis.from_euler(Vector3(.86*(1.-age),side*(slot+.6)*age,0.)).scaled(Vector3(1.41,1.,1.)*size),route.point(d,side*x,y))
		return
	if root:
		y=lerpf(-.44,-.06,age)
		x=ROOT_BASE
		if kind=="R03":y=lerpf(-1.5,1.48,age)
		width=(ROOT_BASE-ROOT_TIP[kind])/WOOD_SPAN*maxf(.01,age)
	else:
		y=lerpf(5.9,1.42 if kind!="B02" else .42,age*age)
		a=-.52*(1.-age)
		if kind=="B03":yaw=1.33*(1.-age)
	item.transform=Transform3D(Basis(Vector3.UP,yaw+(PI if side<0 else 0.))*Basis(Vector3.BACK,a)*Basis.from_scale(Vector3(width,1.,1.)),route.point(d,side*x,y))

func _hurl(item,tree,d,side,age):
	var lift=smoothstep(.16,.51,age)
	var windup=smoothstep(.5,.64,age)
	var fly=clampf((age-.64)/.36,0.,1.)
	var in_air=lift*(1.-fly)
	var h=4.*fly*(1.-fly)
	var depth=d+(4.8+windup)*(1.-fly)
	if tree:
		var tilt=-PI*.5+lift*1.07-.17*windup
		var y=.42+in_air*(3.1+.38*windup)+1.96*h
		var yaw=side*.44*in_air+(PI if side<0 else 0.)
		item.transform=Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,tilt*(1.-fly))*Basis.from_scale(Vector3(1.08,1.,1.)),route.point(depth,side*(5.6-.91*in_air),y))
	else:
		var x=lerpf(7.8,2.45,lift)
		var y=1.92+in_air*(3.41+.34*windup)+1.19*h
		var spin=Basis.from_euler(Vector3(.41*lift-2.15*fly,.6*side*lift,.32*fly))
		item.transform=Transform3D(spin.scaled(Vector3(3.81,2.82,2.82)),route.point(depth,side*lerpf(x,1.28,fly),y))

