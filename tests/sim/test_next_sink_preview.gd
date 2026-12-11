extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const SinkSpawnSystem = preload("res://scripts/run/sink_spawn_system.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const SinkSpawnIntervalCurve = preload("res://scripts/run/sink_spawn_interval_curve.gd")
const RunHudScene = preload("res://scenes/ui/run/run_hud.tscn")
const RunState = preload("res://scripts/run/run_state.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_preview_tests()
	_runner.summary("Next sink preview tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _green_phase() -> SpawnPhaseConfig:
	var phase := SpawnPhaseConfig.new()
	phase.tier_1_weight = 1.0
	phase.spawn_interval_min = 12.0
	phase.spawn_interval_max = 12.0
	return phase


func _run_preview_tests() -> void:
	_runner.run_case("queue_chooses_type_before_spawn", func() -> void:
		var spawn := SinkSpawnSystem.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var phase := _green_phase()
		spawn.ensure_queued_tier(phase, rng)
		_runner.assert_eq(spawn.queued_sink_tier, 1, "NS1 queued green")
		_runner.assert_true(spawn.queued_sink_revision >= 1, "NS1 revision assigned")
	)

	_runner.run_case("preview_uses_actual_spawn_interval", func() -> void:
		var director := RunDirector.new()
		director.config = RunDefaults.mvp_config()
		director.run_state = RunState.State.RUNNING
		director.start_recurring_sink_spawns()
		var expected: float = SinkSpawnIntervalCurve.interval_for_index(0)
		var preview: Dictionary = director.get_next_sink_preview()
		_runner.assert_eq(float(preview.get("interval", -1.0)), expected, "NS2 interval is curve[0]")
		_runner.assert_eq(float(preview.get("remaining", -1.0)), expected, "NS2 remaining starts full")
		_runner.assert_eq(float(preview.get("fill", -1.0)), 1.0, "NS2 bar starts full")
		_runner.assert_true(int(preview.get("tier", 0)) > 0, "NS2 type chosen")
		_runner.assert_false(preview.has("cell"), "NS2 no spawn location")
		_runner.assert_false(preview.has("visual_tier"), "NS2 no sink level")
		director.next_spawn_in = expected * 0.5
		preview = director.get_next_sink_preview()
		_runner.assert_eq(float(preview.get("fill", -1.0)), 0.5, "NS2 bar tracks remaining/interval")
	)

	_runner.run_case("next_sink_preview_changes_after_a_sink_spawn", func() -> void:
		var director := RunDirector.new()
		director.config = RunDefaults.mvp_config()
		director.run_state = RunState.State.RUNNING
		director.start_recurring_sink_spawns()
		var before: Dictionary = director.get_next_sink_preview()
		var before_rev: int = int(before.get("revision", 0))
		_runner.assert_true(before_rev > 0, "NS3 queued before spawn")
		director._on_queued_sink_spawned(true)
		var after: Dictionary = director.get_next_sink_preview()
		_runner.assert_true(int(after.get("revision", 0)) > before_rev, "NS3 following sink chosen")
		_runner.assert_true(int(after.get("tier", 0)) > 0, "NS3 following type ready")
		_runner.assert_eq(float(after.get("fill", 0.0)), 1.0, "NS3 bar refills for next wait")
		_runner.assert_eq(
			float(after.get("interval", -1.0)),
			SinkSpawnIntervalCurve.interval_for_index(1),
			"NS3 next wait uses next curve sample",
		)
	)

	_runner.run_case("hud_shows_type_and_draining_bar", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null:
			_runner.assert_true(false, "NS4 scene tree missing")
			return
		var director := RunDirector.new()
		director.config = RunDefaults.mvp_config()
		director.run_state = RunState.State.RUNNING
		director.start_recurring_sink_spawns()
		var interval: float = float(director.get_next_sink_preview().get("interval", 1.0))
		director.next_spawn_in = interval
		var hud = RunHudScene.instantiate()
		tree.root.add_child(hud)
		hud.bind_for_test(director)
		hud._refresh_next_sink()
		_runner.assert_not_null(hud.get_next_sink_bar(), "NS4 bar exists")
		_runner.assert_true(hud._next_sink_root.visible, "NS4 preview visible")
		_runner.assert_eq(hud.get_next_sink_bar().value, 1.0, "NS4 bar full at schedule")
		_runner.assert_not_null(hud.get_next_sink_icon().texture, "NS4 type icon")
		_runner.assert_true(
			hud.get_next_sink_bar().custom_minimum_size.x >= 60.0
			and hud.get_next_sink_bar().custom_minimum_size.x <= 90.0,
			"NS4 bar is compact under the icon",
		)
		director.next_spawn_in = 0.0
		hud._refresh_next_sink()
		_runner.assert_eq(hud.get_next_sink_bar().value, 0.0, "NS4 bar empty at spawn")
		hud.queue_free()
	)
