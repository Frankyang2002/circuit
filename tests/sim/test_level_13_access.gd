extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const SceneManagerScript = preload("res://autoloader/SceneManager.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_access_tests()
	_runner.summary("Level 13–15 access tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_access_tests() -> void:
	_runner.run_case("level13_preset_valid_and_startable", func() -> void:
		var level = LevelPresets.twin_rivers()
		_runner.assert_eq(level.level_number, 13, "L13 number")
		var occupied: Dictionary = {}
		for entity in level.starting_entities:
			if entity == null:
				continue
			var key := "%d,%d" % [entity.cell_x, entity.cell_y]
			_runner.assert_false(occupied.has(key), "L13 no overlap at %s" % key)
			occupied[key] = true
		var validation := LevelValidator.validate(level)
		_runner.assert_true(
			validation.get("ok", false),
			"L13 validates: %s" % validation.get("reason", ""),
		)
		var bootstrap := RunBootstrap.from_level(level)
		_runner.assert_true(bootstrap.validation_ok, "L13 bootstrap")
		var manager := SceneManagerScript.new()
		_runner.assert_true(manager.is_level_unlocked(&"twin_rivers"), "L13 unlocked in debug")
		_runner.assert_true(manager.prepare_campaign_level(level), "L13 prepare")
		manager.pending_bootstrap = null
		manager.free()
	)

	_runner.run_case("levels_14_15_startable", func() -> void:
		var manager := SceneManagerScript.new()
		for level_id in [&"concentric_moats", &"river_labyrinth"]:
			var level = LevelPresets.get_by_id(level_id)
			_runner.assert_not_null(level, "%s exists" % String(level_id))
			_runner.assert_true(
				LevelValidator.validate(level).get("ok", false),
				"%s valid" % String(level_id),
			)
			_runner.assert_true(manager.is_level_unlocked(level_id), "%s unlocked" % String(level_id))
			_runner.assert_true(manager.prepare_campaign_level(level), "%s prepare" % String(level_id))
			manager.pending_bootstrap = null
		manager.free()
	)

	_runner.run_case("chapter_5_in_unlock_logic", func() -> void:
		_runner.assert_eq(LevelSelectLogic.get_chapter_count(), 5, "five chapters")
		_runner.assert_eq(LevelSelectLogic.get_chapter_level_range(5), Vector2i(13, 15), "ch5 range")
		_runner.assert_eq(LevelSelectLogic.get_chapter_number(13), 5, "L13 chapter")
		_runner.assert_true(LevelSelectLogic.is_chapter_unlocked(1), "ch1 open")
		_runner.assert_eq(LevelSelectLogic.chapter_capacitor_requirement(5), 24, "ch5 needs 24 capacitors")
		_runner.assert_false(LevelSelectLogic.is_chapter_unlocked(5, 23), "ch5 needs 24")
		_runner.assert_true(LevelSelectLogic.is_chapter_unlocked(5, 24), "ch5 unlocks at 24")
		var manager := SceneManagerScript.new()
		_runner.assert_eq(manager.get_chapter_total_stars(4), 0, "empty ch4 stars")
		manager.record_campaign_level_result(&"converter_ring", 100, 2)
		manager.record_campaign_level_result(&"five_demands", 100, 1)
		_runner.assert_eq(manager.get_chapter_total_stars(4), 3, "ch4 total stars")
		manager.free()
	)
