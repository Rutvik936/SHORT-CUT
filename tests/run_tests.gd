extends SceneTree

const MovementRoomFixture := preload("res://tests/fixtures/movement_room_fixture.gd")
const MOTORCYCLE_TEST := preload("res://scenes/prototypes/motorcycle_test.tscn")
const OFFICE_TRAFFIC := preload("res://scenes/chapters/office_traffic.tscn")
const OFFICE_TO_TAPRI := preload("res://scenes/chapters/office_to_tapri.tscn")
const OFFICE_TO_JUNGLE := preload("res://scenes/chapters/office_to_jungle.tscn")
const OFFICE_TO_CONFRONTATION := preload("res://scenes/chapters/office_to_confrontation.tscn")
const OFFICE_TO_ESCAPE := preload("res://scenes/chapters/office_to_escape.tscn")
const FIXTURE_SCENES := {"b05": MOTORCYCLE_TEST, "b06": OFFICE_TRAFFIC, "b07": OFFICE_TO_TAPRI,
	"b08_1": MOTORCYCLE_TEST, "b08_2": OFFICE_TO_JUNGLE, "b08_3": OFFICE_TO_CONFRONTATION,
	"b08_4": OFFICE_TO_ESCAPE, "b08_5": preload("res://scenes/chapters/office_to_pursuit.tscn"),
	"b08_6": preload("res://scenes/chapters/office_to_safe_jungle.tscn"),
	"b09_1": preload("res://scenes/chapters/office_to_safe_jungle_foundation.tscn"),
	"b09_2": preload("res://scenes/chapters/office_to_jungle_loop.tscn"),
	"b09_3": preload("res://scenes/chapters/office_to_temple_approach.tscn"),
	"b09_4": preload("res://scenes/chapters/office_to_silent_hunt.tscn"),
	"b09_5": preload("res://scenes/chapters/office_to_temple_escape.tscn")}
const CASES := {
	"b01": preload("res://tests/movement_room_check.gd"),
	"b02": preload("res://tests/interaction_room_check.gd"),
	"b04": preload("res://tests/run_state_check.gd"),
	"b05": preload("res://tests/motorcycle_check.gd"),
	"b06": preload("res://tests/office_traffic_check.gd"),
	"b07": preload("res://tests/shortcut_tapri_check.gd"),
	"b08_1": preload("res://tests/jungle_foundation_check.gd"),
	"b08_2": preload("res://tests/jungle_entry_check.gd"),
	"b08_3": preload("res://tests/bhakshi_encounter_check.gd"),
	"b08_4": preload("res://tests/jungle_escape_check.gd"),
	"b08_5": preload("res://tests/jungle_pursuit_check.gd"),
	"b08_6": preload("res://tests/jungle_final_pursuit_check.gd"),
	"b09_1": preload("res://tests/safe_jungle_check.gd"),
	"b09_2": preload("res://tests/jungle_loop_check.gd"),
	"b09_3": preload("res://tests/temple_approach_check.gd"),
	"b09_4": preload("res://tests/silent_hunt_check.gd"),
	"b09_5": preload("res://tests/temple_escape_check.gd"),
}

var _case_name: String
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		for case_name: String in CASES:
			await _run_case(case_name)
	elif args.size() == 2 and args[0] == "--case" and CASES.has(args[1]):
		await _run_case(args[1])
	elif args == PackedStringArray(["--verify-failure"]):
		_case_name = "failure_probe"
		print("CASE " + _case_name)
		_check(false, "Deliberate assertion to verify failure reporting")
	else:
		printerr("Usage: run_tests.gd [-- --case <%s> | -- --verify-failure]" % "|".join(CASES.keys()))
		quit(2)
		return

	print("TOTAL: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_case(case_name: String) -> void:
	_case_name = case_name
	print("CASE " + case_name)
	var passed_before := _passed
	var failed_before := _failed
	var case_script: GDScript = CASES[case_name]
	if not case_script.can_instantiate():
		_check(false, "Case script could not be instantiated")
		return
	var fixture := MovementRoomFixture.new(self, FIXTURE_SCENES.get(case_name, MovementRoomFixture.ROOM))
	fixture.setup()
	var test_case = case_script.new()
	if not await test_case.run(fixture, _check):
		_check(false, "Case ended before completing its checks")
	await fixture.cleanup()
	print("RESULT [%s]: %d passed, %d failed." %
		[case_name, _passed - passed_before, _failed - failed_before])


func _check(passed: bool, label: String, detail: Variant = null) -> void:
	var suffix := " (%s)" % detail if detail != null else ""
	var message := "[%s] %s%s" % [_case_name, label, suffix]
	if passed:
		_passed += 1
		print("PASS " + message)
	else:
		_failed += 1
		printerr("FAIL " + message)
