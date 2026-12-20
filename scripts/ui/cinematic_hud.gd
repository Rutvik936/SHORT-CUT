extends Control

const METERS := [&"health", &"stamina", &"fear", &"bladder"]
const ITEMS := [&"taaviz", &"vibhuti", &"water"]
const METER_COLORS := [Color("#d86867"), Color("#80be97"), Color("#ad8bcd"), Color("#65b0cb")]
const GOLD := Color("#e1b868")
const TRACK := Color("#777c7a")
const FADE_IN := 0.25
const FADE_OUT := 0.75
const RECOVERY_HOLD := 2.0
const ITEM_VISIBLE := 3.0
const PULSE_PERIOD := 1.5

var mode := 0
var meters: Array[float] = [1.0, 1.0, 0.0, 0.0]
var quantities := Vector3i.ZERO
var petrol := -1.0
var preview := false
var stamina_only := false
var pin_stamina := false
var _meter_alpha := Vector4.ZERO
var _recovery_left := Vector4.ZERO
var _item_alpha := Vector3.ZERO
var _item_left := Vector3.ZERO
var _pulse_time := 0.0
var _vignette_alpha := Vector2.ZERO
var _vignettes: Array[GradientTexture2D] = []


func meter_visible(index: int) -> bool:
	if stamina_only and index != 1:
		return false
	if pin_stamina and index == 1 and mode != 2:
		return true
	match mode:
		1: return true
		2: return false
		_: return meters[index] < 1.0 if index < 2 else meters[index] > 0.5


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	if not preview and not stamina_only:
		_vignettes = [_edge_texture(Color("#841f24")), _edge_texture(Color("#090810"))]


func sync_state(values: Array[float], items: Vector3i) -> void:
	meters = values
	quantities = items
	_recovery_left = Vector4.ZERO
	_meter_alpha = Vector4.ZERO
	_item_left = Vector3.ZERO
	_item_alpha = Vector3.ZERO
	_vignette_alpha = Vector2.ZERO
	_pulse_time = 0.0
	queue_redraw()


func update_meter(index: int, fraction: float) -> void:
	var was_requested := _context_requires_meter(index)
	var previous := meters[index]
	meters[index] = fraction
	if was_requested and not _context_requires_meter(index):
		_recovery_left[index] = RECOVERY_HOLD
	elif _context_requires_meter(index):
		_recovery_left[index] = 0.0
	if index == 0 and previous >= 0.5 and fraction < 0.5:
		reveal_item(2)
	elif index == 2 and previous <= 0.5 and fraction > 0.5:
		reveal_item(1)
	queue_redraw()


func update_item(index: int, count: int) -> void:
	if quantities[index] == count:
		return
	quantities[index] = count
	if count == 0:
		_item_left[index] = 0.0
		_item_alpha[index] = 0.0
	else:
		reveal_item(index)
	queue_redraw()


func reveal_item(index: int) -> void:
	if quantities[index] > 0:
		_item_left[index] = ITEM_VISIBLE


func advance(delta: float) -> void:
	if mode == 2:
		_meter_alpha = Vector4.ZERO
		_item_alpha = Vector3.ZERO
		_vignette_alpha = Vector2.ZERO
		return
	var meter_before := _meter_alpha
	var item_before := _item_alpha
	var vignette_before := _vignette_alpha
	var pulse := false
	for index in METERS.size():
		var fade_delta := delta
		var visible_for := _recovery_left[index]
		_recovery_left[index] = maxf(0.0, visible_for - delta)
		if visible_for > 0.0 and _recovery_left[index] == 0.0:
			fade_delta -= visible_for
		var requested := meter_visible(index) or _recovery_left[index] > 0.0
		_meter_alpha[index] = _fade(_meter_alpha[index], requested, fade_delta, FADE_IN, FADE_OUT)
		pulse = pulse or (_meter_alpha[index] > 0.0 and _is_critical(index))
	for index in ITEMS.size():
		var visible_for := _item_left[index]
		_item_left[index] = maxf(0.0, visible_for - delta)
		var requested := quantities[index] > 0 and (mode == 1 or _item_left[index] > FADE_OUT)
		var fade_delta := delta
		if visible_for > FADE_OUT and not requested and mode != 1:
			fade_delta -= visible_for - FADE_OUT
		_item_alpha[index] = _fade(_item_alpha[index], requested, fade_delta, FADE_IN, FADE_OUT)
	_pulse_time = fposmod(_pulse_time + delta, PULSE_PERIOD) if pulse else 0.0
	_vignette_alpha.x = _fade(_vignette_alpha.x, _is_critical(0), delta, 0.5, 1.0)
	_vignette_alpha.y = _fade(_vignette_alpha.y, _is_critical(2), delta, 0.5, 1.0)
	if pulse or _meter_alpha != meter_before or _item_alpha != item_before or _vignette_alpha != vignette_before:
		queue_redraw()


func _fade(value: float, show_it: bool, delta: float, fade_in: float, fade_out: float) -> float:
	return move_toward(value, 1.0 if show_it else 0.0, delta / (fade_in if show_it else fade_out))


func _context_requires_meter(index: int) -> bool:
	return meters[index] < 1.0 if index < 2 else meters[index] > 0.5


func _is_critical(index: int) -> bool:
	match index:
		0: return meters[0] < 0.20
		1: return meters[1] < 0.15
		2: return meters[2] > 0.85
		_: return meters[3] > 0.85


func _edge_texture(color: Color) -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.54, 0.81, 1.0])
	ramp.colors = PackedColorArray([Color(color, 0.0), Color(color, 0.0),
		Color(color, 0.17), Color(color, 0.35)])
	var texture := GradientTexture2D.new()
	texture.width = 128
	texture.height = 128
	texture.gradient = ramp
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 1.0)
	return texture


func _draw() -> void:
	if preview:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#1b2320"))
		draw_circle(size * 0.5, 1.4, Color(1, 1, 1, 0.84), true, -1.0, true)
	if mode == 2:
		return
	for index in _vignettes.size():
		if _vignette_alpha[index] > 0.0:
			draw_texture_rect(_vignettes[index], Rect2(Vector2.ZERO, size), false,
				Color(1, 1, 1, _vignette_alpha[index]))
	var inset := 14.0 if preview else 28.0
	var width := minf(174.0, size.x * 0.29)
	var y := size.y - inset - 12.0
	for index in range(METERS.size() - 1, -1, -1):
		var alpha := float(meter_visible(index)) if preview else _meter_alpha[index]
		if alpha > 0.0:
			if _is_critical(index):
				alpha *= lerpf(0.75, 1.0, 0.5 + 0.5 * cos(TAU * _pulse_time / PULSE_PERIOD))
			var color := Color(METER_COLORS[index], alpha)
			var icon_at := Vector2(inset + 10.0, y)
			_draw_meter_icon(index, icon_at, color)
			_bar(icon_at + Vector2(23, 0), width, meters[index], color)
			y -= 29.0
	var x := size.x - inset - 16.0
	for index in range(ITEMS.size() - 1, -1, -1):
		var alpha := float(mode == 1) if preview else _item_alpha[index]
		if quantities[index] > 0 and alpha > 0.0:
			_draw_item(index, Vector2(x, size.y - inset - 12.0), quantities[index], alpha)
			x -= 48.0
	if petrol >= 0.0:
		var fuel_at := Vector2(size.x - inset - 24.0 - width * 0.72, inset + 11.0)
		draw_rect(Rect2(fuel_at + Vector2(0, -9), Vector2(12, 18)), GOLD, false, 1.4, true)
		draw_rect(Rect2(fuel_at + Vector2(3, -6), Vector2(6, 5)), GOLD, false, 1.1, true)
		_outline(fuel_at, [Vector2(12, 5), Vector2(16, 5), Vector2(16, -5), Vector2(13, -8)], GOLD)
		_bar(fuel_at + Vector2(24, 0), width * 0.72, petrol, GOLD)


func _bar(at: Vector2, width: float, fraction: float, color: Color) -> void:
	draw_line(at, at + Vector2(width, 0), Color(0.04, 0.05, 0.05, 0.75 * color.a), 8.0, true)
	draw_line(at, at + Vector2(width, 0), Color(TRACK, color.a), 1.0, true)
	if fraction > 0.0:
		var end := at + Vector2(width * fraction, 0)
		draw_line(at, end, Color(color, 0.17 * color.a), 10.0, true)
		draw_line(at, end, color, 5.0, true)


func _outline(at: Vector2, points: Array, color: Color) -> void:
	var path := PackedVector2Array()
	for point: Vector2 in points:
		path.append(at + point)
	draw_polyline(path, color, 1.5, true)


func _draw_meter_icon(index: int, at: Vector2, color: Color) -> void:
	match index:
		0:
			_outline(at, [Vector2(-3,-9), Vector2(3,-9), Vector2(3,-3), Vector2(9,-3),
				Vector2(9,3), Vector2(3,3), Vector2(3,9), Vector2(-3,9),
				Vector2(-3,3), Vector2(-9,3), Vector2(-9,-3), Vector2(-3,-3), Vector2(-3,-9)], color)
		1:
			_outline(at, [Vector2(2,-11), Vector2(-8,1), Vector2(-1,1), Vector2(-3,10),
				Vector2(8,-3), Vector2(2,-3), Vector2(2,-11)], color)
		2:
			_outline(at, [Vector2(-10,0), Vector2(-6,-4), Vector2(0,-6), Vector2(6,-4),
				Vector2(10,0), Vector2(6,4), Vector2(0,6), Vector2(-6,4), Vector2(-10,0)], color)
			draw_circle(at, 2.3, color, true, -1.0, true)
		3:
			_outline(at, [Vector2(0,-10), Vector2(5,-3), Vector2(7,2), Vector2(6,6),
				Vector2(3,8), Vector2(-3,8), Vector2(-6,6), Vector2(-7,2), Vector2(-5,-3), Vector2(0,-10)], color)


func _draw_item(index: int, at: Vector2, count: int, alpha: float) -> void:
	match index:
		0:
			var gold := Color(GOLD, alpha)
			draw_arc(at + Vector2(0, -12), 9, 0.15, PI - 0.15, 11, gold, 1.5, true)
			draw_rect(Rect2(at + Vector2(-5, -3), Vector2(10, 13)), gold, false, 1.5, true)
			draw_line(at + Vector2(0, 0), at + Vector2(0, 6), gold, 2.0, true)
		1:
			var ash := Color(Color("#ded2b9"), alpha)
			_outline(at, [Vector2(-10,2), Vector2(-4,-1), Vector2(1,-5), Vector2(6,-1),
				Vector2(10,2), Vector2(6,7), Vector2(-6,7), Vector2(-10,2), Vector2(10,2)], ash)
		2:
			var water := Color(METER_COLORS[3], alpha)
			_outline(at, [Vector2(-3,-10), Vector2(3,-10), Vector2(3,-6), Vector2(6,-2),
				Vector2(6,10), Vector2(-6,10), Vector2(-6,-2), Vector2(-3,-6), Vector2(-3,-10)], water)
	draw_string(get_theme_default_font(), at + Vector2(10, 11), str(count),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(Color("#e5e3db"), alpha))
