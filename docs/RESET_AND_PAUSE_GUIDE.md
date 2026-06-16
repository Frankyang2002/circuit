# Reset and Pause Guide

---

## Fresh Run vs Restart

Both use **`RunDirector._execute_reset_and_start`**. Differences:

| Aspect | `start_new_run` | `restart_run` |
|--------|-----------------|---------------|
| Config | New `RunConfig` argument | `config.duplicate_config()` |
| `summary.restart_count` | Preserved only on restart | Incremented |
| Guard | Blocks if already `RUNNING` after autostart | Always allowed (unless `_is_starting_or_resetting`) |

---

## Subsystem Reset Order

Exact order in **`RunDirector._execute_reset_and_start`**:

```text
1. spawn_paused = true, run_state = PRE_RUN
2. _block_run_input / _cancel_placement_modes
3. _disconnect_run_signals
4. _clear_run_entities → GridManager.clear_infrastructure(sim)
5. _reset_subsystems:
     packet_system → dispatcher → generator_system → transformer_system
     → sinks → generators.clear → transformers.clear
     → binding.clear_all → graph.clear → progression_system
6. upgrade_service.reset_for_run()
7. upgrade_service.set_starting_inventory(config wires)
8. _place_starting_infrastructure()
9. _connect_run_signals
10. _schedule_next_spawn, spawn_paused = false, run_state = RUNNING
11. GameState.NORMAL, set_simulation_paused(false)
```

### Per-subsystem `reset_for_run` behavior

| System | Clears |
|--------|--------|
| `PacketSystem` | Packets, occupancy, queues, visuals |
| `DemandDispatcher` | Routes, attempts, accumulators |
| `GeneratorSystem` | Jobs, queues, sim time |
| `TransformerSystem` | Jobs, queues, metrics |
| `SinkSystem` | Sink states, requests, sim time |
| `ProgressionSystem` | Progress, queue, milestone keys, pause flags |
| `PlacementController` | Draft state, rejection codes (`reset_for_run`) |

---

## Entity Unregister Flow

**`LevelSimulation.unregister_infrastructure(entity)`**:

1. `binding.get_node_id` → if sink: `sinks.unregister_sink`
2. If generator: cancel jobs, `upgrade_service.on_infrastructure_unregistered`, `generators.unregister_generator`, `notify_generators_changed`
3. If transformer: cancel packets/jobs, registry unregister, `notify_transformers_changed`
4. `binding.unbind_node`

**`GridManager.clear_infrastructure`** calls unregister before `queue_free` and clears all `GameState` lists.

---

## Signal Disconnection

**`_disconnect_run_signals`** before reset; **`_connect_run_signals`** after infrastructure:

- `SinkSystem.sink_failed` → `RunDirector._on_sink_failed`
- `SinkSystem.delivery_completed` → `RunDirector._on_delivery_completed`
- `ProgressionSystem.reward_ready` → `RunDirector._on_reward_ready`
- `ProgressionSystem.reward_resolved` → `RunDirector._on_reward_resolved`
- `ProgressionSystem.super_reward_resolved` → `RunDirector._on_super_reward_resolved`

Subsystems wire their own signals in `configure()` (e.g. dispatcher ↔ sinks) and persist across reset — only RunDirector links are toggled.

---

## RNG Reset

```gdscript
rng.seed = config.run_seed  # MVP: 1337
```

Spawn tier/cell uses same RNG; reward candidate generation uses separate deterministic hash from `UpgradeState.run_seed`.

---

## Starting Infrastructure Reconstruction

**`_place_starting_infrastructure`**:

1. Instantiate `PowerSource` → `configure_generator_visual(true, 0)`, `production_slot_count = 1`
2. `grid.add_entity(config.get_starting_generator_cell(), generator)`
3. For each `StartingSinkConfig`: `PowerSink.set_tier`, `configured_initial_powered_duration`, `add_entity`

`add_entity` triggers **`LevelSimulation.register_infrastructure`** → graph node + sink registration.

---

## Pause Mechanisms

| Pause type | Who captures | Who pauses | Who restores | Precedence |
|------------|--------------|------------|--------------|------------|
| **Player pause** | `RunDirector._capture_player_pause_snapshot` → `RunPauseSnapshot` | `run_state=PAUSED`, `spawn_paused=true`, `set_simulation_paused(true)` | `player_resume` → `_restore_player_pause_snapshot` | Blocks spawn; sim frozen |
| **Reward pause** | `ProgressionSystem._capture_pause_snapshot` → `SimulationPauseSnapshot` | `set_simulation_paused(true)`, `GameState=REWARD_SELECT`, `run_state=REWARD_SELECT`, `spawn_paused=true` | `RunDirector._finish_reward_pause_restore` when queue empty | Sim frozen; placement blocked via `GameState` |
| **WON pause** | None | `set_simulation_paused(true)`, `run_state=WON`, `spawn_paused=true` | Manual restart only | Terminal |
| **LOST pause** | None | Same as WON with `LOST` | Restart only | Terminal |
| **PRE_RUN** | N/A | `_is_starting_or_resetting` blocks `advance` | Ends when `RUNNING` | During reset |
| **Subsystem `paused` flags** | Per-system booleans | Individual `advance` early-return | Snapshot restore | Composed into player/reward pause |
| **Spawn pause** | `RunDirector.spawn_paused` | Skips `_advance_spawn_timer` | Cleared on run start / player resume / reward restore to RUNNING | Independent of sim pause during reward if player was already paused |

### Player vs reward pause

| | Player | Reward |
|--|--------|--------|
| `run_state` | `PAUSED` | `REWARD_SELECT` |
| `GameState` | Stays `NORMAL` (placement still gated by `run_state`) | `REWARD_SELECT` |
| Snapshot owner | `RunDirector._player_pause_snapshot` | `ProgressionSystem._pause_snapshot` + `_reward_prior_run_state` |
| Restore | `player_resume()` | `_finish_reward_pause_restore()` restores `_reward_prior_run_state` (`RUNNING` or `PAUSED`) |

### Edge cases

- **Loss during reward select:** `pending_run_end = LOST`; loss triggers after queue empties
- **Win during reward:** `_on_super_reward_resolved` may call `_trigger_win` before restore
- **Player paused then reward:** `_reward_prior_run_state = PAUSED`; after rewards, returns to `PAUSED` with `spawn_paused=true`
- **Progression restore without RunDirector:** `_restore_pause_after_rewards` applies `SimulationPauseSnapshot` directly (test path)

---

## State Transition Diagram

```mermaid
stateDiagram-v2
    [*] --> PRE_RUN: scene load / reset start
    PRE_RUN --> RUNNING: _execute_reset_and_start complete
    RUNNING --> PAUSED: player_pause
    PAUSED --> RUNNING: player_resume
    RUNNING --> REWARD_SELECT: reward_ready
    PAUSED --> REWARD_SELECT: reward_ready
    REWARD_SELECT --> RUNNING: rewards done, prior=RUNNING
    REWARD_SELECT --> PAUSED: rewards done, prior=PAUSED
    REWARD_SELECT --> LOST: pending_run_end=LOST
    REWARD_SELECT --> WON: pending_run_end=WON
    RUNNING --> WON: final SUPER resolved
    RUNNING --> LOST: failure_limit reached
    WON --> RUNNING: restart_run
    LOST --> RUNNING: restart_run
```

---

## Restart Sequence Diagram

```mermaid
sequenceDiagram
    participant UI as RunHud
    participant RD as RunDirector
    participant GM as GridManager
    participant LS as LevelSimulation

    UI->>RD: restart_run()
    RD->>RD: disconnect signals, cancel placement
    RD->>GM: clear_infrastructure(LS)
    GM->>LS: unregister each entity
    RD->>LS: reset all subsystems + graph
    RD->>RD: upgrade reset + starting inventory
    RD->>GM: place generator + sinks
    GM->>LS: register_infrastructure
    RD->>RD: connect signals, RUNNING
```
