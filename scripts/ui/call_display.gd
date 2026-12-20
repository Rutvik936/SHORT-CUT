extends Control

const ACCEPT := Color("57cc90")
const DECLINE := Color("df7571")
var status := "Incoming call"

# A single handset silhouette for the phone glass and keyboard prompts.
static func handset(canvas: CanvasItem, center: Vector2, radius: float, answer: bool, color: Color) -> void:
	var path := PackedVector2Array()
	for p in [Vector2(-1,.33),Vector2(-1,-.07),Vector2(-.84,-.29),Vector2(-.42,-.41),
			Vector2(.42,-.41),Vector2(.84,-.29),Vector2(1,-.07),Vector2(1,.33),
			Vector2(.54,.33),Vector2(.48,.03),Vector2(.34,-.04),Vector2(-.34,-.04),
			Vector2(-.48,.03),Vector2(-.54,.33)]:
		path.append(center + p.rotated(-2.35 if answer else 0.) * radius)
	canvas.draw_colored_polygon(path,color)

func _draw() -> void:
	for y in 672:
		draw_line(Vector2(0,y),Vector2(320,y),Color("193442").lerp(Color("101021"),y/672.),1.)
	var font := ThemeDB.fallback_font
	var ivory := Color("f3f5f5")
	draw_string(font,Vector2(23,39),"7:00",HORIZONTAL_ALIGNMENT_LEFT,-1,16,ivory)
	for n in 4:
		draw_rect(Rect2(241+n*5,37-n*3,3,3+n*3),ivory)
	draw_rect(Rect2(270,26,23,11),ivory,false,2.)
	draw_rect(Rect2(273,29,15,5),ivory)
	draw_circle(Vector2(160,171),53,Color("385563"))
	draw_circle(Vector2(160,156),15,ivory)
	draw_arc(Vector2(160,199),21,PI,TAU,32,ivory,13,true)
	draw_string(font,Vector2(0,293),"Didi",HORIZONTAL_ALIGNMENT_CENTER,320,45,ivory)
	draw_string(font,Vector2(0,338),status,HORIZONTAL_ALIGNMENT_CENTER,320,21,Color("c7d5de"))
	if status == "Incoming call":
		for accept in [false,true]:
			var point := Vector2(240 if accept else 80,534)
			draw_circle(point,34,ACCEPT if accept else DECLINE)
			handset(self,point,17,accept,Color.WHITE)
			draw_string(font,Vector2(point.x-60,601),"Accept" if accept else "Decline",HORIZONTAL_ALIGNMENT_CENTER,120,16,ivory)
	draw_line(Vector2(114,649),Vector2(206,649),ivory,3,true)
