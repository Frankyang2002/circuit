extends RefCounted
class_name TestSuites


static func all_suites() -> Array:
	return (
		simulation_suites()
		+ gameplay_suites()
		+ campaign_suites()
		+ progression_suites()
		+ ui_suites()
	)


static func simulation_suites() -> Array:
	return [
		{"script": load("res://tests/sim/test_runtime_isolation.gd"), "label": "runtime_isolation"},
		{"script": load("res://tests/sim/test_grid_graph.gd"), "label": "graph"},
		{"script": load("res://tests/sim/test_placement_controller.gd"), "label": "placement"},
		{"script": load("res://tests/sim/test_placement_interaction.gd"), "label": "interaction"},
		{"script": load("res://tests/sim/test_placement_rejection.gd"), "label": "rejection"},
		{"script": load("res://tests/sim/test_placement_cycle_validation.gd"), "label": "cycle_validation"},
		{"script": load("res://tests/sim/test_wire_path_geometry.gd"), "label": "geometry"},
		{"script": load("res://tests/sim/test_placement_branch_delete.gd"), "label": "branch_delete"},
		{"script": load("res://tests/sim/test_placement_inventory.gd"), "label": "inventory"},
		{"script": load("res://tests/sim/test_placement_orphan_prune.gd"), "label": "orphan"},
		{"script": load("res://tests/sim/test_placement_direct_connector.gd"), "label": "direct_connector"},
		{"script": load("res://tests/sim/test_demand_dispatcher.gd"), "label": "dispatch"},
		{"script": load("res://tests/sim/test_generator_system.gd"), "label": "generator"},
		{"script": load("res://tests/sim/test_packet_system.gd"), "label": "packet"},
		{"script": load("res://tests/sim/test_merge_arbitration.gd"), "label": "merge"},
		{"script": load("res://tests/sim/test_congestion_metrics.gd"), "label": "congestion_metrics"},
		{"script": load("res://tests/sim/test_topology_preservation.gd"), "label": "topology"},
		{"script": load("res://tests/sim/test_transformer_routing.gd"), "label": "transformer_routing"},
		{"script": load("res://tests/sim/test_transformer_tier_transitions.gd"), "label": "transformer_tier_transitions"},
		{"script": load("res://tests/sim/test_transformer_system.gd"), "label": "transformer_system"},
		{"script": load("res://tests/sim/test_transformer_integration.gd"), "label": "transformer_integration"},
		{"script": load("res://tests/sim/test_transformer_staged_conversion.gd"), "label": "transformer_staged_conversion"},
		{"script": load("res://tests/sim/test_universal_transformer_routing.gd"), "label": "universal_transformer_routing"},
		{"script": load("res://tests/sim/test_transformer_multistep_routing.gd"), "label": "transformer_multistep_routing"},
		{"script": load("res://tests/sim/test_wire_path_obstruction.gd"), "label": "wire_path_obstruction"},
		{"script": load("res://tests/sim/test_reverse_wire_overlap.gd"), "label": "reverse_wire_overlap"},
		{"script": load("res://tests/sim/test_wire_refund.gd"), "label": "wire_refund"},
		{"script": load("res://tests/sim/test_wire_cell_reuse.gd"), "label": "wire_cell_reuse"},
		{"script": load("res://tests/sim/test_power_line.gd"), "label": "power_line"},
		{"script": load("res://tests/sim/test_infrastructure_efficiency.gd"), "label": "infrastructure_efficiency"},
		{"script": load("res://tests/sim/test_power_line_travel.gd"), "label": "power_line_travel"},
		{"script": load("res://tests/sim/test_shared_load_congestion.gd"), "label": "shared_load"},
		{"script": load("res://tests/sim/test_grid_expansion_integration.gd"), "label": "grid_expansion_integration"},
		{"script": load("res://tests/sim/test_territory_expansion.gd"), "label": "territory_expansion"},
	]


static func gameplay_suites() -> Array:
	return [
		{"script": load("res://tests/sim/test_sink_system.gd"), "label": "sink"},
		{"script": load("res://tests/sim/test_sink_spawning.gd"), "label": "sink_spawning"},
		{"script": load("res://tests/sim/test_sink_spawn_guarantee.gd"), "label": "sink_spawn_guarantee"},
		{"script": load("res://tests/sim/test_sink_spawn_recovery.gd"), "label": "sink_spawn_recovery"},
		{"script": load("res://tests/sim/test_supply_tier_reachability.gd"), "label": "supply_tier_reachability"},
		{"script": load("res://tests/sim/test_sink_spawn_performance.gd"), "label": "sink_spawn_performance"},
		{"script": load("res://tests/sim/test_continuous_sink_spawning.gd"), "label": "continuous_spawn"},
		{"script": load("res://tests/sim/test_next_sink_preview.gd"), "label": "next_sink_preview"},
		{"script": load("res://tests/sim/test_initial_sink_spawning.gd"), "label": "initial_sink_spawning"},
		{"script": load("res://tests/sim/test_sink_development.gd"), "label": "sink_development"},
		{"script": load("res://tests/sim/test_sink_development_reset.gd"), "label": "sink_development_reset"},
		{"script": load("res://tests/sim/test_sink_initial_grace.gd"), "label": "sink_initial_grace"},
		{"script": load("res://tests/sim/test_sink_phase_multipliers.gd"), "label": "sink_phase_multipliers"},
		{"script": load("res://tests/sim/test_sink_accessibility.gd"), "label": "sink_accessibility"},
		{"script": load("res://tests/sim/test_sink_gameplay_rules.gd"), "label": "sink_gameplay_rules"},
		{"script": load("res://tests/sim/test_preset_sink_validation.gd"), "label": "preset_sink_validation"},
		{"script": load("res://tests/sim/test_red_hexagon_tier.gd"), "label": "red_hexagon_tier"},
		{"script": load("res://tests/sim/test_upgrade_system.gd"), "label": "upgrade_system"},
		{"script": load("res://tests/sim/test_upgrade_startup.gd"), "label": "upgrade_startup"},
		{"script": load("res://tests/sim/test_upgrade_display.gd"), "label": "upgrade_display"},
		{"script": load("res://tests/sim/test_tier_balance_and_upgrades.gd"), "label": "tier_balance_and_upgrades"},
		{"script": load("res://tests/sim/test_game_balance_runtime.gd"), "label": "game_balance_runtime"},
		{"script": load("res://tests/sim/test_generic_remover.gd"), "label": "generic_remover"},
		{"script": load("res://tests/sim/test_infrastructure_zone_init.gd"), "label": "infrastructure_zone_init"},
		{"script": load("res://tests/sim/test_zone_visual_cache.gd"), "label": "zone_visual_cache"},
		{"script": load("res://tests/sim/test_generator_free_zone.gd"), "label": "generator_free_zone"},
		{"script": load("res://tests/sim/test_wire_reward_quantity.gd"), "label": "wire_reward_quantity"},
		{"script": load("res://tests/sim/test_strict_reward_pool.gd"), "label": "strict_reward_pool"},
		{"script": load("res://tests/sim/test_reward_eligibility.gd"), "label": "reward_eligibility"},
		{"script": load("res://tests/sim/test_universal_generator_rarity.gd"), "label": "universal_generator_rarity"},
		{"script": load("res://tests/sim/test_run_config.gd"), "label": "run_config"},
		{"script": load("res://tests/sim/test_run_config_resolution.gd"), "label": "run_config_resolution"},
		{"script": load("res://tests/sim/test_run_state.gd"), "label": "run_state"},
		{"script": load("res://tests/sim/test_run_reset.gd"), "label": "run_reset"},
		{"script": load("res://tests/sim/test_run_serialization.gd"), "label": "run_serialization"},
		{"script": load("res://tests/sim/test_restart_map_and_seed.gd"), "label": "restart_map_and_seed"},
		{"script": load("res://tests/sim/test_life_display.gd"), "label": "life_display"},
	]


static func campaign_suites() -> Array:
	return [
		{"script": load("res://tests/sim/test_level_system.gd"), "label": "level_system"},
		{"script": load("res://tests/sim/test_campaign_authoring.gd"), "label": "campaign_authoring"},
		{"script": load("res://tests/sim/test_campaign_levels.gd"), "label": "campaign_levels"},
		{"script": load("res://tests/sim/test_level1_generator_placement.gd"), "label": "level1_generator_placement"},
		{"script": load("res://tests/sim/test_campaign_levels_4_6.gd"), "label": "campaign_levels_4_6"},
		{"script": load("res://tests/sim/test_campaign_levels_7_9.gd"), "label": "campaign_levels_7_9"},
		{"script": load("res://tests/sim/test_campaign_levels_10_12.gd"), "label": "campaign_levels_10_12"},
		{"script": load("res://tests/sim/test_campaign_levels_8_15.gd"), "label": "campaign_levels_8_15"},
		{"script": load("res://tests/sim/test_level_13_access.gd"), "label": "level_13_access"},
		{"script": load("res://tests/sim/test_build_config.gd"), "label": "build_config"},
		{"script": load("res://tests/sim/test_level_chooser.gd"), "label": "level_chooser"},
		{"script": load("res://tests/sim/test_map_catalog.gd"), "label": "map_catalog"},
		{"script": load("res://tests/sim/test_map_unlock_system.gd"), "label": "map_unlock_system"},
		{"script": load("res://tests/sim/test_map_terrain.gd"), "label": "map_terrain"},
		{"script": load("res://tests/sim/test_island_planner_map.gd"), "label": "island_planner_map"},
		{"script": load("res://tests/sim/test_free_play.gd"), "label": "free_play"},
		{"script": load("res://tests/sim/test_free_play_settings.gd"), "label": "free_play_settings"},
		{"script": load("res://tests/sim/test_daily_challenge.gd"), "label": "daily_challenge"},
		{"script": load("res://tests/sim/test_continue_free_play.gd"), "label": "continue_free_play"},
		{"script": load("res://tests/sim/test_campaign_autosave.gd"), "label": "campaign_autosave"},
		{"script": load("res://tests/sim/test_game_settings.gd"), "label": "game_settings"},
	]


static func progression_suites() -> Array:
	return [
		{"script": load("res://tests/sim/test_progression_config.gd"), "label": "progression_config"},
		{"script": load("res://tests/sim/test_progression_system.gd"), "label": "progression_system"},
		{"script": load("res://tests/sim/test_progression_pause.gd"), "label": "progression_pause"},
		{"script": load("res://tests/sim/test_progression_bar_math.gd"), "label": "progression_bar_math"},
		{"script": load("res://tests/sim/test_progression_integration.gd"), "label": "progression_integration"},
		{"script": load("res://tests/sim/test_reward_progression.gd"), "label": "reward_progression"},
		{"script": load("res://tests/sim/test_reward_flow.gd"), "label": "reward_flow"},
		{"script": load("res://tests/sim/test_progress_bar_markers.gd"), "label": "progress_bar_markers"},
		{"script": load("res://tests/sim/test_milestone_frequency.gd"), "label": "milestone_frequency"},
		{"script": load("res://tests/sim/test_progress_bar_endless.gd"), "label": "progress_bar_endless"},
		{"script": load("res://tests/sim/test_campaign_progress_bar.gd"), "label": "campaign_progress_bar"},
		{"script": load("res://tests/sim/test_endless_progression.gd"), "label": "endless_progression"},
		{"script": load("res://tests/sim/test_endless_campaign.gd"), "label": "endless_campaign"},
		{"script": load("res://tests/sim/test_major_expansion.gd"), "label": "major_expansion"},
		{"script": load("res://tests/sim/test_reward_two_step.gd"), "label": "reward_two_step"},
		{"script": load("res://tests/sim/test_major_reward_resume.gd"), "label": "major_reward_resume"},
		{"script": load("res://tests/sim/test_flat_power_scoring.gd"), "label": "flat_power_scoring"},
	]


static func ui_suites() -> Array:
	return [
		{"script": load("res://tests/sim/test_main_menu.gd"), "label": "main_menu"},
		{"script": load("res://tests/sim/test_menu_transition.gd"), "label": "menu_transition"},
		{"script": load("res://tests/sim/test_quit_confirm.gd"), "label": "quit_confirm"},
		{"script": load("res://tests/sim/test_level_select_ui.gd"), "label": "level_select_ui"},
		{"script": load("res://tests/sim/test_level_chooser_visual.gd"), "label": "level_chooser_visual"},
		{"script": load("res://tests/sim/test_carousel_transitions.gd"), "label": "carousel_transitions"},
		{"script": load("res://tests/sim/test_run_ui.gd"), "label": "run_ui"},
		{"script": load("res://tests/sim/test_run_hud_pause.gd"), "label": "run_hud_pause"},
		{"script": load("res://tests/sim/test_run_hud_loss.gd"), "label": "run_hud_loss"},
		{"script": load("res://tests/sim/test_tutorial_system.gd"), "label": "tutorial_system"},
		{"script": load("res://tests/sim/test_generator_load_tutorial.gd"), "label": "generator_load_tutorial"},
		{"script": load("res://tests/sim/test_sink_level_up_tutorial.gd"), "label": "sink_level_up_tutorial"},
		{"script": load("res://tests/sim/test_bug_report.gd"), "label": "bug_report"},
		{"script": load("res://tests/sim/test_visual_layers.gd"), "label": "visual"},
		{"script": load("res://tests/sim/test_sink_delivery_animation.gd"), "label": "sink_anim"},
		{"script": load("res://tests/sim/test_generator_load_visual.gd"), "label": "generator_load_visual"},
		{"script": load("res://tests/sim/test_sink_patience_visual.gd"), "label": "sink_patience_visual"},
		{"script": load("res://tests/sim/test_wire_reset_visual.gd"), "label": "wire_reset_visual"},
		{"script": load("res://tests/sim/test_wire_render_network.gd"), "label": "wire_render_network"},
		{"script": load("res://tests/sim/test_map_preview.gd"), "label": "map_preview"},
		{"script": load("res://tests/sim/test_camera_safe_area.gd"), "label": "camera_safe_area"},
		{"script": load("res://tests/sim/test_ui_and_score_regressions.gd"), "label": "ui_and_score_regressions"},
	]
