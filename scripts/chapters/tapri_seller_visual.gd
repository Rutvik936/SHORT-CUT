extends Node3D


func _ready() -> void:
	var player := find_child("AnimationPlayer", true, false) as AnimationPlayer
	var idle := player.get_animation(&"StandingIdle")
	idle.loop_mode = Animation.LOOP_LINEAR
	player.play(&"StandingIdle")
