extends Node
## Coordinates a run. Public flow: start_from_bootstrap / start_new_run,
## restart_run, advance, continue_as_free_play, abandon_run_to_menu.
## Owns run_state, phases, and session counters. Does not own graph/routes/packets.
## Spawn cells: SinkSpawnSystem. Construction: SinkDevelopmentSystem.
## Tutorials: TutorialService. Loss persistence: RunResultRecorder.
class_name RunDirector

const RunStateScript = preload("run_state.gd")
const RunConfig = preload("run_config.gd")
const SinkTierConfig = preload("../sim/sink/sink_tier_config.gd")
const SinkRunTimingPolicy = preload("../sim/sink/sink_run_timing_policy.gd")
const RunDefaults = preload("run_defaults.gd")
const RunConfigValidator = preload("run_config_validator.gd")
const RunSummary = preload("run_summary.gd")
const RunPauseSnapshot = preload("run_pause_snapshot.gd")
const RunSerialization = preload("run_serialization.gd")
const SinkSpawnSystem = preload("sink_spawn_system.gd")
const SinkDevelopmentSystem = preload("sink_development_system.gd")
const SpawnPhaseConfig = preload("spawn_phase_config.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")
const SinkState = preload("../sim/sink/sink_state.gd")
const BalanceMetricsCollector = preload("../debug/balance_metrics_collector.gd")
const RewardProgressionConfig = preload("../progression/reward_progression_config.gd")
const PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")
const PowerSinkScene = preload("res://scenes/Entities/PowerSink/PowerSink.tscn")
const TransformerScene = preload("res://scenes/Entities/transformer/transformer.tscn")
const TutorialServiceScript = preload("../tutorial/tutorial_service.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")

## Emitted on every run_state transition (PRE_RUN, RUNNING, PAUSED, REWARD_SELECT, WON, LOST).
signal run_state_changed(old_state: int, new_state: int)
## Emitted when spawn phase index advances after trigger + min_duration are met.
signal phase_changed(old_index: int, new_index: int)
## Emitted frequently from advance and run events; summary dict is display metadata only.
signal summary_changed(summary: Dictionary)
## Emitted once when final-cycle SUPER resolves successfully. Payload is run summary.
signal win_triggered(summary: Dictionary)
## Emitted once when starting_lives are exhausted (or pending loss after reward queue).
signal loss_triggered(summary: Dictionary)

## Mutable session. `config` is a duplicated RunConfig snapshot for this run.
var config: RunConfig = null
var run_state: int = RunStateScript.State.PRE_RUN
var phase_index: int = 0
var phase_elapsed: float = 0.0
var total_elapsed: float = 0.0
## Mirror of SinkSystem.get_failure_life_loss(); kept for HUD/save.
var failure_count: int = 0
## Save-compat only. Runtime lives lost come from SinkSystem, not this dict.
var counted_failure_keys: Dictionary = {}
## Dedup for RunSummary.demands_delivered (ProgressionSystem has its own ids).
var _counted_delivery_request_ids: Dictionary = {}
var spawn_paused: bool = false
var pending_run_end: int = -1
var summary: RunSummary = RunSummary.new()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _sim = null
var _spawn_system: SinkSpawnSystem = SinkSpawnSystem.new()
var next_spawn_in: float:
	get:
		return _spawn_system.next_spawn_in
	set(value):
		_spawn_system.next_spawn_in = value
var spawn_retry_in: float:
	get:
		return _spawn_system.spawn_retry_in
	set(value):
		_spawn_system.spawn_retry_in = value
var _spawn_interval_index: int:
	get:
		return _spawn_system.spawn_interval_index
	set(value):
		_spawn_system.spawn_interval_index = value
var _development_system: SinkDevelopmentSystem = SinkDevelopmentSystem.new()
var _run_generation: int = 0
var _player_pause_snapshot: RunPauseSnapshot = null
var _reward_prior_run_state: int = RunStateScript.State.RUNNING
var _is_starting_or_resetting: bool = false
var _autostart_completed: bool = false
var _signals_connected: bool = false
var _restart_requested: bool = false
var _restart_seed_counter: int = 0
var _final_cycle_index: int = -1
var _run_bootstrap: RunBootstrap = null
var _initial_sink_spawn_remaining: int = 0
var _initial_sink_spawn_timer: float = 0.0
var _initial_sinks_complete: bool = false
var _peak_active_sinks: int = 0
var _free_play_config: FreePlayConfig = null
var _scaled_spawn_phase_cache: SpawnPhaseConfig = null
var _scaled_spawn_phase_cycle: int = -1

const FreePlayConfigScript = preload("free_play_config.gd")
const FreePlayEndlessScaling = preload("free_play_endless_scaling.gd")
const RunResultRecorder = preload("run_result_recorder.gd")
const CampaignAutosaveStore = preload("campaign_autosave_store.gd")
const CampaignRunSnapshot = preload("campaign_run_snapshot.gd")
## Hard safety guard for continuous spawning — not gameplay pacing.
const EMERGENCY_ACTIVE_SINK_CAP: int = 256


func configure(level_simulation) -> void:
	_sim = level_simulation


func is_resetting() -> bool:
	return _is_starting_or_resetting


func is_free_play_run() -> bool:
	return _run_bootstrap != null and _run_bootstrap.is_free_play()


func is_daily_run() -> bool:
	return _run_bootstrap != null and _run_bootstrap.is_daily()


func get_run_state() -> int:
	return run_state


func get_starting_lives() -> int:
	if config == null:
		return 0
	return config.starting_lives


func get_lives_remaining() -> int:
	return RunStateScript.lives_remaining(get_starting_lives(), failure_count)


## True only in RUNNING with GameState.NORMAL. Used by LevelSimulation and InputManager.
func is_placement_input_allowed() -> bool:
	if run_state != RunStateScript.State.RUNNING:
		return false
	var game_state = _game_state()
	if game_state == null:
		return true
	return game_state.game_state == game_state.NORMAL


func _ready() -> void:
	if _sim == null and get_parent() != null and get_parent().has_method("get"):
		var parent = get_parent()
		if parent is LevelSimulation:
			configure(parent)


func bind_startup(level_simulation) -> void:
	configure(level_simulation)
	if _sim != null and not _sim.startup_ready.is_connected(_on_startup_ready):
		_sim.startup_ready.connect(_on_startup_ready)


func _on_startup_ready() -> void:
	if _autostart_completed:
		return
	if _sim != null and _sim.get("autostart_run") == false:
		var bootstrap := _consume_pending_bootstrap()
		if bootstrap != null:
			start_from_bootstrap(bootstrap)
		return
	start_new_run(RunDefaults.mvp_config())


func is_campaign_run() -> bool:
	return _run_bootstrap != null and _run_bootstrap.is_campaign()


func can_campaign_autosave() -> bool:
	if not is_campaign_run():
		return false
	if _is_starting_or_resetting:
		return false
	if config == null:
		return false
	if (
		run_state == RunStateScript.State.WON
		or run_state == RunStateScript.State.LOST
		or run_state == RunStateScript.State.PRE_RUN
	):
		return false
	return true


func save_campaign_autosave(_reason: String = "") -> bool:
	if not can_campaign_autosave():
		return false
	return CampaignAutosaveStore.save_from_director(self)


func save_campaign_autosave_on_quit() -> bool:
	return save_campaign_autosave("quit")


func clear_campaign_autosave() -> void:
	if is_campaign_run() or CampaignAutosaveStore.has_active_run():
		CampaignAutosaveStore.clear_active_run()


func start_from_bootstrap(bootstrap: RunBootstrap) -> bool:
	if bootstrap == null or not bootstrap.validation_ok:
		push_error("RunDirector: bootstrap failed: %s" % bootstrap.validation_error if bootstrap else "null")
		return false
	_run_bootstrap = bootstrap
	_prepare_map(_run_bootstrap.duplicate_authored_map())
	var resume_data := _consume_pending_resume_snapshot()
	if not resume_data.is_empty():
		if resume_from_snapshot(bootstrap, resume_data):
			return true
		push_warning("RunDirector: campaign resume failed; starting a fresh run")
		CampaignAutosaveStore.clear_active_run()
	bootstrap.apply_phase(0)
	var map_runtime = _map_runtime()
	if map_runtime != null:
		map_runtime.set_active_zones(bootstrap.active_zone_ids)
	return start_new_run(bootstrap.run_config)


## Begins a fresh run: full subsystem reset, starting inventory, and infrastructure.
## Safe only when not already RUNNING after autostart. Does not emit win/loss signals.
func start_new_run(run_config: RunConfig) -> bool:
	if _is_starting_or_resetting:
		return false
	if run_state == RunStateScript.State.RUNNING and _autostart_completed:
		return false
	## Authored starting entities are validated against the full map, not the
	## currently unlocked playable window (unlock can grow during the run).
	var halves: Vector2i = _validation_half_extents()
	var validation: Dictionary = RunConfigValidator.validate(run_config, halves.x, halves.y)
	if not validation.get("ok", false):
		push_error("RunDirector: invalid run config: %s" % validation.get("reason", ""))
		return false
	_reset_and_start_run(run_config, false)
	return true


## Full reset of the current config (new seed except Daily). Increments restart_count.
func restart_run() -> bool:
	if _is_starting_or_resetting:
		return false
	if config == null:
		return false
	_restart_requested = true
	_reset_and_start_run(config.duplicate_config(), true)
	return true


func player_pause() -> void:
	if run_state != RunStateScript.State.RUNNING:
		return
	_player_pause_snapshot = _capture_player_pause_snapshot()
	spawn_paused = true
	if _development_system != null:
		_development_system.paused = true
	_set_run_state(RunStateScript.State.PAUSED)
	_sim.set_simulation_paused(true, "player_pause")


func player_resume() -> void:
	if run_state != RunStateScript.State.PAUSED or _player_pause_snapshot == null:
		return
	_restore_player_pause_snapshot(_player_pause_snapshot)
	_player_pause_snapshot = null
	spawn_paused = false
	if _development_system != null:
		_development_system.paused = false
	_set_run_state(RunStateScript.State.RUNNING)


func advance(delta: float) -> void:
	if _is_starting_or_resetting:
		return
	if run_state == RunStateScript.State.WON or run_state == RunStateScript.State.LOST:
		return
	if run_state == RunStateScript.State.PRE_RUN:
		return
	total_elapsed += delta
	summary.elapsed_time = total_elapsed
	var active_count: int = _active_sink_count()
	if active_count > _peak_active_sinks:
		_peak_active_sinks = active_count
		summary.peak_active_sinks = _peak_active_sinks
	if run_state == RunStateScript.State.RUNNING and not spawn_paused:
		phase_elapsed += delta
		_advance_sink_development(delta)
		_advance_initial_sink_spawns(delta)
		_try_advance_phase()
		_advance_spawn_timer(delta)
	_emit_summary()


func to_dictionary() -> Dictionary:
	return RunSerialization.to_dictionary(self)


func load_from_dictionary(data: Dictionary) -> bool:
	var result: Dictionary = RunSerialization.load_into(self, data)
	return result.get("ok", false)


func _reset_and_start_run(run_config: RunConfig, is_restart: bool) -> void:
	_is_starting_or_resetting = true
	spawn_paused = true
	_set_run_state(RunStateScript.State.PRE_RUN)
	_block_run_input()
	_disconnect_run_signals()
	_prepare_run_visual_reset()
	_reset_subsystems()
	if is_restart:
		summary.restart_count += 1
	config = run_config.duplicate_config()
	if is_restart:
		## Daily challenges stay deterministic. Ordinary restarts keep a new seed.
		if _run_bootstrap != null and _run_bootstrap.is_daily():
			config.run_seed = maxi(1, _run_bootstrap.authored_run_seed)
		else:
			config.run_seed = _generate_restart_seed()
	elif _run_bootstrap != null and _run_bootstrap.is_daily():
		config.run_seed = maxi(1, _run_bootstrap.authored_run_seed)
	elif config.run_seed <= 0:
		config.run_seed = RunConfig.generate_fresh_seed()
	_apply_sink_tier_config()
	_apply_sink_run_timing()
	_resolve_final_cycle_index()
	_free_play_config = _resolve_free_play_config()
	_scaled_spawn_phase_cache = null
	_scaled_spawn_phase_cycle = -1
	_peak_active_sinks = 0
	rng.seed = config.run_seed
	if _sim != null and _sim.sinks != null:
		_sim.sinks.random.set_seed(config.run_seed)
	refresh_spawn_grid_bounds()
	_connect_grid_expansion_listener()
	var preserved_restarts: int = summary.restart_count
	summary = RunSummary.new()
	summary.restart_count = preserved_restarts
	failure_count = 0
	counted_failure_keys.clear()
	_counted_delivery_request_ids.clear()
	phase_index = 0
	phase_elapsed = 0.0
	total_elapsed = 0.0
	_spawn_system.reset_schedule()
	pending_run_end = -1
	_player_pause_snapshot = null
	_run_generation += 1
	if _run_bootstrap != null:
		var fresh_map = _run_bootstrap.duplicate_authored_map()
		if fresh_map != null:
			_prepare_map(fresh_map)
	_development_system.reset_for_run(_run_generation)
	_reward_prior_run_state = RunStateScript.State.RUNNING
	_sim.upgrade_service.reset_for_run()
	_sim.upgrade_service.state.run_seed = config.run_seed
	if _run_bootstrap != null:
		_sim.upgrade_service.set_campaign_allowed_upgrades(_run_bootstrap.allowed_upgrade_ids)
	else:
		_sim.upgrade_service.clear_campaign_state()
	# Starting inventory is granted exactly once per fresh run, never on load_from_dictionary.
	_sim.upgrade_service.set_starting_inventory(
		config.starting_standard_wire,
		config.starting_power_line_count,
	)
	_sim.upgrade_service.apply_starting_token_inventory(config)
	if _sim.progression_system != null:
		_sim.progression_system.super_rewards_enabled = config.super_rewards_enabled
		if config.star_3_score > 0:
			_sim.progression_system.set_campaign_star_thresholds(
				config.star_1_score,
				config.star_2_score,
				config.star_3_score,
			)
		else:
			_sim.progression_system.clear_campaign_star_thresholds()
	_place_starting_infrastructure()
	_place_starting_power_lines()
	spawn_initial_sinks()
	_apply_bootstrap_phase(phase_index)
	_connect_run_signals()
	start_recurring_sink_spawns()
	spawn_paused = true
	_autostart_completed = true
	_is_starting_or_resetting = false
	_restart_requested = false
	_set_run_state(RunStateScript.State.PRE_RUN)
	if _sim != null and _sim.has_method("set_simulation_paused"):
		_sim.set_simulation_paused(true, "pre_run_tutorials")
	if is_campaign_run():
		CampaignAutosaveStore.clear_active_run()
	_emit_summary()
	_offer_contextual_tutorials()


func _offer_contextual_tutorials() -> void:
	TutorialServiceScript.offer_for_run(
		_campaign_level_id_for_tutorials(),
		_tutorial_offer_context(),
		Callable(self, "_begin_gameplay_after_tutorials"),
	)


func _begin_gameplay_after_tutorials() -> void:
	if run_state != RunStateScript.State.PRE_RUN:
		return
	if _is_starting_or_resetting:
		return
	spawn_paused = false
	_set_run_state(RunStateScript.State.RUNNING)
	var game_state = _game_state()
	if game_state != null:
		game_state.game_state = game_state.NORMAL
	if _sim != null and _sim.has_method("set_simulation_paused"):
		_sim.set_simulation_paused(false, "run_start")
	if _sim != null and _sim.has_method("apply_game_speed_on_run_start"):
		_sim.apply_game_speed_on_run_start()
	if _sim != null and _sim.sinks != null:
		_sim.sinks.set_run_grace_active(true)
	_emit_summary()


func _tutorial_offer_context() -> Dictionary:
	var map = null
	if _run_bootstrap != null:
		map = _run_bootstrap.map_definition
	var has_zones := false
	var has_gfz := false
	var has_expansion := false
	if map != null:
		has_zones = not map.tier_zone_cells.is_empty() or bool(map.spawn_requires_placed_zone)
		has_gfz = not map.generator_free_zone_cells.is_empty()
		has_expansion = (
			map.starting_grid_half_extents.x >= 0
			and not map.grid_unlock_half_extent_steps.is_empty()
		)
	var has_transformers := false
	var has_universal := false
	var has_power_lines := false
	var has_coloured := false
	if config != null:
		has_power_lines = config.starting_power_line_count > 0
		has_transformers = (
			config.starting_step_up_transformer_tokens > 0
			or config.starting_step_down_transformer_tokens > 0
			or not config.starting_transformers.is_empty()
		)
		has_universal = config.starting_universal_generator_tokens > 0
		has_zones = has_zones or (
			config.starting_zone_tokens_t1 > 0
			or config.starting_zone_tokens_t2 > 0
			or config.starting_zone_tokens_t3 > 0
			or config.starting_zone_tokens_t4 > 0
			or config.starting_zone_tokens_t5 > 0
			or bool(config.spawn_requires_placed_zone)
		)
		has_coloured = (
			config.starting_generator_tokens_t2 > 0
			or config.starting_generator_tokens_t3 > 0
			or config.starting_generator_tokens_t4 > 0
			or config.starting_generator_tokens_t5 > 0
		)
	if _run_bootstrap != null and _run_bootstrap.level_definition != null:
		for entity in _run_bootstrap.level_definition.starting_entities:
			if entity == null:
				continue
			if entity.entity_type == StartingEntityPlacementScript.EntityType.TRANSFORMER:
				has_transformers = true
			if bool(entity.is_universal):
				has_universal = true
			if entity.entity_type == StartingEntityPlacementScript.EntityType.GENERATOR and int(entity.tier) >= 2:
				has_coloured = true
	return {
		"has_power_lines": has_power_lines,
		"has_zones": has_zones,
		"has_transformers": has_transformers,
		"has_universal_generator": has_universal,
		"has_grid_expansion": has_expansion,
		"has_generator_free_zone": has_gfz,
		"has_coloured_generators": has_coloured,
	}


func _campaign_level_id_for_tutorials() -> StringName:
	if _run_bootstrap != null and _run_bootstrap.level_definition != null:
		return _run_bootstrap.level_definition.level_id
	if config != null and not String(config.campaign_level_id).is_empty():
		return StringName(config.campaign_level_id)
	return &""


func _resolve_final_cycle_index() -> void:
	_final_cycle_index = -1
	var library = RewardProgressionConfig.build_library()
	for i in range(library.cycles.size()):
		var cycle = library.cycles[i]
		if cycle != null and cycle.cycle_id == config.final_progression_cycle_id:
			_final_cycle_index = i
			break


func spawn_initial_sinks() -> void:
	_initial_sinks_complete = false
	_initial_sink_spawn_remaining = 0
	_initial_sink_spawn_timer = 0.0
	if config == null:
		_initial_sinks_complete = true
		return
	var configured_count: int = config.starting_sinks.size()
	var target_count: int = maxi(0, config.initial_sink_count)
	if target_count <= configured_count:
		_initial_sinks_complete = true
		return
	_initial_sink_spawn_remaining = target_count - configured_count
	_initial_sink_spawn_timer = maxf(0.0, config.initial_sink_spawn_delay)
	if _initial_sink_spawn_remaining <= 0:
		_initial_sinks_complete = true
	else:
		_ensure_queued_sink_tier()


func start_recurring_sink_spawns() -> void:
	_schedule_next_spawn()
	_ensure_queued_sink_tier()


func _advance_initial_sink_spawns(delta: float) -> void:
	if _initial_sinks_complete or _initial_sink_spawn_remaining <= 0:
		return
	if run_state != RunStateScript.State.RUNNING or spawn_paused:
		return
	_initial_sink_spawn_timer -= delta
	if _initial_sink_spawn_timer > 0.0:
		return
	if not _try_begin_dynamic_sink(_current_spawn_phase()):
		_initial_sink_spawn_timer = maxf(0.1, config.spawn_retry_delay if config != null else 0.25)
		return
	_on_queued_sink_spawned(false)
	_initial_sink_spawn_remaining -= 1
	if _initial_sink_spawn_remaining <= 0:
		_initial_sinks_complete = true
		_initial_sink_spawn_timer = 0.0
	else:
		_initial_sink_spawn_timer = maxf(0.0, config.initial_sink_spawn_delay if config != null else 0.25)


func _place_starting_infrastructure() -> void:
	## Instantiates authored starting scenes onto GridManager. Placement validation
	## lives on RunConfigValidator; no other system owns this scene wiring.
	var grid = _grid_manager()
	if grid == null:
		return
	if not config.starting_generators.is_empty():
		for gen_config in config.starting_generators:
			if gen_config == null:
				continue
			var generator = PowerSourceScene.instantiate()
			generator.configure_generator_visual(gen_config.is_universal, gen_config.tier)
			generator.production_slot_count = 1
			grid.add_entity(gen_config.get_cell(), generator)
	elif config.has_starting_generator:
		var gen_cell: Vector3i = config.get_starting_generator_cell()
		var generator = PowerSourceScene.instantiate()
		generator.configure_generator_visual(true, 0)
		generator.production_slot_count = 1
		grid.add_entity(gen_cell, generator)
	# Starting sinks count toward active_sink_cap but not dynamic_sinks_spawned.
	summary.starting_sink_count = config.starting_sinks.size()
	for sink_config in config.starting_sinks:
		if sink_config == null:
			continue
		var sink = PowerSinkScene.instantiate()
		sink.set_tier(sink_config.tier)
		sink.is_starting_sink = true
		sink.configured_initial_powered_duration = sink_config.initial_powered_duration
		sink.configured_initial_request_deadline = sink_config.initial_request_deadline
		sink.configured_initial_demand_delay = sink_config.initial_demand_delay
		grid.add_entity(sink_config.get_cell(), sink)
	for tx_config in config.starting_transformers:
		if tx_config == null:
			continue
		var transformer = TransformerScene.instantiate()
		if tx_config.is_step_up():
			transformer.configure_generic_step_up()
		else:
			transformer.configure_generic_step_down()
		transformer.is_fixed_infrastructure = tx_config.is_fixed
		grid.add_entity(tx_config.get_cell(), transformer)
	_apply_authored_map_zones()
	if _sim != null and _sim.has_method("reapply_infrastructure_zones"):
		_sim.reapply_infrastructure_zones()


func _place_starting_power_lines() -> void:
	if _sim == null or _sim.placement == null or config == null:
		return
	for link in config.starting_power_line_links:
		var from_cell := Vector3i(link.x, link.y, 0)
		var to_cell := Vector3i(link.z, link.w, 0)
		var result = _sim.placement.place_authored_power_line(from_cell, to_cell)
		if result == null or not result.ok:
			push_error(
				"Starting power line failed %s -> %s: %s"
				% [str(from_cell), str(to_cell), result.message if result != null else "no result"]
			)


func _apply_authored_map_zones() -> void:
	if _run_bootstrap == null or _sim == null or _sim.zone_placement == null:
		return
	var map_def = _run_bootstrap.map_definition
	if map_def == null:
		return
	_sim.zone_placement.apply_authored_map_zones(map_def)


func refresh_spawn_grid_bounds() -> void:
	if _sim == null or config == null:
		return
	var halves: Vector2i = _grid_half_extents()
	_spawn_system.configure(_sim, config, halves.x, halves.y)
	if _development_system != null:
		_development_system.configure(_sim, config, halves.x, halves.y)


func _connect_grid_expansion_listener() -> void:
	var grid = _grid_manager()
	if grid == null:
		return
	if not grid.field_expanded.is_connected(_on_grid_field_expanded):
		grid.field_expanded.connect(_on_grid_field_expanded)
	var map_runtime = _map_runtime()
	if map_runtime != null and not map_runtime.region_unlocked.is_connected(_on_grid_field_expanded):
		map_runtime.region_unlocked.connect(_on_grid_field_expanded)


func _on_grid_field_expanded(_new_draw_range: Vector2i) -> void:
	refresh_spawn_grid_bounds()


func _grid_half_extents() -> Vector2i:
	var grid = _grid_manager()
	if grid != null and grid.has_method("get_half_extents"):
		return grid.get_half_extents()
	return Vector2i(5, 3)


func _validation_half_extents() -> Vector2i:
	var map_runtime = _map_runtime()
	if map_runtime != null and map_runtime.get("active") and map_runtime.has_method("get_maximum_half_extents"):
		var max_half: Vector2i = map_runtime.get_maximum_half_extents()
		if max_half.x > 0 and max_half.y > 0:
			return max_half
	var grid = _grid_manager()
	if grid != null and grid.has_method("get_maximum_half_extents"):
		var grid_max: Vector2i = grid.get_maximum_half_extents()
		if grid_max.x > 0 and grid_max.y > 0:
			return grid_max
	return _grid_half_extents()


func _active_sink_count() -> int:
	if _sim == null or _sim.sinks == null:
		return 0
	return _sim.sinks.get_non_failed_sink_count()


func _effective_active_sink_cap(phase: SpawnPhaseConfig) -> int:
	if phase.continuous_sink_spawning:
		return EMERGENCY_ACTIVE_SINK_CAP
	return phase.active_sink_cap


func _spawn_phase_index() -> int:
	if config == null or config.phases.is_empty():
		return -1
	return clampi(phase_index, 0, config.phases.size() - 1)


func _current_spawn_phase() -> SpawnPhaseConfig:
	var index: int = _spawn_phase_index()
	if index < 0:
		return null
	return _get_effective_spawn_phase(config.phases[index])


func _get_effective_spawn_phase(base_phase: SpawnPhaseConfig) -> SpawnPhaseConfig:
	if base_phase == null:
		return null
	if _run_bootstrap == null or not _run_bootstrap.allows_endless_difficulty_scaling():
		return base_phase
	if _free_play_config == null:
		return base_phase
	if config == null or config.phases.is_empty():
		return base_phase
	if phase_index < config.phases.size() - 1:
		return base_phase
	var cycle_index: int = 0
	if _sim != null and _sim.progression_system != null:
		cycle_index = _sim.progression_system.current_cycle_index
	if _scaled_spawn_phase_cache != null and _scaled_spawn_phase_cycle == cycle_index:
		return _scaled_spawn_phase_cache
	_scaled_spawn_phase_cycle = cycle_index
	_scaled_spawn_phase_cache = FreePlayEndlessScaling.apply_to_phase(
		base_phase,
		cycle_index,
		_free_play_config,
	)
	return _scaled_spawn_phase_cache


func _advance_spawn_timer(delta: float) -> void:
	if run_state != RunStateScript.State.RUNNING or spawn_paused:
		return
	var phase: SpawnPhaseConfig = _current_spawn_phase()
	if phase == null:
		return
	if spawn_retry_in > 0.0:
		spawn_retry_in -= delta
		if spawn_retry_in > 0.0:
			return
		_try_spawn_or_defer(phase)
		return
	if next_spawn_in > 0.0:
		next_spawn_in -= delta
		if next_spawn_in > 0.0:
			return
	_try_spawn_or_defer(phase)


func _try_spawn_or_defer(phase: SpawnPhaseConfig) -> void:
	_ensure_queued_sink_tier()
	if _active_sink_count() >= _effective_active_sink_cap(phase):
		_schedule_spawn_retry()
		return
	_try_spawn_queued_sink(phase)


func _schedule_spawn_retry() -> void:
	var delay: float = -1.0
	if config != null:
		delay = config.spawn_retry_delay
	_spawn_system.schedule_retry(delay)


func _schedule_next_spawn() -> void:
	_spawn_system.schedule_next(
		_current_spawn_phase(),
		rng,
		_uses_standard_spawn_interval_curve(),
	)


func _ensure_queued_sink_tier() -> void:
	_spawn_system.ensure_queued_tier(_current_spawn_phase(), rng)


func _try_spawn_queued_sink(phase: SpawnPhaseConfig) -> void:
	if not _try_begin_dynamic_sink(phase):
		_schedule_spawn_retry()
		return
	_on_queued_sink_spawned(true)


func _on_queued_sink_spawned(schedule_next_interval: bool) -> void:
	_spawn_system.consume_queued_tier()
	if schedule_next_interval:
		_schedule_next_spawn()
	else:
		_ensure_queued_sink_tier()


## Type-only preview of the next sink. Does not include spawn cell or visual level.
func get_next_sink_preview() -> Dictionary:
	var remaining: float = next_spawn_in
	var interval: float = _spawn_system.scheduled_interval
	if spawn_retry_in > 0.0:
		remaining = spawn_retry_in
		interval = _spawn_system.retry_interval
	elif not _initial_sinks_complete and _initial_sink_spawn_remaining > 0:
		remaining = _initial_sink_spawn_timer
		if config != null:
			interval = maxf(0.001, config.initial_sink_spawn_delay)
		else:
			interval = maxf(0.001, remaining)
	remaining = maxf(0.0, remaining)
	var fill: float = 0.0
	if interval > 0.0:
		fill = clampf(remaining / interval, 0.0, 1.0)
	return {
		"tier": _spawn_system.queued_sink_tier,
		"remaining": remaining,
		"interval": interval,
		"fill": fill,
		"revision": _spawn_system.queued_sink_revision,
	}


func _uses_standard_spawn_interval_curve() -> bool:
	## Campaign (and any non-Free-Play/Daily run) uses GameBalance.sink_spawn_intervals.
	## Free Play and Daily keep their own phase / endless-scaling intervals.
	if is_free_play_run() or is_daily_run():
		return false
	return true


func _try_begin_dynamic_sink(phase: SpawnPhaseConfig) -> bool:
	if phase == null or _spawn_system == null:
		return false
	_spawn_system.ensure_queued_tier(phase, rng)
	var extra_blocked: Dictionary = {}
	if _development_system != null:
		extra_blocked = _development_system.get_reserved_cells()
	var spawn_result: Dictionary = _spawn_system.try_spawn_dynamic_sink(
		phase,
		rng,
		{},
		extra_blocked,
	)
	if not spawn_result.get("ok", false):
		return false
	if _development_system == null:
		return false
	var attempts: Array = spawn_result.get("attempts", [])
	if attempts.is_empty():
		attempts = [spawn_result]
	for attempt in attempts:
		var development_id: int = _development_system.begin_sink_development(
			attempt.get("cell", Vector3i.ZERO),
			int(spawn_result.get("tier", 1)),
			-1.0,
			bool(attempt.get("allow_path_break", false)),
		)
		if development_id >= 0:
			return true
	return false


func _try_advance_phase() -> void:
	if config == null:
		return
	# Only the immediate next phase is evaluated; phases cannot be skipped in one tick.
	var next_index: int = phase_index + 1
	if next_index >= config.phases.size():
		return
	var next_phase: SpawnPhaseConfig = config.phases[next_index]
	if phase_elapsed < next_phase.min_duration:
		return
	if not _phase_trigger_met(next_phase):
		return
	var old_index: int = phase_index
	phase_index = next_index
	phase_elapsed = 0.0
	summary.final_phase = phase_index
	_apply_bootstrap_phase(phase_index)
	_sync_sink_phase_multipliers()
	phase_changed.emit(old_index, phase_index)
	if not _uses_standard_spawn_interval_curve():
		_schedule_next_spawn()
	save_campaign_autosave("phase")


func _phase_trigger_met(phase: SpawnPhaseConfig) -> bool:
	match phase.trigger_type:
		SpawnPhaseConfig.TriggerType.IMMEDIATE:
			return true
		SpawnPhaseConfig.TriggerType.PROGRESS:
			if _sim == null or _sim.progression_system == null:
				return false
			return _sim.progression_system.total_progress >= phase.progress_threshold
		SpawnPhaseConfig.TriggerType.CYCLE_INDEX:
			if _sim == null or _sim.progression_system == null:
				return false
			return _sim.progression_system.current_cycle_index >= phase.cycle_index_threshold
	return false


func catch_up_phases_after_load() -> void:
	while true:
		var next_index: int = phase_index + 1
		if next_index >= config.phases.size():
			break
		if not _phase_trigger_met(config.phases[next_index]):
			break
		phase_index = next_index
		phase_elapsed = 0.0
	_sync_sink_phase_multipliers()


func _on_sink_failed(_sink_node_id: int, _request_id: int) -> void:
	_sync_failure_count()
	if config != null and config.unlimited_lives:
		_emit_summary()
		return
	if failure_count >= config.starting_lives:
		if run_state == RunStateScript.State.REWARD_SELECT:
			pending_run_end = RunStateScript.State.LOST
		else:
			_trigger_loss()
	_emit_summary()


func _advance_sink_development(delta: float) -> void:
	if _development_system == null:
		return
	_development_system.paused = false
	_development_system.advance(delta)


func _on_construction_completed(_development_id: int, cell: Vector3i, tier: int) -> void:
	if _is_starting_or_resetting:
		return
	if not _development_system.is_run_generation_current(_run_generation):
		return
	var grid = _grid_manager()
	if grid == null:
		_retry_unplaced_dynamic_sink(tier)
		return
	var sink = PowerSinkScene.instantiate()
	sink.set_tier(tier)
	sink.awaiting_spawn_activation = true
	sink.prepare_spawn_animation()
	grid.add_entity(cell, sink)
	summary.dynamic_sinks_spawned += 1
	call_deferred("_finalize_spawned_sink", sink)


func _retry_unplaced_dynamic_sink(tier: int) -> void:
	if _spawn_system != null and _spawn_system.queued_sink_tier <= 0 and EnergyTier.is_valid(tier):
		_spawn_system.queued_sink_tier = tier
		_spawn_system.queued_sink_revision += 1
	_schedule_spawn_retry()


func _finalize_spawned_sink(sink) -> void:
	if sink == null or not is_instance_valid(sink):
		return
	var sink_node_id: int = _find_sink_node_id(sink)
	if sink_node_id <= 0:
		return
	if sink.has_method("play_spawn_animation"):
		sink.play_spawn_animation(func() -> void:
			if _sim != null and _sim.sinks != null:
				_sim.sinks.activate_sink_after_spawn(
					sink_node_id,
					config.dynamic_sink_first_request_deadline,
				)
		)
	else:
		_sim.sinks.activate_sink_after_spawn(
			sink_node_id,
			config.dynamic_sink_first_request_deadline,
		)


func _find_sink_node_id(sink) -> int:
	if _sim == null or _sim.binding == null or sink == null:
		return -1
	for sink_node_id in _sim.sinks.get_all_sink_node_ids():
		if _sim.binding.get_entity(sink_node_id) == sink:
			return sink_node_id
	return -1


func _on_delivery_completed(request_id: int, _sink_node_id: int) -> void:
	if request_id > 0:
		if _counted_delivery_request_ids.has(request_id):
			return
		_counted_delivery_request_ids[request_id] = true
	summary.demands_delivered += 1
	_emit_summary()


func _on_reward_ready(_entry) -> void:
	if run_state == RunStateScript.State.PAUSED:
		_reward_prior_run_state = RunStateScript.State.PAUSED
	elif run_state == RunStateScript.State.RUNNING:
		_reward_prior_run_state = RunStateScript.State.RUNNING
	spawn_paused = true
	_set_run_state(RunStateScript.State.REWARD_SELECT)


func _on_reward_resolved(_milestone_key: String, _choice) -> void:
	if _sim == null or _sim.progression_system == null:
		_finish_reward_pause_restore()
		return
	if _sim.progression_system.peek_current_reward_entry() != null:
		return
	_finish_reward_pause_restore()


func _on_super_reward_resolved(cycle_index: int, _milestone_key: String) -> void:
	if _run_bootstrap != null and _run_bootstrap.is_campaign():
		return
	if config == null or not config.has_victory_condition:
		return
	if cycle_index == _final_cycle_index:
		_trigger_win()


## Restores pre-reward run_state after queue empties. WON/LOST bypass RUNNING restore.
func _finish_reward_pause_restore() -> void:
	# Pending loss goes directly to LOST without an intermediate RUNNING frame.
	if pending_run_end == RunStateScript.State.LOST:
		_trigger_loss()
		return
	if pending_run_end == RunStateScript.State.WON:
		_trigger_win()
		return
	if run_state == RunStateScript.State.WON or run_state == RunStateScript.State.LOST:
		return
	var restore_state: int = _reward_prior_run_state
	if restore_state != RunStateScript.State.RUNNING and restore_state != RunStateScript.State.PAUSED:
		restore_state = RunStateScript.State.RUNNING
	spawn_paused = restore_state != RunStateScript.State.RUNNING
	_set_run_state(restore_state)
	if restore_state == RunStateScript.State.RUNNING:
		spawn_paused = false
		if _sim != null and _sim.has_method("set_simulation_paused"):
			_sim.set_simulation_paused(false, "reward_restore")
	var game_state = _game_state()
	if game_state != null and restore_state == RunStateScript.State.RUNNING:
		game_state.game_state = game_state.NORMAL


func _trigger_win() -> void:
	spawn_paused = true
	_set_run_state(RunStateScript.State.WON)
	summary.result = "won"
	summary.final_phase = phase_index
	var progression = _sim.progression_system if _sim != null else null
	if is_campaign_run() and progression != null:
		summary.campaign_score = progression.total_progress
		summary.campaign_stars = progression.campaign_stars_earned
		RunResultRecorder.record_campaign_level_result(
			config,
			summary.campaign_score,
			summary.campaign_stars,
		)
	_sim.set_simulation_paused(true, "won")
	_block_run_input()
	if is_campaign_run():
		CampaignAutosaveStore.clear_active_run()
	win_triggered.emit(summary.to_dictionary())
	_emit_summary()


func can_continue_as_free_play() -> bool:
	if run_state != RunStateScript.State.WON:
		return false
	if _run_bootstrap == null or not _run_bootstrap.is_campaign():
		return false
	return _run_bootstrap.map_definition != null


func continue_as_free_play() -> bool:
	if not can_continue_as_free_play():
		return false
	CampaignAutosaveStore.clear_active_run()
	## Keep the live session; switch mode in place rather than resolving a new RunConfig.
	_run_bootstrap.convert_to_free_play_continuation(config)
	_resolve_final_cycle_index()
	if _sim != null and _sim.upgrade_service != null:
		_sim.upgrade_service.clear_campaign_state()
	var map_runtime = _map_runtime()
	if map_runtime != null:
		map_runtime.set_active_zones([] as Array[StringName])
	pending_run_end = -1
	summary.result = ""
	spawn_paused = false
	spawn_retry_in = 0.0
	if _sim != null and _sim.progression_system != null:
		_sim.progression_system.clear_campaign_star_thresholds()
	_run_generation += 1
	_development_system.reset_for_run(_run_generation)
	_set_run_state(RunStateScript.State.RUNNING)
	_sim.set_simulation_paused(false, "continue_free_play")
	var game_state = _game_state()
	if game_state != null:
		game_state.game_state = game_state.NORMAL
	_emit_summary()
	return true


func _trigger_loss() -> void:
	spawn_paused = true
	_set_run_state(RunStateScript.State.LOST)
	summary.result = "lost"
	summary.final_phase = phase_index
	var progression = _sim.progression_system if _sim != null else null
	RunResultRecorder.record_on_loss(
		summary,
		config,
		_run_bootstrap,
		progression,
		total_elapsed,
		_peak_active_sinks,
		_is_endless_campaign_run(),
	)
	if is_campaign_run():
		CampaignAutosaveStore.clear_active_run()
	_sim.set_simulation_paused(true, "lost")
	_block_run_input()
	loss_triggered.emit(summary.to_dictionary())
	_emit_summary()


func _set_run_state(new_state: int) -> void:
	if run_state == new_state:
		return
	var old_state: int = run_state
	run_state = new_state
	run_state_changed.emit(old_state, new_state)


func _block_run_input() -> void:
	if _sim != null and _sim.upgrade_service != null:
		_sim.upgrade_service.cancel_placement_mode()


func _cancel_placement_modes() -> void:
	if _sim == null:
		return
	if _sim.upgrade_service != null:
		_sim.upgrade_service.cancel_placement_mode()
	if _sim.placement != null and _sim.placement.has_method("reset_for_run"):
		_sim.placement.reset_for_run()
	_clear_input_previews()
	_clear_wire_flow_visuals()


func _prepare_run_visual_reset() -> void:
	_cancel_placement_modes()
	if _sim == null:
		return
	if _sim.has_method("clear_all_runtime_objects"):
		_sim.clear_all_runtime_objects()
		return
	if _sim.packet_system != null:
		_sim.packet_system.reset_for_run()
	if _sim.placement != null and _sim.placement.has_method("clear_all_run_visuals"):
		_sim.placement.clear_all_run_visuals()
	if _sim.has_method("clear_all_runtime_sinks"):
		_sim.clear_all_runtime_sinks()
	var grid = _grid_manager()
	if grid != null:
		grid.clear_infrastructure(_sim)


func _clear_input_previews() -> void:
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		var input_manager = tree.root.get_node_or_null("InputManager")
		if input_manager != null and input_manager.has_method("reset_previews_for_run"):
			input_manager.reset_previews_for_run()


func _clear_wire_flow_visuals() -> void:
	if _sim != null and _sim.has_method("reset_wire_flow_visual"):
		_sim.reset_wire_flow_visual()


func _apply_sink_tier_config() -> void:
	if _sim == null or _sim.sinks == null:
		return
	if config != null and config.sink_tier_config != null:
		_sim.sinks.set_tier_config(config.sink_tier_config)
	else:
		_sim.sinks.set_tier_config(SinkTierConfig.default_config())


func _apply_sink_run_timing() -> void:
	if _sim == null or _sim.sinks == null or config == null:
		return
	var policy := SinkRunTimingPolicy.new()
	policy.starting_sink_grace_period = config.starting_sink_grace_period
	policy.dynamic_sink_initial_powered_duration = config.dynamic_sink_initial_powered_duration
	policy.dynamic_sink_first_request_deadline = config.dynamic_sink_first_request_deadline
	policy.starting_sink_first_request_deadline = config.starting_sink_first_request_deadline
	_sim.sinks.configure_run_timing_policy(policy)
	_sync_sink_phase_multipliers()


func _sync_sink_phase_multipliers() -> void:
	if _sim == null or _sim.sinks == null or config == null:
		return
	var phase: SpawnPhaseConfig = _current_spawn_phase()
	if phase == null:
		_sim.sinks.reset_phase_demand_multipliers()
		return
	_sim.sinks.set_phase_demand_multipliers(
		phase.sink_powered_duration_multiplier,
		phase.request_deadline_multiplier,
	)


## Clears sim state but keeps subsystem Node instances and configure() wiring intact.
func _reset_subsystems() -> void:
	if _sim == null:
		return
	if _sim.packet_system != null:
		_sim.packet_system.reset_for_run()
	if _sim.dispatcher != null:
		_sim.dispatcher.reset_for_run()
	if _sim.generator_system != null:
		_sim.generator_system.reset_for_run()
	if _sim.transformer_system != null:
		_sim.transformer_system.reset_for_run()
	if _sim.sinks != null:
		_sim.sinks.reset_for_run()
	if _sim.generators != null:
		_sim.generators.clear()
	if _sim.transformers != null:
		_sim.transformers.clear()
	if _sim.binding != null:
		_sim.binding.clear_all()
	if _sim.graph != null:
		_sim.graph.clear()
	if _sim.progression_system != null:
		_sim.progression_system.reset_for_run()


func _connect_run_signals() -> void:
	if _sim == null or _signals_connected:
		return
	if not _sim.sinks.sink_failed.is_connected(_on_sink_failed):
		_sim.sinks.sink_failed.connect(_on_sink_failed)
	if not _sim.sinks.delivery_completed.is_connected(_on_delivery_completed):
		_sim.sinks.delivery_completed.connect(_on_delivery_completed)
	if not _sim.progression_system.reward_ready.is_connected(_on_reward_ready):
		_sim.progression_system.reward_ready.connect(_on_reward_ready)
	if not _sim.progression_system.reward_resolved.is_connected(_on_reward_resolved):
		_sim.progression_system.reward_resolved.connect(_on_reward_resolved)
	if not _sim.progression_system.super_reward_resolved.is_connected(_on_super_reward_resolved):
		_sim.progression_system.super_reward_resolved.connect(_on_super_reward_resolved)
	if not _sim.progression_system.progress_changed.is_connected(_on_campaign_progress_changed):
		_sim.progression_system.progress_changed.connect(_on_campaign_progress_changed)
	if not _development_system.construction_completed.is_connected(_on_construction_completed):
		_development_system.construction_completed.connect(_on_construction_completed)
	_signals_connected = true


func _disconnect_run_signals() -> void:
	if _sim == null:
		return
	if _sim.sinks.sink_failed.is_connected(_on_sink_failed):
		_sim.sinks.sink_failed.disconnect(_on_sink_failed)
	if _sim.sinks.delivery_completed.is_connected(_on_delivery_completed):
		_sim.sinks.delivery_completed.disconnect(_on_delivery_completed)
	if _sim.progression_system.reward_ready.is_connected(_on_reward_ready):
		_sim.progression_system.reward_ready.disconnect(_on_reward_ready)
	if _sim.progression_system.reward_resolved.is_connected(_on_reward_resolved):
		_sim.progression_system.reward_resolved.disconnect(_on_reward_resolved)
	if _sim.progression_system.super_reward_resolved.is_connected(_on_super_reward_resolved):
		_sim.progression_system.super_reward_resolved.disconnect(_on_super_reward_resolved)
	if _sim.progression_system.progress_changed.is_connected(_on_campaign_progress_changed):
		_sim.progression_system.progress_changed.disconnect(_on_campaign_progress_changed)
	if _development_system.construction_completed.is_connected(_on_construction_completed):
		_development_system.construction_completed.disconnect(_on_construction_completed)
	_signals_connected = false


func _capture_player_pause_snapshot() -> RunPauseSnapshot:
	var snapshot := RunPauseSnapshot.new()
	snapshot.prior_run_state = run_state
	if _sim.sinks != null:
		snapshot.sink_paused = _sim.sinks.paused
	if _sim.dispatcher != null:
		snapshot.dispatcher_paused = _sim.dispatcher.paused
	if _sim.generator_system != null:
		snapshot.generator_paused = _sim.generator_system.paused
	if _sim.transformer_system != null:
		snapshot.transformer_paused = _sim.transformer_system.paused
	if _sim.packet_system != null:
		snapshot.packet_paused = _sim.packet_system.paused
	snapshot.spawn_paused = spawn_paused
	return snapshot


func _restore_player_pause_snapshot(snapshot: RunPauseSnapshot) -> void:
	if snapshot == null or _sim == null:
		return
	if _sim.sinks != null:
		_sim.sinks.paused = snapshot.sink_paused
	if _sim.dispatcher != null:
		_sim.dispatcher.paused = snapshot.dispatcher_paused
	if _sim.generator_system != null:
		_sim.generator_system.paused = snapshot.generator_paused
	if _sim.transformer_system != null:
		_sim.transformer_system.paused = snapshot.transformer_paused
	if _sim.packet_system != null:
		_sim.packet_system.paused = snapshot.packet_paused
	spawn_paused = snapshot.spawn_paused


func _sync_failure_count() -> void:
	if _sim == null or _sim.sinks == null:
		return
	failure_count = _sim.sinks.get_failure_life_loss()
	summary.sink_failures = failure_count


func _emit_summary() -> void:
	_sync_failure_count()
	if config != null:
		summary.run_seed = config.run_seed
	summary_changed.emit(summary.to_dictionary())


func get_debug_pacing_snapshot() -> Dictionary:
	var requesting: int = 0
	var critical: int = 0
	var failed: int = 0
	var in_transit: int = 0
	var progress: int = 0
	var queue_count: int = 0
	var wire_inventory: int = 0
	if _sim != null:
		if _sim.sinks != null:
			failed = _sim.sinks.get_dead_sink_count()
			in_transit = _sim.sinks.get_in_transit_request_ids().size()
			for sink_id in _sim.sinks.get_all_sink_node_ids():
				var runtime = _sim.sinks.get_runtime_state(sink_id)
				if runtime == null:
					continue
				match runtime.state:
					SinkState.State.REQUESTING:
						requesting += 1
					SinkState.State.CRITICAL:
						critical += 1
		if _sim.progression_system != null:
			progress = _sim.progression_system.total_progress
		if _sim.generator_system != null:
			queue_count = _sim.generator_system.get_ready_release_candidates().size()
		if _sim.upgrade_service != null and _sim.upgrade_service.inventory != null:
			wire_inventory = _sim.upgrade_service.inventory.standard_wire_length
	return {
		"elapsed_time": total_elapsed,
		"progress": progress,
		"phase_index": phase_index,
		"active_sinks": _active_sink_count(),
		"requesting_sinks": requesting,
		"critical_sinks": critical,
		"failed_sinks": failed,
		"packets_in_transit": in_transit,
		"generator_queue_count": queue_count,
		"next_spawn_timer": next_spawn_in,
		"spawn_retry_timer": spawn_retry_in,
		"wire_inventory": wire_inventory,
		"balance_metrics": _debug_balance_metrics(),
	}


func _debug_balance_metrics() -> Dictionary:
	var game_state = _game_state()
	if game_state == null or not game_state.show_debug_ui:
		return {}
	return BalanceMetricsCollector.build_snapshot(_sim, self)


func _grid_manager():
	return get_node_or_null("/root/GridManager")


func _map_runtime():
	return get_node_or_null("/root/MapRuntime")


func _game_state():
	if _sim != null and _sim.has_method("get_game_state"):
		var sim_state = _sim.get_game_state()
		if sim_state != null:
			return sim_state
	if is_inside_tree():
		return get_node_or_null("/root/GameState")
	var tree = Engine.get_main_loop()
	if tree is SceneTree:
		return tree.root.get_node_or_null("/root/GameState")
	return null


func _scene_manager():
	return get_node_or_null("/root/SceneManager")


func _consume_pending_bootstrap() -> RunBootstrap:
	var scene_manager = _scene_manager()
	if scene_manager == null:
		return null
	if scene_manager.has_method("consume_pending_bootstrap"):
		return scene_manager.consume_pending_bootstrap()
	return null


func _consume_pending_resume_snapshot() -> Dictionary:
	var scene_manager = _scene_manager()
	if scene_manager == null or not scene_manager.has_method("consume_pending_campaign_resume"):
		return {}
	if not bool(scene_manager.consume_pending_campaign_resume()):
		return {}
	return CampaignAutosaveStore.load_snapshot()


func resume_from_snapshot(bootstrap: RunBootstrap, data: Dictionary) -> bool:
	if bootstrap == null or not bootstrap.validation_ok or data.is_empty():
		return false
	_is_starting_or_resetting = true
	spawn_paused = true
	_set_run_state(RunStateScript.State.PRE_RUN)
	_block_run_input()
	_disconnect_run_signals()
	_prepare_run_visual_reset()
	_reset_subsystems()
	_run_bootstrap = bootstrap
	config = bootstrap.run_config.duplicate_config()
	_apply_sink_tier_config()
	_apply_sink_run_timing()
	_resolve_final_cycle_index()
	_free_play_config = _resolve_free_play_config()
	_scaled_spawn_phase_cache = null
	_scaled_spawn_phase_cycle = -1
	refresh_spawn_grid_bounds()
	_connect_grid_expansion_listener()
	if not CampaignRunSnapshot.restore(self, data):
		_is_starting_or_resetting = false
		return false
	if _sim != null and _sim.sinks != null:
		_sim.sinks.random.set_seed(config.run_seed)
	_apply_bootstrap_phase(phase_index, false)
	_sync_sink_phase_multipliers()
	if _sim != null and _sim.upgrade_service != null:
		var sim_data: Dictionary = data.get("simulation", {})
		if sim_data.has("upgrade_state"):
			_sim.upgrade_service.load_from_dictionary(sim_data["upgrade_state"])
	_connect_run_signals()
	_autostart_completed = true
	_is_starting_or_resetting = false
	_restart_requested = false
	var restored_state: int = run_state
	if restored_state == RunStateScript.State.PAUSED or restored_state == RunStateScript.State.PRE_RUN:
		restored_state = RunStateScript.State.RUNNING
	if restored_state == RunStateScript.State.REWARD_SELECT:
		spawn_paused = true
		_set_run_state(RunStateScript.State.REWARD_SELECT)
		if _sim != null and _sim.has_method("set_simulation_paused"):
			_sim.set_simulation_paused(true, "resume_reward")
	else:
		spawn_paused = false
		_set_run_state(RunStateScript.State.RUNNING)
		var game_state = _game_state()
		if game_state != null:
			game_state.game_state = game_state.NORMAL
		if _sim != null and _sim.has_method("set_simulation_paused"):
			_sim.set_simulation_paused(false, "campaign_resume")
		if _sim != null and _sim.has_method("apply_game_speed_on_run_start"):
			_sim.apply_game_speed_on_run_start()
	_emit_summary()
	return true


func _prepare_map(map_def) -> void:
	if map_def == null:
		return
	var grid = _grid_manager()
	if grid != null and grid.has_method("apply_map_definition"):
		grid.apply_map_definition(map_def)
	var map_runtime = _map_runtime()
	if map_runtime != null:
		map_runtime.load_map(map_def)
		if config != null and config.grid_fully_open and map_runtime.has_method("unlock_to_maximum"):
			map_runtime.unlock_to_maximum()


func _generate_restart_seed() -> int:
	_restart_seed_counter += 1
	var mixer := RandomNumberGenerator.new()
	mixer.seed = hash(
		"%d:%d:%d:%d"
		% [
			Time.get_ticks_usec(),
			_restart_seed_counter,
			summary.restart_count,
			OS.get_process_id(),
		]
	)
	return mixer.randi() & 0x7fffffff


func _apply_bootstrap_phase(phase_index_value: int, apply_zones: bool = true) -> void:
	if _run_bootstrap == null:
		return
	var clamped_index: int = phase_index_value
	if config != null and not config.phases.is_empty():
		clamped_index = clampi(phase_index_value, 0, config.phases.size() - 1)
	_run_bootstrap.apply_phase(clamped_index)
	var map_runtime = _map_runtime()
	if apply_zones and map_runtime != null:
		map_runtime.set_active_zones(_run_bootstrap.active_zone_ids)
	if _sim != null and _sim.upgrade_service != null:
		_sim.upgrade_service.set_campaign_allowed_upgrades(_run_bootstrap.allowed_upgrade_ids)


func _on_campaign_progress_changed(_old_value: int, _new_value: int) -> void:
	if config == null or not _is_endless_campaign_run():
		return
	if run_state != RunStateScript.State.RUNNING:
		return
	if _sim != null and _sim.progression_system != null:
		_sim.progression_system.refresh_campaign_stars()


func _is_endless_campaign_run() -> bool:
	return (
		_run_bootstrap != null
		and _run_bootstrap.is_campaign()
		and config != null
		and config.star_3_score > 0
	)


func _resolve_free_play_config() -> FreePlayConfig:
	if _run_bootstrap == null or not (_run_bootstrap.is_free_play() or _run_bootstrap.is_daily()):
		return null
	if _run_bootstrap.resolved_free_play_config != null:
		return _run_bootstrap.resolved_free_play_config
	return FreePlayConfigScript.load_default()


func abandon_run_to_menu() -> void:
	save_campaign_autosave_on_quit()
	spawn_paused = true
	_disconnect_run_signals()
	_prepare_run_visual_reset()
	_reset_subsystems()
	var map_runtime = _map_runtime()
	if map_runtime != null:
		map_runtime.clear()
	_run_bootstrap = null
	if _sim != null and _sim.upgrade_service != null:
		_sim.upgrade_service.clear_campaign_state()
	config = null
	failure_count = 0
	phase_index = 0
	pending_run_end = -1
	_set_run_state(RunStateScript.State.PRE_RUN)
	_autostart_completed = false
