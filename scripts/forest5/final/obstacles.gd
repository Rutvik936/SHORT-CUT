extends Node3D
## Moving obstacles only. The trail scene owns all distances and cover.
var shapes=[]
var debris=preload("res://scripts/forest5/final/debris.gd").new()
var direction=1.
var slabs=[]
var mat=ShaderMaterial.new()

func _limb(parent,a,b,r,tip):
	var axis=b-a
	var mesh=CylinderMesh.new()
	mesh.height=axis.length()+.045
	mesh.bottom_radius=r
	mesh.top_radius=tip
	mesh.radial_segments=14
	mesh.material=mat
	var branch=MeshInstance3D.new()
	parent.add_child(branch)
	branch.mesh=mesh
	branch.position=(a+b)*.5
	branch.quaternion=Quaternion(Vector3.UP,axis.normalized())
	branch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func build(trail):
	mat=trail.get_node("Corridor/Trunk0").mesh.material
	add_child(debris)
	for index in 5:
		var b=StaticBody3D.new()
		add_child(b)
		b.name=["Sweep","Log","Roots","Side","Slant"][index]
		slabs.append(b)
		var col=CollisionShape3D.new()
		var box=BoxShape3D.new()
		b.add_child(col)
		col.shape=box
		shapes.append(col)
		if index==2:
			for i in 8:
				var p=Vector3(i*1.35-5.,-.2,.24*sin(i*1.32))
				var crest=p+Vector3(.34+.23*sin(i*4.),.62+.086*sin(i),-.17)
				var knot=crest+Vector3(.27+.18*cos(i),-.065,.094)
				var end=p+Vector3(1.4,0,.1)
				_limb(b,p,crest,.23,.175)
				_limb(b,crest,knot,.18,.15)
				_limb(b,knot,end,.16,.21)
				var fork=knot+Vector3(-.27,-.11,.36)
				_limb(b,knot,fork,.122,.079)
				_limb(b,fork,p+Vector3(.61,.02,.4),.088,.038)
			box.size=Vector3(12,.6,.84)
			col.position.y=.30
		elif index!=3:
			var r=.21 if index==0 else .397
			var width=10. if index==0 else 20.
			_limb(b,Vector3.LEFT*width*.5,Vector3.RIGHT*width*.5,r*1.04,r*.97)
			for i in 13:
				var base=Vector3((i/12.-.5)*width,0,0)
				var end=base+Vector3(.56*cos(i*4.),.52+.42*cos(i),.52*sin(i))
				_limb(b,base,end,.14,.08)
				_limb(b,end,end+Vector3(.32,.54,-.27),.083,.021)
				_limb(b,end,end+Vector3(-.25,.25,.27),.06,.016)
			box.size=Vector3(width,2.*r,.7)
	reset()

func reset():
	for b in slabs:
		b.hide()
		b.collision_layer=0
		b.position.y=-14.
	debris.clear()

func animate(idx,where,u):
	var b=slabs[idx]
	if idx==3:return
	b.show()
	b.position=where
	b.rotation=Vector3.ZERO
	if idx==0:
		b.position+=Vector3(-direction*lerpf(13.,4.76,u),1.25+.32*(1.-u),0.)
		b.rotation.z=-direction*(.21-.25*u)
		b.rotation.y=PI if direction<0. else 0.
	elif idx==2:
		b.position.y=-.89*(1.-u)
	else:
		b.position.y=1.144+6.6*(1.-u*u)
		b.rotation.z=(1.-u)*.275
		b.rotation.y=.148 if idx==4 else 0.
	b.collision_layer=1 if u>=.99 else 0

func clear(idx):
	slabs[idx].collision_layer=0
