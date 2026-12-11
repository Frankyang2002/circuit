extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const ProductionTimingConfig = preload("res://scripts/sim/generator/production_timing_config.gd")
const PacketMovementConfig = preload("res://scripts/sim/packet/packet_movement_config.gd")
const TransformerTimingConfig = preload("res://scripts/sim/transformer/transformer_timing_config.gd")
const SinkSpawnIntervalCurve = preload("res://scripts/run/sink_spawn_interval_curve.gd")
const RunConfig = preload("res://scripts/run/run_config.gd")
const UpgradeBalanceConfig = preload("res://scripts/upgrades/upgrade_balance_config.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const UpgradeModifiers = preload("res://scripts/upgrades/upgrade_modifiers.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_runtime_tests()
	_runner.summary("GameBalance runtime tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_runtime_tests() -> void:
	_runner.run_case("game_balance_edits_affect_runtime", func() -> void:
		var original: GameBalance = GameBalance.load_default()
		var edited: GameBalance = original.duplicate(true) as GameBalance
		edited.sink_spawn_intervals = [11.0] as Array[float]
		edited.sink_spawn_interval_floor = 11.0
		edited.power_score_values = {1: 9, 2: 2, 3: 4, 4: 7, 5: 10}
		edited.generator_t1_base_duration = 3.5
		edited.generator_production_time_multiplier_by_tier = {1: 1.0, 2: 1.2, 3: 1.4, 4: 1.7, 5: 2.0}
		edited.packet_t1_base_speed = 7.0
		edited.packet_speed_multiplier_by_tier = {1: 1.0, 2: 1.2, 3: 1.5, 4: 2.0, 5: 2.5}
		edited.transformer_base_duration = 4.25
		edited.global_packet_speed_bonus_per_level = 0.5
		edited.starting_lives = 8
		GameBalance.replace_cached_for_tests(edited)

		_runner.assert_eq(SinkSpawnIntervalCurve.interval_for_index(0), 11.0, "GB1 spawn interval")
		_runner.assert_eq(GameBalance.load_default().get_score_value_for_tier(1), 9, "GB2 score per tier")
		_runner.assert_true(
			absf(ProductionTimingConfig.duration_for_tier(1) - 3.5) < 0.001,
			"GB3 production time",
		)
		_runner.assert_true(
			absf(PacketMovementConfig.speed_cells_per_second(1) - 7.0) < 0.001,
			"GB4 packet speed",
		)
		_runner.assert_true(
			absf(TransformerTimingConfig.duration_for_input_tier(1) - 4.25) < 0.001,
			"GB5 transformer timing",
		)
		edited.power_line_load_time = 2.5
		edited.power_line_unload_time = 3.5
		var PowerLineTimingConfig = load("res://scripts/sim/power_line_timing_config.gd")
		_runner.assert_true(
			absf(PowerLineTimingConfig.load_time_for_tier(1) - 2.5) < 0.001,
			"GB5b power line load time",
		)
		_runner.assert_true(
			absf(PowerLineTimingConfig.unload_time_for_tier(1) - 3.5) < 0.001,
			"GB5c power line unload time",
		)
		edited.power_line_travel_speed_multiplier = 1.8
		_runner.assert_true(
			absf(PacketMovementConfig.power_line_travel_speed_multiplier() - 1.8) < 0.001,
			"GB5d power line travel speed multiplier",
		)
		_runner.assert_true(
			absf(PacketMovementConfig.apply_power_line_travel_speed(100.0) - 180.0) < 0.001,
			"GB5e power line travel speed applies to current speed",
		)
		var upgrade_balance := UpgradeBalanceConfig.new()
		edited.apply_to_upgrade_balance(upgrade_balance)
		var state := UpgradeState.new()
		state.global_packet_speed_level = 1
		var modifiers := UpgradeModifiers.new()
		modifiers.configure(state, upgrade_balance)
		_runner.assert_true(
			absf(modifiers.get_global_packet_speed_multiplier() - 1.5) < 0.001,
			"GB6 upgrade strength",
		)
		var run_config := RunConfig.new()
		edited.apply_to_run_config(run_config)
		_runner.assert_eq(run_config.starting_lives, 8, "GB7 starting lives")

		GameBalance.replace_cached_for_tests(original)
	)
