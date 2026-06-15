extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var ProgressionSystem
var ProgressionDefaults
var ProgressionSimStub
var SinkSystem
var SinkTimingConfig
var DemandRequestState


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_integration_tests()
	_runner.summary("Progression integration tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var tests_dir := ProjectSettings.globalize_path("res://")
	var root_dir := tests_dir.path_join("../")
	var prog_dir := root_dir.path_join("scripts/progression/")
	var sim_dir := root_dir.path_join("scripts/sim/")
	var sink_dir := sim_dir.path_join("sink/")
	var demand_dir := sim_dir.path_join("demand/")
	ProgressionSystem = load(prog_dir.path_join("progression_system.gd"))
	ProgressionDefaults = load(prog_dir.path_join("progression_defaults.gd"))
	ProgressionSimStub = load("res://sim/stubs/progression_sim_stub.gd")
	SinkSystem = load(sink_dir.path_join("sink_system.gd"))
	SinkTimingConfig = load(sink_dir.path_join("sink_timing_config.gd"))
	DemandRequestState = load(demand_dir.path_join("demand_request_state.gd"))


func _make_progression_with_sinks():
	var sim = ProgressionSimStub.new()
	var sinks = SinkSystem.new()
	sinks.timing = SinkTimingConfig.new()
	sinks.timing.powered_duration = 5.0
	sim.sinks = sinks
	sim.dispatcher = SinkSystem.new()
	sim.generator_system = SinkSystem.new()
	sim.transformer_system = SinkSystem.new()
	sim.packet_system = SinkSystem.new()
	var system = ProgressionSystem.new()
	system.configure(sim, ProgressionDefaults.build_default_library())
	sinks.delivery_completed.connect(system.on_delivery_completed)
	return {"system": system, "sinks": sinks, "sim": sim}


func _run_integration_tests() -> void:
	_runner.run_case("progression_integration", func() -> void:
		var ctx = _make_progression_with_sinks()
		var system = ctx.system
		var sinks = ctx.sinks

		sinks.register_sink(1, 1, 1.0)
		sinks.advance(1.0)
		var request_id: int = sinks.get_runtime_state(1).active_request_id
		sinks.debug_deliver_request(request_id)
		_runner.assert_eq(system.total_progress, 0, "PI1 debug delivery does not grant progress")

		var request = sinks.get_request(request_id)
		request.state = DemandRequestState.State.PRODUCING
		sinks.register_sink(2, 2, 1.0)
		sinks.advance(1.0)
		var real_id: int = sinks.get_runtime_state(2).active_request_id
		_runner.assert_true(sinks.reserve_request(real_id, 1, 1), "PI2 reserve request")
		_runner.assert_true(sinks.begin_production(real_id), "PI2b begin production")
		_runner.assert_true(sinks.begin_transit(real_id, 99), "PI2 begin transit")
		_runner.assert_true(sinks.deliver_request(real_id, 99), "PI3 real delivery")
		_runner.assert_eq(system.total_progress, 1, "PI4 real delivery grants progress once")

		sinks.deliver_request(real_id, 99)
		_runner.assert_eq(system.total_progress, 1, "PI5 duplicate delivery ignored")

		var save_data: Dictionary = system.to_dictionary()
		var system_b = ProgressionSystem.new()
		var sim_b = ProgressionSimStub.new()
		sim_b.sinks = SinkSystem.new()
		sim_b.dispatcher = SinkSystem.new()
		sim_b.generator_system = SinkSystem.new()
		sim_b.transformer_system = SinkSystem.new()
		sim_b.packet_system = SinkSystem.new()
		system_b.configure(sim_b, ProgressionDefaults.build_default_library())
		_runner.assert_true(system_b.load_from_dictionary(save_data), "PI6 serialization load")
		_runner.assert_eq(system_b.total_progress, 1, "PI7 serialized progress restored")

		var bad_save: Dictionary = save_data.duplicate(true)
		bad_save["pending_reward_entries"] = [{"milestone_key": "bad", "cycle_index": 99}]
		var system_c = ProgressionSystem.new()
		system_c.configure(ProgressionSimStub.new(), ProgressionDefaults.build_default_library())
		system_c.load_from_dictionary(bad_save)
		_runner.assert_eq(
			int(system_c.get_snapshot().get("pending_reward_count", 0)),
			0,
			"PI8 invalid pending entries discarded",
		)

		_runner.assert_true(system.active, "PI9 progression system active in integration")

		var snap: Dictionary = system.get_snapshot()
		_runner.assert_true(snap.has("milestones"), "PI10 snapshot milestones for UI")
		if snap.get("milestones", []).size() > 0:
			var first: Dictionary = snap["milestones"][0]
			_runner.assert_true(first.has("absolute_threshold"), "PI11 milestone absolute threshold")
			_runner.assert_true(first.has("normalized_position"), "PI12 milestone normalized position")
	)
