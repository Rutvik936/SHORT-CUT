extends RefCounted

const Intro := preload("res://scripts/ui/startup_introduction.gd")


static func until(tree: SceneTree, predicate: Callable, timeout_msec := 8000) -> bool:
	var limit := Time.get_ticks_msec() + timeout_msec
	while not predicate.call():
		if Time.get_ticks_msec() >= limit:
			return false
		if DisplayServer.get_name() == "headless":
			# Give wall-clock gates time even in existing fixed-FPS fixtures.
			OS.delay_msec(12)
		await tree.process_frame
	return true


static func send_key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


static func tap_enter() -> void:
	send_key(KEY_ENTER, true)
	send_key(KEY_ENTER, false)


static func start_through_introduction(tree: SceneTree, menu: Node) -> bool:
	var menu_id := menu.get_instance_id()
	menu.get_node("Center/Menu/Start").pressed.emit()
	var intro := menu.get_node_or_null("StartupIntroduction") as Intro
	if intro == null:
		return false
	for page in [Intro.Page.WARNING, Intro.Page.DISCLAIMER]:
		if not await until(tree, func(): return intro.page == page and intro.warning_ready()):
			return false
		tap_enter()
	if not await until(tree, func(): return intro.page == Intro.Page.COMIC_FIRST and not intro._busy):
		return false
	for _frame_index in range(Intro.COMIC_PATHS.size() - 1):
		intro._next.pressed.emit()
		if not await until(tree, func(): return intro.page == Intro.Page.COMIC_FIRST + _frame_index + 1 and not intro._busy):
			return false
	intro._next.pressed.emit()
	return await until(tree, func():
		return is_instance_valid(tree.current_scene) and tree.current_scene.get_instance_id() != menu_id)
