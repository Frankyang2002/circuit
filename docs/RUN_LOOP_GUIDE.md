# Run Loop Guide

---

## Core Types

| Class | File | Role |
|-------|------|------|
| `RunConfig` | `scripts/run/run_config.gd` | Resource: wires, seed, phases, sinks, win cycle |
| `SpawnPhaseConfig` | `scripts/run/spawn_phase_config.gd` | Interval, cap, tier weights, trigger |
| `StartingSinkConfig` | `scripts/run/starting_sink_config.gd` | Cell + tier + initial powered duration |
| `RunDirector` | `scripts/run/run_director.gd` | State machine, spawn, failure, win/loss |
| `SinkSpawnSystem` | `scripts/run/sink_spawn_system.gd` | Tier pick + cell from RNG |
| `SpawnPositionFinder` | `scripts/run/spawn_position_finder.gd` | Validates distance from buildings |
| `RunSummary` | `scripts/run/run_summary.gd` | Stats for HUD/serialization |
| `RunState` | `scripts/run/run_state.gd` | Enum: PRE_RUN, RUNNING, PAUSED, REWARD_SELECT, WON, LOST |

---

## Autostart Policy

| Context | `autostart_run` | Behavior |
|---------|-----------------|----------|
| `main.tscn` / `LevelSimulation` default | `true` | `RunDirector._on_startup_ready` → `start_new_run(mvp_config())` |
| Integration tests | `false` before `add_child` | Manual `start_new_run()` when needed |
| `PROCESS_MODE_DISABLED` | test sims | Prevents `_process` during unit tests |

---

## Exact MVP Run Configuration

From **`resources/run/mvp_run_config.tres`**:

```text
config_id:                    "mvp"
failure_limit:                5
starting_standard_wire:       20
starting_fast_wire:         0
run_seed:                     1337
failed_sink_cleanup_delay:    2.0 seconds
min_building_distance:        2 cells
min_starting_infrastructure_distance: 2 cells
final_progression_cycle_id:   "cycle_02"
starting_generator_cell:      (0, 0, 0) BASE layer
```

**Starting sinks:**

| Config | Cell | Tier | initial_powered_duration |
|--------|------|------|--------------------------|
| `starting_sink_a` | (3, 0, 0) | 1 (GREEN) | 15.0 |
| `starting_sink_b` | (-3, 0, 0) | 1 (GREEN) | 15.0 |

**Spawn phases:**

| Phase | Trigger | min_duration | active_sink_cap | spawn_interval | Tier weights |
|-------|---------|--------------|-----------------|----------------|--------------|
| 01 | IMMEDIATE | — | 6 | 10–16s | T1: 1.0 |
| 02 | PROGRESS ≥ 50 | — | 8 | 8–14s | T1: 0.7, T2: 0.3 |
| 03 | CYCLE_INDEX ≥ 1 | — | 10 | 7–12s | T1: 0.5, T2: 0.3, T3: 0.2 |
| 04 | PROGRESS ≥ 175 | — | 12 | 6–11s | T1: 0.35, T2: 0.25, T3: 0.2, T4: 0.2 |

Phase triggers evaluated in **`RunDirector._phase_trigger_met`** during `advance`.

---

## Starting Universal Generator

- Scene: `PowerSource.tscn`
- `configure_generator_visual(true, 0)` — universal sprite
- `production_slot_count = 1`
- Registered as **`GeneratorRegistry.register_universal_generator`**
- Can produce any tier (dedicated generators use `register_dedicated_generator`)

---

## Deterministic Spawning

1. `rng.seed = config.run_seed` on reset
2. **`_schedule_next_spawn`:** `next_spawn_in = rng.randf_range(phase.min, phase.max)`
3. **`SinkSpawnSystem.try_spawn_dynamic_sink`:** weighted tier + random valid cell
4. **`SpawnPositionFinder`:** rejects cells too close to existing infrastructure (`min_building_distance`)

Spawn blocked when:

- `spawn_paused`
- `run_state != RUNNING`
- `_active_sink_count() >= phase.active_sink_cap`

---

## Failure Identity

```gdscript
failure_key = "%s:%s" % [sink_node_id, request_id]
```

One count per unique sink+request pair (`counted_failure_keys`).

---

## Final SUPER Win Condition

1. `_resolve_final_cycle_index()` maps `final_progression_cycle_id` → index (`cycle_02` → index 1)
2. Player completes cycle_02 SUPER milestone and **resolves** reward
3. `super_reward_resolved(cycle_index=1)` → `_trigger_win()` if `cycle_index == _final_cycle_index`

Win does **not** require completing phase 04 or emptying spawn queue.

---

## Failed Sink Cleanup

After failure: `_queue_failed_cleanup` with `failed_sink_cleanup_delay` (2s). Entity removed via `_remove_sink_entity` → unregister + `grid.remove_entity` + `GameState` list erase.

---

## Restart

**`restart_run()`** — duplicates config, increments `summary.restart_count`, full reset sequence (see `RESET_AND_PAUSE_GUIDE.md`).

---

## Run Summary

**`RunSummary`** fields exposed via `summary_changed`:

- `elapsed_time`, `demands_delivered`, `sink_failures`, `dynamic_sinks_spawned`
- `starting_sink_count`, `final_phase`, `restart_count`, `result` ("won"/"lost"/"")

---

## Run-Layer Serialization

**`RunSerialization.to_dictionary`** includes:

- Run director state, phase timers, failure keys, RNG state
- `progression_state`, `upgrade_state`
- `entity_snapshot_included: false` (explicit)

**`load_into`**:

- Warns: *"spatial entity snapshot absent; wires, sink positions, packets, and routes are not restored"*
- Rejects if `entity_snapshot_included == true` (not implemented)
- **`catch_up_phases_after_load`** available on director for phase index sync

### Limitation (explicit)

**Full graph/entity spatial save restoration is NOT included.** Mid-run load restores progression/upgrades/run metadata only; player must rebuild grid manually or restart.

---

## Run State Diagram

```mermaid
stateDiagram-v2
    PRE_RUN --> RUNNING: reset complete
    RUNNING --> PAUSED: player_pause
    PAUSED --> RUNNING: player_resume
    RUNNING --> REWARD_SELECT: milestone
    REWARD_SELECT --> RUNNING: rewards cleared
    RUNNING --> LOST: failures >= limit
    RUNNING --> WON: final SUPER resolved
    LOST --> RUNNING: restart
    WON --> RUNNING: restart
```
