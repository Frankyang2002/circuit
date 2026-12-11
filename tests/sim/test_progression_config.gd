extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var RewardProgressionConfig
var ProgressionValidator
var ProgressionCycleLibrary
var ProgressionCycleConfig
var ProgressMilestoneConfig
var ProgressionBarMath
var RewardType


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_config_tests()
	_runner.summary("Progression config tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	var prog_dir := root_dir.path_join("scripts/progression/")
	ProgressionValidator = load(prog_dir.path_join("progression_validator.gd"))
	ProgressionCycleLibrary = load(prog_dir.path_join("progression_cycle_library.gd"))
	ProgressionCycleConfig = load(prog_dir.path_join("progression_cycle_config.gd"))
	ProgressMilestoneConfig = load(prog_dir.path_join("progress_milestone_config.gd"))
	ProgressionBarMath = load(prog_dir.path_join("progression_bar_math.gd"))
	RewardType = load(prog_dir.path_join("reward_type.gd"))
	RewardProgressionConfig = load(prog_dir.path_join("reward_progression_config.gd"))


func _run_config_tests() -> void:
	_runner.run_case("progression_config", func() -> void:
		var library = RewardProgressionConfig.build_library()
		var validation: Dictionary = ProgressionValidator.validate_library(library)
		_runner.assert_true(validation.get("ok", false), "PC1 default library validates")

		var cycle1 = library.cycles[0]
		var cycle2 = library.cycles[1]
		_runner.assert_eq(cycle1.super_target, 215, "PC2 cycle1 target")
		_runner.assert_eq(cycle2.super_target, 965, "PC3 cycle2 target")

		var c2_start: int = library.cycles[0].super_target if library.cycles.size() > 0 else 0
		_runner.assert_eq(c2_start, 215, "PC4 cycle2 derived start")

		_runner.assert_eq(RewardProgressionConfig.minor_threshold(1, 0), 305, "PC5 cycle2 first minor threshold")

		var final_c1: int = ProgressionValidator.compute_milestone_threshold(
			0, 215, 1.0
		)
		_runner.assert_eq(final_c1, 215, "PC6 cycle1 final equals cycle end")

		var final_c2: int = ProgressionValidator.compute_milestone_threshold(
			215, 965, 1.0
		)
		_runner.assert_eq(final_c2, 965, "PC7 cycle2 final equals cycle end")

		var bad_library = ProgressionCycleLibrary.new()
		var dup_a = ProgressionCycleConfig.new()
		dup_a.cycle_id = "dup"
		dup_a.super_target = 100
		dup_a.milestones = cycle1.milestones.duplicate()
		var dup_b = ProgressionCycleConfig.new()
		dup_b.cycle_id = "dup"
		dup_b.super_target = 200
		dup_b.milestones = cycle2.milestones.duplicate()
		bad_library.cycles.append(dup_a)
		bad_library.cycles.append(dup_b)
		var dup_result: Dictionary = ProgressionValidator.validate_library(bad_library)
		_runner.assert_false(dup_result.get("ok", true), "PC8 duplicate cycle id fails")

		var flat_library = ProgressionCycleLibrary.new()
		var flat_a = ProgressionCycleConfig.new()
		flat_a.cycle_id = "a"
		flat_a.super_target = 100
		flat_a.milestones = cycle1.milestones.duplicate()
		var flat_b = ProgressionCycleConfig.new()
		flat_b.cycle_id = "b"
		flat_b.super_target = 100
		flat_b.milestones = cycle2.milestones.duplicate()
		flat_library.cycles.append(flat_a)
		flat_library.cycles.append(flat_b)
		var flat_result: Dictionary = ProgressionValidator.validate_library(flat_library)
		_runner.assert_false(flat_result.get("ok", true), "PC9 super targets must increase")

		var key: String = ProgressionValidator.milestone_key("cycle_01", "minor_1")
		_runner.assert_eq(key, "cycle_01:minor_1", "PC10 milestone key format")

		_runner.assert_eq(
			ProgressionBarMath.display_ratio(215, 215),
			1.0,
			"PC11 display ratio full cycle",
		)
		_runner.assert_eq(
			ProgressionBarMath.display_ratio(215, 965),
			215.0 / 965.0,
			"PC12 display ratio zoom out",
		)

		var bad_cycle = ProgressionCycleConfig.new()
		bad_cycle.cycle_id = "bad"
		bad_cycle.super_target = 50
		var bad_cycle_result: Dictionary = ProgressionValidator.validate_cycle(bad_cycle, 100)
		_runner.assert_false(bad_cycle_result.get("ok", true), "PC13 super target above start")

		var no_super = ProgressionCycleConfig.new()
		no_super.cycle_id = "no_super"
		no_super.super_target = 100
		var only_minor = ProgressMilestoneConfig.new()
		only_minor.milestone_id = "only"
		only_minor.reward_type = RewardType.Type.MINOR
		only_minor.normalized_position = 1.0
		no_super.milestones.append(only_minor)
		var no_super_result: Dictionary = ProgressionValidator.validate_cycle(no_super, 0)
		_runner.assert_true(no_super_result.get("ok", false), "PC14 final minor at 1.0 is valid")

		var dup_milestone_cycle = ProgressionCycleConfig.new()
		dup_milestone_cycle.cycle_id = "dup_m"
		dup_milestone_cycle.super_target = 100
		var m1 = ProgressMilestoneConfig.new()
		m1.milestone_id = "same"
		m1.reward_type = RewardType.Type.MINOR
		m1.normalized_position = 0.5
		var m2 = ProgressMilestoneConfig.new()
		m2.milestone_id = "same"
		m2.reward_type = RewardType.Type.SUPER
		m2.normalized_position = 1.0
		dup_milestone_cycle.milestones.append(m1)
		dup_milestone_cycle.milestones.append(m2)
		var dup_m_result: Dictionary = ProgressionValidator.validate_cycle(dup_milestone_cycle, 0)
		_runner.assert_false(dup_m_result.get("ok", true), "PC15 duplicate milestone id fails")
	)
