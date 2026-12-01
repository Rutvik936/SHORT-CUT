extends Area3D

enum Action { PRAY, BELL, OFFER_WATER, INSPECT, COLLECT, OIL, WICKS, LIGHT_DIYA, PHONE, SLEEP }

@export var action: Action
@export var prompt := ""
@export var identification := ""


func interaction_prompt() -> String:
	return prompt


func interact(_interaction: Node) -> void:
	get_parent().use_target(self)
