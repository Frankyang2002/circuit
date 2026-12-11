extends SceneTree

const TestHarness = preload("res://tests/test_harness.gd")


func _init() -> void:
	TestHarness.prepare(self)
	call_deferred("_run_and_quit")


func _run_and_quit() -> void:
	TestHarness.finish(
		self,
		TestHarness.run_suites(
			self,
			[
				{"script": load("res://tests/sim/test_reward_progression.gd"), "label": "reward_progression"},
				{"script": load("res://tests/sim/test_reward_flow.gd"), "label": "reward_flow"},
				{"script": load("res://tests/sim/test_reward_eligibility.gd"), "label": "reward_eligibility"},
				{"script": load("res://tests/sim/test_infrastructure_efficiency.gd"), "label": "infrastructure_efficiency"},
				{"script": load("res://tests/sim/test_transformer_integration.gd"), "label": "transformer_integration"},
				{"script": load("res://tests/sim/test_transformer_staged_conversion.gd"), "label": "transformer_staged_conversion"},
				{"script": load("res://tests/sim/test_tier_balance_and_upgrades.gd"), "label": "tier_balance_and_upgrades"},
				{"script": load("res://tests/sim/test_game_balance_runtime.gd"), "label": "game_balance_runtime"},
				{"script": load("res://tests/sim/test_strict_reward_pool.gd"), "label": "strict_reward_pool"},
				{"script": load("res://tests/sim/test_milestone_frequency.gd"), "label": "milestone_frequency"},
				{"script": load("res://tests/sim/test_sink_spawn_recovery.gd"), "label": "sink_spawn_recovery"},
				{"script": load("res://tests/sim/test_sink_spawn_performance.gd"), "label": "sink_spawn_performance"},
				{"script": load("res://tests/sim/test_sink_spawning.gd"), "label": "sink_spawning"},
				{"script": load("res://tests/sim/test_sink_spawn_guarantee.gd"), "label": "sink_spawn_guarantee"},
				{"script": load("res://tests/sim/test_next_sink_preview.gd"), "label": "next_sink_preview"},
				{"script": load("res://tests/sim/test_continuous_sink_spawning.gd"), "label": "continuous_spawn"},
				{"script": load("res://tests/sim/test_run_hud_pause.gd"), "label": "run_hud_pause"},
				{"script": load("res://tests/sim/test_build_config.gd"), "label": "build_config"},
			],
		),
		"res://test_targeted_results.txt",
	)
