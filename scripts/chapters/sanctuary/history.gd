extends Control
## The 94 s clock includes the 1.5 s cut after the curse.
const ROOT = "res://assets/temple/history/"
const PANELS = ["B01_Village","B02_Living_Bhakshi","B03_Disappearances","B04_Ritual_Discovery",
	"B05_Villagers_Retaliate","B06_Bhakshi_Curse","B07_Abandoned_Village","B08_Pandit_Protector"]
const SECONDS = [12.,10.,12.,12.,12.,10.,12.,14.]
const DEPTH = ["background","character","foreground","effects"]
const START = [Vector3(.5,.5,1.),Vector3(.68,.95,1.14),Vector3(0,.5,1.1),Vector3(.50,.50,1.),
	Vector3(.05,.5,1.12),Vector3(.5,.58,1.),Vector3(.35,.55,1.13),Vector3(.94,.95,1.64)]
const END = [Vector3(.58,.49,1.09),Vector3(.67,.05,1.12),Vector3(1,.5,1.1),Vector3(.72,.53,1.13),
	Vector3(.97,.5,1.12),Vector3(.52,.34,1.16),Vector3(.5,.5,1.),Vector3(.23,.23,1.05)]
var panel = -1
var frames = {}
var queued = {}
var paths = {}
var fx: ColorRect
var clock = 0.

func _ready():
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in PANELS.size():
		var stem = ROOT + PANELS[i]
		paths[i] = {}
		for slot in DEPTH:
			var path = stem+"_"+slot+".png"
			if ResourceLoader.exists(path): paths[i][slot]=path
		if not paths[i].has("background"): paths[i]["background"]=stem+".png"
	fx = ColorRect.new()
	fx.material = ShaderMaterial.new()
	fx.material.shader = preload("res://scripts/chapters/sanctuary/haze.gdshader")
	add_child(fx)
	fx.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_request(0)
	_request(1)

func _request(i):
	if i >= PANELS.size() or queued.has(i): return
	for path in paths[i].values():
		ResourceLoader.load_threaded_request(path)
	queued[i]=true

func _take(i):
	var frame=Control.new()
	add_child(frame)
	move_child(fx,-1)
	frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for slot in DEPTH:
		if not paths[i].has(slot): continue
		var art=TextureRect.new()
		art.name=slot
		art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		art.texture=ResourceLoader.load_threaded_get(paths[i][slot])
		frame.add_child(art)
	frames[i]=frame
	queued.erase(i)
	_request(i+1)

func clear():
	for i in queued:
		for path in paths[i].values():
			ResourceLoader.load_threaded_get(path)
	queued.clear()
	for f in frames.values(): f.queue_free()
	frames.clear()
	hide()

func seek(t):
	clock=t
	var extent=get_viewport_rect().size
	size=Vector2(16,9)*minf(extent.x/16.,extent.y/9.)
	position=(extent-size)*.5
	var i=0
	var local=t
	while i<7 and local>=SECONDS[i]:
		local-=SECONDS[i]
		i+=1
	if panel!=i:
		panel=i
		_take(i)
		fx.material.set_shader_parameter("shot",i)
	for j in frames.keys():
		if j<i and (local>=1. or i==6):
			frames[j].queue_free()
			frames.erase(j)
			continue
		var age=local if j==i else SECONDS[j]+local
		var w=smoothstep(-.5,SECONDS[j]+1.,age)
		var camera=START[j].lerp(END[j],w)
		for art in frames[j].get_children():
			var depth=DEPTH.find(art.name)
			frame_art(art,size,camera,depth)
			if depth>0:art.position+=depth*Vector2(4.*(w-.5),sin(t*.68)*.75)
		frames[j].modulate.a=smoothstep(0.,1.,age) if j==i else 1.
	fx.material.set_shader_parameter("age",local)
	modulate.a=0. if i==5 and local>=8.5 else 1.-smoothstep(93.,94.,t)

static func frame_art(art: TextureRect, extent: Vector2, camera: Vector3, depth := 0) -> void:
	var src := art.texture.get_size()
	art.size = src * maxf(extent.x / src.x, extent.y / src.y) * (camera.z + .014 * depth)
	art.position = (extent - art.size) * Vector2(camera.x, camera.y)
