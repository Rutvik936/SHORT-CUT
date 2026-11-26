extends Node

const Jungle := preload("res://scripts/chapters/jungle_entry.gd")
const Bhakshi := preload("res://scripts/chapters/bhakshi_encounter.gd")
const Checkpoints := preload("res://scripts/state/checkpoint_store.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const Canister := preload("res://scripts/props/petrol_canister.gd")
const Terrain := preload("res://scripts/chapters/jungle_terrain.gd")

signal chase_ready(payload: Dictionary)

enum Phase { WAITING, PREPARE, COUNTING, EXPIRED, COMPLETE }
const DURATION := 30.0
const FAST_THRESHOLD := 10.0
const REFUEL_SECONDS := 3.0
const IGNITION_FUEL := 5.0
const PRESS_COOLDOWN := 0.35
const HOLD_SECONDS := 1.0
const COUNTS := {30: "Tees", 25: "Pachchees", 20: "Bees", 15: "Pandrah",
	10: "Das", 5: "Paanch", 4: "Chaar", 3: "Teen", 2: "Do", 1: "Ek"}
const PANIC := ["Kisne bola tha shortcut lene ko?!", "Maa hospital mein hai... mujhe ghar pahunchna hi hoga!",
	"Hey Bajrangbali, aaj bacha lo bas!"]
const HALLUCINATION := Vector2(0, 10)

@onready var jungle: Jungle = get_parent().get_node("JungleEntry")
@onready var ghost: Bhakshi = get_parent().get_node("BhakshiEncounter")
@onready var timer: Label = $EscapeHUD/Timer
@onready var instruction: Label = $EscapeHUD/Instruction

var phase := Phase.WAITING
var remaining := DURATION
var expired_for := 0.0
var attempts := 0
var acceleration_started := false
var hold_progress := 0.0
var _holding := false
var _cooldown := 0.0
var _attack_due := 0.0
var _attack_index := 0
var _next_cue := 0
var _last_second := -1
var _start := Vector3.ZERO
var _story_wait := 0.0
var _thanks_pending := false
var _reminder_pending := false
var _running_time := 0.0
var _optional_index := 0
var _refuelling_started := false
var _last_moving_point := Vector3.ZERO


func _ready() -> void:
	ghost.release_dialogue = "Tere ko itna jaldi nahi maarungi... ja bhaag teri bike tak, main bhi dekhti hoon kahan tak bhagega."
	jungle.checkpoint_prepared.connect(_register)
	ghost.escape_reached.connect(_begin)


func _register(store: Checkpoints) -> void:
	store.register_participant(&"escape", _capture, _restore)


func _begin(_payload: Dictionary) -> void:
	if phase == Phase.WAITING:
		_prepare(true)


func _prepare(play_dialogue: bool) -> void:
	phase = Phase.PREPARE
	_start = jungle.opening.player.global_position
	_last_moving_point = _start
	jungle.canister.timed_refuelling = true
	jungle.canister.refuelling_enabled = false
	jungle.opening.interaction.encounter_action = _interaction
	ghost.escape_combat = true
	_thanks_pending = play_dialogue
	_reminder_pending = true
	_story_wait = 3.6 if play_dialogue else 0.0
	jungle.opening.objective.text = "Get the petrol · Return to the motorcycle"
	_update_hud()


func _physics_process(delta: float) -> void:
	if phase in [Phase.WAITING, Phase.COMPLETE]:
		return
	var state := jungle.opening.run_state
	if state.meter_value(&"health") <= state.meter_bounds(&"health").x:
		return
	var player := jungle.opening.player
	var point := player.global_position
	ghost._tick_items(delta)
	_cooldown = maxf(0, _cooldown - delta)
	_story_wait = maxf(0, _story_wait - delta)
	if phase == Phase.PREPARE and (jungle.canister.is_carried or _left_release_area(point)):
		_start_countdown()
	if phase == Phase.COUNTING:
		_tick_countdown(delta)
	elif phase == Phase.EXPIRED:
		_tick_attacks(delta)
	if phase in [Phase.COUNTING, Phase.EXPIRED]:
		_tick_refuel(delta, Input.is_action_pressed("interact"))
		_tick_ignition(delta, Input.is_action_pressed("bike_engine"))
	if phase == Phase.COMPLETE:
		return
	_update_story(delta, point.distance_squared_to(_last_moving_point) > 0.0001)
	_last_moving_point = point
	_update_hud()


func _left_release_area(point: Vector3) -> bool:
	var local_start := jungle.to_local(_start)
	var local_point := jungle.to_local(point)
	if Terrain.CHASE_CLEARING.has_point(Vector2(local_start.x, local_start.z)):
		return not Terrain.CHASE_CLEARING.has_point(Vector2(local_point.x, local_point.z))
	return point.distance_to(_start) >= 5.0


func _start_countdown() -> void:
	if phase != Phase.PREPARE:
		return
	phase = Phase.COUNTING
	jungle.canister.refuelling_enabled = true
	jungle.opening.objective.text = "Reach the motorcycle · Follow the trail back"


func _tick_countdown(delta: float) -> void:
	if acceleration_started and remaining > FAST_THRESHOLD:
		var fast_time := minf(delta, (remaining - FAST_THRESHOLD) * 0.5)
		remaining -= 2.0 * fast_time
		delta -= fast_time
	remaining = maxf(0.0, remaining - delta)
	if remaining <= 0.00001:
		remaining = 0.0
		phase = Phase.EXPIRED
		_attack_due = 5.0
		ghost.ghost.hide()
		ghost._clear_attack()
		ghost._cue(Bhakshi.Cue.STRIKE)
		return
	_tick_horror()
	if _next_cue == 3 and ghost.ghost.visible and ghost.vulnerable_left == 0.0:
		ghost.ghost.global_position += Vector3.BACK * (delta * 2.0)


func _tick_horror() -> void:
	var thresholds := [26.0, 21.0, 18.0, 13.0, 8.0, 5.0]
	if _next_cue < thresholds.size() and remaining <= thresholds[_next_cue]:
		var cue := _next_cue
		while _next_cue < thresholds.size() and remaining <= thresholds[_next_cue]:
			cue = _next_cue
			_next_cue += 1
		match cue:
			0:
				ghost._notice("Whispers in the trees")
				ghost._cue(Bhakshi.Cue.WHISPER)
			1: ghost._cue(Bhakshi.Cue.LAUGH)
			2, 3, 4:
				var player := jungle.opening.player
				var offset: Vector3 = player.camera.global_basis.x * (2.7 if cue == 4 else 5.0)
				if ghost.vulnerable_left == 0.0:
					ghost._place_ghost(player.global_position + offset)
					ghost._face_ghost(player.global_position)
				if cue == 3:
					ghost._cue(Bhakshi.Cue.TELEPORT)
					ghost._apply_hit(Bhakshi.Attack.TELEPORT)
				elif cue == 4:
					ghost._cue(Bhakshi.Cue.SCREAM)
					jungle.opening.run_state.change_meter(&"fear", HALLUCINATION.y)
			5:
				ghost.ghost.hide()
				ghost._cue(Bhakshi.Cue.SCREAM)


func attack_interval(elapsed: float) -> float:
	return 5.0 if elapsed < 10 else (4.0 if elapsed < 20 else 3.0)


func _tick_attacks(delta: float) -> void:
	expired_for += delta
	ghost._update_branch(delta)
	if ghost.attack != Bhakshi.Attack.NONE:
		ghost._advance_attack(delta)
		return
	if expired_for < _attack_due or ghost.stun_left > 0 or ghost.stagger_left > 0 or ghost._branch_left > 0:
		return
	var sequence := [Bhakshi.Attack.ROCK, Bhakshi.Attack.BRANCH, Bhakshi.Attack.DIRECT,
		Bhakshi.Attack.TELEPORT, Bhakshi.Attack.SCREAM]
	var step := _attack_index % 6
	if step == 5:
		ghost._cue(Bhakshi.Cue.WHISPER)
		ghost._notice("A shadow closes in")
		jungle.opening.run_state.change_meter(&"fear", HALLUCINATION.y)
	else:
		ghost._arm(sequence[step], 1.25)
	_attack_index += 1
	_attack_due = expired_for + attack_interval(expired_for)


func _can_refuel() -> bool:
	return jungle.canister.can_refuel(jungle.opening.bike, jungle.opening.interaction)


func _tick_refuel(delta: float, pressed: bool) -> void:
	if not pressed or not _can_refuel():
		return
	var canister := jungle.canister
	var bike := jungle.opening.bike
	if not _refuelling_started:
		_refuelling_started = true
		if ghost.warning.text.is_empty():
			_say("Jaldi... jaldi... jaldi!")
	canister.transfer_fuel(bike, Canister.FUEL_UNITS * delta / REFUEL_SECONDS)
	if canister.remaining_fuel <= 0.00001:
		bike.refuel(canister.remaining_fuel)
		canister.remaining_fuel = 0.0
		var wanted := jungle.opening.player.global_position + Vector3.BACK
		var safe := jungle.terrain.recovery_position(canister, canister.shape, wanted)
		if safe.is_finite():
			canister.empty_on_ground(jungle.opening.interaction, safe)


func _interaction(action: StringName) -> bool:
	if phase in [Phase.WAITING, Phase.COMPLETE]:
		return false
	if action == &"bike_engine":
		_ignition_press()
		return true
	return action == &"interact" and _can_refuel()


func _eligible() -> bool:
	var bike := jungle.opening.bike
	return phase in [Phase.COUNTING, Phase.EXPIRED] and bike.fuel >= IGNITION_FUEL - 0.00001 \
		and bike.mode == Motorcycle.Mode.RIDING and jungle.opening.interaction.vehicle == bike


func _ignition_press() -> void:
	if not _eligible() or _cooldown > 0 or _holding:
		return
	if attempts == 3:
		_holding = true
		hold_progress = 0.0
		return
	attempts += 1
	_cooldown = PRESS_COOLDOWN
	ghost._cue(Bhakshi.Cue.CRANK)
	var lines := ["Abe yaar! Abhi hi band hona tha tujhe?!", "Abe chalu ho na, please!", "JAI BAJRANGBALI!"]
	_say(lines[attempts - 1])
	if attempts == 1 and phase == Phase.COUNTING and remaining > FAST_THRESHOLD:
		acceleration_started = true
		ghost._notice("Itni jaldi? Chal, thoda aur maza lete hain!")


func _tick_ignition(delta: float, pressed: bool) -> void:
	if not _holding:
		return
	if not pressed or not _eligible():
		_holding = false
		hold_progress = 0.0
		return
	hold_progress += delta
	if hold_progress >= HOLD_SECONDS - 0.00001:
		_complete()


func _complete() -> void:
	var state := jungle.opening.run_state
	if not _eligible() or state.meter_value(&"health") <= state.meter_bounds(&"health").x:
		return
	attempts = 4
	_holding = false
	phase = Phase.COMPLETE
	jungle.opening.bike.engine_running = true
	jungle.canister.refuelling_enabled = false
	_clear_combat()
	_update_hud()
	jungle.opening.objective.text = "CP3 saved · Motorcycle chase handoff · End of B08.4 prototype"
	if jungle.checkpoint.activate(Checkpoints.CP3):
		state.grant_damage_grace(3.0)
		_say("Chal meri Bullet! Aaj izzat rakh lena!")
		var payload := jungle._capture_world()
		payload.run = state.snapshot()
		payload.escape = _capture()
		chase_ready.emit(payload)


func _update_story(delta: float, moving: bool) -> void:
	if _story_wait > 0 or not ghost.warning.text.is_empty():
		return
	if _thanks_pending:
		_thanks_pending = false
		_say("Tha... tha... thank you!")
	elif _reminder_pending and not _refuelling_started and attempts == 0:
		_reminder_pending = false
		_say("Petrol! Iske bina toh bike bhi nahi chalegi!")
	elif phase == Phase.COUNTING and moving and attempts == 0 and not _can_refuel() \
			and not jungle.opening.interaction.has_vehicle() and remaining > 5.0 \
			and jungle.opening.player.global_position.distance_squared_to(jungle.opening.bike.global_position) > 25.0:
		_running_time += delta
		if _running_time >= 2.5:
			_running_time = 0
			var line := "Jai Hanuman gyan gun sagar,\nJai Kapis tihun lok ujagar."
			if _optional_index % 2 == 1:
				line = PANIC[(_optional_index / 2) % PANIC.size()]
			_optional_index += 1
			_say(line)
			ghost._cue(Bhakshi.Cue.RELEASE)


func _say(line: String) -> void:
	ghost._line(line)
	_story_wait = 3.6


func _update_hud() -> void:
	instruction.text = ""
	timer.text = ""
	if phase == Phase.COUNTING:
		var second := ceili(remaining)
		timer.text = "%02d s  %s" % [second, COUNTS.get(second, "")]
		timer.modulate = Color(1, 0.24, 0.22) if remaining <= 5 else Color.WHITE
		if second != _last_second and COUNTS.has(second) and ghost.warning.text.is_empty() and _story_wait == 0 and not ghost.sound.playing:
			ghost._cue(Bhakshi.Cue.COUNT)
		_last_second = second
	elif phase == Phase.EXPIRED:
		timer.modulate = Color(1, 0.24, 0.22)
		timer.text = "00 s  ·  Dodge the attacks"
	if _can_refuel():
		instruction.text = "Hold [E] to refuel · %.0f%%" % ((1.0 - jungle.canister.remaining_fuel / Canister.FUEL_UNITS) * 100)
	elif _eligible():
		instruction.text = "Hold [F] to start · %.0f%%" % (hold_progress * 100) if attempts == 3 else "Press [F] to crank · %d/3" % attempts
	elif phase in [Phase.COUNTING, Phase.EXPIRED] and jungle.opening.interaction.has_vehicle():
		instruction.text = "Finish refuelling before ignition"


func _capture() -> Dictionary:
	return {"phase": phase, "attempts": attempts, "remaining": remaining,
		"acceleration_started": acceleration_started}


func _restore(saved: Dictionary) -> void:
	_clear_combat()
	phase = saved.phase
	attempts = saved.attempts
	remaining = saved.remaining
	acceleration_started = saved.acceleration_started
	expired_for = 0
	_attack_due = 0
	_attack_index = 0
	_next_cue = 0
	_last_second = -1
	_cooldown = 0
	_holding = false
	hold_progress = 0
	_optional_index = 0
	_running_time = 0
	_story_wait = 0
	_thanks_pending = false
	_reminder_pending = false
	_refuelling_started = false
	if phase == Phase.WAITING and ghost.stage == Bhakshi.Stage.RELEASED:
		_prepare(false)
	elif phase == Phase.COMPLETE:
		jungle.opening.objective.text = "CP3 saved · End of B08.4 prototype"
	_update_hud()


func _clear_combat() -> void:
	ghost.escape_combat = false
	ghost._clear_attack()
	ghost._cancel_water()
	ghost._branch_left = 0
	ghost._branch.hide()
	ghost.ghost.hide()
