extends Node3D
## Dynamic pedestrian animation for the saved urban street environment.
## Static road geometry, props, material variants, and collision are authored in urban_street.tscn.

const StreetModels := preload("res://scripts/traffic/street_models.gd")
const PEOPLE := [
	preload("res://assets/street/business-man.glb"), preload("res://assets/street/business-woman.glb"),
	preload("res://assets/street/casual-man.glb"), preload("res://assets/street/casual-woman.glb"),
	preload("res://assets/street/local_man.glb"), preload("res://assets/street/local_woman.glb"),
	preload("res://assets/street/casual-man.glb")
]
var _walkers: Array[Dictionary] = []
var _animations: Array[AnimationPlayer] = []
var _lod_time := 0.

func _ready() -> void:
	_spawn_footpath_pedestrians()

func _process(delta: float) -> void:
	_lod_time -= delta
	if _lod_time <= 0.:
		_lod_time = .25
		var eye := get_viewport().get_camera_3d()
		if eye:
			for anim in _animations:
				var d := eye.global_position.distance_to((anim.get_parent() as Node3D).global_position)
				anim.active = d < 88.
	if _walkers.is_empty():
		return
	for walker in _walkers:
		var root: Node3D = walker.node
		var dir: float = walker.dir
		var speed: float = walker.speed
		var min_x: float = walker.min_x
		var max_x: float = walker.max_x
		root.position.x += dir * speed * delta
		if root.position.x >= max_x:
			root.position.x = max_x
			walker.dir = -1.0
			root.rotation.y = -PI * 0.5
		elif root.position.x <= min_x:
			root.position.x = min_x
			walker.dir = 1.0
			root.rotation.y = PI * 0.5


func _spawn_footpath_pedestrians() -> void:
	var group := Node3D.new()
	group.name = "FootpathPedestrians"
	add_child(group)

	var specs := [
		{"pos": Vector3(-12.0, 0.14, -4.18), "walk": true, "dir": 1.0, "min_x": -18.0, "max_x": 28.0, "speed": 1.15, "phase": 0.0},
		{"pos": Vector3(18.0, 0.14, -4.22), "walk": true, "dir": -1.0, "min_x": 4.0, "max_x": 52.0, "speed": 1.05, "phase": 1.7},
		{"pos": Vector3(44.0, 0.14, 4.18), "walk": true, "dir": 1.0, "min_x": 12.0, "max_x": 74.0, "speed": 1.1, "phase": 3.1},
		{"pos": Vector3(-14.5, 0.14, 4.20), "walk": true, "dir": -1.0, "min_x": -26.0, "max_x": -5.0, "speed": 0.95, "phase": 2.2},
		{"pos": Vector3(-9.2, 0.14, -4.35), "walk": false, "yaw": 0.35},
		{"pos": Vector3(-8.3, 0.14, -4.30), "walk": false, "yaw": -2.4},
		{"pos": Vector3(24.2, 0.14, 4.42), "walk": false, "yaw": 3.0},
	]

	for x in [39.,68.,88.,115.,143.,164.,181.]:
		var side := 1. if int(x)%2==0 else -1.
		specs.append({"pos":Vector3(x,.14,4.16*side),"walk":true,"dir":side,"min_x":x-13.,"max_x":x+11.,"speed":1.+.13*side,"phase":x*.53})
		specs.append({"pos":Vector3(x+2.,.14,-4.57*side),"walk":false,"yaw":side*.38})
	for i in specs.size():
		var spec: Dictionary = specs[i]
		var ped := PEOPLE[i if i<7 else (i/2)%4].instantiate() as Node3D
		ped.name = "Pedestrian_%02d" % i
		ped.position = spec.pos
		group.add_child(ped)
		if spec.walk:
			ped.rotation.y = PI * .5 if spec.dir > 0. else -PI * .5
			_walkers.append({"node":ped,"dir":spec.dir,"min_x":spec.min_x,"max_x":spec.max_x,"speed":spec.speed})
		else:
			ped.rotation.y = spec.yaw
		var players := ped.find_children("*","AnimationPlayer",true,false)
		if players.is_empty():
			var mesh: MeshInstance3D = ped.find_children("*","MeshInstance3D",true,false)[0]
			var height := 1.73 if i == 4 else 1.59
			ped.scale = Vector3.ONE * height / mesh.get_aabb().size.y
			ped.position.y -= mesh.get_aabb().position.y * ped.scale.y
			var breath := ped.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
			breath.tween_property(ped,"scale:y",ped.scale.y*1.003,1.8+i*.12)
			breath.tween_property(ped,"scale:y",ped.scale.y,2.1)
		else:
			StreetModels.outfit(ped,[Color("476378"),Color("9e6054"),Color("86967d"),Color("c5a477"),Color("735760")][i%5])
			StreetModels.contact(ped,.61,.48)
			_animations.append(players[0])
			var anim: AnimationPlayer = players[0]
			var clip := "Walk" if spec.walk else "Idle"
			anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			anim.play(clip)
			anim.speed_scale = spec.speed / 1.2 if spec.walk else 1.
			anim.seek(fmod(spec.get("phase",0.),anim.current_animation_length), true)
