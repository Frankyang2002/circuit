# State Ownership

Authoritative owners, readers, writers, reset methods, and serialization status.

**Legend:** Auth = authoritative; Der = derived/mirror; Leg = legacy/disabled.

---

## Master Table

| State | Authoritative owner | Readers | Writers | Reset method | Serialized? | Auth/Der |
|-------|---------------------|---------|---------|--------------|-------------|----------|
| Graph nodes & edges | `GridGraph` (`LevelSimulation.graph`) | Placement, dispatcher, packet, route finder | `PlacementController.commit_draft`, `delete_connection_selection` | `graph.clear()` | No (run save excludes spatial) | Auth |
| Edge wire type | `GridGraphEdge` on graph | Packet speed, visuals | Set at `add_edge` / split | `graph.clear()` | Partial via `UpgradeService.export_edge_wire_types` (not in run load) | Auth |
| Entity placement (spatial) | `GridManager.grid` | Input, visuals, spawn finder | `add_entity`, `remove_entity`, `clear_infrastructure` | `clear_infrastructure` | No | Auth |
| Entity ↔ node binding | `GridGraphBinding` | All sim systems | `register_infrastructure`, `bind_node` | `binding.clear_all()` | No | Auth |
| Committed routes | `DemandDispatcher._routes` | Generator, packet, topology migrator | `_attempt_dispatch_request`, `apply_route_replacements` | `dispatcher.reset_for_run()` | No | Auth |
| Packet positions & state | `PacketSystem._packets` | Binding visuals, sink delivery | `advance`, release, destroy | `packet_system.reset_for_run()` | No | Auth |
| Edge occupancy | `PacketSystem._edge_occupancy` | Movement, congestion | Fixed-step advance | `reset_for_run` | No | Auth |
| Sink lifecycle runtime | `SinkSystem._sink_states` | Dispatcher, RunDirector | `register_sink`, `_advance_sink`, `_fail_sink` | `sinks.reset_for_run()` | No | Auth |
| Demand requests | `SinkSystem._requests` | Dispatcher, generator, packet | `_create_request`, state transitions | `sinks.reset_for_run()` | No | Auth |
| Generator runtime | `GeneratorRegistry` | Dispatcher, generator system | `register_*`, `set_enabled` | `generators.clear()` | No | Auth |
| Production jobs & queues | `GeneratorSystem` | Dispatcher, packet release | `enqueue_for_request`, `advance` | `generator_system.reset_for_run()` | No | Auth |
| Transformer runtime | `TransformerRegistry` | Route finder, transformer system | `register_transformer` | `transformers.clear()` | No | Auth |
| Transformer jobs & queues | `TransformerSystem` | Packet admission | `try_admit_packet`, `advance` | `transformer_system.reset_for_run()` | No | Auth |
| Total progress | `ProgressionSystem.total_progress` | RunDirector phase triggers, HUD | `on_delivery_completed` | `progression_system.reset_for_run()` | Yes (`progression_state`) | Auth |
| Current progression cycle | `ProgressionSystem.current_cycle_index` | Phase triggers, win check | `_advance_cycle_after_super` | `reset_for_run` | Yes | Auth |
| Pending rewards | `ProgressionSystem._reward_queue` | HUD, RunDirector | Milestone cross, resolve pop | `reset_for_run` | Yes | Auth |
| Reward candidate sets | `UpgradeService.candidate_sets_by_milestone_key` | Reward UI | `ensure_candidates`, erased on apply | `upgrade_service.reset_for_run()` | Yes (within upgrade_state) | Auth |
| Upgrade levels (tier/global) | `UpgradeState` via `UpgradeService` | `UpgradeModifiers` | `UpgradeApplicationService.apply` | `reset_for_run` | Yes | Auth |
| Wire/generator/token inventories | `UpgradeInventory` | Placement, HUD | Grants, placement consumption | `reset_for_run` + `set_starting_inventory` | Yes | Auth |
| Local speed assignments | `UpgradeState.local_speed_token_count_by_node` | Generator/transformer duration | `try_apply_speed_token` | `reset_for_run`; node removed on unregister | Yes | Auth |
| Run phase index | `RunDirector.phase_index` | Spawn system | `_try_advance_phase` | `_execute_reset_and_start` | Yes | Auth |
| Run state | `RunDirector.run_state` | Input gating, HUD, sim tick guard | `_set_run_state` | Reset/start/win/loss/pause | Yes | Auth |
| Failure count | `RunDirector.failure_count` | HUD, loss check | `_on_sink_failed` | Reset | Yes | Auth |
| Counted failure keys | `RunDirector.counted_failure_keys` | Dedup only | `_on_sink_failed` | Reset | Yes | Auth |
| Spawn RNG | `RunDirector.rng` | `SinkSpawnSystem`, spawn timer | `rng.seed = config.run_seed` | Reset + reseed | Yes (`rng_state`) | Auth |
| Player pause snapshot | `RunDirector._player_pause_snapshot` | Resume | `player_pause` | Cleared on reset/resume | Yes | Auth |
| Reward pause snapshot | `ProgressionSystem._pause_snapshot` | Restore (legacy path) | `_capture_pause_and_open_rewards` | Cleared when RunDirector handles restore | Yes (in progression save) | Auth |
| HUD display values | UI labels | User | Signal handlers only | N/A | No | Der |
| `GameState.sources/sinks/...` | `GameState` lists | Legacy distance map, some UI | `GridManager.add_entity` | `clear_infrastructure` clears | No | **Mirror** of grid |
| `GameState.wire_inventory` | `GameState` | Legacy `InputManager` fallback | Legacy GameManager | Not reset by RunDirector | No | **Leg** — `UpgradeInventory` is auth |
| `GameState.game_state` enum | `GameState` | InputManager, placement | Progression reward pause, RunDirector | Set NORMAL on run start | No | Auth for input mode |
| `GameState.distance_map` | `GameState` | Legacy `power.gd` + disabled `GameManager.distance_calculation` | `distance_calculation` | Not cleared on run reset | No | **Legacy** — unused by sim path (`RouteFinder` uses `GridGraph`) |

---

## Duplicated / Mirrored State

```mermaid
flowchart LR
    GM[GridManager.grid spatial]
    GS[GameState entity lists]
    GG[GridGraph logical]
    BIND[GridGraphBinding]

    GM -->|add_entity syncs| GS
    GM -->|register_infrastructure| BIND
    BIND --> GG
```

| Mirror | Authoritative | Why it exists | Risk |
|--------|---------------|---------------|------|
| `GameState.sources/sinks/transformers/powers` | `GridManager.grid` + binding | Pre-Stage-3 signal hub | Stale if entity removed without `clear_infrastructure` |
| `GameState.wire_inventory` | `UpgradeInventory` | Legacy layer system | `InputManager._can_begin_wire_placement` still checks fallback |
| `Entity.input_entities/output_entities` | `GridGraph` adjacency | Legacy BFS (`loop_check`, `distance_calculation`) | Sim path uses graph, not entity lists |
| HUD snapshot dict | `ProgressionSystem.get_snapshot()` | UI decoupling | Display-only; safe |

---

## Intended vs Actual: Progression Pause Restore

| | |
|--|--|
| **Intended** | `ProgressionSystem` restores simulation pause after reward queue empties |
| **Actual** | When `run_director` present, `_restore_pause_after_rewards` clears snapshot without restoring; **`RunDirector._finish_reward_pause_restore`** owns restoration |
| **Risk** | Tests without RunDirector use progression-only restore path |

---

## Intended vs Actual: Serialization

| | |
|--|--|
| **Intended** | Run save preserves playable mid-run state |
| **Actual** | `entity_snapshot_included: false`; load warns spatial state absent |
| **Risk** | Loaded run cannot resume wire/sink topology |
