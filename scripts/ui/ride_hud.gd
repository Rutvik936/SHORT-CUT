extends Control
## Shared by every first-person player. Reads input for key feedback only.
const Meter := preload("res://scripts/ui/cinematic_hud.gd")
const CAP := preload("res://assets/street/keycap.svg")
const ACTIONS := {
	"Mount": [&"interact"], "Dismount": [&"interact"], "Hold to lift bike": [&"interact"],
	"Push bike": [&"drop_prop"], "Release": [&"drop_prop"],
	"Start engine": [&"bike_engine"], "Stop engine": [&"bike_engine"],
	"Accelerate": [&"move_forward"], "Steer": [&"move_left", &"move_right"],
	"Brake": [&"move_back"], "Reverse": [&"move_back"], "Release to stop": [&"move_back"],
	"Push": [&"move_forward"], "Pull": [&"move_back"]
}
@onready var io = get_node("../..")
@onready var player = get_node("../../..")
@onready var settings = get_node("/root/InterfaceSettings")
var meter: Meter
var tutorial: Node
var controls: Array[String] = []
var _labels := {}
var _pressed := {}
var _opacity := 0.
var _owns_prompt := false
var _prompt_tint := Color.WHITE

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	settings.changed.connect(_bindings)
	_bindings()
	_bind_stamina.call_deferred()

func use_chapter_meter(existing: Meter) -> void:
	meter = existing

func _bind_stamina() -> void:
	if meter or not player.run_state: return
	meter = Meter.new()
	meter.name = "Stamina"
	meter.stamina_only = true
	add_child(meter)
	meter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player.run_state.meter_changed.connect(_on_meter)
	player.run_state.run_started.connect(_sync_stamina)
	_sync_stamina()

func _sync_stamina() -> void:
	_on_meter(&"stamina",player.run_state.meter_value(&"stamina"))

func _on_meter(id: StringName, value: float) -> void:
	if id != &"stamina": return
	var limits: Vector2 = player.run_state.meter_bounds(id)
	if limits.y > limits.x:
		meter.update_meter(1,clampf(inverse_lerp(limits.x,limits.y,value),0.,1.))

func _bindings() -> void:
	for actions in ACTIONS.values():
		for action in actions:
			_labels[action] = settings.key_label(action)
	queue_redraw()

func _replace_prompt(replace: bool) -> void:
	if replace == _owns_prompt: return
	_owns_prompt = replace
	if replace:
		_prompt_tint = io.prompt.self_modulate
		io.prompt.self_modulate = Color.TRANSPARENT
	else:
		io.prompt.self_modulate = _prompt_tint

func _process(delta: float) -> void:
	var bike = io.vehicle if io.has_vehicle() else io.bike_target
	var has_bike := is_instance_valid(bike)
	var can_use: bool = has_bike and (io.has_vehicle() or not io.encounter_vehicle_blocked)
	var active: bool = not get_tree().paused and player.camera.current and player.is_physics_processing() \
		and io.is_physics_processing() and player.is_processing_unhandled_input() and not player.encounter_motion_locked
	if has_bike and (bike.cinematic_drive or bike.petrol_check or not bike.is_physics_processing()):
		active = false
	var hidden: bool = settings.values.hud == settings.Hud.COMPLETELY_HIDDEN
	visible = active and not hidden
	var teaching := is_instance_valid(tutorial) and tutorial.is_physics_processing()
	if meter:
		meter.pin_stamina = can_use and active and (io.prompt.visible or teaching)
		if meter.stamina_only:
			meter.mode = settings.values.hud
			if active: meter.advance(delta)
	# Keep blocked exits and scripted interactions (including refuelling) intact.
	var ordinary: bool = has_bike and not bike._blocked_exit and not io.prompt.text.is_empty() \
		and io.prompt.text == (bike.active_prompt() if io.has_vehicle() else bike.interaction_prompt())
	_replace_prompt(ordinary)
	if not visible or not ordinary or not io.prompt.visible or not can_use:
		_clear()
		return
	var next: Array[String] = []
	if bike.fallen:
		next.append("Hold to lift bike")
	elif not io.has_vehicle():
		next.append("Mount")
		if not bike.engine_running and bike.run_state: next.append("Push bike")
	elif bike.mode == bike.Mode.PUSHING:
		next.assign(["Push","Pull","Steer","Release"])
	else:
		if bike.engine_running and bike._speed >= 0.: next.append("Accelerate")
		next.append("Steer")
		if bike._speed < 0.:
			next.append("Release to stop")
		elif bike._speed > 0.:
			next.append("Brake")
		elif bike.run_state:
			next.append("Reverse")
		if bike.engine_running or bike.fuel > 0.:
			next.append("Stop engine" if bike.engine_running else "Start engine")
		if bike._speed == 0.: next.append("Dismount")
	if teaching and tutorial.strip.visible:
		for title in tutorial.cards:
			if not tutorial.cards[title].visible: continue
			next.erase(title)
			if title == "Brake":
				next.erase("Reverse")
				next.erase("Release to stop")
	if controls != next:
		controls = next
		queue_redraw()
	if _opacity < 1.:
		_opacity = minf(1.,_opacity+delta/.18)
		queue_redraw()
	for title in controls:
		for action in ACTIONS[title]:
			var down := Input.is_action_pressed(action)
			if _pressed.get(action,false) != down:
				_pressed[action] = down
				queue_redraw()

func _clear() -> void:
	if controls.is_empty(): return
	controls.clear()
	_opacity = 0.
	queue_redraw()

func _draw() -> void:
	if controls.is_empty(): return
	var font := get_theme_default_font()
	var widths := {}
	var total := 0.
	for title in controls:
		for action in ACTIONS[title]:
			widths[action] = maxf(29.,font.get_string_size(_labels[action],HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+14.)
			total += widths[action]+4.
		total += font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+21.
	total -= 18.
	# The full chapter HUD reserves three inventory slots at bottom right.
	var right := 28. + (144. if meter and not meter.stamina_only else 0.)
	var factor := minf(1., (size.x - minf(245.,size.x*.31) - 34. - right) / total)
	if factor <= 0.: return
	draw_set_transform(Vector2(size.x-right-total*factor,size.y-40.),0.,Vector2.ONE*factor)
	var left := 0.
	var ink := Color("f3eee4",_opacity)
	var shade := Color(0.015,.016,.019,.68*_opacity)
	draw_rect(Rect2(-10,-20,total+20,40),shade)
	for title in controls:
		for action in ACTIONS[title]:
			var width: float = widths[action]
			var down: bool = _pressed.get(action,false)
			var y := 2. if down else 0.
			draw_texture_rect(CAP,Rect2(left,y-14.5,width,29),false,Color("e7b778",_opacity) if down else ink)
			draw_string(font,Vector2(left,y+3.),_labels[action],HORIZONTAL_ALIGNMENT_CENTER,width,14,Color("201d1c",_opacity))
			left += width+4.
		left += 3.
		draw_string(font,Vector2(left,5.),title,HORIZONTAL_ALIGNMENT_LEFT,-1,15,ink)
		left += font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+18.
