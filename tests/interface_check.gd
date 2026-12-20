extends SceneTree

const Menu := preload("res://scripts/ui/main_menu.gd")
const SHARED_HUD_FIXTURE := preload("res://scenes/chapters/office_to_temple_escape.tscn")
const Hud := preload("res://scripts/ui/cinematic_hud.gd")
const Motorcycle := preload("res://scripts/vehicles/motorcycle.gd")
const Preferences := preload("res://scripts/ui/interface_settings.gd")
const Bhakshi := preload("res://scripts/chapters/bhakshi_encounter.gd")
const IntroductionFixture := preload("res://tests/fixtures/startup_introduction_fixture.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var settings: Preferences = root.get_node("InterfaceSettings")
	var main_scene: String = ProjectSettings.get_setting("application/run/main_scene")
	_check(main_scene == "res://scenes/ui/main_menu.tscn", "Default entry points to the main menu")
	_check(change_scene_to_file(main_scene) == OK, "Main menu loads")
	await scene_changed
	var menu: Menu = current_scene
	var rendered := DisplayServer.get_name() != "headless"
	if rendered:
		await RenderingServer.frame_post_draw
		_check(root.size == Vector2i(1280, 720)
			and RenderingServer.get_current_rendering_method() == "gl_compatibility", "Rendered Compatibility at 1280 × 720")
	var backdrop: Node3D = menu.get_node("ForestBackdrop")
	var camera: Camera3D = backdrop.get_node("Camera3D")
	var bullet: Node3D = backdrop.get_node("BulletVisuals")
	_check(camera.current and bullet.get_node("IntermittentHeadlight").light_energy > 0.0
		and backdrop.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"The forest and Bullet contain no gameplay bodies and start with the headlight on")
	var lens := bullet.find_child("MARK_Headlight", true, false) as Node3D
	_check(camera.is_position_in_frustum(lens.global_position),
		"The primary headlight detail stays inside the frame even when the lower motorcycle is cropped")
	var menu_pose := camera.global_transform
	settings.set_value("fog", false)
	_check(not backdrop.get_node("Environment").environment.fog_enabled
		and not backdrop.get_node("MovingFog").visible, "Menu fog control affects depth fog and moving mist")
	settings.set_value("fog", true)
	settings.set_value("menu_flicker", false)
	_check(backdrop._flicker_clock.is_stopped() and is_equal_approx(backdrop._lamp_fraction, 1.0),
		"Accessibility stops the menu flicker and holds the headlight on")
	settings.set_value("menu_flicker", true)
	_check(not backdrop._flicker_clock.is_stopped() and backdrop._flicker_clock.time_left >= 5.0
		and backdrop._flicker_clock.time_left <= 10.0, "Re-enabled menu flicker schedules a random 5–10 second delay")
	var buttons := menu.get_node("Center/Menu").get_children().filter(func(child): return child is Button)
	_check(buttons.map(func(button): return button.text) == ["Start Game", "Continue Game", "Settings",
		"How to Play", "Credits", "Quit Game"], "The six approved menu buttons appear in order")
	_check(buttons[0].has_focus() and buttons[1].disabled and buttons[5].pressed.is_connected(quit),
		"Start has focus, unsupported Continue is disabled and Quit is connected")
	for index in [2, 3, 4]:
		buttons[index].pressed.emit()
		await process_frame
		_check(menu._page != null and menu._page.is_visible_in_tree(), "%s opens its page" % buttons[index].text)
		menu._back()
	_check(settings.values.hud == Preferences.Hud.CINEMATIC, "A new preference profile defaults to Cinematic")
	_check(settings.binding_error(&"move_forward", KEY_R) != "" and settings.binding_error(&"move_forward", KEY_A) != "",
		"Remap protects both hard-coded and assigned keys")
	settings.bind_key(&"move_forward", KEY_I)
	var forward := InputMap.action_get_events(&"move_forward")
	_check(forward[0].physical_keycode == KEY_I and forward[1].physical_keycode == KEY_W,
		"Remap updates the real input action and preserves the key printed in gameplay")
	settings.set_volume(&"Ambient", 50)
	_check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Ambient")) - linear_to_db(0.5)) < 0.01,
		"Ambient control changes its actual audio bus")
	settings.restore_defaults()
	_check(InputMap.action_get_events(&"move_forward")[0].physical_keycode == KEY_W
		and settings.volume(&"Ambient") == 100, "Restore defaults restores key and mixer values")
	_check(camera.global_transform == menu_pose, "Menu transitions keep the camera static")
	var started := await IntroductionFixture.start_through_introduction(self, menu)
	var production_flow = current_scene
	_check(started and production_flow.scene_file_path == Menu.CHAPTER
		and production_flow.name == "ProductionParking"
		and production_flow.get_node_or_null("ApprovedParkingAndUrban") != null
		and production_flow.call_state == production_flow.CallState.WAITING,
		"New Game opens the approved parking and urban production flow after the existing introduction")
	var parking_loader := root.get_node_or_null("ParkingLoadingScreen")
	while is_instance_valid(parking_loader) and not parking_loader.loading_finished:
		await process_frame
	_check(root.get_node_or_null("ParkingLoadingScreen") == null,
		"Shared interface regression waits for the parking loading handoff to complete")
	var parking_readout: Control = production_flow.get_node("ApprovedParkingAndUrban/StatusHUD/Readout")
	for _frame in 120:
		if not parking_readout.visible:
			break
		await process_frame
	var parking_crosshair: CanvasItem = production_flow.get_node("ApprovedParkingAndUrban/Player/Interaction/HUD/Crosshair")
	_check(parking_crosshair.visible
		and not parking_readout.visible,
		"Parking keeps the centre crosshair and hides the test-only HUD readout")
	if not started or production_flow.scene_file_path != Menu.CHAPTER:
		print("INTERFACE_COMPLETED passed=%d failed=%d" % [_passed, _failed])
		quit(1)
		return
	# Keep broad shared HUD regression isolated from New Game's phone-event production scene.
	_check(change_scene_to_packed(SHARED_HUD_FIXTURE) == OK, "Shared gameplay HUD regression fixture loads")
	await scene_changed
	var chapter = current_scene
	_check(not chapter.get_node("HUD/Karma").visible and chapter.get_node("Player/Interaction/HUD/Prompt").visible,
		"Karma notices are hidden and interaction prompts remain visible")
	var hud: Hud = chapter.get_node("ChapterInterface/CinematicHUD")
	_check(not hud.meter_visible(0) and not hud.meter_visible(1), "Full health and stamina are hidden")
	chapter.run_state.change_meter(&"health", -7.0)
	chapter.run_state.change_meter(&"stamina", -8.0)
	_check(hud.meter_visible(0) and hud.meter_visible(1), "Injury and stamina consumption reveal their meters")
	chapter.run_state.change_meter(&"stamina", 4.0)
	_check(hud.meter_visible(1), "Partial recovery retains the stamina indicator")
	chapter.run_state.change_meter(&"stamina", 4.0)
	_check(not hud.meter_visible(1), "Full stamina recovery hides its indicator")
	hud.sync_state([1.0, 1.0, 0.0, 0.0], Vector3i.ZERO)
	hud.update_meter(1, 0.70)
	hud.advance(0.125)
	_check(is_equal_approx(hud._meter_alpha.y, 0.5), "Fade-in reaches half opacity at 0.125 s")
	hud.advance(0.125)
	hud.update_meter(1, 1.0)
	hud.advance(2.0)
	_check(is_equal_approx(hud._meter_alpha.y, 1.0), "Recovered meter stays up for two seconds")
	hud.advance(0.75)
	_check(is_zero_approx(hud._meter_alpha.y), "Recovered meter finishes its fade in 0.75 s")
	hud.update_meter(0, 0.20)
	hud.update_meter(1, 0.15)
	hud.update_meter(2, 0.85)
	hud.update_meter(3, 0.85)
	_check(not [0, 1, 2, 3].any(func(index): return hud._is_critical(index)),
		"Exact critical threshold values stay out of the critical state")
	hud.update_meter(0, 0.19)
	hud.update_meter(1, 0.14)
	hud.update_meter(2, 0.86)
	hud.update_meter(3, 0.86)
	hud.advance(0.5)
	_check([0, 1, 2, 3].all(func(index): return hud._is_critical(index))
		and hud._vignette_alpha.is_equal_approx(Vector2.ONE), "Critical meters and both approved vignettes activate")
	hud.advance(1.5)
	_check(is_equal_approx(hud._pulse_time, 0.5), "Critical pulse repeats after 1.5 seconds")
	hud.update_meter(0, 0.2)
	hud.update_meter(2, 0.85)
	hud.advance(1.0)
	_check(hud._vignette_alpha.is_zero_approx(), "Vignettes fade out in one second after recovery")
	hud.sync_state([1.0, 1.0, 0.0, 0.0], Vector3i.ZERO)
	for meter in [&"fear", &"bladder"]:
		chapter.run_state.change_meter(meter, 50.0)
	_check(not hud.meter_visible(2) and not hud.meter_visible(3), "Fear and bladder stay hidden at 50 percent")
	for meter in [&"fear", &"bladder"]:
		chapter.run_state.change_meter(meter, 1.0)
	_check(hud.meter_visible(2) and hud.meter_visible(3), "Fear and bladder appear above 50 percent")
	chapter.run_state.grant_item(&"water", 2, &"ui_fixture_water")
	hud.advance(0.25)
	_check(hud._item_left.z == 2.75 and hud._item_alpha.z == 1.0, "Collected water fades in during its three-second display")
	hud.advance(2.0)
	hud.advance(0.75)
	_check(hud._item_left.z == 0.0 and hud._item_alpha.z == 0.0, "Temporary quick item disappears at three seconds")
	chapter.run_state.consume_item(&"water")
	_check(hud.quantities.z > 0 and hud._item_left.z == 3.0, "Using a possessed item shows the actual remaining quantity")
	hud.advance(3.0)
	chapter.run_state.change_meter(&"health", -48.0)
	_check(hud._item_left.z == 3.0, "Critical water reminder uses the below-50 percent health crossing")
	settings.set_value("hud", Preferences.Hud.ALWAYS_VISIBLE)
	chapter.run_state.grant_item(&"taaviz", 1, &"ui_fixture")
	chapter.run_state.grant_item(&"vibhuti", 2, &"ui_fixture_ash")
	_check(hud.meter_visible(1) and hud.quantities.x == 1 and hud.quantities.y == 2
		and hud.quantities.z == chapter.run_state.quantity(&"water"),
		"Always Visible uses actual possessed items and full meters")
	var interface = chapter.get_node("ChapterInterface")
	hud.advance(3.0)
	chapter.run_state.change_meter(&"fear", -1.0)
	chapter.run_state.change_meter(&"fear", 1.0)
	var enemy: Bhakshi = chapter.get_node("BhakshiEncounter")
	enemy.stage = Bhakshi.Stage.INTRO
	interface._process(0.0)
	enemy.stage = Bhakshi.Stage.WAITING
	_check(hud._item_left.x == 3.0 and hud._item_left.y == 3.0,
		"Existing supernatural encounter and fear edges reveal only possessed protection and vibhuti")
	settings.set_value("hud", Preferences.Hud.COMPLETELY_HIDDEN)
	_check(not hud.meter_visible(0) and not hud.meter_visible(1) and not hud.meter_visible(2)
		and not hud.meter_visible(3), "Hidden mode suppresses the stat overlay")
	_check(chapter.get_node("Player/Interaction/HUD/Crosshair").visible, "Hidden mode keeps the centre reticle")
	_tab()
	var inventory = interface._inventory
	print("INTERFACE_TAB paused=", paused, " open=", inventory.visible, " mouse=", Input.mouse_mode,
		" office_choice=", interface._choices.text, " temple_choice=", interface._temple_choices.visible,
		" stats=", inventory._stats[0].text, " items=", inventory._items.text)
	_check(paused and inventory.visible and inventory._stats[0].text.contains("45")
		and inventory._items.text.contains("Taaviz"), "Tab opens the live inventory and pauses gameplay in Hidden mode")
	_tab()
	_check(not paused and not inventory.visible, "A second Tab closes the inventory and restores play")
	settings.set_value("hud", Preferences.Hud.CINEMATIC)
	settings.set_value("mouse", 0.0040)
	settings.set_value("distance", 500.0)
	_check(is_equal_approx(chapter.player.mouse_sensitivity, 0.004) and chapter.player.camera.far == 500.0,
		"Mouse and render distance apply to the original player")
	chapter.bike.fuel = 8.0
	chapter.interaction.vehicle = chapter.bike
	chapter.bike.mode = Motorcycle.Mode.RIDING
	interface._process(0.0)
	_check(is_equal_approx(hud.petrol, 8.0 / chapter.bike.fuel_capacity), "Mounted petrol reads the original Bullet")
	chapter.bike.mode = Motorcycle.Mode.PARKED
	chapter.interaction.vehicle = null
	interface._process(0.0)
	_check(hud.petrol == -1.0, "Dismount hides petrol")
	chapter.player.set_physics_process(false)
	interface._process(0.0)
	_check(not hud.visible and chapter.get_node("Player/Interaction/HUD/Prompt").visible,
		"Scripted control lock hides the HUD without changing the interaction prompt")
	_tab()
	_check(not paused and not inventory.visible, "Tab leaves a scripted presentation in control")
	settings.set_value("shadows", 1024)
	_check(root.positional_shadow_atlas_size == 1024, "Shadow quality adjusts the actual positional shadow atlas")
	settings.restore_defaults()
	print("INTERFACE_COMPLETED passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _tab() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_TAB
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("PASS ", description)
	else:
		_failed += 1
		print("FAIL ", description)
