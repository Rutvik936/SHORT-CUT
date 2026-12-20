extends Node3D

const Bike := preload("res://scripts/vehicles/motorcycle.gd")
const Canister := preload("res://scripts/props/petrol_canister.gd")
const CanisterScene := preload("res://scenes/props/petrol_canister.tscn")
const Geometry := preload("res://scripts/chapters/perfect_return_geometry.gd")
const Sleep := preload("res://scripts/chapters/temple_sleep.gd")
const REACH := 2.50
const FULL_TANK := 20.0
const EXTERIOR_SELLER := Vector3(3.65, 0, -82.80)
const EMPTY_RECOVERY := Transform3D(Basis.IDENTITY, Geometry.CANISTER_SOCKET)

enum Seller { PUNCH, ABUSE, COMFORT, TALK, LEAVE, SKIP }

var haveli
var safe
var bike: Bike
var player: CharacterBody3D
var hands
var pursuit
var geometry: Geometry
var canister: Canister
var seller_exterior: StaticBody3D
var seller_shutter: Dictionary = {}
var last_canister_pose := Transform3D.IDENTITY
var has_recovery_pose := false
var refuel_complete := false
var lift_time := 0.0
var recovery_failed := false
var stuck_push := false
var _manual_time := 0.0
var _manual_distance := 0.0
var _previous_bike := Vector3.ZERO
var _canister_sample := 0.0
var _unreachable_time := 0.0


func configure(host) -> void:
	haveli = host
	safe = host.safe
	bike = safe.bike
	player = safe.player
	hands = safe.interaction
	pursuit = safe.finale.pursuit
	_previous_bike = bike.global_position


func open_exit() -> void:
	if is_instance_valid(geometry):
		return
	geometry = Geometry.new()
	geometry.name = "PerfectReturnGeometry"
	add_child(geometry)
	geometry.build(haveli.route == Sleep.TOILET_ROUTE)
	if not is_instance_valid(canister):
		canister = CanisterScene.instantiate()
		canister.name = "FinalPetrolCanister"
		add_child(canister)
	canister.show()
	canister.collision_layer = 1
	canister.collision_mask = 1
	canister.pickup_enabled = true
	canister.spent = false
	canister.remaining_fuel = FULL_TANK
	canister.relocate(EMPTY_RECOVERY)
	canister.freeze = true


func clear(keep_canister := false) -> void:
	if is_instance_valid(canister):
		if hands.carried_prop == canister:
			hands.clear_carried_prop()
		canister.hide()
		canister.collision_layer = 0
		canister.collision_mask = 0
		if not keep_canister:
			canister.queue_free()
			canister = null
	if is_instance_valid(geometry):
		remove_child(geometry)
		geometry.queue_free()
		geometry = null
	clear_seller()
	has_recovery_pose = false
	last_canister_pose = Transform3D.IDENTITY
	refuel_complete = false
	recovery_failed = false
	stuck_push = false
	lift_time = 0.0
	_manual_time = 0.0
	_manual_distance = 0.0
	_unreachable_time = 0.0


func capture() -> Dictionary:
	return {"refuel_complete": refuel_complete, "canister": canister.capture_checkpoint() if is_instance_valid(canister) else {},
		"socketed": is_instance_valid(canister) and canister.freeze and not canister.is_carried
			and canister.global_position.is_equal_approx(Geometry.CANISTER_SOCKET),
		"last_canister_pose": last_canister_pose, "has_recovery_pose": has_recovery_pose, "stuck_push": stuck_push}


func restore(saved: Dictionary, exit_opened: bool) -> void:
	if not exit_opened:
		clear(true)
		return
	open_exit()
	refuel_complete = saved.get("refuel_complete", false)
	last_canister_pose = saved.get("last_canister_pose", Transform3D.IDENTITY)
	has_recovery_pose = saved.get("has_recovery_pose", false)
	stuck_push = saved.get("stuck_push", false)
	recovery_failed = false
	lift_time = 0.0
	_manual_time = 0.0
	_manual_distance = 0.0
	_unreachable_time = 0.0
	_previous_bike = bike.global_position
	if not saved.get("canister", {}).is_empty():
		canister.restore_checkpoint(saved.canister, hands)
		if saved.get("socketed", false):
			canister.freeze = true
	keep_full()


func static_motorcycle_target() -> bool:
	return not hands.has_vehicle() and not hands.is_hiding() and not bike.fallen and bike.is_stopped() \
		and player.is_on_floor() and player.global_position.distance_to(bike.global_position) <= REACH \
		and hands._target(REACH) == bike


func can_fill() -> bool:
	return not refuel_complete and is_instance_valid(canister) and hands.carried_prop == canister \
		and canister.remaining_fuel + 0.00001 >= FULL_TANK - bike.fuel and static_motorcycle_target()


func fill() -> bool:
	if not can_fill():
		return false
	var required := maxf(0.0, FULL_TANK - bike.fuel)
	if required > 0:
		canister.transfer_fuel(bike, required)
	if not is_equal_approx(bike.fuel, FULL_TANK):
		return false
	refuel_complete = true
	keep_full()
	return true


func keep_full() -> void:
	if refuel_complete:
		bike.fuel = FULL_TANK
		bike.fuel_consumption_enabled = false


func mount_ready() -> bool:
	return hands.vehicle == bike and bike.mode == Bike.Mode.RIDING and bike.is_stopped() and not bike.fallen


func tick(delta: float) -> String:
	keep_full()
	var position := bike.global_position
	if bike.mode == Bike.Mode.PUSHING and (Input.is_action_pressed("move_forward") or Input.is_action_pressed("move_back")):
		_manual_time += delta
		_manual_distance += position.distance_to(_previous_bike)
		if _manual_distance >= 0.15:
			_manual_time = 0.0
			_manual_distance = 0.0
			stuck_push = false
		elif _manual_time >= 3.0:
			stuck_push = true
	else:
		_manual_time = 0.0
		_manual_distance = 0.0
	_previous_bike = position
	_canister_sample += delta
	if _canister_sample >= 0.25:
		_sample_canister(_canister_sample)
		_canister_sample = 0.0
	if bike.fallen and not hands.has_vehicle() and hands._target(REACH) == bike and not recovery_failed:
		var progress: Dictionary = pursuit.advance_lift(delta, lift_time)
		lift_time = progress.elapsed
		if progress.done:
			stuck_push = false
		return progress.hint
	lift_time = 0.0
	return ""


func can_offer_recovery() -> bool:
	if hands.has_vehicle() or hands.is_hiding() or is_instance_valid(hands.carried_prop) \
			or player.global_position.distance_to(bike.global_position) > REACH or hands._target(REACH) != bike:
		return false
	var lift_available: bool = bike.fallen and safe.state.meter_value(&"stamina") >= pursuit.lift_cost
	return not lift_available and (stuck_push or not _dismount_clear(bike.global_transform))


func recover_bike() -> bool:
	if not can_offer_recovery():
		return false
	var origin := bike.global_position
	var offsets: Array[Vector2i] = []
	for x in range(-16, 17):
		for z in range(-16, 17):
			if x * x + z * z <= 256 and (x != 0 or z != 0):
				offsets.append(Vector2i(x, z))
	offsets.sort_custom(_nearest_first)
	for offset in offsets:
		var candidate := origin + Vector3(offset.x * 0.50, 0, offset.y * 0.50)
		var floor_hit := _floor(candidate, 0.61, 0.61)
		if floor_hit.is_empty() or absf(float(floor_hit.position.y) - origin.y) > 0.55:
			continue
		var pose := Transform3D(bike.global_basis, floor_hit.position + Vector3.UP * 0.06)
		if not _valid_departure(pose) or not _dismount_clear(pose):
			continue
		bike.global_transform = pose
		bike.reset_physics_interpolation()
		stuck_push = false
		recovery_failed = false
		_previous_bike = pose.origin
		return true
	recovery_failed = true
	return false


func _nearest_first(a: Vector2i, b: Vector2i) -> bool:
	if a.length_squared() != b.length_squared():
		return a.length_squared() < b.length_squared()
	return a.y < b.y if a.y != b.y else a.x < b.x


func _floor(at: Vector3, above := 0.40, below := 0.72, extra: RID = RID()) -> Dictionary:
	var filter: Array[RID] = [bike.get_rid(), player.get_rid()]
	if extra.is_valid():
		filter.append(extra)
	if is_instance_valid(canister) and canister.get_rid() != extra:
		filter.append(canister.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * above, at - Vector3.UP * below, 1, filter)
	return get_world_3d().direct_space_state.intersect_ray(ray)


func _bike_query(pose: Transform3D) -> PhysicsShapeQueryParameters3D:
	var collision := bike.get_node("Collision") as CollisionShape3D
	var exclusions: Array[RID] = [bike.get_rid(), player.get_rid()]
	return hands._shape_query(collision.shape, pose * collision.transform, 1, exclusions)


func _valid_departure(pose: Transform3D) -> bool:
	var space := get_world_3d().direct_space_state
	var hull := _bike_query(pose)
	if not space.intersect_shape(hull, 1).is_empty():
		return false
	var floor_hit := _floor(pose.origin)
	if floor_hit.is_empty() or floor_hit.normal.y < cos(deg_to_rad(18)):
		return false
	for offset: Vector3 in [Vector3(0.72, 0, 0), Vector3(-0.72, 0, 0), Vector3(0, 0, 0.72), Vector3(0, 0, -0.72)]:
		if _floor(pose.origin + offset, 0.32, 0.40).is_empty():
			return false
	var direction := -pose.basis.z
	var previous := pose.origin
	for i in range(1, 7):
		var next := pose.origin + direction * float(i) * 0.30
		var ground := _floor(next, 0.38, 0.50)
		if ground.is_empty() or ground.normal.y < cos(deg_to_rad(18)):
			return false
		next = ground.position + Vector3.UP * 0.06
		hull.motion = next - previous
		if space.cast_motion(hull)[0] < 0.999:
			return false
		hull.transform.origin += hull.motion
		previous = next
	return true


func _dismount_clear(pose: Transform3D) -> bool:
	var space := get_world_3d().direct_space_state
	var standing: Shape3D = player.standing_shape
	for mark: Node3D in bike.exits.get_children():
		var exit := pose * mark.position
		var support := _floor(exit, 0.33, 0.43)
		if support.is_empty() or support.normal.y < cos(player.floor_max_angle):
			continue
		var stop: Vector3 = support.position + Vector3.UP * 0.06
		var filter: Array[RID] = [bike.get_rid(), player.get_rid()]
		var query: PhysicsShapeQueryParameters3D = hands._shape_query(standing,
			Transform3D(Basis.IDENTITY, stop + Vector3.UP * 0.90), 1, filter)
		if not space.intersect_shape(query, 1).is_empty():
			continue
		var start := pose.origin + Vector3.UP * 0.96
		query.transform.origin = start
		query.motion = stop + Vector3.UP * 0.90 - start
		if space.intersect_shape(query, 1).is_empty() and space.cast_motion(query)[0] >= 0.999:
			return true
	return false


func _sample_canister(delta: float) -> void:
	if not is_instance_valid(canister) or canister.is_carried or canister.freeze:
		_unreachable_time = 0.0
		return
	var point := canister.global_position
	var ground := _floor(point, 0.05, 0.85, canister.get_rid())
	if not ground.is_empty() and ground.normal.y >= 0.77 and canister.linear_velocity.length_squared() < 0.16 \
			and _reachable_canister(point, ground.position):
		last_canister_pose = canister.global_transform
		has_recovery_pose = true
		_unreachable_time = 0.0
		return
	_unreachable_time = _unreachable_time + delta if canister.linear_velocity.length() < 0.8 else 0.0
	if point.y < -2.0 or _unreachable_time >= 1.0:
		canister.relocate(last_canister_pose if has_recovery_pose else EMPTY_RECOVERY)
		if not has_recovery_pose:
			canister.freeze = true
		_unreachable_time = 0.0


func _reachable_canister(point: Vector3, ground: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var filter: Array[RID] = [player.get_rid(), canister.get_rid()]
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var support := _floor(ground + side * 0.95, 0.55, 0.55, canister.get_rid())
		if support.is_empty() or support.normal.y < cos(player.floor_max_angle):
			continue
		var feet: Vector3 = support.position
		var head := feet + Vector3.UP * 1.60
		var query: PhysicsShapeQueryParameters3D = hands._shape_query(player.standing_shape,
			Transform3D(Basis.IDENTITY, feet + Vector3.UP * 0.94), 1, filter)
		if space.intersect_shape(query, 1).is_empty() and head.distance_to(point) <= REACH \
				and space.intersect_ray(PhysicsRayQueryParameters3D.create(head, point, 1, filter)).is_empty():
			return true
	return false


func seller_history(flags: Dictionary) -> Seller:
	if flags.get("punch_recorded", false):
		return Seller.PUNCH
	if flags.get("abuse_recorded", false):
		return Seller.ABUSE
	if flags.get("positive_claimed", false) or flags.get("seller_hugged", false):
		return Seller.COMFORT
	if flags.get("seller_conversation", false):
		return Seller.TALK
	if flags.get("seller_interacted", false):
		return Seller.LEAVE
	return Seller.SKIP


func seller_target() -> StaticBody3D:
	return seller_exterior if is_instance_valid(seller_exterior) else safe.jungle.tapri.seller


func show_seller(flags: Dictionary) -> void:
	if not flags.get("shop_closed", false) and seller_history(flags) != Seller.PUNCH:
		return
	if is_instance_valid(seller_exterior):
		return
	var tapri = safe.jungle.tapri
	seller_shutter = {"visible": tapri.shutter.visible, "disabled": tapri.shutter_collision.disabled}
	tapri.shutter.show()
	tapri.shutter_collision.disabled = false
	seller_exterior = StaticBody3D.new()
	seller_exterior.name = "PerfectExteriorSeller"
	add_child(seller_exterior)
	seller_exterior.global_position = EXTERIOR_SELLER + Vector3.UP * 0.94
	for child in tapri.seller.get_children():
		if child is MeshInstance3D:
			seller_exterior.add_child(child.duplicate())
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.38, 1.74, 0.38)
	collision.shape = shape
	seller_exterior.add_child(collision)


func clear_seller() -> void:
	if is_instance_valid(seller_exterior):
		seller_exterior.hide()
		seller_exterior.collision_layer = 0
		seller_exterior.queue_free()
		seller_exterior = null
	if not seller_shutter.is_empty():
		safe.jungle.tapri.shutter.visible = seller_shutter.visible
		safe.jungle.tapri.shutter_collision.disabled = seller_shutter.disabled
		seller_shutter.clear()
