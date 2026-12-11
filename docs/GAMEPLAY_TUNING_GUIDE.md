# Gameplay Tuning Guide

Edit **one place** for global numbers: `resources/balance/game_balance.tres` (script: `scripts/balance/game_balance.gd`). Open it in the Godot Inspector; groups match the table below.

Do not search the codebase for duplicate constants. If a value is global, it belongs on `GameBalance`. Explicit level or mode overrides are named `*_override` where that is the run-time field.

| Want to change | Global location | Property | Runtime consumer | Explicit override |
| -------------- | --------------- | -------- | ---------------- | ----------------- |
| Sink spawn interval curve | `game_balance.tres` | `sink_spawn_intervals`, `sink_spawn_interval_floor` | `SinkSpawnIntervalCurve` → campaign `SinkSpawnSystem` | None for campaign. Free Play / Daily: `FreePlayConfig.phase_*_spawn_interval_*` |
| Spawn retry when no cell found | `game_balance.tres` | `spawn_retry_delay` | `RunDirector` via `RunConfig.spawn_retry_delay` | Level/mode may copy a different value onto `RunConfig` |
| Initial sink count / delay | `game_balance.tres` | `initial_sink_count`, `initial_sink_spawn_delay` | `RunDirector` via `RunConfig` | `LevelDefinition.initial_sink_count` / `initial_sink_spawn_delay` |
| Sink visual 1→2→3 energy | `game_balance.tres` | `sink_energy_required_for_upgrade` | `SinkTierConfig` / `SinkSystem` | `resources/run/sink_tier_config.tres` on a run |
| Sink power reserve / powered-by-visual-tier | `game_balance.tres` | `sink_power_reserve_required`, `sink_powered_duration_by_visual_tier` | `SinkTierConfig` | `sink_tier_config.tres` |
| Sink max visual tier / energy per delivery | `game_balance.tres` | `sink_max_visual_tier`, `sink_energy_per_delivery` | `SinkTierConfig` | `sink_tier_config.tres` |
| Sink development animation | `game_balance.tres` | `sink_development_duration` | `SinkDevelopmentSystem` via `RunConfig` | `LevelDefinition.sink_development_duration_override` |
| Sink patience / critical | `game_balance.tres` | `sink_failure_countdown`, `sink_critical_threshold_fraction` | `SinkTimingConfig` → `SinkSystem` | None (global) |
| Base powered duration | `game_balance.tres` | `sink_base_powered_duration` | `SinkTimingConfig.powered_duration` fallback | `RunConfig.dynamic_sink_initial_powered_duration` when ≥ 0 |
| Powered duration by energy colour | `game_balance.tres` | `sink_powered_duration_by_energy_tier` | `SinkPoweredDurationConfig` | None (global) |
| First-request deadlines | `game_balance.tres` | `dynamic_sink_first_request_deadline`, `starting_sink_first_request_deadline` | `RunConfig` → `SinkSystem` | `LevelDefinition` same-named fields; Free Play config |
| Starting sink grace | `game_balance.tres` | `starting_sink_grace_period` | `RunConfig` → starting sink registration | Level/run can copy a different value |
| Failed-sink cleanup delay | `game_balance.tres` | `failed_sink_cleanup_delay` | `RunDirector` via `RunConfig` | Run/level copy |
| Building spacing | `game_balance.tres` | `min_building_distance`, `min_starting_infrastructure_distance` | Placement / `RunConfig` | Run/level copy |
| Score per energy tier | `game_balance.tres` | `power_score_values`, `fallback_score` | `ProgressionSystem` / `GameBalance.get_score_value_for_tier` | Optional `PowerScoreConfig` resource for tests |
| Duration-upgrade score multiplier | `game_balance.tres` | `global_duration_score_bonus_per_level` | `UpgradeModifiers` via `UpgradeBalanceConfig` | None (global) |
| Generator production times | `game_balance.tres` | `generator_t1_base_duration`, `generator_production_time_multiplier_by_tier` | `ProductionTimingConfig` | None (global). Upgrades multiply via `UpgradeModifiers` |
| Packet speeds | `game_balance.tres` | `packet_t1_base_speed`, `packet_speed_multiplier_by_tier` | `PacketMovementConfig` | `RunConfig.packet_speed_multiplier_override` from `LevelDefinition.packet_speed_multiplier_override` |
| Transformer hop timing | `game_balance.tres` | `transformer_base_duration_by_tier` | `TransformerTimingConfig` | None (global). Packet-speed upgrade also speeds transformers |
| Starting lives | `game_balance.tres` | `starting_lives` | `RunConfig.starting_lives` | Campaign: `LevelDefinition.starting_lives` (0 inherits). Free Play: `FreePlaySettings.lives_mode` |
| Starting wire | `game_balance.tres` | `starting_standard_wire_length` | `UpgradeService` / `RunConfig.starting_standard_wire` | Campaign: `LevelDefinition.starting_wire_count`. Free Play: `starting_standard_wire` / map `override_starting_wire` |
| Starting power lines | `game_balance.tres` | `starting_power_line_count` | `RunConfig` → inventory | Level `starting_power_line_count` |
| Upgrade grant amounts | `game_balance.tres` | `standard_wire_bundle_amount`, `power_line_bundle_amount`, `*_tokens_per_reward`, zone/infra grants | `UpgradeApplicationService` via `UpgradeBalanceConfig` | None (global) |
| Local / global upgrade strengths | `game_balance.tres` | `local_production_speed_bonus`, `max_local_speed_tokens_per_building`, `global_*_bonus_per_level`, `universal_generator_duration_multiplier` | `UpgradeModifiers` | None (global) |
| Reward candidate weights | `game_balance.tres` | `minor_tier_*`, `major_generator_*`, `*_sink_weight`, `minority_baseline_chance` | `RewardWeightConfig` / `RewardGenerator` | None (global) |
| Minor cadence / costs | `game_balance.tres` | `minor_reward_costs`, `minors_per_cycle` | `RewardProgressionConfig` | None (global); later minors extend the array pattern in that script |
| Major / Super cadence | `game_balance.tres` | `majors_per_super`, `authored_cycle_count` | `RewardProgressionConfig` | `LevelDefinition.super_rewards_enabled` can disable Super |
| Power-line range | `game_balance.tres` | `power_line_max_range_cells` | `PlacementController` via `apply_to_placement` | None (global) |
| Critical sink shake | `game_balance.tres` | `critical_shake_strength`, `critical_shake_interval` | `PowerSink` | None (global) |
| Carousel input cooldown | `game_balance.tres` | `carousel_input_cooldown` | `LevelCarousel` | None (global) |
| Menu camera/card motion | `game_balance.tres` | `menu_transition_speed`, `card_expand_duration` | `MenuTransitionController` | Scene export defaults match these values |
| Star thresholds | Level preset | `star_1_score` … `star_3_score` | `RunConfig` / pause HUD | Level only |
| Spawn pressure (active cap) | Level phase / Free Play | `maximum_active_sinks` / `phase_*_active_sink_cap` | `RunDirector` | Level or Free Play |
| Map geometry | Map preset | cells, obstacles, terrain | `MapRuntime` | Level / map |

Curve logic (not a raw Inspector number) stays in:

- `scripts/progression/reward_progression_config.gd` — how listed minor costs extend after the Inspector array
- `scripts/run/sink_spawn_interval_curve.gd` — reads `GameBalance` spawn intervals
- `scripts/run/free_play_endless_scaling.gd` — how Free Play caps/intervals grow after the last tier phase

### Global vs level-specific

**Global (`GameBalance`)** — production times, packet speeds, transformer hops, score-per-tier, upgrade magnitudes, sink failure patience, development 1→2→3 energy, default lives/wire, campaign spawn-interval curve.

**Level-specific (`LevelDefinition` / map preset)** — layout, starting buildings, star scores, this level’s spawn phases, this level’s starting inventory, this level’s lives if they should differ from the global default.

**Mode-specific** — Free Play and Daily Challenge keep their own spawn pressure and endless scaling. Changing `GameBalance` spawn intervals does not retune Free Play.

When adding a new campaign level, copy pacing from a neighbour preset. Only put a number on the level when that level should **not** follow `GameBalance`.

### How configuration resolves

```text
Global GameBalance
        ↓
optional level / mode override
        ↓
resolved RunConfig
        ↓
runtime system  (RunDirector, sinks, packets, upgrades, …)
```

`RunConfig` is the snapshot for one run. Changing hearts remaining, score, inventory, or elapsed time during play does **not** edit `RunConfig`. Restart rebuilds session state from that snapshot.

| Tuning | Global file | Optional override | Resolved field | Runtime |
| ------ | ----------- | ----------------- | -------------- | ------- |
| Lives | `resources/balance/game_balance.tres` → `starting_lives` | Campaign: `LevelDefinition.starting_lives` (0 = inherit). Free Play: `FreePlaySettings.lives_mode` | `RunConfig.starting_lives` | `RunDirector.failure_count` vs starting lives (HUD hearts) |
| Wire | `game_balance.tres` → `starting_standard_wire_length` | Campaign: `LevelDefinition.starting_wire_count` (0 = inherit). Free Play: `FreePlayConfig.starting_standard_wire` / map `override_starting_wire` | `RunConfig.starting_standard_wire` | `UpgradeService` inventory |
| Packet speed | `game_balance.tres` → `packet_t1_base_speed`, `packet_speed_multiplier_by_tier` | `LevelDefinition.packet_speed_multiplier_override` (1.0 = no extra scale) | `RunConfig.packet_speed_multiplier_override` | `PacketMovementConfig` × run multiplier |
| Spawn pacing | `game_balance.tres` → `sink_spawn_intervals` (campaign only) | None on campaign levels. Free Play / Daily: `FreePlayConfig.phase_*_spawn_interval_*` | Campaign: curve index in `SinkSpawnSystem`. Free Play / Daily: `SpawnPhaseConfig.spawn_interval_min/max` | `SinkSpawnSystem` |
| Sink development | `game_balance.tres` → `sink_development_duration` | `LevelDefinition.sink_development_duration_override` (−1 = inherit) | `RunConfig.sink_development_duration` | `SinkDevelopmentSystem` |
| Scoring | `game_balance.tres` → `power_score_values` | Campaign stars: `LevelDefinition.star_1_score` … `star_3_score` | Stars on `RunConfig`; per-delivery score stays on `GameBalance` | `ProgressionSystem` |

**What to edit**

- Change every campaign run that does not set an override: `resources/balance/game_balance.tres`.
- Change one campaign level: that level’s preset under `scripts/level/presets/`.
- Change Free Play / Daily defaults: `resources/run/free_play_config.tres` (and player settings on the Free Play setup screen). Daily uses the same resolver with a fixed seed.

### Where to tune Free Play and Daily

| Want to change | Edit |
| -------------- | ---- |
| Global campaign numbers (spawn curve, packet speed, default lives, score, upgrades) | `resources/balance/game_balance.tres` |
| Free Play mode defaults (lives options, starting wire, spawn intervals, active-sink caps, endless scaling) | `resources/run/free_play_config.tres` (`scripts/run/free_play_config.gd`) |
| Free Play map pool / display names / preview | `scripts/map/map_catalog.gd` (`available_in_free_play`, campaign registration, Free Play-only maps) |
| Map geometry | `scripts/map/presets/map_<id>.gd` via `MapPresets` |
| Per-map Free Play exceptions | None on catalog maps today. Daily may set `FreePlayMapConfig.override_starting_wire` when resolving a challenge. Lives are player/Daily settings, not map overrides. |
| Player-selected Free Play settings (demand, resources, lives, grid, map) | Free Play setup screen → `FreePlaySettings` |
| Daily pressure / seed / map template | `scripts/run/daily_challenge_generator.gd` templates, then `FreePlayRunResolver` + `free_play_config.tres` |

Flow: map id → `MapCatalog` → `FreePlayMapConfig` → `FreePlayRunResolver` → `RunConfig`.

### Spawn pacing

**Campaign** — edit `resources/balance/game_balance.tres`: `sink_spawn_intervals` (seconds between the 1st, 2nd, … dynamic spawn) and `sink_spawn_interval_floor` (after the array). Consumed by `SinkSpawnIntervalCurve` → `SinkSpawnSystem`. There is no per-level spawn-cadence override.

**One campaign level** — you cannot change spawn cadence on a level. Change when a phase starts with `"begins_at"` (score). Change what that phase spawns with `"zones"`, `"t1"`…`"t5"`, `"upgrades"`, `"powered_mult"`, `"deadline_mult"`.

**Free Play** — `resources/run/free_play_config.tres`: `phase_1_spawn_interval_min` / `_max` through `phase_5_*`, plus `endless_spawn_interval_reduction` and `endless_spawn_interval_*_floor`. Demand presets in Free Play settings scale those values. Does not use `GameBalance.sink_spawn_intervals`.

**Daily Challenge** — same Free Play config path, resolved through `FreePlayRunResolver` with the challenge’s demand preset and seed. Also independent of the campaign curve.

**Phase start vs spawn cadence** — `"begins_at"` / `begins_at_progress` is when the phase’s zones, tiers, and multipliers apply. It is compared to `ProgressionSystem.total_progress` (score). Spawn wait times in campaign come only from the GameBalance curve index.

### Editing a campaign level

Open **one level file** and **one map file**. Do not start in the registry.

Lookup only:

- Campaign list / ID: `scripts/level/level_presets.gd` (`all_levels()`, `get_by_id()`)
- Map ID used by Free Play / Daily / previews: `scripts/map/map_catalog.gd` (identity/pool). Geometry factory: `scripts/map/map_presets.gd`.
- Resolved run snapshot: `LevelRunBuilder.build_run_config()` → `RunConfig`

Campaign spawn **timing** is only `GameBalance.sink_spawn_intervals` / `sink_spawn_interval_floor`. Levels do not author spawn cadence. Phase `"begins_at"` is a **score/progress threshold** (`LevelPhaseDefinition.begins_at_progress` → `SpawnPhaseConfig.progress_threshold`), not spawn timing. Phase fields that apply in campaign: zone lists, tier weights, `begins_at`, powered/deadline multipliers, upgrade pool.

Omit a level field to inherit GameBalance (`starting_lives` 0, `starting_wire_count` 0, negative sink timing / development).

#### Normal level: First Connections (level 1)

| Want to change | File | Where |
| -------------- | ---- | ----- |
| Map shape / starting unlocked size | `scripts/map/presets/map_small_open.gd` | `grid_width` / `grid_height`; `default_five_stage_expansion(..., Vector2i(5, 3))` |
| River layout | same map file | none on this map (open land) |
| Sink spawn zones | same map file | `full_playable_zone(&"all", ...)` |
| Starting entities | `scripts/level/presets/level_first_connection.gd` | `starting_entities` |
| Starting wire / tokens | same level file | `starting_wire_count`, `starting_generator_tokens_t1` |
| Lives | same level file, or omit | `starting_lives` (0 = `GameBalance.starting_lives`) |
| Sink spawn pacing | `resources/balance/game_balance.tres` | `sink_spawn_intervals`, `sink_spawn_interval_floor` (every campaign level) |
| Phase start threshold | same level file | phase `"begins_at"` (score / `total_progress`, not spawn cadence) |
| Sink development | same level file, or omit | `sink_development_duration_override` (−1 = GameBalance) |
| Packet speed multiplier | same level file | `packet_speed_multiplier_override` (1.0 = no extra scale) |
| Star scores | same level file | `star_1_score` … `star_3_score` |
| Progression / rewards | same level file | `super_rewards_enabled`; each phase `"upgrades"` (here `level1_upgrades()`) |
| Expansion stages | map file | `default_five_stage_expansion` start half-extents |
| Special rules | level file, bottom comment | no starting generator; 35s starting-sink deadline; Super off |

Map ID is `small_open` because Free Play reuses this geography. The level file preloads `map_small_open.gd`.

#### Special-mechanic level: Converter Ring (level 10)

| Want to change | File | Where |
| -------------- | ---- | ----- |
| Map shape / moat | `scripts/map/presets/map_converter_ring.gd` | `grid_*`, `ring_radius`, `river_cells`, `gate_cells` land gaps |
| River / ring layout | same map file | the moat loops; gate cells stay land |
| Sink spawn zones | same map file | `inner` / `outer` |
| Starting entities **including the four fixed gates** | `scripts/level/presets/level_converter_ring.gd` | `starting_entities` — `fixed_step_up_transformer(...)` |
| Starting wire / transformer tokens | same level file | `starting_wire_count`, `starting_step_up_transformer_tokens`, `starting_step_down_transformer_tokens` |
| Lives | omit unless this level should differ | `starting_lives` |
| Sink spawn pacing | `resources/balance/game_balance.tres` | same global campaign curve as every other campaign level |
| Phase start threshold | level file | phase `"begins_at"` |
| Sink development | omit unless override | `sink_development_duration_override` |
| Packet speed multiplier | omit unless override | `packet_speed_multiplier_override` |
| Star scores | level file | `star_1_score` … `star_3_score` |
| Progression / rewards | level file | phase `"upgrades"` (`chapter_transformer_green_blue_cyan_orange_upgrades()`) |
| Expansion stages | map file | `default_five_stage_expansion(map, Vector2i(5, 5))` |
| Special rules | level file `starting_entities` + bottom comment | four **fixed** step-up transformers on the land gates; inner green / outer higher tiers |

Do not look for ring-gate logic in map helpers. The map only leaves land at the four gate cells; the level places the transformers.

#### Other special maps (same pattern)

- Generator-free shore: `level_uneven_shores.gd` + `map_uneven_shores.gd` (`generator_free_zone_cells`)
- Island expansion: `level_island_planner.gd` + `map_island_planner.gd` (`expansion_stage_cells`; island algorithms stay in `map_preset_helpers.gd`)
- Colour patches: `level_patchwork.gd` + `map_patchwork.gd` (`tier_zone_cells`)

### Progression and rewards

```text
delivery score (GameBalance.power_score_values)
        ↓
ProgressionSystem.total_progress
        ↓
milestone crossed (RewardProgressionConfig costs)
        ↓
FIFO RewardQueue (Minor, then Major or Super at cycle end)
        ↓
pause sim → RewardContext.from_sim → RewardGenerator
        ↓
player picks a candidate
        ↓
UpgradeApplicationService (grant/strength from GameBalance)
```

| Want to change | Edit |
| -------------- | ---- |
| Points needed for each Minor | `game_balance.tres` → `minor_reward_costs` (later Minors extend in `reward_progression_config.gd`) |
| Minors per bar / cycle | `minors_per_cycle` |
| Major vs Super cadence | `majors_per_super` (Super replaces the Major on every Nth major-cycle endpoint). Disable Super on a level with `super_rewards_enabled` |
| How many authored cycles before endless | `authored_cycle_count` |
| Which upgrades exist | `scripts/upgrades/upgrade_defaults.gd` (`UpgradeDefinition` identity/tags) |
| Reward pick weights | `game_balance.tres` → `minor_tier_*`, `major_generator_*`, `*_sink_weight` |
| Upgrade strength | `game_balance.tres` → `global_*_bonus_per_level`, local speed bonus |
| Grant quantity (wire, tokens, zones) | `game_balance.tres` → `standard_wire_bundle_amount`, `*_tokens_per_reward`, zone/infra amounts |
| Per-level allowed upgrade pool | that level’s preset → each phase `"upgrades"` |

Cadence numbers live only on GameBalance. `RewardProgressionConfig` turns them into cycle thresholds. Do not edit a separate defaults/library resource for those values.


