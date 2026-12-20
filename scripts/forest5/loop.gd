extends "res://scripts/chapters/jungle_loop.gd"

func _build_route() -> void:
	ghat = preload("res://scripts/forest5/bank.gd").new()
	ghat.name = "SafeGhat"
	ghat.build(road)
	safe.parking_area = ghat.PARKING
	safe.relief_areas = ghat.relief_areas

func _cross(on_bike: bool, translation: Vector3) -> void:
	super(on_bike,translation)
	if road.phone.visible:
		road.phone.global_position+=translation
		road.phone.reset_physics_interpolation()
	if not ending.running:
		road.returned(completed_loops)

const CROSSING="res://scenes/chapters/final_forest.tscn"
var destination
var requested=false
var leaving=false

func _physics_process(delta:float)->void:
	super(delta)
	if leaving or not safe.active or ending.running:return
	var q=road.encounters
	if not requested:
		requested=true
		var error=ResourceLoader.load_threaded_request(CROSSING)
		if error!=OK:push_error("Forest approach request failed: "+error_string(error))
	if not destination:
		var status=ResourceLoader.load_threaded_get_status(CROSSING)
		if status==ResourceLoader.THREAD_LOAD_FAILED:
			push_error("Cannot prepare the forest approach")
			set_physics_process(false)
		elif status==ResourceLoader.THREAD_LOAD_LOADED:
			destination=ResourceLoader.load_threaded_get(CROSSING).instantiate()
			destination.get_node("Grove").build(ghat)
		return
	# Reaching the mandir path is enough, even if Rutvik missed the ritual site.
	if not onward_seen or q.active or not q._can_act():return
	var p=road.to_local(player.global_position)
	if ONWARD_END.has_point(Vector2(p.x,p.z)) and safe.state.meter_value(&"health")>0.:
		leaving=true
		_depart.call_deferred()

func _depart():
	if not safe.active or ending.running:
		leaving=false
		return
	var next=destination
	destination=null
	get_tree().root.add_child(next)
	next.begin(self)

func _exit_tree():
	if is_instance_valid(destination):destination.free()

