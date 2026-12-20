extends Node3D
## Local finish pass for the two imported street modules. Keep collisions in the street scene.
const WALL = preload("res://scenes/city/plaster.gdshader")
const WINDOWS = preload("res://scenes/city/panes.gdshader")
const CEMENT = preload("res://assets/environments/tapri/restroom/cement.jpg")
const PAINT = ["a49a8b","bca78a","c1bfb5","968b7e","b0a999","a79f8f"]
static var finishes := {}

func _ready() -> void:
	var index := absi(roundi(global_position.x*2.))%PAINT.size()
	for mesh: MeshInstance3D in find_children("*","MeshInstance3D",true,false):
		var id := String(mesh.name)
		if id in ["StreetCrown","DistantCrown"]: continue
		mesh.lod_bias=.65
		mesh.visibility_range_end=58.
		mesh.visibility_range_end_margin=6.
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		match id:
			"BuildingPlasterWarm","BuildingPlasterRose","TowerCompositePanel":
				mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				mesh.visibility_range_end=210.
				var tint:=Color(PAINT[index])
				if id=="BuildingPlasterRose": tint=tint.darkened(.37)
				if id=="TowerCompositePanel": tint=tint.lerp(Color("646b70"),.67)
				mesh.material_override=_finish(tint)
			"WindowsAndShowcase","RoomAndShopGlow","TowerCurtainGlass":
				mesh.visibility_range_end=156.
				mesh.material_override=_finish(Color.TRANSPARENT)
			"CompoundWallAndPlinth","GraniteWallAndPlinth","DrivewayAsphalt","PlazaPavers","StreetBlockPavers","CurtainMullions":
				mesh.visibility_range_end=130.
			"OfficeInteriorGlow","BougainvilleaFlowers","BougainvilleaLeaves","AvenueTreeTrunks","AvenueTreeCanopies","ParkedScootersBody","CornerShopSign","PlanterShrubsGreen","PlanterShrubsBurgundy":
				mesh.visible=false
			"Mesh","shrub_03_a","PlasticStools","TeaUrnAndTrays","HangingBulbsGlow":
				mesh.visibility_range_end=38.

func _finish(tint:Color) -> ShaderMaterial:
	if not finishes.has(tint):
		var mat:=ShaderMaterial.new()
		if tint==Color.TRANSPARENT:
			mat.shader=WINDOWS
		else:
			mat.shader=WALL
			mat.set_shader_parameter("pigment",tint)
			mat.set_shader_parameter("concrete",CEMENT)
		finishes[tint]=mat
	return finishes[tint]
