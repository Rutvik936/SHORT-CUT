extends Control
var mic

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_BOTTOM_LEFT)
	position=Vector2(32,-60)
	size=Vector2(91,28)

func _draw():
	if not mic:return
	var ink=Color(.87,.9,.89,.8)
	var warn=maxf(mic.level,mic.exposure)
	if warn>.35:ink=ink.lerp(Color("e7b571"),smoothstep(.35,.55,warn))
	if warn>.72:ink=ink.lerp(Color("e97769"),smoothstep(.72,.92,warn))
	draw_line(Vector2(10,5),Vector2(10,12),ink,7.,true)
	for y in [5,12]:draw_circle(Vector2(10,y),3.5,ink)
	draw_arc(Vector2(10,11),7.,0.,PI,18,ink,1.6,true)
	draw_line(Vector2(10,18),Vector2(10,23),ink,1.6)
	draw_line(Vector2(6,23),Vector2(14,23),ink,1.6)
	for i in 8:
		var h=3.+(4.+i*1.8)*smoothstep(i*.115,i*.115+.17,mic.level)
		draw_line(Vector2(26+i*7,13-h*.5),Vector2(26+i*7,13+h*.5),ink,3.)
