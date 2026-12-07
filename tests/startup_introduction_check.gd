extends SceneTree

const Menu := preload("res://scripts/ui/main_menu.gd")
const Fixture := preload("res://tests/fixtures/startup_introduction_fixture.gd")
const Intro := Fixture.Intro

var _passed := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check(_manifest_matches_asset_folders(), "Playback manifest matches all comic assets in the approved folder and numeric order")
	var replay := "--replay" in OS.get_cmdline_user_args()
	var force_first_view := "--first-view" in OS.get_cmdline_user_args()
	var config := ConfigFile.new()
	var persisted: bool = config.load(Intro.PREFERENCES) == OK and config.get_value("introduction", "completed", false) == true
	if not force_first_view:
		_check(persisted == replay, "Expected first-view/replay preference state")
	_check(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "Production menu loads")
	await scene_changed
	var menu := current_scene as Menu
	var menu_id := menu.get_instance_id()
	menu.get_node("Center/Menu/Start").pressed.emit()
	var intro := menu.get_node_or_null("StartupIntroduction") as Intro
	if force_first_view and intro != null:
		intro._can_skip = false
	_check(intro != null and intro.page == Intro.Page.WARNING, "New Game opens existing warning flow")
	for notice in [[Intro.Page.WARNING, "CONTENT WARNING", Intro.WARNING, Color("#b54a43")],
		[Intro.Page.DISCLAIMER, "DISCLAIMER", Intro.DISCLAIMER, Color.WHITE]]:
		var id: int = notice[0]
		_check(await Fixture.until(self, func(): return intro.page == id and not intro._busy), str(notice[1]) + " is shown")
		Fixture.send_key(KEY_ENTER, true)
		Fixture.send_key(KEY_ENTER, false)
		_check(await Fixture.until(self, func(): return intro.page == id and intro.warning_ready()), str(notice[1]) + " confirmation gate")
		Fixture.tap_enter()
		_check(await Fixture.until(self, func(): return intro.page == id + 1 and not intro._busy), str(notice[1]) + " advances")
	_check(await _check_frame(intro, 0, replay), "First comic frame loads")
	if replay:
		for i in range(1, Intro.COMIC_PATHS.size()):
			intro._next.pressed.emit()
			_check(await Fixture.until(self, func(): return intro.page == Intro.Page.COMIC_FIRST + i and not intro._busy), "Manual Next reaches frame %d" % (i + 1))
			_check(await _check_frame(intro, i, true), "Frame %d verified" % (i + 1))
			if Intro.COMIC_PATHS[i].get_base_dir() != Intro.COMIC_PATHS[i - 1].get_base_dir():
				intro._previous.pressed.emit()
				_check(await Fixture.until(self, func(): return intro.page == Intro.Page.COMIC_FIRST + i - 1 and not intro._busy), "Previous crosses back over boundary before frame %d" % (i + 1))
				intro._next.pressed.emit()
				_check(await Fixture.until(self, func(): return intro.page == Intro.Page.COMIC_FIRST + i and not intro._busy), "Next crosses forward over boundary to frame %d" % (i + 1))
		# Exercise navigation at the end of the comic as well.
		intro._previous.pressed.emit()
		_check(await Fixture.until(self, func(): return intro.page == Intro.Page.COMIC_FIRST + Intro.COMIC_PATHS.size() - 2 and not intro._busy), "Previous returns from the final frame")
		intro._next.pressed.emit()
		_check(await Fixture.until(self, func(): return intro.page == Intro.Page.COMIC_FIRST + Intro.COMIC_PATHS.size() - 1 and not intro._busy), "Next returns to final frame")
		intro._skip.pressed.emit()
	else:
		intro._skip.pressed.emit()
		_check(not intro._busy and intro.page == Intro.Page.COMIC_FIRST, "First viewing cannot skip")
		intro._previous.pressed.emit()
		_check(not intro._busy and intro.page == Intro.Page.COMIC_FIRST, "Previous disabled on first frame")
		for i in range(1, Intro.COMIC_PATHS.size()):
			intro._next.pressed.emit()
			_check(await Fixture.until(self, func(): return intro.page == Intro.Page.COMIC_FIRST + i and not intro._busy), "Manual Next reaches frame %d" % (i + 1))
			_check(await _check_frame(intro, i, false), "Frame %d verified" % (i + 1))
		_check(intro._counter.text == "%d / %d" % [Intro.COMIC_PATHS.size(), Intro.COMIC_PATHS.size()] and intro._next.text == "Start Game", "Final counter and Chapter 1 action")
		intro._skip.pressed.emit()
		_check(not intro._busy and intro.page == Intro.Page.COMIC_FIRST + Intro.COMIC_PATHS.size() - 1, "First viewing cannot skip at final frame")
		intro._next.pressed.emit()
	if not await Fixture.until(self, func(): return is_instance_valid(current_scene) and current_scene.get_instance_id() != menu_id):
		_check(false, "Comic hands off to gameplay")
		_finish()
		return
	var office = current_scene
	_check(office.scene_file_path == Menu.CHAPTER and office.stage == 0, "Existing Chapter 1 OFFICE stage opens")
	_check(config.load(Intro.PREFERENCES) == OK and config.get_value("introduction", "completed", false), "Viewing preference is persisted")
	_finish()

func _check_frame(intro: Intro, index: int, skip: bool) -> bool:
	if not await Fixture.until(self, func(): return not intro._busy):
		return false
	var path: String = Intro.COMIC_PATHS[index]
	var texture := load(path) as Texture2D
	var expected := "%d / %d" % [index + 1, Intro.COMIC_PATHS.size()]
	var ok := texture != null and intro._art.texture.resource_path == texture.resource_path \
		and intro._art.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED \
		and intro._counter.text == expected and intro._skip.disabled != skip
	return _check(ok, "Frame %d path, aspect fit, counter and Skip state" % (index + 1))

func _manifest_matches_asset_folders() -> bool:
	var root_path := "res://assets/comic panels/Before chapter 1/"
	var folders := ["Aaj_Ka_Kaam_Khatam_frames", "Database_Mayhem_at_the_Office_frames",
		"Ladki se baat karna", "Rutvik_s_Office_Mission_frames", "Infotex_After-Work_Meltdown_frames"]
	var expected: Array[String] = []
	for folder in folders:
		var base: String = root_path + folder
		var files: Array[String] = []
		for name in DirAccess.get_files_at(base):
			if name.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp"]:
				files.append(name)
		files.sort_custom(func(a: String, b: String): return _frame_number(a) < _frame_number(b))
		for file in files:
			expected.append(base + "/" + file)
	return expected.size() > 0 and expected == Intro.COMIC_PATHS

func _frame_number(file_name: String) -> int:
	var stem := file_name.get_basename()
	var digits := ""
	for index in range(stem.length() - 1, -1, -1):
		var character := stem.substr(index, 1)
		if not character.is_valid_int():
			break
		digits = character + digits
	return int(digits) if not digits.is_empty() else 0

func _finish() -> void:
	print("STARTUP_INTRO_COMPLETED passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _check(condition: bool, message: String) -> bool:
	print("PASS " if condition else "FAIL ", message)
	if condition:
		_passed += 1
	else:
		_failed += 1
	return condition
