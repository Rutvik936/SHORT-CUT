extends Node3D

const Haveli := preload("res://scripts/chapters/temple_haveli.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")
const Presentation := preload("res://scripts/chapters/perfect_ending_presentation.gd")
const Route := preload("res://scripts/chapters/perfect_return_route.gd")
const Geometry := Route.Geometry
const Bike := Route.Bike
const MENU := "res://scenes/ui/main_menu.tscn"

const PEACE_SYSTEMS := [
	"BhakshiEncounter", "JungleEscape", "JunglePursuit", "JungleFinalPursuit", "SafeJungle",
	"JungleLoop", "TempleApproach", "SilentHunt", "TempleEscape", "TempleMotherIllusion",
	"TempleSleep", "TempleHaveli", "ShortcutTapri",
]

enum Phase { IDLE, LIBERATION, RETURN_TO_BULLET, SUNRISE, TO_TEMPLE, TEMPLE, PANDIT,
	TEMPLE_DEPARTURE, TO_TAPRI, TAPRI, SELLER, HOMEWARD, ENDING }

@onready var haveli: Haveli = $"../TempleHaveli"
@onready var world: WorldEnvironment = $"../WorldEnvironment"
@onready var sun: DirectionalLight3D = $"../NightLight"

var safe
var jungle
var player
var hands
var bike: Bike
var pandit
var route: Route
var presentation: Presentation
var phase := Phase.IDLE
var souls_freed := 0
var father_message := false
var start_complete := false
var pandit_farewell := false
var seller_farewell := false
var final_gate_accepted := false
var defeat_payload: Dictionary = {}
var tapri_flags: Dictionary = {}
var _suspended: Dictionary = {}
var _prior_input: Dictionary = {}
var _night: Dictionary = {}
var _dawn_elapsed := 0.0
var _prior_bike_position := Vector3.ZERO
var _queued := false
var _arrival_blocked := false
var _travel_finished := false


func _ready() -> void:
	safe = haveli.safe
	jungle = safe.jungle
	player = safe.player
	bike = safe.bike
	hands = safe.interaction
	pandit = $"../SacredSanctuary/PanditJi"
	route = Route.new()
	route.name = "ReturnRoute"
	add_child(route)
	route.configure(haveli)
	presentation = Presentation.new()
	presentation.name = "Presentation"
	add_child(presentation)
	presentation.configure(safe)
	presentation.travel_cut.connect(_travel_cut)
	presentation.completed.connect(_cinematic_complete)
	jungle.checkpoint_prepared.connect(_register)
	haveli.permanent_defeat.connect(_accept_defeat)
	safe.state.run_started.connect(_new_run)


func _register(store: Checkpoints) -> void:
	store.register_participant(&"perfect_ending", _capture, _restore)
	store.restoring.connect(_before_restore)


func _valid_defeat(payload: Dictionary) -> bool:
	if payload.get("completed_chaupais") != 40 or payload.get("completed_opening_dohas") != 2:
		return false
	for flag in ["closing_doha_completed", "bhakshi_permanently_defeated", "curse_broken", "controls_restored"]:
		if payload.get(flag, false) != true:
			return false
	for flag in ["attack_active", "force_active", "damage_pending", "prayer_active"]:
		if payload.get(flag, true) != false:
			return false
	return payload.get("player") is Dictionary and payload.get("arena") is Dictionary and payload.get("run") is Dictionary


func _accept_defeat(payload: Dictionary) -> void:
	if phase != Phase.IDLE or not _valid_defeat(payload) or not is_instance_valid(haveli.exploration):
		return
	var final := haveli.exploration.final_confrontation
	if final.stage != final.Stage.DEFEATED or haveli.exploration.boss.mic.enabled() \
			or final.controls_are_locked() or not player.is_physics_processing() or not hands.is_physics_processing() \
			or not player.camera.current:
		return
	defeat_payload = payload.duplicate(true)
	tapri_flags = jungle.shortcut_history()
	phase = Phase.LIBERATION
	_apply_peace()
	_queue_sequence(&"souls")


func _apply_peace() -> void:
	var chapter := get_parent()
	if _prior_input.is_empty():
		_prior_input = {"action": hands.encounter_action, "primary": hands.encounter_primary,
			"prompt": hands.ambient_prompt, "vehicle_blocked": hands.encounter_vehicle_blocked,
			"jungle_item": jungle.combat_item_input, "pandit": pandit.morning_farewell,
			"pandit_prompt": pandit.morning_prompt, "ambience_paused": jungle.ambience.stream_paused}
	if _night.is_empty():
		var env := world.environment
		_night = {"background": env.background_color, "ambient_color": env.ambient_light_color,
			"ambient_energy": env.ambient_light_energy, "light": sun.light_color,
			"energy": sun.light_energy, "rotation": sun.rotation_degrees}
	for group in PEACE_SYSTEMS:
		var node := chapter.get_node(group)
		if not _suspended.has(node):
			_suspended[node] = node.is_physics_processing()
		node.set_physics_process(false)
	jungle.perfect_peace = true
	jungle.final_debug_blocked = true
	jungle.combat_item_input = Callable()
	jungle.ambience.stream_paused = true
	jungle.sputter.stop()
	if is_instance_valid(safe.finale.engine):
		safe.finale.engine.stop()
	safe.relief_active = false
	safe.pending_lines.clear()
	safe.subtitle.clear()
	haveli.escape.hunt.finish_at_sanctuary()
	var combat := haveli.escape.hunt.combat
	combat._clear_attack()
	combat._cancel_water()
	combat._pending_items.clear()
	combat.sound.stop()
	combat.ghost.hide()
	haveli.escape.temple.stop_navigation_bell()
	var loop := haveli.escape.temple.loop
	loop.ending.reset()
	loop.northbound = false
	loop.armed_port = -1
	haveli.mother._reset()
	haveli.sleep._clear_exit_offer()
	var tapri = jungle.tapri
	tapri.get_node("MirrorTimer").stop()
	tapri.get_node("CueTimer").stop()
	if is_instance_valid(tapri._mirror):
		tapri._hide_silhouette()
	tapri.cue.text = ""
	hands.encounter_primary = Callable()
	hands.encounter_action = _action
	hands.ambient_prompt = _ambient_prompt
	hands.encounter_vehicle_blocked = false
	hands._pending_actions.clear()
	pandit.dismiss_exit_choices()
	pandit.choices.hide()
	pandit.morning_farewell = _pandit
	pandit.morning_prompt = ""
	haveli.set_perfect_victory(true, father_message)


func _clear_peace() -> void:
	for node in _suspended:
		if is_instance_valid(node):
			node.set_physics_process(_suspended[node])
	_suspended.clear()
	if not _prior_input.is_empty():
		hands.encounter_action = _prior_input.action
		hands.encounter_primary = _prior_input.primary
		hands.ambient_prompt = _prior_input.prompt
		hands.encounter_vehicle_blocked = _prior_input.vehicle_blocked
		jungle.combat_item_input = _prior_input.jungle_item
		pandit.morning_farewell = _prior_input.pandit
		pandit.morning_prompt = _prior_input.pandit_prompt
		jungle.ambience.stream_paused = _prior_input.ambience_paused
		_prior_input.clear()
	jungle.perfect_peace = false
	jungle.final_debug_blocked = false
	haveli.set_perfect_victory(false)
	if not _night.is_empty():
		_paint_dawn(0.0)
		_night.clear()


func _paint_dawn(amount: float) -> void:
	var env := world.environment
	env.background_color = (_night.background as Color).lerp(Color(0.67, 0.74, 0.76), amount)
	env.ambient_light_color = (_night.ambient_color as Color).lerp(Color(0.87, 0.88, 0.82), amount)
	env.ambient_light_energy = lerpf(_night.ambient_energy, 0.62, amount)
	sun.light_color = (_night.light as Color).lerp(Color(1.0, 0.84, 0.65), amount)
	sun.light_energy = lerpf(_night.energy, 0.58, amount)
	sun.rotation_degrees = (_night.rotation as Vector3).lerp(Vector3(-27.0, -65.0, 0.0), amount)


func _queue_sequence(sequence: StringName) -> void:
	if _queued or presentation.kind != &"":
		return
	_queued = true
	_open_sequence.call_deferred(sequence, phase)


func _open_sequence(sequence: StringName, expected: Phase) -> void:
	_queued = false
	if phase != expected or presentation.kind != &"":
		return
	var params := {}
	match sequence:
		&"souls":
			if not player.is_on_floor() or not _save(Checkpoints.CP13):
				return
			params = {"wada": haveli.exploration.wada}
		&"temple_travel", &"tapri_travel":
			var temple := sequence == &"temple_travel"
			var arrival := Geometry.TEMPLE_ARRIVAL if temple else Geometry.TAPRI_ARRIVAL
			var yaw := 90.0 if temple else 180.0
			var target_pose := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), arrival + Vector3.UP * 0.06)
			if not route._valid_departure(target_pose) or not route._dismount_clear(target_pose):
				_arrival_blocked = true
				_objective()
				return
			_travel_finished = false
			params = {"arrival": arrival, "direction": -target_pose.basis.z}
		&"pandit":
			params = {"actor": pandit}
		&"seller":
			var history := route.seller_history(tapri_flags)
			params = {"actor": route.seller_target(), "hug": history != Route.Seller.PUNCH,
				"apology": history in [Route.Seller.ABUSE, Route.Seller.PUNCH],
				"frightened": history == Route.Seller.PUNCH, "skip": history == Route.Seller.SKIP}
	presentation.begin(sequence, params)


func _travel_cut(sequence: StringName) -> void:
	var temple := sequence == &"temple_travel"
	var arrival := Geometry.TEMPLE_ARRIVAL if temple else Geometry.TAPRI_ARRIVAL
	var yaw := 90.0 if temple else 180.0
	var pose := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), arrival)
	var clearance := pose.translated(Vector3.UP * 0.06)
	if hands.vehicle != bike or not route._valid_departure(clearance) or not route._dismount_clear(clearance):
		_arrival_blocked = true
		return
	bike.global_transform = pose
	bike.velocity = Vector3.ZERO
	bike._speed = 0.0
	bike.reset_physics_interpolation()
	player.camera.rotation = Vector3.ZERO
	bike._sync_player()
	player.reset_physics_interpolation()
	_travel_finished = true


func _cinematic_complete(sequence: StringName) -> void:
	match sequence:
		&"souls":
			souls_freed = 99
			father_message = true
			haveli.set_perfect_victory(true, true)
			route.open_exit()
			phase = Phase.RETURN_TO_BULLET
			_save(Checkpoints.CP14)
		&"sunrise":
			start_complete = true
			phase = Phase.TO_TEMPLE
			_save(Checkpoints.CP15)
			presentation.morning_audio()
			_queue_sequence(&"temple_travel")
		&"temple_travel":
			if _travel_finished:
				phase = Phase.TEMPLE
		&"pandit":
			pandit_farewell = true
			phase = Phase.TEMPLE_DEPARTURE
			_save(Checkpoints.CP16)
		&"tapri_travel":
			if _travel_finished:
				route.show_seller(tapri_flags)
				phase = Phase.TAPRI
		&"seller":
			seller_farewell = true
			phase = Phase.HOMEWARD
			_save(Checkpoints.CP17)
		&"ending":
			get_tree().change_scene_to_file.call_deferred(MENU)
	_prior_bike_position = bike.global_position
	_objective()


func _physics_process(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	if father_message and _dawn_elapsed < 18.0 and not presentation.focus_paused:
		_dawn_elapsed = minf(18.0, _dawn_elapsed + delta)
		_paint_dawn(smoothstep(0.0, 18.0, _dawn_elapsed))
	if presentation.kind != &"" or _queued:
		return
	if phase == Phase.LIBERATION:
		if player.is_on_floor():
			_queue_sequence(&"souls")
		return
	if phase == Phase.ENDING or _arrival_blocked:
		return
	var lift_hint := route.tick(delta)
	var current := bike.global_position
	if phase == Phase.TEMPLE_DEPARTURE and _temple_crossing(_prior_bike_position, current):
		phase = Phase.TO_TAPRI
		_queue_sequence(&"tapri_travel")
	elif phase == Phase.HOMEWARD and _final_crossing(_prior_bike_position, current):
		final_gate_accepted = true
		phase = Phase.ENDING
		_save(Checkpoints.CP18)
		_queue_sequence(&"ending")
	_prior_bike_position = current
	_objective(lift_hint)


func _temple_crossing(previous: Vector3, current: Vector3) -> bool:
	return pandit_farewell and _moving_bullet() and bike.velocity.x < -0.30 and -bike.global_basis.z.x < -0.5 \
		and previous.x > Geometry.TEMPLE_EXIT_X and current.x <= Geometry.TEMPLE_EXIT_X \
		and absf(current.z + 1687.32) <= 0.90 and absf(current.y - 15.72) <= 0.14


func _final_crossing(previous: Vector3, current: Vector3) -> bool:
	return not final_gate_accepted and pandit_farewell and seller_farewell and _moving_bullet() \
		and bike.velocity.z > 0.30 and -bike.global_basis.z.z > 0.50 \
		and previous.z < Geometry.FINAL_EXIT_Z and current.z >= Geometry.FINAL_EXIT_Z and absf(current.x) <= 3.20


func _moving_bullet() -> bool:
	return hands.vehicle == bike and bike.mode == Bike.Mode.RIDING and bike.engine_running \
		and bike.is_on_floor() and not bike.fallen and bike.speed() > 0.30


func _action(action: StringName) -> bool:
	if phase == Phase.IDLE:
		return false
	if _queued or presentation.kind != &"":
		return true
	if action == &"bike_engine" and phase == Phase.RETURN_TO_BULLET and route.refuel_complete \
			and route.mount_ready() and not bike.engine_running:
		bike.handle_action(action)
		if bike.engine_running:
			phase = Phase.SUNRISE
			_queue_sequence(&"sunrise")
		return true
	if action != &"interact" or hands.has_vehicle():
		return false
	if phase == Phase.RETURN_TO_BULLET:
		if route.fill():
			_objective()
			return true
		if route.can_offer_recovery():
			route.recover_bike()
			_objective()
			return true
	if phase == Phase.TAPRI and hands._target(Route.REACH, true) == route.seller_target() and _farewell_ready():
		phase = Phase.SELLER
		_queue_sequence(&"seller")
		return true
	return false


func _farewell_ready() -> bool:
	return not hands.has_vehicle() and not hands.is_hiding() and not is_instance_valid(hands.carried_prop) \
		and player.is_on_floor() and bike.is_stopped()


func _pandit() -> void:
	if phase != Phase.TEMPLE or not _farewell_ready() or hands._target(Route.REACH, true) != pandit:
		return
	phase = Phase.PANDIT
	pandit.morning_prompt = ""
	_queue_sequence(&"pandit")


func _ambient_prompt() -> String:
	return ""


func _objective(lift_hint := "") -> void:
	var note := ""
	if _arrival_blocked or route.recovery_failed:
		note = "The way is blocked. R  Retry"
	elif not lift_hint.is_empty():
		note = lift_hint
	else:
		match phase:
			Phase.RETURN_TO_BULLET:
				if route.can_fill():
					note = "E  Refuel the Bullet"
				elif route.can_offer_recovery():
					note = "E  Recover the Bullet"
				elif route.refuel_complete:
					note = "G  Set down the canister, then start the Bullet with F" if hands.carried_prop == route.canister \
						else "Mount and start the Bullet with F"
				elif hands.carried_prop == route.canister:
					note = "Return to the original Bullet with the petrol"
				else:
					note = "Collect the petrol canister from the Jeep"
			Phase.TEMPLE: note = "Park, dismount and speak with Pandit ji"
			Phase.TEMPLE_DEPARTURE: note = "Mount the Bullet and ride west from the temple platform"
			Phase.TAPRI: note = "Park, dismount and speak with the tea seller"
			Phase.HOMEWARD: note = "Ride home"
	pandit.morning_prompt = "E  Speak with Pandit ji" if phase == Phase.TEMPLE and _farewell_ready() else ""
	if phase == Phase.TAPRI and _farewell_ready() and hands._target(Route.REACH, true) == route.seller_target():
		note = "E  Speak with the tea seller"
	jungle.opening.objective.text = note


func _unhandled_key_input(event: InputEvent) -> void:
	if phase == Phase.IDLE or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_R and (phase == Phase.ENDING or route.recovery_failed or _arrival_blocked):
		get_viewport().set_input_as_handled()
		jungle.retry_jungle.call_deferred()


func _save(id: StringName) -> bool:
	return jungle.checkpoint.has_checkpoint(id) or jungle.checkpoint.activate(id)


func _capture() -> Dictionary:
	if phase == Phase.IDLE:
		return {}
	var held := NodePath()
	if is_instance_valid(hands.carried_prop):
		held = get_parent().get_path_to(hands.carried_prop)
	return {"phase": phase, "defeat": defeat_payload, "souls": souls_freed, "father": father_message,
		"start": start_complete, "pandit": pandit_farewell, "seller": seller_farewell, "gate": final_gate_accepted,
		"history": tapri_flags, "dawn": _dawn_elapsed, "route": route.capture(), "held": held,
		"bike": bike.capture_checkpoint(),
		"crouched": player.crouched, "view": player.camera.rotation, "pose": player.global_transform}


func _before_restore(id: StringName) -> void:
	_queued = false
	presentation.cancel()
	if id not in Checkpoints.PERFECT_IDS:
		_new_run()


func _restore(saved: Dictionary) -> void:
	if saved.is_empty():
		return
	phase = saved.phase
	defeat_payload = saved.defeat
	souls_freed = saved.souls
	father_message = saved.father
	start_complete = saved.start
	pandit_farewell = saved.pandit
	seller_farewell = saved.seller
	final_gate_accepted = saved.gate
	tapri_flags = saved.history
	_dawn_elapsed = saved.dawn
	_arrival_blocked = false
	_apply_peace()
	# Earlier pursuit participants deliberately reset the bike on their ordinary Retry.
	hands.detach_for_checkpoint()
	bike.restore_checkpoint(saved.bike, hands)
	route.restore(saved.route, father_message)
	if phase in [Phase.TAPRI, Phase.HOMEWARD, Phase.ENDING]:
		route.show_seller(tapri_flags)
	else:
		route.clear_seller()
	_paint_dawn(smoothstep(0.0, 18.0, _dawn_elapsed))
	if start_complete:
		presentation.morning_audio()
	else:
		presentation.quiet()
	if not saved.held.is_empty() and not is_instance_valid(hands.carried_prop):
		var held := get_parent().get_node_or_null(saved.held)
		if is_instance_valid(held):
			hands.pick_up(held)
	player.restore_stance(saved.crouched)
	player.global_transform = saved.pose
	player.camera.rotation = saved.view
	player.reset_physics_interpolation()
	_prior_bike_position = bike.global_position
	_objective()
	match phase:
		Phase.LIBERATION: _queue_sequence(&"souls")
		Phase.TO_TEMPLE: _queue_sequence(&"temple_travel")
		Phase.ENDING: _queue_sequence(&"ending")


func _new_run() -> void:
	if phase == Phase.IDLE:
		return
	phase = Phase.IDLE
	presentation.cancel()
	presentation.quiet()
	_clear_peace()
	route.clear()
	souls_freed = 0
	father_message = false
	start_complete = false
	pandit_farewell = false
	seller_farewell = false
	final_gate_accepted = false
	defeat_payload.clear()
	tapri_flags.clear()
	_dawn_elapsed = 0.0
	_queued = false
	_arrival_blocked = false

