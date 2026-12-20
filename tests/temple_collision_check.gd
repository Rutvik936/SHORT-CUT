extends SceneTree
## Focused collision probe. Pass --inspect after -- to move around the actual chapter at the temple.

const CHAPTER := preload("res://scenes/chapters/office_to_temple_escape.tscn")
const Fixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const STANDING := 0.6
var fixture: Fixture
var temple: Node3D
var failures := 0
var passes := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	fixture = Fixture.new(self, CHAPTER)
	fixture.setup()
	temple = fixture.room.get_node("IntegratedTemple")
	var player := fixture.player
	player.rotation = Vector3.ZERO
	player.get_node("Camera3D").rotation = Vector3.ZERO
	fixture.place_player(temple.to_global(Vector3(0, 0.02, 7.8)))
	await fixture.advance(10)
	if "--inspect" in OS.get_cmdline_user_args():
		print("Temple movement inspection. Start at the courtyard entrance. Use the normal movement controls.")
		return
	if DisplayServer.get_name() != "headless":
		_check(root.size == Vector2i(1280, 720)
			and RenderingServer.get_current_rendering_method() == "gl_compatibility",
			"1280 × 720 Compatibility startup")
	var collision := fixture.room.get_node("TempleCollision") as Node3D
	_check(collision.global_transform.is_equal_approx(temple.global_transform),
		"Collision and approved GLB transforms match")
	_check(player.is_on_floor() and absf(temple.to_local(player.global_position).y) < 0.012,
		"Player feet rest on the visible courtyard")
	Input.action_press("move_forward")
	for tick in 210:
		if temple.to_local(player.global_position).z < -1.0:
			break
		await fixture.advance(1)
	Input.action_release("move_forward")
	var landing := temple.to_local(player.global_position)
	_check(player.is_on_floor() and landing.z < -1.0 and absf(landing.y - STANDING) < 0.012,
		"Normal player input traverses the courtyard, stairs, doorway and Mandap")
	for spot: Vector3 in [Vector3(0, STANDING, -11.4), Vector3(-6.7, STANDING, -1.4),
			Vector3(6.7, STANDING, -1.4), Vector3(-7.45, STANDING, -1.2),
			Vector3(7, 0, 5), Vector3(-1.5, 0, 6.75), Vector3(4.2, 0, 4.75),
			Vector3(-4, 0, 5.15), Vector3(7, 0, 6.75)]:
		fixture.place_player(temple.to_global(spot + Vector3.UP * 0.045))
		await fixture.advance(12)
		_check(player.is_on_floor() and temple.to_local(player.global_position).distance_to(spot) < 0.012,
			"Player feet settle at authored floor or platform " + str(spot))
	_probe_passages(player)
	_probe_obstacles()
	var altar_ray := PhysicsRayQueryParameters3D.create(
		temple.to_global(Vector3(0.72, 1.35, -12.60)), temple.to_global(Vector3(0.72, 0.62, -12.60)))
	var altar := temple.get_world_3d().direct_space_state.intersect_ray(altar_ray)
	_check(not altar.is_empty() and absf(temple.to_local(altar.position).y - 0.96) < 0.012,
		"Shrine altar collision is flush with the visible platform")
	await fixture.cleanup()
	print("TEMPLE COLLISION: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)


func _probe_passages(player: CharacterBody3D) -> void:
	var passages: Dictionary = {}
	for depth in [2.1, 4.5, 6.9]:
		passages["Central aisle at bay " + str(depth)] = [Vector2(-1.75, -depth), Vector2(1.75, -depth)]
	for side in [-1, 1]:
		for depth in [3.3, 5.7]:
			passages["Between pillars %d at %.1f" % [side, depth]] = [
				Vector2(side * 1.7, -depth), Vector2(side * 3.85, -depth)]
		passages["Side aisle %d" % side] = [Vector2(side * 3.85, -1.35), Vector2(side * 3.85, -7.8)]
		passages["Wing doorway %d" % side] = [Vector2(side * 4.55, -1.64), Vector2(side * 6.5, -1.64)]
	passages["Garbhagriha doorway"] = [Vector2(0, -8.0), Vector2(0, -11.0)]
	var space := temple.get_world_3d().direct_space_state
	for label: String in passages:
		var points: Array = passages[label]
		var a: Vector2 = points[0]
		var b: Vector2 = points[1]
		var start := temple.to_global(Vector3(a.x, STANDING + 0.93, a.y))
		var finish := temple.to_global(Vector3(b.x, STANDING + 0.93, b.y))
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = (player.get_node("Collision") as CollisionShape3D).shape
		query.exclude = [player.get_rid()]
		query.transform = Transform3D(Basis.IDENTITY, start)
		var clear := space.intersect_shape(query, 1).is_empty()
		query.motion = finish - start
		clear = clear and space.cast_motion(query)[0] >= 0.999
		query.transform.origin = finish
		query.motion = Vector3.ZERO
		clear = clear and space.intersect_shape(query, 1).is_empty()
		_check(clear, label)


func _probe_obstacles() -> void:
	var rays := {
		"Facade": [Vector3(3, 1.55, 1), Vector3(3, 1.55, -1), "Walls"],
		"West wing exterior": [Vector3(-9.4, 1.55, -1.5), Vector3(-8.1, 1.55, -1.5), "Walls"],
		"Sanctum wall": [Vector3(1.6, 1.55, -8), Vector3(1.6, 1.55, -10), "Walls"],
		"Pillar": [Vector3(1.7, 1.55, -4.5), Vector3(3.4, 1.55, -4.5), "Pillars"],
		"Pooja storage": [Vector3(-7.4, 1.1, -1.15), Vector3(-8.45, 1.1, -1.15), "SolidProps"],
		"Tulsi planter": [Vector3(5.95, 0.5, 5.1), Vector3(5.95, 0.5, 4), "SolidProps"],
		"Deepstambh": [Vector3(-5.7, 0.8, 5.1), Vector3(-5.7, 0.8, 4), "SolidProps"],
		"Courtyard parapet": [Vector3(8.1, 0.4, 6), Vector3(9.3, 0.4, 6), "CourtyardWalls"],
	}
	var space := temple.get_world_3d().direct_space_state
	for label: String in rays:
		var path: Array = rays[label]
		var ray := PhysicsRayQueryParameters3D.create(temple.to_global(path[0]), temple.to_global(path[1]))
		ray.exclude = [fixture.player.get_rid()]
		var hit := space.intersect_ray(ray)
		_check(not hit.is_empty() and hit.collider.name == path[2], label + " is solid")


func _check(ok: bool, label: String) -> void:
	if ok:
		passes += 1
		print("PASS " + label)
	else:
		failures += 1
		printerr("FAIL " + label)
