class_name StageDJunction
extends Node3D
## Stage D: Smooth curved Y-fork junction past X = -440 m, overhead Indian highway gantry sign,
## heavy Main Road traffic jam + MultiMesh distant illusion, traffic-free Alternate Route,
## and Sahyadri nighttime mountain/forest backdrop.

const TrafficVehiclesScript := preload("res://scripts/traffic/traffic_vehicles.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")

signal shortcut_endpoint_reached

const ROAD_APPROACH_START_X := -440.0
const FORK_SPLIT_X := -466.0
const ALT_ENDPOINT_TRIGGER_X := -610.0

const HORN_STREAMS := [
	"res://assets/audio/traffic_horn_01.wav",
	"res://assets/audio/traffic_horn_02.wav",
]
const ENGINE_STREAM := "res://assets/audio/traffic_engine_loop.wav"
const FOREST_PNG := "res://assets/textures/sahyadri_dense_forest.png"

var bike: Motorcycle
var player: CharacterBody3D
var _subtitle_cb: Callable

var jam_vehicles: Array[Dictionary] = []
var distant_jam_count := 0
var sign_node: Node3D
var alternate_route_clear := true
var shortcut_reached := false

var _jam_container: Node3D
var _jam_dialogue_shown := false
var _alt_dialogue_shown := false
var _entered_main_jam := false
var _loop_dialogue_shown := false
var _sim_time := 0.0
var _horn_cooldown_until_usec := 0
var _horn_player: AudioStreamPlayer3D
var _ambience_player: AudioStreamPlayer
var _horn_clips: Array[AudioStream] = []
var _rng := RandomNumberGenerator.new()


func setup(target_bike: Motorcycle, target_player: CharacterBody3D, subtitle_callback: Callable) -> void:
	bike = target_bike
	player = target_player
	_subtitle_cb = subtitle_callback
	_rng.seed = 20261209
	_clear_west_extension_stop()
	_build_road_network()
	_build_overhead_gantry_sign()
	_build_main_road_jam()
	_build_distant_jam_illusion()
	_build_alternate_route_scenery()
	_build_dense_forest_layers()
	_build_middle_distance_hills()
	_build_audio()


func _clear_west_extension_stop() -> void:
	var search_root := get_parent() if get_parent() != null else self
	var stop := search_root.find_child("FutureExtensionStop", true, false) as StaticBody3D
	if stop != null:
		stop.hide()
		for col: CollisionShape3D in stop.find_children("*", "CollisionShape3D", true, false):
			col.set_deferred("disabled", true)


func _physics_process(delta: float) -> void:
	_sim_time += delta
	var pos := _active_position()
	var near_stage_d := pos.x <= -375.0
	if _jam_container != null and _jam_container.visible != near_stage_d:
		_jam_container.visible = near_stage_d
	if pos.x <= -415.0:
		_step_jam_vehicles(delta)
	_step_audio()
	_check_player_progression()


func _active_position() -> Vector3:
	if player != null and bike != null and bike.mode == bike.Mode.PARKED:
		return player.global_position
	if bike != null:
		return bike.global_position
	if player != null:
		return player.global_position
	return Vector3(-440.0, 0.0, 16.0)


func _check_player_progression() -> void:
	var pos := _active_position()
	if not _jam_dialogue_shown and pos.x <= -454.0:
		_jam_dialogue_shown = true
		_say("Itna bada traffic jam?! Agar yahan fasa toh maa ke paas time pe nahi pahuch paunga...")
	elif not _alt_dialogue_shown and pos.x <= -466.0:
		_alt_dialogue_shown = true
		_say("Yeh right wala rasta khali lag raha hai... shayad yahan se jaldi nikal jaunga.")

	if pos.x <= -490.0 and pos.z >= 25.0:
		_entered_main_jam = true
	if _entered_main_jam and not _loop_dialogue_shown and pos.x >= -462.0 and pos.z <= 23.0:
		_loop_dialogue_shown = true
		_say("Bilkul rasta band hai... alternate route hi lena padega.")

	if not shortcut_reached and pos.x <= ALT_ENDPOINT_TRIGGER_X and pos.z <= -2.0:
		shortcut_reached = true
		_say("Rasta toh bilkul khali hai... bas jaldi ghar pahuch jau.")
		shortcut_endpoint_reached.emit()


func _say(line: String) -> void:
	if _subtitle_cb.is_valid():
		_subtitle_cb.call(line)


func _build_road_network() -> void:
	var asphalt := _mat(Color(0.135, 0.14, 0.155), 0.92)
	var alt_asphalt := _mat(Color(0.145, 0.15, 0.16), 0.94)
	var shoulder_mat := _mat(Color(0.22, 0.20, 0.17), 0.95)
	var ground_mat := _mat(Color(0.065, 0.085, 0.06), 0.96)
	var fp_mat := _mat(Color(0.28, 0.28, 0.30), 0.92)
	var curb_mat := _mat(Color(0.46, 0.46, 0.44), 0.88)
	var dash_mat := _mat(Color(0.86, 0.80, 0.48), 0.85)
	var edge_mat := _mat(Color(0.84, 0.85, 0.88), 0.85)

	# Continuous terrain support across the entire Stage D area & outskirts.
	_static_box(self, "StageDTerrain", Vector3(-585.0, -0.32, 20.0), Vector3(340.0, 0.40, 220.0), ground_mat)

	# 1. 26 m seamless approach from X = -440.0 to X = -466.0 (Z = 16.0, width 7.0 m).
	_static_box(self, "ApproachRoad", Vector3(-453.0, -0.10, 16.0), Vector3(26.0, 0.20, 7.0), asphalt)
	for z_sign in [-1.0, 1.0]:
		_static_box(self, "ApproachFootpath", Vector3(-453.0, -0.03, 16.0 + z_sign * 4.36), Vector3(26.0, 0.34, 1.3), fp_mat)
		_static_box(self, "ApproachCurb", Vector3(-453.0, 0.08, 16.0 + z_sign * 3.61), Vector3(26.0, 0.20, 0.22), curb_mat)
		add_child(_box(Vector3(26.0, 0.012, 0.14), Vector3(-453.0, 0.008, 16.0 + z_sign * 3.32), edge_mat))

	# 2. Unified Y-junction asphalt surface (zero overlapping road decks!).
	var dash_transforms: Array[Transform3D] = []
	for x in range(-442, -465, -5):
		dash_transforms.append(Transform3D(Basis.IDENTITY, Vector3(float(x), 0.010, 16.0)))

	# Shared Y-throat (-466..-477) flaring smoothly from 7.0 m to 11.2 m wide.
	_build_strip_between("YThroat",
		[Vector2(-466.0, 19.5), Vector2(-471.5, 20.3), Vector2(-477.0, 21.6)],
		[Vector2(-466.0, 12.5), Vector2(-471.5, 11.7), Vector2(-477.0, 10.4)],
		asphalt, edge_mat, curb_mat, true, true, true, dash_transforms, false)

	# Left Main Road Fork (-477..-516) with non-overlapping Bezier outer & inner edges.
	var main_outer := _sample_bezier(Vector2(-477.0, 21.6), Vector2(-490.0, 25.0), Vector2(-503.0, 43.5), Vector2(-516.0, 43.5), 10)
	var main_inner := _sample_bezier(Vector2(-477.0, 16.0), Vector2(-488.0, 19.5), Vector2(-501.0, 36.5), Vector2(-516.0, 36.5), 10)
	_build_strip_between("MainFork", main_outer, main_inner, asphalt, edge_mat, curb_mat, true, true, true, dash_transforms, true)

	# Right Alternate Route Fork (-477..-516) with non-overlapping Bezier outer & inner edges.
	var alt_inner := _sample_bezier(Vector2(-477.0, 16.0), Vector2(-488.0, 12.5), Vector2(-501.0, -4.8), Vector2(-516.0, -4.8), 10)
	var alt_outer := _sample_bezier(Vector2(-477.0, 10.4), Vector2(-490.0, 7.0), Vector2(-503.0, -11.2), Vector2(-516.0, -11.2), 10)
	_build_strip_between("AltFork", alt_inner, alt_outer, alt_asphalt, edge_mat, curb_mat, false, true, true, dash_transforms, true)

	# 3. Exact-fitting Tapered Triangular Divider Island between MainFork inner and AltFork inner.
	_build_triangular_island(main_inner, alt_inner, curb_mat, ground_mat)

	# 4. Straight Main Road (-516, 40.0) -> (-710, 40.0).
	_static_box(self, "MainStraightRoad", Vector3(-613.0, -0.10, 40.0), Vector3(194.0, 0.20, 7.0), asphalt)
	for z_sign in [-1.0, 1.0]:
		_static_box(self, "MainCurb", Vector3(-613.0, 0.08, 40.0 + z_sign * 3.61), Vector3(194.0, 0.20, 0.22), curb_mat)
		add_child(_box(Vector3(194.0, 0.012, 0.14), Vector3(-613.0, 0.008, 40.0 + z_sign * 3.32), edge_mat))
	for x in range(-518, -708, -5):
		dash_transforms.append(Transform3D(Basis.IDENTITY, Vector3(float(x), 0.010, 40.0)))

	# Optional Physical U-Turn Service Loop (Main Road X = -534, Z = 43.5 -> Z = 54.0 -> X = -456 -> Z = 19.5).
	_static_box(self, "UTurnExitLeg", Vector3(-534.0, -0.10, 48.5), Vector3(5.6, 0.20, 11.0), asphalt)
	_static_box(self, "UTurnReturnRun", Vector3(-495.0, -0.10, 54.0), Vector3(83.6, 0.20, 5.6), asphalt)
	_static_box(self, "UTurnRejoinLeg", Vector3(-456.0, -0.10, 36.8), Vector3(5.6, 0.20, 35.0), asphalt)

	# 5. Straight Alternate Route (-516, -8.0) -> (-630, -8.0).
	_static_box(self, "AltStraightRoad", Vector3(-573.0, -0.10, -8.0), Vector3(114.0, 0.20, 6.4), alt_asphalt)
	for z_sign in [-1.0, 1.0]:
		_static_box(self, "AltShoulder", Vector3(-573.0, -0.07, -8.0 + z_sign * 3.75), Vector3(114.0, 0.14, 1.1), shoulder_mat)
		add_child(_box(Vector3(114.0, 0.012, 0.12), Vector3(-573.0, 0.008, -8.0 + z_sign * 3.05), edge_mat))
	for x in range(-518, -628, -5):
		dash_transforms.append(Transform3D(Basis.IDENTITY, Vector3(float(x), 0.010, -8.0)))

	# Single MultiMeshInstance3D for all Stage D dashed lane markings (1 draw call!).
	var dash_mm := MultiMesh.new()
	dash_mm.transform_format = MultiMesh.TRANSFORM_3D
	dash_mm.instance_count = dash_transforms.size()
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(2.2, 0.012, 0.13)
	dash_mm.mesh = dash_mesh
	for i in dash_transforms.size():
		dash_mm.set_instance_transform(i, dash_transforms[i])
	var dash_mmi := MultiMeshInstance3D.new()
	dash_mmi.name = "StageDLaneDashes"
	dash_mmi.multimesh = dash_mm
	dash_mmi.material_override = dash_mat
	dash_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dash_mmi)


func _sample_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, segments: int) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for i in segments + 1:
		pts.append(p0.bezier_interpolate(p1, p2, p3, float(i) / float(segments)))
	return pts


func _build_strip_between(prefix: String, left_2d: Array[Vector2], right_2d: Array[Vector2],
		road_mat: Material, edge_mat: Material, curb_mat: Material,
		add_outer_curb: bool, draw_left_edge: bool, draw_right_edge: bool,
		dash_transforms: Array[Transform3D], emit_dashes: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := mini(left_2d.size(), right_2d.size()) - 1
	for i in count:
		var l0 := Vector3(left_2d[i].x, 0.0, left_2d[i].y)
		var r0 := Vector3(right_2d[i].x, 0.0, right_2d[i].y)
		var l1 := Vector3(left_2d[i + 1].x, 0.0, left_2d[i + 1].y)
		var r1 := Vector3(right_2d[i + 1].x, 0.0, right_2d[i + 1].y)
		st.set_normal(Vector3.UP)
		st.add_vertex(l0)
		st.set_normal(Vector3.UP)
		st.add_vertex(r0)
		st.set_normal(Vector3.UP)
		st.add_vertex(l1)

		st.set_normal(Vector3.UP)
		st.add_vertex(r0)
		st.set_normal(Vector3.UP)
		st.add_vertex(r1)
		st.set_normal(Vector3.UP)
		st.add_vertex(l1)

		# Smooth edge lines & curbs along exact left/right boundary pairs.
		if draw_left_edge:
			var l_vec := left_2d[i + 1] - left_2d[i]
			var l_mid := (left_2d[i] + left_2d[i + 1]) * 0.5
			var l_nrm := Vector2(-l_vec.y, l_vec.x).normalized()
			var l_yaw := atan2(-l_vec.y, l_vec.x)
			var ep := l_mid - l_nrm * 0.16
			var e_box := _box(Vector3(l_vec.length() + 0.10, 0.012, 0.13), Vector3(ep.x, 0.008, ep.y), edge_mat)
			e_box.rotation.y = l_yaw
			add_child(e_box)
			if add_outer_curb and l_mid.y > 18.0:
				var cp := l_mid + l_nrm * 0.11
				var cb := _box(Vector3(l_vec.length() + 0.12, 0.20, 0.22), Vector3(cp.x, 0.08, cp.y), curb_mat)
				cb.rotation.y = l_yaw
				add_child(cb)

		if draw_right_edge:
			var r_vec := right_2d[i + 1] - right_2d[i]
			var r_mid := (right_2d[i] + right_2d[i + 1]) * 0.5
			var r_nrm := Vector2(-r_vec.y, r_vec.x).normalized()
			var r_yaw := atan2(-r_vec.y, r_vec.x)
			var ep := r_mid + r_nrm * 0.16
			var e_box := _box(Vector3(r_vec.length() + 0.10, 0.012, 0.13), Vector3(ep.x, 0.008, ep.y), edge_mat)
			e_box.rotation.y = r_yaw
			add_child(e_box)

		if emit_dashes and i % 2 == 1:
			var c0 := (left_2d[i] + right_2d[i]) * 0.5
			var c1 := (left_2d[i + 1] + right_2d[i + 1]) * 0.5
			var c_mid := (c0 + c1) * 0.5
			var c_vec := c1 - c0
			dash_transforms.append(Transform3D(Basis(Vector3.UP, atan2(-c_vec.y, c_vec.x)), Vector3(c_mid.x, 0.010, c_mid.y)))

	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = prefix + "Mesh"
	mi.mesh = mesh
	mi.material_override = road_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	var body := StaticBody3D.new()
	body.name = prefix + "Col"
	add_child(body)
	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)


func _build_triangular_island(main_inner: Array[Vector2], alt_inner: Array[Vector2], curb_mat: Material, fill_mat: Material) -> void:
	# Exact-fitting landscaped island between MainFork inner and AltFork inner (zero gaps, no yellow placeholder).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := mini(main_inner.size(), alt_inner.size()) - 1
	for i in count:
		var l0 := Vector3(main_inner[i].x, 0.16, main_inner[i].y)
		var r0 := Vector3(alt_inner[i].x, 0.16, alt_inner[i].y)
		var l1 := Vector3(main_inner[i + 1].x, 0.16, main_inner[i + 1].y)
		var r1 := Vector3(alt_inner[i + 1].x, 0.16, alt_inner[i + 1].y)
		st.set_normal(Vector3.UP)
		st.add_vertex(l0)
		st.set_normal(Vector3.UP)
		st.add_vertex(r0)
		st.set_normal(Vector3.UP)
		st.add_vertex(l1)
		st.set_normal(Vector3.UP)
		st.add_vertex(r0)
		st.set_normal(Vector3.UP)
		st.add_vertex(r1)
		st.set_normal(Vector3.UP)
		st.add_vertex(l1)

	var island_mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "ForkDividerIsland"
	mi.mesh = island_mesh
	mi.material_override = fill_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	# Continuous curb framing both inner island edges.
	for arr in [main_inner, alt_inner]:
		for i in arr.size() - 1:
			var a: Vector2 = arr[i]
			var b: Vector2 = arr[i + 1]
			var mid := (a + b) * 0.5
			var vec := b - a
			var curb := _box(Vector3(vec.length() + 0.08, 0.22, 0.24), Vector3(mid.x, 0.09, mid.y), curb_mat)
			curb.rotation.y = atan2(-vec.y, vec.x)
			add_child(curb)


func _build_overhead_gantry_sign() -> void:
	# Realistic Indian overhead highway gantry spanning across the approach road at X = -458.0.
	sign_node = Node3D.new()
	sign_node.name = "OverheadHighwayGantry"
	sign_node.position = Vector3(-458.0, 0.0, 16.0)
	sign_node.rotation.y = PI * 0.5 # Local +Z faces East (+X) toward approaching Rutvik!
	add_child(sign_node)

	var steel := _mat(Color(0.56, 0.58, 0.60), 0.42, 0.68)
	var concrete := _mat(Color(0.38, 0.39, 0.41), 0.90)
	var board_green := _mat(Color(0.04, 0.32, 0.16), 0.38, 0.12)
	board_green.emission_enabled = true
	board_green.emission = Color(0.03, 0.18, 0.09)
	board_green.emission_energy_multiplier = 0.25
	var border_white := _mat(Color(0.94, 0.96, 0.95), 0.30, 0.08)
	border_white.emission_enabled = true
	border_white.emission = Color(0.88, 0.92, 0.90)
	border_white.emission_energy_multiplier = 0.22

	# Support pillars outside the 7.0 m carriageway (local X = ±4.55 -> world Z = 11.45 & 20.55).
	for px in [-4.55, 4.55]:
		sign_node.add_child(_box(Vector3(0.55, 0.45, 0.55), Vector3(px, 0.22, 0.0), concrete))
		sign_node.add_child(_box(Vector3(0.24, 6.3, 0.24), Vector3(px, 3.15, 0.0), steel))
		# Diagonal knee braces near top of pillar.
		var brace := _box(Vector3(1.1, 0.10, 0.10), Vector3(px - signf(px) * 0.45, 5.15, 0.0), steel)
		brace.rotation.z = signf(px) * 0.65
		sign_node.add_child(brace)

	# Horizontal overhead steel truss chords (5.0 m+ clearance above carriageway).
	sign_node.add_child(_box(Vector3(9.4, 0.14, 0.14), Vector3(0.0, 6.15, -0.08), steel))
	sign_node.add_child(_box(Vector3(9.4, 0.14, 0.14), Vector3(0.0, 5.20, -0.08), steel))
	for gx in [-3.4, -1.7, 0.0, 1.7, 3.4]:
		sign_node.add_child(_box(Vector3(0.10, 0.95, 0.10), Vector3(gx, 5.68, -0.08), steel))

	# Large horizontal green reflective signboard (6.4 m x 1.65 m) with white border & divider.
	sign_node.add_child(_box(Vector3(6.50, 1.72, 0.06), Vector3(0.0, 5.62, 0.06), border_white))
	sign_node.add_child(_box(Vector3(6.32, 1.54, 0.07), Vector3(0.0, 5.62, 0.065), board_green))
	sign_node.add_child(_box(Vector3(0.04, 1.30, 0.02), Vector3(0.0, 5.62, 0.105), border_white))

	# Bilingual reflective text matching approved artwork.
	var left_lbl := Label3D.new()
	left_lbl.text = "↖  मुख्य रस्ता\n     MAIN ROAD"
	left_lbl.font_size = 44
	left_lbl.pixel_size = 0.0068
	left_lbl.modulate = Color(0.96, 0.98, 0.96)
	left_lbl.position = Vector3(-1.62, 5.62, 0.115)
	sign_node.add_child(left_lbl)

	var right_lbl := Label3D.new()
	right_lbl.text = "पर्यायी मार्ग  ↗\nALTERNATE ROUTE"
	right_lbl.font_size = 44
	right_lbl.pixel_size = 0.0068
	right_lbl.modulate = Color(0.96, 0.98, 0.96)
	right_lbl.position = Vector3(1.62, 5.62, 0.115)
	sign_node.add_child(right_lbl)


func _build_main_road_jam() -> void:
	_jam_container = Node3D.new()
	_jam_container.name = "StageDJamVehicles"
	add_child(_jam_container)
	var kinds := ["bus", "sedan", "auto", "hatchback", "suv", "delivery", "motorcycle", "sedan"]
	var palette := [
		Color(0.68, 0.16, 0.15), Color(0.76, 0.78, 0.82), Color(0.12, 0.42, 0.22),
		Color(0.24, 0.27, 0.32), Color(0.42, 0.44, 0.48), Color(0.18, 0.34, 0.60),
		Color(0.84, 0.84, 0.86), Color(0.55, 0.16, 0.16),
	]
	var p0 := Vector2(-466.0, 16.0)
	var p1 := Vector2(-484.0, 16.0)
	var p2 := Vector2(-498.0, 40.0)
	var p3 := Vector2(-516.0, 40.0)

	# 1. Curved tail queue well past the divider island (t >= 0.48 -> X <= -488, never touching island!).
	for i in 4:
		var t := 0.48 + float(i) * 0.15
		var pt := p0.bezier_interpolate(p1, p2, p3, t)
		var tan_v := (p0.bezier_interpolate(p1, p2, p3, minf(t + 0.04, 1.0)) - pt).normalized()
		var yaw := atan2(-tan_v.y, tan_v.x) + PI
		var nrm := Vector2(-tan_v.y, tan_v.x)
		var lane_p := pt + nrm * (1.45 if i % 2 == 0 else -1.45)
		_spawn_jam_vehicle(kinds[(i + 1) % kinds.size()], Vector3(lane_p.x, 0.0, lane_p.y), yaw, palette[i % palette.size()], i)

	# 2. Straight Main Road bumper-to-bumper 2-column gridlock (-518..-596).
	for col_idx in 2:
		var z_lane := 38.45 if col_idx == 0 else 41.55
		var cursor_x := -518.0 - float(col_idx) * 2.2
		var idx := 0
		while cursor_x > -596.0:
			var kind: String = kinds[(idx + col_idx * 3) % kinds.size()]
			var built_col: Color = palette[(idx + col_idx * 2) % palette.size()]
			var v := _spawn_jam_vehicle(kind, Vector3(cursor_x, 0.0, z_lane), PI, built_col, 20 + col_idx * 30 + idx)
			cursor_x -= float(v.length) + _rng.randf_range(0.95, 1.45)
			idx += 1


func _spawn_jam_vehicle(kind: String, pos: Vector3, yaw: float, color: Color, idx: int) -> Dictionary:
	var built := TrafficVehiclesScript.create_vehicle(kind, color)
	var node: AnimatableBody3D = built.node
	node.name = "Jam_%s_%02d" % [kind.capitalize(), idx]
	node.position = pos
	node.rotation.y = yaw
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _jam_container != null:
		_jam_container.add_child(node)
	else:
		add_child(node)

	var brake_mat := built.brake_mat as StandardMaterial3D
	if brake_mat != null:
		brake_mat.emission_energy_multiplier = 2.4

	var spec := {
		"node": node,
		"base_pos": pos,
		"yaw": yaw,
		"length": built.length,
		"wheels": built.wheels,
		"brake_mat": brake_mat,
		"phase": _rng.randf_range(0.0, 7.0),
		"crawl_offset": 0.0,
	}
	jam_vehicles.append(spec)
	return spec


func _build_distant_jam_illusion() -> void:
	var tail_mat := _emissive(Color(1.0, 0.14, 0.12), 2.8)
	var head_mat := _emissive(Color(1.0, 0.92, 0.72), 1.6)
	var body_mat := _mat(Color(0.32, 0.34, 0.38), 0.7)

	var body_mm := MultiMesh.new()
	body_mm.transform_format = MultiMesh.TRANSFORM_3D
	body_mm.instance_count = 32
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(4.2, 1.6, 1.7)
	body_mm.mesh = body_mesh

	var tail_mm := MultiMesh.new()
	tail_mm.transform_format = MultiMesh.TRANSFORM_3D
	tail_mm.instance_count = 32
	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(0.08, 0.18, 1.35)
	tail_mm.mesh = tail_mesh

	var head_mm := MultiMesh.new()
	head_mm.transform_format = MultiMesh.TRANSFORM_3D
	head_mm.instance_count = 32
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.08, 0.16, 1.25)
	head_mm.mesh = head_mesh

	for i in 32:
		var lane := i % 2
		var x := -599.0 - float(i / 2) * 6.5 - float(lane) * 2.4
		var z := 38.45 if lane == 0 else 41.55
		var is_tall := (i % 5 == 0)
		var sy := 1.55 if is_tall else 0.95
		var sx := 1.35 if is_tall else 0.92
		body_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sx, sy, 1.0)), Vector3(x, 0.8 * sy, z)))
		tail_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x + 2.1 * sx + 0.03, 0.65, z)))
		head_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x - 2.1 * sx - 0.03, 0.58, z)))
		distant_jam_count += 1

	for spec in [
		{"name": "DistantJamBodies", "mm": body_mm, "mat": body_mat},
		{"name": "DistantJamTails", "mm": tail_mm, "mat": tail_mat},
		{"name": "DistantJamHeads", "mm": head_mm, "mat": head_mat},
	]:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = spec.name
		mmi.multimesh = spec.mm
		mmi.material_override = spec.mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


func _build_alternate_route_scenery() -> void:
	var lamp_scene := load("res://scenes/tests/urban_streetlight.tscn") as PackedScene
	var street_block_scene := load("res://assets/tests/urban_phase1/street_block_building.glb") as PackedScene
	var trunk_mat := _mat(Color(0.22, 0.17, 0.12), 0.95)
	var leaf_mat := _mat(Color(0.09, 0.19, 0.10), 0.92)

	if lamp_scene != null:
		# Approach lamps on left (+Z) roadside pointing onto carriageway (rotation.y = PI -> -Z).
		for x in [-448.0, -462.0]:
			var lamp := lamp_scene.instantiate() as Node3D
			lamp.position = Vector3(x, 0.14, 20.58)
			lamp.rotation.y = PI
			add_child(lamp)
		# Shortcut lamps on left (+Z) roadside pointing onto carriageway (z = -8.0), spacing out toward forest.
		for x in [-516.0, -538.0, -566.0]:
			var alt_lamp := lamp_scene.instantiate() as Node3D
			alt_lamp.position = Vector3(x, 0.02, -4.05)
			alt_lamp.rotation.y = PI
			add_child(alt_lamp)

	if street_block_scene != null:
		# One last urban block on the +Z approach (-452) and one suburban shop near Alternate Route entry (-512).
		for spec in [
			{"x": -452.0, "z": 24.5, "yaw": PI},
			{"x": -512.0, "z": -16.5, "yaw": 0.0},
		]:
			var b := street_block_scene.instantiate() as Node3D
			b.position = Vector3(spec.x, 0.0, spec.z)
			b.rotation.y = spec.yaw
			add_child(b)

	# Realistic low-poly Sahyadri 3D trees (0-15m from road + outskirts): angled trunks/branches + multi-cluster canopies.
	var tree_positions: Array[Vector3] = []
	for i in 14:
		var tx := -526.0 - float(i) * 7.8 + _rng.randf_range(-1.6, 1.6)
		var tz := -13.2 - _rng.randf_range(0.0, 2.5) if i % 2 == 0 else -2.6 + _rng.randf_range(0.0, 2.5)
		tree_positions.append(Vector3(tx, 0.0, tz))
	# Additional framing trees along the AltFork curve & forest entrance (-618..-645).
	for spec_t in [
		Vector3(-495.0, 0.0, -14.5), Vector3(-506.0, 0.0, -18.5), Vector3(-500.0, 0.0, 4.5),
		Vector3(-624.0, 0.0, -13.8), Vector3(-632.0, 0.0, -15.5), Vector3(-626.0, 0.0, -2.2),
		Vector3(-635.0, 0.0, -1.5), Vector3(-642.0, 0.0, -14.5), Vector3(-644.0, 0.0, -2.0),
	]:
		tree_positions.append(spec_t)

	var trunk_transforms: Array[Transform3D] = []
	var canopy_transforms: Array[Transform3D] = []
	for tp in tree_positions:
		var sc := _rng.randf_range(0.85, 1.35)
		var yaw := _rng.randf_range(0.0, TAU)
		var lean_x := _rng.randf_range(-0.08, 0.08)
		var lean_z := _rng.randf_range(-0.08, 0.08)
		var base_b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean_x) * Basis(Vector3.FORWARD, lean_z)
		# Main trunk
		trunk_transforms.append(Transform3D(base_b.scaled(Vector3(sc, sc * 1.15, sc)), Vector3(tp.x, 1.6 * sc, tp.z)))
		# Two angled upper branches
		for br_i in 2:
			var br_b := base_b * Basis(Vector3.UP, float(br_i) * 2.2 + 0.5) * Basis(Vector3.FORWARD, 0.52)
			trunk_transforms.append(Transform3D(br_b.scaled(Vector3(0.55 * sc, 0.72 * sc, 0.55 * sc)), Vector3(tp.x, 2.75 * sc, tp.z)))
		# 4 irregular overlapping canopy clusters per tree (non-uniformly flattened/stretched)
		var offsets := [
			Vector3(0.0, 4.1, 0.0),
			Vector3(0.95, 3.6, 0.55),
			Vector3(-0.85, 3.7, -0.45),
			Vector3(0.15, 4.7, -0.50),
		]
		for off_i in offsets.size():
			var off: Vector3 = (offsets[off_i] * sc).rotated(Vector3.UP, yaw)
			var c_yaw := _rng.randf_range(0.0, TAU)
			var sx := _rng.randf_range(1.15, 1.65) * sc
			var sy := _rng.randf_range(0.65, 0.95) * sc
			var sz := _rng.randf_range(1.10, 1.55) * sc
			canopy_transforms.append(Transform3D(Basis(Vector3.UP, c_yaw).scaled(Vector3(sx, sy, sz)), Vector3(tp.x + off.x, off.y, tp.z + off.z)))

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.instance_count = trunk_transforms.size()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.28
	trunk_mesh.height = 3.2
	trunk_mesh.radial_segments = 6
	trunk_mm.mesh = trunk_mesh
	for i in trunk_transforms.size():
		trunk_mm.set_instance_transform(i, trunk_transforms[i])

	var canopy_mm := MultiMesh.new()
	canopy_mm.transform_format = MultiMesh.TRANSFORM_3D
	canopy_mm.instance_count = canopy_transforms.size()
	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 1.35
	canopy_mesh.height = 2.0
	canopy_mesh.radial_segments = 7
	canopy_mesh.rings = 3
	canopy_mm.mesh = canopy_mesh
	for i in canopy_transforms.size():
		canopy_mm.set_instance_transform(i, canopy_transforms[i])

	leaf_mat = _mat(Color(0.055, 0.125, 0.065), 0.94)
	for spec in [
		{"name": "StageDTreeTrunks", "mm": trunk_mm, "mat": trunk_mat},
		{"name": "StageDTreeCanopies", "mm": canopy_mm, "mat": leaf_mat},
	]:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = spec.name
		mmi.multimesh = spec.mm
		mmi.material_override = spec.mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


	# Varied roadside bushes/shrubs filling empty spaces between buildings & behind footpaths (1 draw call).
	var bush_transforms: Array[Transform3D] = []
	for i in 34:
		var bx := -435.0 - float(i) * 5.8 + _rng.randf_range(-1.8, 1.8)
		var bz := -13.5 - _rng.randf_range(0.0, 9.0) if i % 2 == 0 else 22.0 + _rng.randf_range(0.0, 9.0)
		if bx <= -474.0 and bx >= -484.0 and bz > 10.0 and bz < 34.0:
			bz = -14.5 # Keep the narrow nose of the Y-fork clear of bushes.
		elif bx < -484.0 and bz > 10.0 and bz < 34.0:
			bz = 16.0 + _rng.randf_range(-1.4, 1.4) # Inside the wider triangular divider island!
		var sc := _rng.randf_range(0.65, 1.35)
		bush_transforms.append(Transform3D(Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(sc * 1.2, sc * 0.75, sc)), Vector3(bx, 0.45 * sc, bz)))

	var bush_mm := MultiMesh.new()
	bush_mm.transform_format = MultiMesh.TRANSFORM_3D
	bush_mm.instance_count = bush_transforms.size()
	var bush_mesh := SphereMesh.new()
	bush_mesh.radius = 0.85
	bush_mesh.height = 1.2
	bush_mesh.radial_segments = 6
	bush_mesh.rings = 3
	bush_mm.mesh = bush_mesh
	for i in bush_transforms.size():
		bush_mm.set_instance_transform(i, bush_transforms[i])
	var bush_mmi := MultiMeshInstance3D.new()
	bush_mmi.name = "StageDBushes"
	bush_mmi.multimesh = bush_mm
	bush_mmi.material_override = leaf_mat
	bush_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bush_mmi)


func _build_dense_forest_layers() -> void:
	# Multi-layered transparent dense forest PNG impostors (alpha-scissor, 1 MultiMeshInstance3D draw call, no colliders/shadows).
	var tex: Texture2D = null
	if ResourceLoader.exists(FOREST_PNG):
		tex = load(FOREST_PNG) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(FOREST_PNG)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null:
				tex = ImageTexture.create_from_image(img)
	if tex == null:
		return

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.26, 0.34, 0.28) # Match 8 PM night lighting so foliage isn't bright.
	mat.roughness = 0.94
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.42
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var specs: Array[Dictionary] = []
	# 1. Between Main Road (Z=40) and Shortcut (Z=-8): 3 staggered angled layers hiding traffic from shortcut.
	for layer_i in 3:
		var lz := 5.5 + float(layer_i) * 8.5
		for seg_i in 7:
			var lx := -496.0 - float(seg_i) * 21.0 - float(layer_i % 2) * 8.0
			var yaw := (0.18 if (seg_i + layer_i) % 2 == 0 else -0.22)
			specs.append({"pos": Vector3(lx, 4.9, lz), "yaw": yaw, "sx": _rng.randf_range(0.95, 1.25), "sy": _rng.randf_range(0.90, 1.18)})
			# Crossed angled stabilizer plane to avoid flat-wall look when rotating camera.
			if seg_i % 2 == 0:
				specs.append({"pos": Vector3(lx + 4.0, 4.7, lz + 1.5), "yaw": yaw + 0.85, "sx": 0.85, "sy": 0.95})

	# 2. Right side of Shortcut (-Z): 15-40m and 40-80m overlapping layers.
	for layer_i in 2:
		var lz := -20.5 - float(layer_i) * 18.0
		for seg_i in 8:
			var lx := -492.0 - float(seg_i) * 22.0 - float(layer_i) * 7.0
			var yaw := (0.20 if seg_i % 2 == 0 else -0.18)
			specs.append({"pos": Vector3(lx, 4.9, lz), "yaw": yaw, "sx": _rng.randf_range(1.0, 1.3), "sy": _rng.randf_range(0.95, 1.22)})

	# 3. Fill building gaps & behind roadside buildings (-362..-480) without clipping into any building.
	for b_spec in [
		# Behind Stage C shop (z=23.6) & between -387/-412/-452 buildings (+Z side):
		{"pos": Vector3(-362.0, 4.8, 31.5), "yaw": 0.08, "sx": 0.80, "sy": 1.0},
		{"pos": Vector3(-396.0, 4.8, 29.5), "yaw": -0.10, "sx": 0.72, "sy": 1.0},
		{"pos": Vector3(-428.0, 4.8, 28.8), "yaw": 0.06, "sx": 0.55, "sy": 1.0},
		{"pos": Vector3(-454.0, 4.8, 36.5), "yaw": 0.12, "sx": 0.90, "sy": 1.0},
		# Right (-Z) side gaps past Stage C junction & before AltFork (-376..-482):
		{"pos": Vector3(-376.0, 4.8, -12.0), "yaw": 0.12, "sx": 0.65, "sy": 1.0},
		{"pos": Vector3(-402.0, 4.8, -8.5), "yaw": -0.14, "sx": 0.70, "sy": 1.0},
		{"pos": Vector3(-432.0, 4.8, -4.0), "yaw": 0.16, "sx": 0.85, "sy": 1.0},
		{"pos": Vector3(-458.0, 4.8, -4.5), "yaw": -0.18, "sx": 0.88, "sy": 1.0},
		{"pos": Vector3(-478.0, 4.8, -9.5), "yaw": 0.25, "sx": 0.82, "sy": 1.0},
		{"pos": Vector3(-512.0, 4.8, -26.5), "yaw": -0.22, "sx": 1.05, "sy": 1.0},
	]:
		specs.append(b_spec)

	# 3b. Outer left of Main Road (+Z side, behind U-turn leg at z=54) to fill outer-left void.
	for seg_i in 5:
		var ox := -492.0 - float(seg_i) * 23.0
		specs.append({"pos": Vector3(ox, 4.9, 60.5), "yaw": (0.14 if seg_i % 2 == 0 else -0.16), "sx": 1.1, "sy": 1.05})

	# 4. Forest entrance illusion near Alternate Route endpoint (-625..-668):
	#    Dense overlapping foliage on both sides & off-axis ahead, leaving Z=-8.0 road corridor open!
	for end_spec in [
		{"pos": Vector3(-634.0, 5.1, -21.0), "yaw": 0.65, "sx": 1.15, "sy": 1.10},
		{"pos": Vector3(-634.0, 5.1, 5.0), "yaw": -0.65, "sx": 1.15, "sy": 1.10},
		{"pos": Vector3(-652.0, 5.2, -24.0), "yaw": 1.15, "sx": 1.25, "sy": 1.15},
		{"pos": Vector3(-652.0, 5.2, 8.0), "yaw": -1.15, "sx": 1.25, "sy": 1.15},
		{"pos": Vector3(-666.0, 5.3, -22.0), "yaw": 1.45, "sx": 1.30, "sy": 1.20},
		{"pos": Vector3(-666.0, 5.3, 6.0), "yaw": -1.45, "sx": 1.30, "sy": 1.20},
	]:
		specs.append(end_spec)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = specs.size()
	var quad := QuadMesh.new()
	quad.size = Vector2(28.0, 11.5)
	mm.mesh = quad
	for i in specs.size():
		var s: Dictionary = specs[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(s.yaw)).scaled(Vector3(float(s.sx), float(s.sy), 1.0)), s.pos))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "StageDDenseForestLayers"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _build_middle_distance_hills() -> void:
	# Layer 3: Lightweight rolling Sahyadri foothill ridges framing both sides & far end (zero physics, zero shadows).
	var hill_mat := _mat(Color(0.045, 0.068, 0.052), 0.96)
	var specs := [
		{"name": "NorthHills", "x0": -380.0, "x1": -740.0, "z_base": 78.0, "z_peak": 135.0, "h": 18.0},
		{"name": "SouthHills", "x0": -380.0, "x1": -740.0, "z_base": -44.0, "z_peak": -115.0, "h": 16.0},
		{"name": "WestHills", "x0": -638.0, "x1": -750.0, "z_base": -55.0, "z_peak": 70.0, "h": 14.0},
	]
	for sp in specs:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var steps := 14
		var is_west: bool = sp.name == "WestHills"
		for i in steps:
			var t0 := float(i) / float(steps)
			var t1 := float(i + 1) / float(steps)
			var h0 := float(sp.h) * (0.55 + 0.45 * sin(t0 * 11.0 + 0.8))
			var h1 := float(sp.h) * (0.55 + 0.45 * sin(t1 * 11.0 + 0.8))
			var b0: Vector3
			var b1: Vector3
			var p0: Vector3
			var p1: Vector3
			if is_west:
				var z0 := lerpf(float(sp.z_base), float(sp.z_peak), t0)
				var z1 := lerpf(float(sp.z_base), float(sp.z_peak), t1)
				b0 = Vector3(float(sp.x0), -0.3, z0)
				b1 = Vector3(float(sp.x0), -0.3, z1)
				p0 = Vector3(float(sp.x1), h0, z0)
				p1 = Vector3(float(sp.x1), h1, z1)
			else:
				var x0 := lerpf(float(sp.x0), float(sp.x1), t0)
				var x1 := lerpf(float(sp.x0), float(sp.x1), t1)
				b0 = Vector3(x0, -0.3, float(sp.z_base))
				b1 = Vector3(x1, -0.3, float(sp.z_base))
				p0 = Vector3(x0, h0, float(sp.z_peak))
				p1 = Vector3(x1, h1, float(sp.z_peak))
			st.set_normal(Vector3.UP)
			st.add_vertex(b0)
			st.set_normal(Vector3.UP)
			st.add_vertex(p0)
			st.set_normal(Vector3.UP)
			st.add_vertex(b1)
			st.set_normal(Vector3.UP)
			st.add_vertex(b1)
			st.set_normal(Vector3.UP)
			st.add_vertex(p0)
			st.set_normal(Vector3.UP)
			st.add_vertex(p1)
		var mi := MeshInstance3D.new()
		mi.name = sp.name
		mi.mesh = st.commit()
		mi.material_override = hill_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _step_jam_vehicles(delta: float) -> void:
	for v in jam_vehicles:
		var node: AnimatableBody3D = v.node
		var wave := sin(_sim_time * 0.75 + float(v.phase))
		var crawl := maxf(0.0, wave) * 0.85
		var prev_crawl := float(v.crawl_offset)
		v.crawl_offset = move_toward(prev_crawl, crawl, 0.38 * delta)
		var fwd := Vector3(-cos(float(v.yaw)), 0.0, sin(float(v.yaw)))
		node.position = (v.base_pos as Vector3) + fwd * float(v.crawl_offset)
		var step_dist := float(v.crawl_offset) - prev_crawl
		for wheel: Node3D in v.wheels:
			wheel.rotate_z(-step_dist * 2.6)


func _build_audio() -> void:
	for p in HORN_STREAMS:
		var s := _load_wav(p)
		if s != null:
			_horn_clips.append(s)
	_horn_player = AudioStreamPlayer3D.new()
	_horn_player.name = "StageDJamHorn3D"
	_horn_player.max_distance = 45.0
	_horn_player.volume_db = -7.0
	add_child(_horn_player)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "StageDJamAmbience"
	var eng := _load_wav(ENGINE_STREAM)
	if eng != null:
		eng.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_ambience_player.stream = eng
	_ambience_player.volume_db = -21.0
	add_child(_ambience_player)


func _step_audio() -> void:
	var pos := _active_position()
	var near_jam := pos.x <= -450.0 and pos.z >= 10.0
	if _ambience_player != null and _ambience_player.stream != null:
		if near_jam and not _ambience_player.playing:
			_ambience_player.play()
		elif not near_jam and _ambience_player.playing:
			_ambience_player.stop()
	if near_jam and not _horn_clips.is_empty():
		var now_usec := Time.get_ticks_usec()
		if now_usec >= _horn_cooldown_until_usec and _rng.randf() < 0.012:
			_horn_cooldown_until_usec = now_usec + 2400000
			_horn_player.stream = _horn_clips[_rng.randi_range(0, _horn_clips.size() - 1)]
			_horn_player.global_position = Vector3(-515.0, 1.0, 40.0)
			_horn_player.play()


func _load_wav(path: String) -> AudioStreamWAV:
	if ResourceLoader.exists(path):
		var res := load(path) as AudioStreamWAV
		if res != null:
			return res
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		return AudioStreamWAV.load_from_file(abs_path)
	return null


func _static_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	parent.add_child(body)
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	body.add_child(col)
	body.add_child(_box(size, Vector3.ZERO, mat))


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _mat(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.35
	return m
