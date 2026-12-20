extends Node3D
## Hand-placed discoveries. Sweep small profiles into one static surface per group.
const BONE=Color(.51,.455,.352)
const CLAY=Color(.61,.273,.112)
const RED=Color(.71,.085,.036)
const ASH=Color(.105,.079,.062)
const HIDE=Color(.346,.231,.159)
const TREE=Vector2(-6.4,-1491.1)
const CIRCLE=Vector2(-23.4,-1494.65)
const PYRE=Vector2(36,-1512.2)
const DOE=Vector2(-4.3,-1455.6)
const RACK=Vector2(26.5,-1526.5)
var spots={TREE:"rite",CIRCLE:"rite",PYRE:"rite",DOE:"deer",RACK:"deer"}
var bank
var changes=[]
var rng=RandomNumberGenerator.new()
var mat=ShaderMaterial.new()
var verts=PackedVector3Array()
var shades=PackedColorArray()
var normals=PackedVector3Array()
var indices=PackedInt32Array()
var pivot:Vector2
var yaw=0.

func build(land):
	bank=land
	mat.shader=preload("res://scripts/forest5/patina.gdshader")
	mat.set_shader_parameter("weather",preload("res://assets/forest5/basalt.res"))
	mat.set_shader_parameter("bark",preload("res://assets/ui/menu/environment/textures/island_tree_01_diff_1k.jpg"))
	mat.set_shader_parameter("grain",preload("res://assets/ui/menu/environment/textures/forest_floor_diff_1k.jpg"))
	rng.seed=567
	pivot=DOE
	yaw=.96
	_deer(false)
	_commit("Deer")
	pivot=RACK
	yaw=1.27
	_deer(true)
	_commit("Weathered")
	pivot=TREE
	yaw=0.
	_tree()
	_commit("Vermilion")
	pivot=CIRCLE
	_offerings(false)
	_commit("StoneCircle")
	pivot=PYRE
	_offerings(true)
	_commit("ColdAsh")
	for stage in range(1,5):
		pivot=TREE
		match stage:
			1:
				_sash(.82,1.2,.49,.062)
			2:
				for j in 5:
					var angle=(j-2)*.46
					var p=Vector3(sin(angle),.035,cos(angle))*.83
					_bone(p,p+Vector3(.22*cos(angle),0,-.22*sin(angle)))
				_skull(Vector3(0,.118,.91),.84)
			3:
				for j in 3:
					_sash(1.43+j*.16,j*2.15,.6+j*.21,.071)
				for j in 9:_diya(Vector3(cos(.38*j),.04,sin(.38*j))*1.29)
			4:
				for j in 3:
					var at=Vector3(0,1.06+j*.43,.32)
					_skull(at,.86)
					_sash(at.y+.06,.2,.39,.051)
				for j in 11:
					var angle=.31*j
					var p=Vector3(cos(angle),.07,sin(angle))*1.57
					_bone(p,p+Vector3(.08*cos(angle),.28,.1*sin(angle)))
		changes.append(_commit("Return"+str(stage)))
	phase(0)

func phase(n):
	for j in changes.size():changes[j].visible=j<n

func _commit(label):
	var a=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=verts
	a[Mesh.ARRAY_NORMAL]=normals
	a[Mesh.ARRAY_COLOR]=shades
	a[Mesh.ARRAY_INDEX]=indices
	var model=MeshInstance3D.new()
	model.name=label
	model.mesh=ArrayMesh.new()
	model.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	model.material_override=mat
	model.position=bank.standing_position(pivot)
	model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	model.visibility_range_end=30.
	add_child(model)
	verts=PackedVector3Array()
	shades=PackedColorArray()
	normals=PackedVector3Array()
	indices=PackedInt32Array()
	return model

func _sweep(path,widths,color,flat=1.,steps=8):
	var reference=Vector3.UP
	var ax=(path[-1]-path[0]).normalized()
	if absf(ax.y)>.77:reference=Vector3.RIGHT
	var first=verts.size()
	var last_u=Vector3.ZERO
	var base=bank.grade(pivot)
	for i in path.size():
		var axis=(path[mini(i+1,path.size()-1)]-path[maxi(0,i-1)]).normalized()
		var u=reference.cross(axis).normalized()
		if i and absf(last_u.dot(axis))<.995:u=last_u.slide(axis).normalized()
		last_u=u
		var v=axis.cross(u)
		for j in steps:
			var a=j*TAU/steps
			var p=(path[i]+widths[i]*(u*cos(a)+v*sin(a)*flat)).rotated(Vector3.UP,yaw)
			p.y+=bank.grade(pivot+Vector2(p.x,p.z))-base
			verts.append(p)
			normals.append((u*cos(a)+v*sin(a)/flat).normalized().rotated(Vector3.UP,yaw))
			var value=color*Color(.87+.052*sin(i*1.48+j),.89,.84)
			value.a=1. if pivot==DOE or pivot==RACK else 0.
			shades.append(value)
			if i:
				var b=first+(i-1)*steps+j
				var c=first+(i-1)*steps+(j+1)%steps
				indices.append_array([b,b+steps,c,c,b+steps,c+steps])

func _rod(a,b,r,c):
	_sweep([a,a.lerp(b,.08),a.lerp(b,.86),b],[.001,r,r*.89,.001],c)
func _oval(p,size,c):
	var path=[]
	var radii=[]
	for j in 9:
		var a=PI*j/8.
		path.append(p-Vector3.RIGHT*cos(a)*size.x)
		radii.append(.0001+size.z*sin(a))
	_sweep(path,radii,c,size.y/size.z,12)
func _bone(a,b):
	_sweep([a,a.lerp(b,.07),a.lerp(b,.22),a.lerp(b,.72),a.lerp(b,.94),b],[.011,.028,.012,.011,.023,.009],BONE)
func _skull(p,k):
	_sweep([p+Vector3(0,.025,-.14)*k,p+Vector3(0,.034,-.073)*k,p,p+Vector3(0,-.05,.115)*k,p+Vector3(0,-.065,.177)*k],[.013*k,.097*k,.091*k,.045*k,.033*k],BONE,.91,12)
	_oval(p+Vector3(0,-.05,.169)*k,Vector3(.024,.016,.01)*k,ASH)
	for side in [-1.,1.]:
		var eye=p+Vector3(.075*side,.015,.017)*k
		_oval(eye,Vector3(.026,.033,.035)*k,ASH)
		_rod(eye+Vector3(-.01,.034,-.03)*k,eye+Vector3(-.01,.028,.045)*k,.013*k,BONE)
		var root=p+Vector3(.051*side,.09,-.062)*k
		_sweep([root,root+Vector3(.088*side,.099,-.08)*k,root+Vector3(.143*side,.185,-.123)*k,root+Vector3(.162*side,.28,-.025)*k],[.023*k,.017*k,.012*k,.001],BONE.darkened(.26))
		_rod(root+Vector3(.077*side,.093,-.077)*k,root+Vector3(.052*side,.206,.01)*k,.011*k,BONE)

# All profiles share the original discovery pivot. X follows the spine,
# +Z points towards the hooves of the animal lying on its side.
func _head():
	var hide=HIDE
	var pale=Color(.553,.44,.31)
	var nose=Color(.069,.049,.039)
	_sweep([Vector3(.29,.163,-.065),Vector3(.41,.185,-.06),Vector3(.58,.125,-.114),Vector3(.694,.10,-.165),Vector3(.78,.089,-.135)],
		[.133,.156,.102,.075,.061],hide,.96,14)
	_sweep([Vector3(.658,.112,-.17),Vector3(.727,.118,-.162),Vector3(.79,.111,-.148),Vector3(.843,.097,-.117),Vector3(.92,.065,-.046),Vector3(.976,.054,-.002),Vector3(.991,.054,.012)],
		[.046,.095,.102,.085,.058,.049,.024],hide,.82,16)
	_sweep([Vector3(.766,.071,-.091),Vector3(.805,.065,-.047),Vector3(.894,.047,.004),Vector3(.952,.035,.041)],
		[.038,.047,.029,.008],pale,.58)
	_oval(Vector3(.974,.068,.005),Vector3(.036,.027,.045),nose)
	_oval(Vector3(.807,.184,-.137),Vector3(.039,.012,.027),Color(.235,.133,.07))
	_oval(Vector3(.811,.194,-.13),Vector3(.016,.007,.009),nose)
	_sweep([Vector3(.777,.177,-.153),Vector3(.806,.198,-.144),Vector3(.839,.179,-.119)],[.004,.011,.002],pale,.68)
	for s in [-1.,1.]:
		var p=Vector3(.727,.144+.037*s,-.18)
		var ear=[p,p+Vector3(-.035,.016,.034*s-.050),p+Vector3(-.072,.019,.060*s-.116),p+Vector3(-.090,.002,.068*s-.166)]
		_sweep(ear,[.014,.042,.039,.001],hide,.38)
		_sweep([ear[0],ear[1]+Vector3.UP*.012,ear[2]+Vector3.UP*.01,ear[3]],[.002,.03,.025,.0005],Color(.268,.149,.108),.27)
	_sweep([Vector3(.652,.105,-.191),Vector3(.65,.085,-.268),Vector3(.58,.05,-.33)],[.022,.035,.001],hide,.33)

func _deer(bare):
	var aged=BONE.darkened(.16)
	# A handful of curled leaves and twigs settle into the soil under each skeleton.
	var litter=RandomNumberGenerator.new()
	litter.seed=61 if bare else 19
	for i in 47:
		var p=Vector3(litter.randf_range(-1.,1.),.012,litter.randf_range(-.42,.81))
		var step=Vector3.RIGHT.rotated(Vector3.UP,litter.randf_range(0.,TAU))*litter.randf_range(.041,.096)
		if i%8==0:
			_sweep([p,p+step*1.8,p+step*3.3+Vector3(.04,.0,.04)],[.011,.009,.002],ASH)
		else:
			_sweep([p-step,p,p+step*.5,p+step+Vector3.UP*.016],[.001,.031,.023,.001],Color(.32,.216,.09)*litter.randf_range(.57,1.2),.17,5)
	if not bare:
		_sweep([Vector3(-.696,.13,.03),Vector3(-.602,.162,.034),Vector3(-.48,.177,.025),Vector3(-.36,.175,.022),Vector3(-.25,.145,.015),Vector3(-.085,.111,.016),Vector3(.055,.10,.014),Vector3(.239,.122,.021),Vector3(.365,.166,.016),Vector3(.468,.164,0),Vector3(.512,.14,-.01)],
			[.018,.163,.219,.224,.196,.176,.187,.191,.203,.162,.094],HIDE,.84,18)
		_sweep([Vector3(-.548,.211,-.094),Vector3(-.679,.167,-.132),Vector3(-.779,.112,-.194),Vector3(-.812,.069,-.19)],
			[.035,.051,.03,.002],Color(.49,.367,.26),.72)
		# Weathered, recessed patches between the exposed ribs.
		_sweep([Vector3(-.207,.21,.016),Vector3(-.115,.24,.031),Vector3(.014,.236,.064),Vector3(.155,.238,.036),Vector3(.268,.23,.01)],
			[.019,.109,.152,.147,.026],Color(.161,.074,.043),.34,13)
		_head()
	else:
		# The atlas vertebrae meet the base of the skull, with its jaw resting in the litter.
		var skull=Vector3(.724,.112,-.142)
		var save=verts.size()
		_skull(skull,.96)
		var pivot3=skull.rotated(Vector3.UP,yaw)
		var rot=Basis(Vector3.UP,1.23)*Basis(Vector3.FORWARD,-.26)
		for i in range(save,verts.size()):
			verts[i]=pivot3+rot*(verts[i]-pivot3)
			normals[i]=rot*normals[i]
		for s in [-1.,1.]:
			var p=Vector3(.72,.069,-.12+s*.045)
			_sweep([p+Vector3(-.04,.035,-.018),p,p+Vector3(.078,-.032,.035),p+Vector3(.155,-.038,.047)],[.01,.022,.012,.007],aged)
			var hip=Vector3(-.405,.095,-.113+s*.058)
			_sweep([hip+Vector3(-.115,.012,-.052),hip+Vector3(-.082,.021,.018),hip,hip+Vector3(.071,.01,.063)],[.01,.075,.042,.008],aged,.57)
		_bone(Vector3(-.52,.047,-.36),Vector3(-.32,.024,-.48))
		for j in 22:
			var x=-.51+j*.053
			var p=Vector3(x,.092+.023*sin(5.*x),-.157-.037*sin(x*6.))
			_oval(p,Vector3(.031,.031,.026),aged)
			_rod(p,p+Vector3(-.022,.004,-.042-.029*sin(3.*x)),.012,aged)
			if j%2:_rod(p,p+Vector3(.006,.04,.018),.01,aged)
	for j in range(0 if bare else 2,12 if bare else 10):
		var a=(j-6.5)/6.
		var path=[]
		var radii=[]
		for i in (10 if bare else (6 if j==3 or j==8 else 9)):
			var t=-1.43+i*.31+.029*cos(j)
			var arc=cos(t)
			var y=.092+(.214-.063*a*a)*arc if bare else .202+(.113-.027*a*a)*arc+.008*sin(j*2.)
			path.append(Vector3(-.193+j*.043+.043*sin(t)-.017*arc+.007*sin(3.*t+j),y,(.181-.041*a*a)*sin(t)+.024))
			radii.append(.0125-.00059*i+.0019*sin(j))
		_sweep(path,radii,aged if bare else Color(.443,.339,.245),.78)
	for side in [-1.,1.]:
		for s in [-1.,1.]:
			var front=side>0.
			var a=Vector3(.362*side,.138+s*.06,.03)
			var b=a+Vector3((-.102 if front else .113)+s*.082,-.027,.216)
			var h=b+Vector3((.105 if front else -.218)+s*.159,-.04,.225-.034*s)
			var tip=h+Vector3(.112*s+(.014 if front else -.094),-.041,.173+.042*s)
			tip.y=.027 if s<0. else .043
			if front and s>0.:
				tip=h+Vector3(.166,-.045,.044)
			if not front and s<0.:
				h+=Vector3(.082,.012,-.005)
				tip+=Vector3(.19,0.,.001)
			if bare:
				_oval(b,Vector3(.024,.023,.021),aged)
				_oval(h,Vector3(.016,.019,.019),aged)
				_bone(a,b)
				_bone(b,h)
				_bone(h,tip)
				_rod(b.lerp(h,.16),h+Vector3(.004,0.,.018),.006,aged)
			else:
				_sweep([a,a.lerp(b,.36),b,b.lerp(h,.36),b.lerp(h,.84),h,h.lerp(tip,.18),h.lerp(tip,.83),tip],
					[.113,.107 if not front else .091,.061,.047,.026,.032,.022,.017,.022],HIDE.darkened(.16 if s<0. else .04),.83,11)
				for toe in [-1.,1.]:
					var end=tip+Vector3(.034+toe*.015,-.007,.061-toe*.009)
					_sweep([tip,tip.lerp(end,.47),end],[.014,.018,.004],ASH,.81)

func _sash(y,angle,length,r):
	var cloth=RED.darkened(rng.randf_range(0.,.29))
	var path=[]
	var widths=[]
	for i in 37:
		var a=angle+i*.18
		path.append(Vector3(sin(a)*.347,y+.031*sin(a*3.)+.002*i,cos(a)*.348))
		widths.append(r)
	_sweep(path,widths,cloth,.65)
	var knot=path[0]
	_oval(knot,Vector3(.089,.077,.063),cloth)
	for s in [-1.,1.]:
		var ends=[]
		for j in 11:
			var t=j*.1
			ends.append(knot+Vector3(t*.081*s,-t*length*(.86+.12*s),.034+.036*sin(t*11.)+.021*s).rotated(Vector3.UP,angle))
		_sweep(ends,[.038,.044,.034,.042,.044,.037,.03,.034,.029,.021,.009],cloth,.18,6)

func _diya(p):
	var path=[]
	var widths=[]
	for j in 17:
		var a=TAU*j/16.
		path.append(p+Vector3(.082*cos(a),.031+.016*maxf(0.,cos(a*2.)),.061*sin(a)))
		widths.append(.009)
	_sweep(path,widths,CLAY,1.,6)
	_oval(p,Vector3(.081,.036,.062),CLAY)
	_oval(p+Vector3.UP*.027,Vector3(.071,.012,.049),ASH)
	_rod(p+Vector3(.031,.03,0),p+Vector3(.10,.065,0),.007,ASH)

func _tree():
	# Weathered old trunk grows through an older, narrower red binding.
	bank._pair("Broadleaf 3 near",TREE+Vector2(.03,-.49),Vector3(1.1,1.42,1.1),.1,-.16)
	bank._pair("Broadleaf 3 LOD",TREE+Vector2(.03,-.49),Vector3(1.1,1.42,1.1),.1,-.16)
	_sweep([Vector3.DOWN*.2,Vector3.UP*.27,Vector3.UP*1.6,Vector3.UP*2.8,Vector3.UP*4.45],[.46,.34,.3,.23,.135],Color(.21,.15,.115),1.,14)
	for j in 8:
		var end=Vector3(cos(j*2.4),0,sin(j*2.4))
		_sweep([Vector3.UP*.62,end*.42+Vector3.UP*.09,end*.85,end*1.35-Vector3.UP*.055],[.185,.087,.046,.009],Color(.256,.171,.11))
	_sash(1.19,-.48,.66,.085)
	_sash(1.08,.64,.42,.043)
	for j in 3:
		_rod(Vector3(-.089,.81+j*.061,.302),Vector3(.084,.806+j*.061,.299),.017,Color(.87,.259,.04))
	_oval(Vector3(0,.865,.326),Vector3(.022,.055,.014),RED)
	for i in 4:_diya(Vector3((i-1.5)*.28,.052,.54+sin(i*3.)*.1))
	bank.terrain.fence(bank.standing_position(TREE-Vector2(.23,0)),bank.standing_position(TREE+Vector2(.23,0)),self)

func _offerings(burnt):
	_oval(Vector3(0,-.026,0),Vector3(1.08,.057,.87),ASH if burnt else Color(.251,.154,.097))
	if burnt:
		for i in 13:
			var a=rng.randf()*TAU
			var p=Vector3(sin(a),.13,cos(a))
			_rod(p*.89,-p*.3+Vector3.UP*.105,rng.randf_range(.031,.075),ASH.lightened(rng.randf_range(0.,.22)))
		for i in 4:
			var p=Vector3(-.73,.0,i*.088)
			_sweep([p,p+Vector3(.28,.07,.046),p+Vector3(.43,.04,.23),p+Vector3(.69,.044,.34)],[.046,.076,.054,.02],RED.darkened(.39),.17)
		_diya(Vector3(.51,.04,.64))
	else:
		for i in 18:
			var angle=i*TAU/18.
			var p=Vector3(cos(angle),.05,sin(angle))*(1.+rng.randf_range(-.04,.05))
			_oval(p,Vector3(.158,.123,.142)*rng.randf_range(.76,1.24),Color(.314,.29,.25))
			if i%3==1:_diya(p*.72)
		_skull(Vector3(0,.16,0),1.22)
		for i in 7:
			var p=Vector3(sin(i),.12,cos(i))
			_bone(p*.31,p*.61)
	for i in 31:
		var p=Vector3(rng.randf_range(-.79,.79),.046,rng.randf_range(-.7,.7))
		_oval(p,Vector3(.026,.016,.033)*rng.randf_range(.46,1.14),CLAY if i%3 else Color(.84,.49,.078))
