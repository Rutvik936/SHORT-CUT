extends StaticBody3D

enum Kind { SELLER, WATER, RESTROOM }
@export var kind: Kind


func interaction_prompt() -> String:
	match kind:
		Kind.SELLER: return "E  Speak to tea seller"
		Kind.WATER: return "E  Buy water (INR 20)"
		Kind.RESTROOM: return "E  Use restroom"
	return ""


func interact(interactor: Node) -> void:
	get_parent().use_station(kind, interactor)
