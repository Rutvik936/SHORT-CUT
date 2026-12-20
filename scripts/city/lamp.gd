extends Node3D

func _ready() -> void:
	var lamp:SpotLight3D=$RoadLight
	var edge:=global_position.x < -258. and global_position.z<13.
	var led:=posmod(roundi(global_position.x/14.),3)==1 and not edge
	lamp.light_color=Color("e0ecff" if led else "ffcb89")
	lamp.light_energy=2.85 if edge else (5.45 if led else 6.1)
	lamp.distance_fade_enabled=true
	lamp.distance_fade_begin=44.
	lamp.distance_fade_length=18.
	var lens:MeshInstance3D=$StreetlightModel/WarmLEDLens
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=lamp.light_color
	mat.emission_enabled=true
	mat.emission=lamp.light_color
	mat.emission_energy_multiplier=1.34
	lens.material_override=mat
	for piece:MeshInstance3D in $StreetlightModel.find_children("*","MeshInstance3D",true,false):
		piece.visibility_range_end=140.
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
