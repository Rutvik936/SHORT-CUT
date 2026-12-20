extends Control
## Only this encounter can read the separate audio opt-in.
static var use_mic=false
const DURATION=5.
var duration=DURATION
var keyboard_required=false
var mic=preload("res://scripts/chapters/haveli_chalisa_microphone.gd").new()
var beat=AudioStreamPlayer.new()
var prepared=false
var active=false
var held=false
var failed=false
var started=0
var suspended=0
var last_pulse=0
var listening=false

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	add_child(mic)
	add_child(beat)
	beat.bus=&"Sound Effects"
	beat.stream=preload("res://assets/audio/return/pulse.res")
	beat.volume_db=-7.
	cancel()

func _notification(what):
	if not active:return
	if what==NOTIFICATION_PAUSED:suspended=Time.get_ticks_usec()
	elif what==NOTIFICATION_UNPAUSED and suspended:
		started+=Time.get_ticks_usec()-suspended
		suspended=0

func prepare():
	prepared=true
	held=Input.is_physical_key_pressed(KEY_V) or Input.is_key_pressed(KEY_V)
	listening=not keyboard_required and use_mic and mic.start()

func _input(event):
	if not prepared or not event is InputEventKey:return
	if event.physical_keycode!=KEY_V and event.keycode!=KEY_V:return
	if not event.echo:
		held=event.pressed
		if active and not held and not listening and elapsed()<duration:failed=true
	get_viewport().set_input_as_handled()

func elapsed():
	return ((suspended if suspended else Time.get_ticks_usec())-started)*.000001

func update_test(dt,remaining):
	if listening:
		if not use_mic:mic.stop()
		mic.update(dt,false)
		if not mic.enabled():
			listening=false
			if active:
				active=false
				started=0
				beat.stop()
				# Give the keyboard player a full lead-in after device loss.
				fallback=1.5
	if fallback>0.:
		fallback=maxf(0.,fallback-dt)
		remaining=fallback
	if remaining<=1.5:
		show()
		queue_redraw()
	if remaining>0.:return 0
	if not active:
		active=true
		started=Time.get_ticks_usec()
		last_pulse=-1
		if listening:mic._reset_gate()
	if failed or (mic.latched if listening else not held):return -1
	var t=elapsed()
	if t>=duration:return 1
	var pulse=int(t/.53)
	if pulse!=last_pulse:
		last_pulse=pulse
		beat.play()
	return 0

var fallback=0.
func cancel():
	hide()
	if mic.enabled():mic.stop()
	beat.stop()
	active=false
	prepared=false
	listening=false
	held=false
	failed=false
	started=0
	suspended=0
	fallback=0.

func _draw():
	var k=minf(size.x/1280.,size.y/720.)
	draw_set_transform(size*Vector2(.5,.675),0.,Vector2.ONE*k)
	var font=ThemeDB.fallback_font
	var msg="Hold your breath." if active else "Stay quiet" if listening else "Hold V now"
	draw_string_outline(font,Vector2(-230,-39),msg,HORIZONTAL_ALIGNMENT_CENTER,460,23,6,Color.BLACK)
	draw_string(font,Vector2(-230,-39),msg,HORIZONTAL_ALIGNMENT_CENTER,460,23,Color.WHITE)
	draw_circle(Vector2.ZERO,27.,Color(0.,0.,0.,.56))
	var left=clampf(1.-elapsed()/duration,0.,1.) if active else 1.
	draw_arc(Vector2.ZERO,26.,-PI*.5,-PI*.5+TAU*left,80,Color.WHITE,2.,true)
	draw_string(font,Vector2(-60,7),"MIC" if listening else "V",HORIZONTAL_ALIGNMENT_CENTER,120,16 if listening else 21,Color.WHITE)
