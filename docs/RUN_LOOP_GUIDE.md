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

## Autostart / test MVP

`RunDefaults.mvp_config()` builds a small in-code `RunConfig` (seed 1337, two green sinks, four spawn phases). Campaign and Free Play do **not** use this; they resolve from `LevelPresets` / `FreePlayConfig`.

Lives and starting wire come from `GameBalance` via `RunConfig._init`. Final cycle id is `cycle_06`.

**Starting sinks:** (3,0) and (−3,0), tier 1, 15s powered.

**Spawn phases:** IMMEDIATE cap 6; PROGRESS ≥ 50 cap 8; CYCLE_INDEX ≥ 1 cap 10; PROGRESS ≥ 175 cap 12.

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
