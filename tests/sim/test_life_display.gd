extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LifeDisplayScene = preload("res://scenes/ui/run/life_display.tscn")

const POWERED := preload("res://assets/icon/lifeicon/powergrid_life_powered.png")
const UNPOWERED := preload("res://assets/icon/lifeicon/powergrid_life_unpowered.png")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_life_icon_tests()
	_runner.summary("Life display tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_life_icon_tests() -> void:
	_runner.run_case("five_lives_all_powered", func() -> void:
		var display := _make_display()
		display.update_hearts(5)
		for index in range(5):
			_runner.assert_eq(display.get_life_icon_texture(index), POWERED, "LD1 powered %d" % index)
		_free_display(display)
	)

	_runner.run_case("lose_one_life", func() -> void:
		var display := _make_display()
		display.update_hearts(4)
		for index in range(4):
			_runner.assert_eq(display.get_life_icon_texture(index), POWERED, "LD2 powered %d" % index)
		_runner.assert_eq(display.get_life_icon_texture(4), UNPOWERED, "LD2 one unpowered")
		_free_display(display)
	)

	_runner.run_case("lose_multiple_lives", func() -> void:
		var display := _make_display()
		display.update_hearts(2)
		for index in range(2):
			_runner.assert_eq(display.get_life_icon_texture(index), POWERED, "LD3 powered %d" % index)
		for index in range(2, 5):
			_runner.assert_eq(display.get_life_icon_texture(index), UNPOWERED, "LD3 unpowered %d" % index)
		_free_display(display)
	)

	_runner.run_case("zero_lives_all_unpowered", func() -> void:
		var display := _make_display()
		display.update_hearts(0)
		for index in range(5):
			_runner.assert_eq(display.get_life_icon_texture(index), UNPOWERED, "LD4 unpowered %d" % index)
		_free_display(display)
	)

	_runner.run_case("restart_resets_to_powered", func() -> void:
		var display := _make_display()
		display.update_hearts(1)
		display.update_hearts(5)
		for index in range(5):
			_runner.assert_eq(display.get_life_icon_texture(index), POWERED, "LD5 reset %d" % index)
		_free_display(display)
	)

	_runner.run_case("always_shows_five_slots", func() -> void:
		var display := _make_display()
		_runner.assert_eq(display.maximum_hearts, 5, "LD6 max lives")
		display.update_hearts(0)
		_runner.assert_eq(display.get_life_icon_texture(4), UNPOWERED, "LD6 fifth slot visible")
		_free_display(display)
	)


func _make_display() -> LifeDisplay:
	var display: LifeDisplay = LifeDisplayScene.instantiate() as LifeDisplay
	var tree: SceneTree = RunTestContext.scene_tree
	if tree != null and tree.root != null:
		tree.root.add_child(display)
	return display


func _free_display(display: LifeDisplay) -> void:
	if display != null and is_instance_valid(display):
		display.queue_free()
