extends Node3D

@onready var escape = $"../TempleEscape"
@onready var bounds: CollisionShape3D = $SacredBoundary/Bounds
@onready var pandit = $PanditJi

var active := false


func _ready() -> void:
	pandit.configure(escape.safe)
	escape.sanctuary_entered.connect(_activate)
	escape.sanctuary_reset.connect(_reset)


func contains_point(point: Vector3) -> bool:
	var half := (bounds.shape as BoxShape3D).size * 0.5
	return AABB(-half, half * 2.0).has_point(bounds.to_local(point))


func protects(point: Vector3) -> bool:
	return active and contains_point(point)


func _activate() -> void:
	if active:
		return
	active = true
	# B09 has already stopped the hunt and hidden the actor. Keep its inactive pose outside.
	var hunt = escape.hunt
	if contains_point(hunt.actor.global_position):
		var outward := (bounds.shape as BoxShape3D).size.z * 0.5 + 0.5
		var outside := bounds.to_global(Vector3(0.0, 0.0, outward))
		hunt.actor.global_position = hunt._ground(hunt._plan(outside))
	pandit.begin_introduction()


func _reset() -> void:
	active = false
	pandit.reset_conversation()
