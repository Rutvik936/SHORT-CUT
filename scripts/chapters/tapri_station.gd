extends StaticBody3D

enum Kind { SELLER, WATER, RESTROOM }
@export var kind: Kind


func interaction_prompt() -> String:
	if kind != Kind.RESTROOM and get_parent().shop_closed:
		return ""
	match kind:
		Kind.SELLER: return "E  Speak to tea seller"
		Kind.WATER: return "E  Buy water (INR 20)"
		Kind.RESTROOM: return "E  Use restroom"
	return ""


func interact(interactor: Node) -> void:
	get_parent().use_station(kind, interactor)


func receive_punch(interactor: Node) -> bool:
	var chapter := get_parent()
	if kind != Kind.SELLER or chapter.punch_recorded:
		return false
	chapter.punch_seller(interactor)
	return chapter.punch_recorded
