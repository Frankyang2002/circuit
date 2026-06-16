# Extension Guide

Safe patterns for extending the codebase. Always add tests in `tests/sim/` and register in `run_tests.gd`.

---

## New Power Tier

| Item | Detail |
|------|--------|
| **Files** | `scripts/sim/energy/energy_tier.gd`, `UpgradeDefaults`, `RewardGenerator`, `TierVisuals`, entity scripts |
| **Interfaces** | `EnergyTier.all_tiers()`, sink `set_tier`, generator `supply_tier` |
| **State owner** | `SinkRuntimeState.required_energy_tier`, `GeneratorRegistry` dedicated tier |
| **Tests** | Sink registration, route finder tier compatibility, reward weight picks |
| **Mistakes** | Hard-coding 5 tiers in UI; forgetting transformer step rules |

---

## New Wire Type

| Item | Detail |
|------|--------|
| **Files** | `GridGraphEdge` wire_type field, `PlacementController.draft_wire_type`, `UpgradeInventory`, `UpgradeBalanceConfig` |
| **Interfaces** | `add_edge(..., wire_type)`, `PacketSystem` speed lookup |
| **State owner** | Edge metadata on `GridGraph`; inventory on `UpgradeInventory` |
| **Tests** | Placement inventory, packet speed, cost billing |
| **Mistakes** | Billing path length without `PathInterpolator`; not migrating routes on new topology rules |

---

## New Generator Type

| Item | Detail |
|------|--------|
| **Files** | `PowerSource.gd`, `GeneratorRegistry`, `GeneratorSystem`, `RouteFinder` |
| **Interfaces** | `register_dedicated_generator` / `register_universal_generator`, `can_produce` |
| **State owner** | `GeneratorRegistry` runtime per node |
| **Tests** | Dispatch reservation, queue slots, disable/unregister |
| **Mistakes** | Skipping `notify_generators_changed`; slot count mismatch with scene |

---

## New Transformer Rule

| Item | Detail |
|------|--------|
| **Files** | `Transformer` entity, `TransformerRegistry`, `TransformerSystem`, `RouteFinder` |
| **Interfaces** | `register_transformer(node_id, input_tier, output_tier)`, `try_admit_packet` |
| **State owner** | `TransformerSystem` queues per node |
| **Tests** | `test_transformer_*` suites, routing integration |
| **Mistakes** | Packet tier not updated after conversion; topology change without `on_topology_changed` |

---

## New Sink Behaviour

| Item | Detail |
|------|--------|
| **Files** | `sink_system.gd`, `sink_runtime_state.gd`, `PowerSink.gd`, optionally `SinkSpawnSystem` |
| **Interfaces** | `register_sink`, `_advance_sink` state machine |
| **State owner** | `SinkSystem._sink_states` |
| **Tests** | `test_sink_system.gd`, spawn tests if dynamic |
| **Mistakes** | Breaking `delivery_completed` contract; duplicate active requests |

---

## New Minor Upgrade

| Item | Detail |
|------|--------|
| **Files** | `upgrade_definition.gd`, `UpgradeDefaults._build_mvp_definitions`, `UpgradeType.EffectType`, `UpgradeApplicationService`, `RewardGenerator` tags |
| **Interfaces** | `registry.load_definitions`, `apply(upgrade_id)` |
| **State owner** | `UpgradeState` or `UpgradeInventory` |
| **Tests** | `test_upgrade_stage10.gd` patterns, application + max level |
| **Mistakes** | Missing tag for minor slot fill; no `max_level` on non-repeatable |

---

## New Major Reward

| Item | Detail |
|------|--------|
| **Files** | Same as minor + `UpgradeService.begin_*_placement`, reward modal |
| **Interfaces** | `RewardType.MAJOR`, placement mode signals |
| **State owner** | Inventory tokens until placement consumes |
| **Tests** | Candidate generation slots, placement workflow |
| **Mistakes** | Token granted but no placement mode; not blocking placement when `GameState.CHOOSING` |

---

## New Super Reward

| Item | Detail |
|------|--------|
| **Files** | `UpgradeDefaults`, `RewardGenerator._fill_super_slots`, `RunDirector._on_super_reward_resolved` if win-linked |
| **Interfaces** | `super_reward_resolved` signal |
| **State owner** | `UpgradeState` global levels |
| **Tests** | Progression integration, cycle advance |
| **Mistakes** | Advancing cycle on queue instead of resolution; accidental win trigger |

---

## New Spawn Phase

| Item | Detail |
|------|--------|
| **Files** | `spawn_phase_config.gd`, new `.tres`, `mvp_run_config.tres` phases array |
| **Interfaces** | `TriggerType` enum, `RunDirector._phase_trigger_met` |
| **State owner** | `RunDirector.phase_index` |
| **Tests** | `test_run_config_stage11`, `test_sink_spawning_stage11` |
| **Mistakes** | Trigger unreachable; cap 0; interval min > max |

---

## New Win Condition

| Item | Detail |
|------|--------|
| **Files** | `RunDirector._on_super_reward_resolved`, `RunConfig` fields |
| **Interfaces** | `final_progression_cycle_id` or new predicate |
| **State owner** | `RunDirector.pending_run_end`, `run_state` |
| **Tests** | `test_run_state_stage11` |
| **Mistakes** | Competing with loss `pending_run_end`; win during reward pause ordering |

---

## Full Spatial Save/Load

| Item | Detail |
|------|--------|
| **Files** | `RunSerialization`, `GridManager`, `GridGraph`, `GridGraphBinding`, `DemandDispatcher`, `PacketSystem`, entity scenes |
| **Interfaces** | New snapshot builder; `entity_snapshot_included: true` path |
| **State owner** | All spatial + sim state (see `STATE_OWNERSHIP.md`) |
| **Tests** | Round-trip: place wires, mid-run save, load, assert graph/routes |
| **Mistakes** | Saving `GameState` mirror without graph; stale route IDs after load; not restoring RNG |

---

## New HUD Panel

| Item | Detail |
|------|--------|
| **Files** | `scenes/ui/`, `progression_hud.gd` composition |
| **Interfaces** | Bind to signals (`summary_changed`, `snapshot_changed`); **do not** write sim state |
| **State owner** | Read-only from `RunDirector` / `ProgressionSystem` / `UpgradeService` |
| **Tests** | `test_run_ui_stage11` pattern (bind + signal refresh) |
| **Mistakes** | Direct `GameState` mutation; hard-coded node paths without `bind_simulation` |

---

## General Extension Principles

1. **Gameplay in scripts**, visuals in scenes
2. **Reset hook** — every new authoritative state needs `reset_for_run` or director clear
3. **Signal hygiene** — connect in `configure`, disconnect on teardown if run-scoped
4. **One startup path** — starting assets via `RunDirector`, not `GridManager._ready`
5. **Run tests** — full suite from repo root after changes
