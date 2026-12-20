extends Control
## A single press, timed against the monotonic clock, even during slow motion.
## The director owns input routing, world anchors and the outcome.
const WINDOW := 2.0
var window := WINDOW
# An encounter can drive the HUD and key deadline with its attack clock.
var attack_elapsed := -1.
const SLOW := .15
const FADE := .21
var slow_motion := true
var key := 0
var down := false
var started := 0
var stopped := 0
var suspended := 0
var saved_speed := 1.
var focus := 0.
var exit_focus := 0.
var accepted := false
var label := ""
var direction := 0.
var center := Vector2.ZERO
var target := Vector2.ZERO
var beat := AudioStreamPlayer.new()
var cue := AudioStreamPlayer.new()
var beat_index := 0

func _ready():
	mouse_filter = MOUSE_FILTER_IGNORE
	for sound in [beat,cue]:
		add_child(sound)
		sound.bus = "Sound Effects"
	cue.stream = preload("res://assets/audio/return/kick_rush.res")
	cue.pitch_scale = .72
	cue.volume_db = -19.
	beat.stream = preload("res://assets/audio/return/pulse.res")
	beat.volume_db = -9.
	cancel()

func _notification(what):
	if not started:return
	if what == NOTIFICATION_PAUSED:
		suspended = Time.get_ticks_usec()
	elif what == NOTIFICATION_UNPAUSED and suspended:
		var pause := Time.get_ticks_usec() - suspended
		started += pause
		if stopped: stopped += pause
		suspended = 0

func elapsed() -> float:
	if not started:return 0.
	if attack_elapsed>=0.:return attack_elapsed
	return ((suspended if suspended else Time.get_ticks_usec()) - started) * .000001

func track(camera:Camera3D, world:Vector3, side:float):
	var uv := Vector2(.5 + .19*side,.5)
	if camera and not camera.is_position_behind(world):
		uv = camera.unproject_position(world) / camera.get_viewport().get_visible_rect().size
	# Offset towards the free road for a dodge, above and inboard of a wrist for a chant.
	if direction:
		uv = Vector2(.5 + direction*.132 + clampf(uv.x-.5,-.15,.15)*.19,clampf(uv.y+.082,.42,.57))
	else:
		uv += Vector2(-side*.084,-.124)
		if side==0.:uv = Vector2(.67,.59)
	target = uv.clamp(Vector2(.245,.295),Vector2(.755,.685)) * size

func begin(code:int,camera:Camera3D,world:Vector3,side:float):
	if started:cancel()
	key = code
	down = Input.is_physical_key_pressed(key) or Input.is_key_pressed(key)
	label = OS.get_keycode_string(key)
	direction = -1. if key==KEY_A else (1. if key==KEY_D else 0.)
	track(camera,world,side)
	center = target
	saved_speed = Engine.time_scale
	started = Time.get_ticks_usec()
	beat_index = 0
	cue.play()
	beat.volume_db = -9.
	beat.play()
	show()
	set_process(true)
	queue_redraw()

func press(event:InputEventKey) -> bool:
	if stopped or not key or event.echo:return false
	var code := event.physical_keycode if event.physical_keycode else event.keycode
	if code!=key:return false
	var fresh := event.pressed and not down and elapsed()<window
	down = event.pressed
	return fresh

func finish(success:bool):
	if not started or stopped:return
	accepted = success
	stopped = Time.get_ticks_usec()
	exit_focus = focus
	key = 0

func cancel():
	if started:Engine.time_scale = saved_speed
	attack_elapsed = -1.
	started = 0
	stopped = 0
	suspended = 0
	key = 0
	focus = 0.
	if beat.is_inside_tree():
		beat.stop()
		cue.stop()
	hide()
	set_process(false)

func _exit_tree():
	if started: Engine.time_scale = saved_speed

func _process(delta:float):
	var t := elapsed()
	var real_delta := delta / maxf(.001,Engine.time_scale)
	center = center.lerp(target,1.-exp(-real_delta*13.))
	if stopped:
		var tail := (Time.get_ticks_usec()-stopped)*.000001
		focus = exit_focus*(1.-smoothstep(0.,.16,tail))
		beat.volume_db = -9.-45.*smoothstep(0.,FADE,tail)
		if tail>=FADE:
			cancel()
			return
	else:
		focus = smoothstep(0.,.095,t)
		beat.volume_db = -9.
		if int(t/.49)>beat_index:
			beat_index += 1
			beat.play()
	if slow_motion:Engine.time_scale = saved_speed*lerpf(1.,SLOW,focus)
	queue_redraw()

func _draw():
	if not started:return
	var t := elapsed()
	var u := clampf((Time.get_ticks_usec()-stopped)*.000001/FADE,0.,1.) if stopped else 0.
	var enter := smoothstep(-.025,.085,t) if not stopped else 1.
	var alpha := enter*(1.-smoothstep(.24,1.,u))
	var scale_px := minf(size.x/1280.,size.y/720.) * (.79+.21*enter+.07*sin(PI*u))
	draw_set_transform(center,0.,Vector2.ONE*scale_px)
	var ink := Color(.989,.985,.97,alpha)
	if stopped and not accepted:ink = Color(.81,.32,.29,alpha)
	var remain := 1.-clampf(t/window,0.,1.)
	var o := Vector2.ZERO
	draw_circle(o,37.,Color(.01,.013,.02,.36*alpha),true,-1.,true)
	draw_circle(o,29.,Color(.012,.016,.025,.79*alpha),true,-1.,true)
	draw_arc(o,33.,0.,TAU,100,Color(1.,1.,1.,.24*alpha),1.5,true)
	if stopped:
		draw_arc(o,33.+6.*u,0.,TAU,100,ink,2.6-1.6*u,true)
	else:
		var angle := -PI*.5+TAU*remain
		draw_arc(o,33.,-PI*.5,angle,100,ink,2.65,true)
		draw_circle(Vector2.from_angle(angle)*33.,1.95,ink,true,-1.,true)
	var font := ThemeDB.fallback_font
	var y := roundf((font.get_ascent(32)-font.get_descent(32))*.5)
	draw_string(font,Vector2(-31,y if label.length()==1 else 6),label,HORIZONTAL_ALIGNMENT_CENTER,62.,32 if label.length()==1 else 17,ink)
	if direction:
		var arrow := PackedVector2Array([Vector2(direction*43,-7),Vector2(direction*50,0),Vector2(direction*43,7)])
		draw_polyline(arrow,Color(.01,.015,.02,.8*alpha),5.,true)
		draw_polyline(arrow,ink,2.,true)

