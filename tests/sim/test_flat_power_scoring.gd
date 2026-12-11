extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var PowerScoreConfigScript
var ProgressionSystemScript
var RewardProgressionConfig
var ProgressionSimStub
var UpgradeServiceScript
var SinkSystemScript
var SinkTimingConfigScript
var DemandRequestStateScript
var EnergyTierScript
var SinkStateScript


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_config_tests()
	_run_delivery_tests()
	_run_upgrade_tests()
	_runner.summary("Flat power scoring tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	PowerScoreConfigScript = load(root_dir.path_join("scripts/balance/power_score_config.gd"))
	ProgressionSystemScript = load(root_dir.path_join("scripts/progression/progression_system.gd"))
	RewardProgressionConfig = load(root_dir.path_join("scripts/progression/reward_progression_config.gd"))
	ProgressionSimStub = load("res://tests/sim/stubs/progression_sim_stub.gd")
	UpgradeServiceScript = load(root_dir.path_join("scripts/upgrades/upgrade_service.gd"))
	SinkSystemScript = load(root_dir.path_join("scripts/sim/sink/sink_system.gd"))
	SinkTimingConfigScript = load(root_dir.path_join("scripts/sim/sink/sink_timing_config.gd"))
	DemandRequestStateScript = load(root_dir.path_join("scripts/sim/demand/demand_request_state.gd"))
	EnergyTierScript = load(root_dir.path_join("scripts/sim/energy/energy_tier.gd"))
	SinkStateScript = load(root_dir.path_join("scripts/sim/sink/sink_state.gd"))


func _make_progression(score_config = null) -> Dictionary:
	var sim = ProgressionSimStub.new()
	var sinks = SinkSystemScript.new()
	sinks.timing = SinkTimingConfigScript.new()
	sinks.timing.powered_duration = 5.0
	sim.sinks = sinks
	sim.dispatcher = SinkSystemScript.new()
	sim.generator_system = SinkSystemScript.new()
	sim.transformer_system = SinkSystemScript.new()
	sim.packet_system = SinkSystemScript.new()
	var service = UpgradeServiceScript.new()
	service.configure(sim)
	sim.upgrade_service = service
	var system = ProgressionSystemScript.new()
	var config = score_config
	if config == null:
		config = PowerScoreConfig.new()
	if config == null:
		config = PowerScoreConfigScript.new()
	system.configure(sim, RewardProgressionConfig.build_library(), config)
	sinks.delivery_completed.connect(system.on_delivery_completed)
	return {"system": system, "sinks": sinks, "sim": sim}


func _deliver_tier(sinks, sink_id: int, tier: int) -> int:
	sinks.register_sink(sink_id, tier, 1.0)
	sinks.advance(1.0)
	var request_id: int = sinks.get_runtime_state(sink_id).active_request_id
	_runner.assert_true(sinks.reserve_request(request_id, 1, tier), "FPS reserve")
	_runner.assert_true(sinks.begin_production(request_id), "FPS begin production")
	_runner.assert_true(sinks.begin_transit(request_id, 99), "FPS begin transit")
	_runner.assert_true(sinks.deliver_request(request_id, 99), "FPS deliver")
	return request_id


func _run_config_tests() -> void:
	_runner.run_case("runtime_score_config_all_tiers_are_one", func() -> void:
		var config = PowerScoreConfig.new()
		_runner.assert_not_null(config, "FPS1 config loads")
		for tier in EnergyTierScript.all_tiers():
			_runner.assert_eq(config.get_score_value_for_tier(tier), [1, 2, 4, 7, 10][tier - 1], "FPS1 tier %d" % tier)
	)

	_runner.run_case("script_defaults_all_tiers_are_one", func() -> void:
		var config = PowerScoreConfigScript.new()
		for tier in EnergyTierScript.all_tiers():
			_runner.assert_eq(config.get_score_value_for_tier(tier), [1, 2, 4, 7, 10][tier - 1], "FPS2 tier %d" % tier)
	)


func _run_delivery_tests() -> void:
	_runner.run_case("every_tier_awards_one_progress_point", func() -> void:
		for tier in EnergyTierScript.all_tiers():
			var ctx = _make_progression()
			var sinks = ctx.sinks
			var system = ctx.system
			_deliver_tier(sinks, tier * 10, tier)
			_runner.assert_eq(system.total_progress, [1, 2, 4, 7, 10][tier - 1], "FPS3 tier %d progress" % tier)
	)
	_runner.run_case("multi_slot_sink_awards_one_point_per_delivery", func() -> void:
		var ctx = _make_progression()
		var sinks = ctx.sinks
		var system = ctx.system
		sinks.register_sink(50, 1, 0.0, {"start_state": SinkStateScript.State.UNPOWERED})
		var runtime = sinks.get_runtime_state(50)
		runtime.visual_tier = 3
		sinks._begin_demand_cycle(runtime)
		for slot in range(3):
			var request_id: int = runtime.pending_request_ids[slot]
			var request = sinks.get_request(request_id)
			request.state = DemandRequestStateScript.State.PRODUCING
			_runner.assert_true(sinks.begin_transit(request_id, 100 + slot), "FPS4 transit slot %d" % slot)
			_runner.assert_true(sinks.deliver_request(request_id, 100 + slot), "FPS4 deliver slot %d" % slot)
		_runner.assert_eq(system.total_progress, 3, "FPS4 three slot points")
	)
	_runner.run_case("duplicate_deliveries_do_not_add_score", func() -> void:
		var ctx = _make_progression()
		var sinks = ctx.sinks
		var system = ctx.system
		var request_id: int = _deliver_tier(sinks, 1, 2)
		sinks.deliver_request(request_id, 99)
		_runner.assert_eq(system.total_progress, 2, "FPS5 duplicate ignored")
	)


func _run_upgrade_tests() -> void:
	_runner.run_case("duration_upgrades_multiply_score", func() -> void:
		var ctx = _make_progression()
		var sinks = ctx.sinks
		var system = ctx.system
		var service = ctx.sim.upgrade_service
		service.state.global_duration_level = 1
		service.modifiers.configure(service.state, service.balance, null)
		_deliver_tier(sinks, 99, 5)
		_runner.assert_eq(system.total_progress, 12, "FPS6 duration upgrade multiplies T5 score")
	)
