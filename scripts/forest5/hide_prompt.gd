extends "res://scripts/chase/reaction.gd"
## Share the chase ring and fresh-press logic, without changing game speed.
const REACTION_TIME=5.0
var waiting=false
var result=0

func open(cam,at):
	result=0
	waiting=true
	begin(KEY_C,cam,at,0.)
	target=size*Vector2(.5,.71)
	center=target

# The base ring and press() both use the same two-second dial.
func elapsed()->float:
	return super.elapsed()*WINDOW/REACTION_TIME

func _input(event):
	if not waiting or not event is InputEventKey:return
	if event.physical_keycode!=KEY_C and event.keycode!=KEY_C:return
	if press(event):
		waiting=false
		result=1
		finish(true)
	get_viewport().set_input_as_handled()

func resolve():
	if waiting and elapsed()>=WINDOW:
		result=-1
		waiting=false
		finish(false)
	return result

func cancel():
	waiting=false
	result=0
	super.cancel()

func _process(_delta):
	if stopped and Time.get_ticks_usec()-stopped>=FADE*1000000.:
		# The director consumes the result on the next physics tick.
		hide()
		beat.stop()
		set_process(false)
		return
	queue_redraw()

func _draw():
	super._draw()
	var alpha=1.-smoothstep(.0,FADE,(Time.get_ticks_usec()-stopped)*.000001) if stopped else 1.
	var ink=Color(1.,.98,.93,alpha)
	draw_string_outline(ThemeDB.fallback_font,Vector2(-90,63),"— HIDE",HORIZONTAL_ALIGNMENT_CENTER,180,20,5,Color(0,0,0,alpha*.85))
	draw_string(ThemeDB.fallback_font,Vector2(-90,63),"— HIDE",HORIZONTAL_ALIGNMENT_CENTER,180,20,ink)
