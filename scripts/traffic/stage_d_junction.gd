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
const BACKDROP_TEX := "res://assets/textures/sahyadri_night_backdrop.jpg"

var bike: Motorcycle
var player: CharacterBody3D
var _subtitle_cb: Callable

var jam_vehicles: Array[Dictionary] = []
var distant_jam_count := 0
var sign_node: Node3D
var alternate_route_clear := true
var shortcut_reached := false

var _backdrop_ring: MeshInstance3D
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
	_build_mountain_backdrop()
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


func _process(_delta: float) -> void:
	if _backdrop_ring != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_backdrop_ring.global_position = Vector3(cam.global_position.x, 8.0, cam.global_position.z)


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

	# 2. Smooth curved Y-fork ribbons (continuous 8-segment Bezier sweeps -> zero sharp seams!).
	var dash_transforms: Array[Transform3D] = []
	for x in range(-442, -465, -5):
		dash_transforms.append(Transform3D(Basis.IDENTITY, Vector3(float(x), 0.010, 16.0)))

	# Left Main Road Curve: (-466, 16.0) -> (-516, 40.0), width 7.0 m
	_build_curved_ribbon("MainForkCurve",
		Vector2(-466.0, 16.0), Vector2(-484.0, 16.0), Vector2(-498.0, 40.0), Vector2(-516.0, 40.0),
		7.0, 10, asphalt, edge_mat, curb_mat, true, dash_transforms)

	# Right Alternate Route Curve: (-466, 16.0) -> (-516, -8.0), width 6.4 m
	_build_curved_ribbon("AltForkCurve",
		Vector2(-466.0, 16.0), Vector2(-484.0, 16.0), Vector2(-498.0, -8.0), Vector2(-516.0, -8.0),
		6.4, 10, alt_asphalt, edge_mat, curb_mat, false, dash_transforms)

	# 3. Tapered Triangular Divider Island cleanly inside the Y-split (-475..-489, Z = 16.0).
	_build_triangular_island(curb_mat, fp_mat)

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


func _build_curved_ribbon(prefix: String, p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
		width: float, segments: int, road_mat: Material, edge_mat: Material, curb_mat: Material,
		add_curbs: bool, dash_transforms: Array[Transform3D]) -> void:
	var pts: Array[Vector2] = []
	for i in segments + 1:
		var t := float(i) / float(segments)
		pts.append(p0.bezier_interpolate(p1, p2, p3, t))

	# Build continuous smooth asphalt ribbon mesh + collision.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := width * 0.5
	var left_pts: Array[Vector3] = []
	var right_pts: Array[Vector3] = []
	for i in pts.size():
		var tangent := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-tangent.y, tangent.x)
		var l_p := pts[i] + nrm * half_w
		var r_p := pts[i] - nrm * half_w
		left_pts.append(Vector3(l_p.x, 0.0, l_p.y))
		right_pts.append(Vector3(r_p.x, 0.0, r_p.y))

	for i in segments:
		var l0 := left_pts[i]
		var r0 := right_pts[i]
		var l1 := left_pts[i + 1]
		var r1 := right_pts[i + 1]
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

		# Edge lines & outer curbs following curve segments seamlessly.
		var mid := (pts[i] + pts[i + 1]) * 0.5
		var seg_vec := pts[i + 1] - pts[i]
		var seg_len := seg_vec.length() + 0.12
		var yaw := atan2(-seg_vec.y, seg_vec.x)
		var nrm := Vector2(-seg_vec.y, seg_vec.x).normalized()
		for z_s in [-1.0, 1.0]:
			var is_inner_split := i < 3 and ((float(z_s) < 0.0 and p3.y > 16.0) or (float(z_s) > 0.0 and p3.y < 16.0))
			if not is_inner_split:
				var ep: Vector2 = mid + nrm * (float(z_s) * (half_w - 0.16))
				var e_box := _box(Vector3(seg_len, 0.012, 0.13), Vector3(ep.x, 0.008, ep.y), edge_mat)
				e_box.rotation.y = yaw
				add_child(e_box)
			if add_curbs and ((float(z_s) > 0.0 and p3.y > 16.0) or (float(z_s) < 0.0 and p3.y < 16.0) or i >= 4):
				var cp: Vector2 = mid + nrm * (float(z_s) * (half_w + 0.11))
				var cb := _box(Vector3(seg_len, 0.20, 0.22), Vector3(cp.x, 0.08, cp.y), curb_mat)
				cb.rotation.y = yaw
				add_child(cb)

		if i % 2 == 1:
			dash_transforms.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, 0.010, mid.y)))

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


func _build_triangular_island(curb_mat: Material, fill_mat: Material) -> void:
	# Tapered triangular island between the diverging inner edges (X = -476..-492, Z = 16.0).
	var apex := Vector3(-477.5, 0.18, 16.0)
	var base_l := Vector3(-491.0, 0.18, 22.8)
	var base_r := Vector3(-491.0, 0.18, 9.2)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [apex, base_l, base_r]:
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
	var tri_mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "ForkDividerIsland"
	mi.mesh = tri_mesh
	mi.material_override = fill_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	# Island curb edges + reflective chevron post at the apex.
	for edge_pair in [[apex, base_l], [apex, base_r], [base_l, base_r]]:
		var a: Vector3 = edge_pair[0]
		var b: Vector3 = edge_pair[1]
		var mid := (a + b) * 0.5
		var vec := b - a
		var curb := _box(Vector3(vec.length(), 0.22, 0.28), Vector3(mid.x, 0.09, mid.z), curb_mat)
		curb.rotation.y = atan2(-vec.z, vec.x)
		add_child(curb)

	add_child(_box(Vector3(0.08, 1.5, 0.08), Vector3(-478.2, 0.75, 16.0), _mat(Color(0.22, 0.23, 0.25), 0.7)))
	add_child(_box(Vector3(0.08, 0.45, 0.90), Vector3(-478.2, 1.28, 16.0), _emissive(Color(0.95, 0.74, 0.16), 0.45)))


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
		for x in [-448.0, -462.0]:
			var lamp := lamp_scene.instantiate() as Node3D
			lamp.position = Vector3(x, 0.14, 20.58)
			lamp.rotation.y = 0.0
			add_child(lamp)
		for x in [-520.0, -544.0, -574.0]:
			var alt_lamp := lamp_scene.instantiate() as Node3D
			alt_lamp.position = Vector3(x, 0.08, -11.8)
			alt_lamp.rotation.y = PI
			add_child(alt_lamp)

	if street_block_scene != null:
		# One last urban block on the +Z approach (-452) and one suburban shop near Alternate Route entry (-510).
		for spec in [
			{"x": -452.0, "z": 24.5, "yaw": PI},
			{"x": -512.0, "z": -16.5, "yaw": 0.0},
		]:
			var b := street_block_scene.instantiate() as Node3D
			b.position = Vector3(spec.x, 0.0, spec.z)
			b.rotation.y = spec.yaw
			add_child(b)

	# Middle-distance roadside & outskirt trees rendered with 2 MultiMeshInstance3Ds (2 draw calls total!).
	var tree_positions: Array[Vector3] = []
	for i in 14:
		var tx := -534.0 - float(i) * 7.2
		tree_positions.append(Vector3(tx, 0.0, -13.6 if i % 2 == 0 else -2.6))
	for i in 18:
		var ox := -470.0 - float(i) * 11.5
		tree_positions.append(Vector3(ox, 0.0, -24.0 - float(i % 3) * 8.0))
		tree_positions.append(Vector3(ox, 0.0, 56.0 + float(i % 3) * 8.0))

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.instance_count = tree_positions.size()
	var trunk_mesh := BoxMesh.new()
	trunk_mesh.size = Vector3(0.42, 3.0, 0.42)
	trunk_mm.mesh = trunk_mesh

	var canopy_mm := MultiMesh.new()
	canopy_mm.transform_format = MultiMesh.TRANSFORM_3D
	canopy_mm.instance_count = tree_positions.size()
	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 2.4
	canopy_mesh.height = 3.6
	canopy_mesh.radial_segments = 8
	canopy_mesh.rings = 4
	canopy_mm.mesh = canopy_mesh

	for i in tree_positions.size():
		var tp := tree_positions[i]
		trunk_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(tp.x, 1.5, tp.z)))
		canopy_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(tp.x, 3.8, tp.z)))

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


func _build_mountain_backdrop() -> void:
	# Curved 360-degree Sahyadri nighttime mountain & forest ring at 380 m horizon radius.
	# No colliders, no shadow casting, feathered top/bottom edges blending into night sky & mist.
	var tex: Texture2D = null
	if ResourceLoader.exists(BACKDROP_TEX):
		tex = load(BACKDROP_TEX) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(BACKDROP_TEX)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null:
				tex = ImageTexture.create_from_image(img)
	if tex == null:
		return

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled;

uniform sampler2D backdrop_tex : source_color, filter_linear_mipmap, repeat_enable;

void fragment() {
	// Crop out foreground corner branches (0.16..0.84) and mirror smoothly so 360-degree wrap has zero seam.
	float t = abs(fract(UV.x * 2.0) * 2.0 - 1.0);
	float u = mix(0.16, 0.84, t);
	vec3 col = texture(backdrop_tex, vec2(u, UV.y)).rgb * vec3(1.18, 1.28, 1.48);
	vec3 sky_navy = vec3(0.015, 0.024, 0.065);
	float top_fade = smoothstep(0.04, 0.30, UV.y);
	float bot_fade = 1.0 - smoothstep(0.84, 0.99, UV.y);
	// Opaque blend into night sky navy (zero alpha-overdraw cost).
	ALBEDO = mix(sky_navy, col, top_fade * bot_fade);
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	smat.set_shader_parameter("backdrop_tex", tex)

	var cyl := CylinderMesh.new()
	cyl.top_radius = 210.0
	cyl.bottom_radius = 210.0
	cyl.height = 78.0
	cyl.radial_segments = 36
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false

	_backdrop_ring = MeshInstance3D.new()
	_backdrop_ring.name = "SahyadriMountainBackdrop"
	_backdrop_ring.mesh = cyl
	_backdrop_ring.material_override = smat
	_backdrop_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_backdrop_ring.position = Vector3(-320.0, 26.0, 16.0)
	add_child(_backdrop_ring)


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
