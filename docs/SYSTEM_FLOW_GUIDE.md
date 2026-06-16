# System Flow Guide

Step-by-step traces with classes, methods, signals, and state changes. All paths confirmed from implementation.

---

## Flow A: Player Draws a Wire

### Input entry

1. **`InputManager._unhandled_input`** — left press when `_placement_input_allowed()`:
   - `GameState.game_state == NORMAL`
   - `LevelSimulation.is_placement_input_allowed()` → `RunDirector.is_placement_input_allowed()` (`run_state == RUNNING`)
2. **`InputManager.start_wire_drag`** → **`PlacementController.begin_draft(cell)`**
   - Snap via `resolve_snap_target(mouse_world)`

### Draft start (`PlacementController.begin_draft`)

| Start cell | `start_kind` | Result |
|------------|--------------|--------|
| Graph node (generator/sink/transformer) | `NODE` | Active if `GraphNodeKind.allows_outgoing` |
| Interior wire cell | `WIRE_INTERIOR` | Active; `start_edge_id` set |
| Empty / invalid | — | `INVALID_START` |

### Drag extension

- **`InputManager.extend_active_draft`** — cardinal step via `PlacementSnap.dominant_cardinal_step`
- **`PlacementController.extend_draft`** — inventory pre-check (`INSUFFICIENT_WIRE` blocks extend)
- Preview: **`get_draft_preview_state`** → `InputManager.draw_draft_preview`

### Wire type

- **`PlacementController.draft_wire_type`** (0 = standard, 1 = fast)
- Set by **`UpgradeService`** / tools panel when player selects wire mode
- Cost: **`draft_wire_cost`** → `PathInterpolator.edge_length_cells(grid_path)`
- Inventory: **`UpgradeService.get_wire_length_available`** (fallback: `GameState.wire_inventory[BASE]` in `InputManager._can_begin_wire_placement`)

### Release / commit

1. **`InputManager.release_drag`** → **`PlacementController.preview_commit`** then **`commit_draft`**
2. **`_validate_draft`** — path, cycle check, endpoint resolution, transaction kind:
   - `node_to_node` — direct `GridGraph.add_edge`
   - `wire_to_node` — split at interior + branch (`SplitDirection.BRANCH_OUT`)
   - `node_to_wire` — split + merge in (`SplitDirection.MERGE_IN`)

### Inventory validation (commit)

```text
wire_cost = _wire_cost_for_transaction(draft, validation)
if wire_cost > inventory → INSUFFICIENT_WIRE (rollback, no graph change)
```

### Graph change

- **`GridGraph.add_edge`** or **`split_and_add_edge`**
- Before split: **`LevelSimulation.validate_topology_split`** — route replacements + packet preview
- On success: edge IDs assigned; **`topology_change`** may include **`EdgeSplitMigration`** records

### Scene visual

- **`_prepare_wire_instances`** / **`_attach_prepared_wires`** — `Wire` scenes parented under `GridManager`
- **`_finalize_split_visuals`** — junction markers on splits
- **`_refresh_edge_visuals`** — Line2D geometry via `WirePathGeometry`

### Topology migration

- **`PlacementController._notify_topology_changed(graph_result)`** → **`LevelSimulation.notify_topology_changed`**
- If split migrations:
  1. `RouteTopologyMigrator.build_split_replacements`
  2. `dispatcher.apply_route_replacements`
  3. `packet_system.apply_edge_split_migration`
- Else: **`_finalize_topology_notifications`** — `packet_system.on_topology_changed`, `transformer_system.on_topology_changed`, `dispatcher.mark_topology_dirty`

### Route invalidation vs preservation

- **Preserved:** Committed routes updated via replacement maps when split is migratable
- **Rejected:** `validate_topology_split` returns false → commit aborted, wires freed
- **Revalidated later:** `DemandDispatcher._revalidate_committed_routes` on topology/generator revision change → may `release_to_unassigned`

### Branch from existing edge

Start at interior cell → `wire_to_node` transaction → original edge ID survives in migration metadata; two new edges replace one.

### Cancellation

- Release without valid draft → draft discarded, preview cleared
- Right-click during drag not used for cancel (right = delete mode)

### Invalid placement codes (`GraphOpResult.Code`)

`INVALID_START`, `PORT_VIOLATION`, `INVALID_PATH`, `CYCLE_DETECTED`, `INSUFFICIENT_WIRE`, `PATH_CELL_CONFLICT`, `EDGE_NOT_FOUND` (delete)

---

## Flow B: Sink Requests Power

```mermaid
sequenceDiagram
    participant SS as SinkSystem
    participant DD as DemandDispatcher
    participant RF as RouteFinder
    participant GS as GeneratorSystem
    participant PS as PacketSystem
    participant TS as TransformerSystem
    participant PROG as ProgressionSystem

    SS->>SS: _advance_powered → powered_remaining <= 0
    SS->>SS: _create_request → UNASSIGNED
    SS->>DD: request_created
    DD->>DD: _dispatch_tick (every 0.5s)
    DD->>RF: find_best_route
    RF-->>DD: route + generator_node_id
    DD->>SS: reserve_request → RESERVED
    DD->>GS: enqueue_for_request → PRODUCING job queued
    GS->>GS: job completes → READY
    GS->>PS: release creates packet → IN_TRANSIT
    PS->>PS: fixed-step movement, edge occupancy
    PS->>TS: try_admit_packet (if route crosses transformer)
    TS->>PS: conversion complete, new tier packet
    PS->>SS: deliver_request → DELIVERED
    SS->>PROG: delivery_completed
```

### Sink lifecycle states (`SinkState`)

| State | Entry | Behavior |
|-------|-------|----------|
| `POWERED` | Register / delivery | Countdown `powered_remaining` |
| `REQUESTING` | Timer expires | Active demand; failure deadline running |
| `CRITICAL` | `remaining <= critical_threshold` | `sink_entered_critical` |
| `FAILED` | Past deadline | `sink_failed` signal |

### Demand states (`DemandRequestState`)

`UNASSIGNED` → `RESERVED` → `PRODUCING` → `IN_TRANSIT` → `DELIVERED` | `FAILED` | `CANCELLED`

### Dispatcher reservation

- **`DemandDispatcher._attempt_dispatch_request`**
- **`RouteFinder.find_best_route`** — graph reachability, generator capability, transformer costs
- **`CommittedRoute`** stored in `_routes`; `_request_to_route` map
- **`GeneratorSystem.enqueue_for_request`** — on failure: route removed, `release_to_unassigned`

### Production

- **`GeneratorSystem`** — per-generator queue, EDF by failure deadline
- Duration from **`_production_duration_for_job`** (tier + local/global speed modifiers)
- **`consume_ready_job`** → packet creation in **`PacketSystem`**

### Movement & delivery

- **`PacketSystem._advance_fixed_step`** — occupancy, merge turns, transformer admission queue
- Arrival at sink node → **`SinkSystem.deliver_request`**
- **`delivery_completed`** → **`ProgressionSystem.on_delivery_completed`**

---

## Flow C: Reward Selection

1. **Delivery** — `ProgressionSystem.on_delivery_completed(request_id)`
2. **Progress** — `total_progress += tier` (default `ProgressAmountConfig.Mode.SINK_TIER`)
3. **Milestone crossing** — `ProgressionMilestoneEvaluator.find_crossed_milestones`
   - Threshold: `cycle_start + round((super_target - cycle_start) * normalized_position)`
4. **Reward queue** — `RewardQueue.enqueue(RewardQueueEntry)` per crossed milestone
5. **Pause snapshot** — `_capture_pause_and_open_rewards`:
   - `SimulationPauseSnapshot` captures subsystem `paused` flags + `GameState.game_state`
   - `LevelSimulation.set_simulation_paused(true)`
   - `GameState.game_state = REWARD_SELECT`
6. **RunDirector** — `progression_system.reward_ready` → `run_state = REWARD_SELECT`, `spawn_paused = true`
7. **Candidate generation** — `UpgradeService.ensure_candidates(milestone_key, reward_type)`
   - `RewardGenerator.generate_candidates` — deterministic seed `hash(run_seed:milestone_key:gen_index)`
   - Demand-weighted tier picks via `RewardWeightConfig` + `RewardContextBuilder`
8. **Reward modal** — `ProgressionHud._on_reward_ready` → `RewardSelection.show_for_entry`
9. **Upgrade transaction** — `ProgressionSystem.resolve_current_reward_by_upgrade_id` → `UpgradeService.apply_selected_reward` → `UpgradeApplicationService.apply`
10. **Resolution** — `_finalize_reward_resolution`: pop queue, `reward_resolved` emit
11. **SUPER cycle advance** — if `reward_type == SUPER`: `super_reward_resolved` → `_advance_cycle_after_super` (only after resolution, not on queue)
12. **Pause restoration** — when queue empty: `_restore_pause_after_rewards` defers to **`RunDirector._finish_reward_pause_restore`** when `run_director` present

---

## Flow D: Run Failure

1. **Request expiry** — `SinkSystem._advance_requesting` → `request.is_past_deadline(sim_time)`
2. **`_fail_sink`** — request `FAILED`, `sink_failed.emit(sink_node_id, request_id)`
3. **Failure identity** — `RunDirector._on_sink_failed`: key `"%d:%d" % [sink_node_id, request_id]` in `counted_failure_keys`
4. **Failure count** — `failure_count++`, `summary.sink_failures`
5. **Pending loss** — if `run_state == REWARD_SELECT`: `pending_run_end = LOST` (waits for reward modal)
6. **Immediate loss** — else `_trigger_loss()` when `failure_count >= config.failure_limit`
7. **Stop spawning** — `spawn_paused = true` (already true during reward select)
8. **Simulation pause** — `set_simulation_paused(true, "lost")`
9. **Loss modal** — `loss_triggered` → `RunHud._on_loss`

Failed sink cleanup: `_queue_failed_cleanup` → after `failed_sink_cleanup_delay`, entity removed from grid and unregistered.

---

## Flow E: Run Win

1. **Final SUPER queued** — player reaches super milestone on `cycle_02` (final cycle per `mvp_run_config.final_progression_cycle_id`)
2. **Player selects upgrade** — same reward flow as Flow C
3. **SUPER resolves** — `super_reward_resolved(cycle_index, milestone_key)`
4. **Win check** — `RunDirector._on_super_reward_resolved`: if `cycle_index == _final_cycle_index` → `_trigger_win()`
5. **`WON`** — `run_state = WON`, simulation paused, `win_triggered`, input blocked via `upgrade_service.cancel_placement_mode`

**Note:** Win requires SUPER **resolution**, not merely reaching the threshold.

---

## Flow F: Restart

Triggered by **`RunDirector.restart_run()`** (RunHud button) or initial **`start_new_run`**.

```mermaid
sequenceDiagram
    participant RD as RunDirector
    participant GM as GridManager
    participant LS as LevelSimulation
    participant US as UpgradeService
    participant PROG as ProgressionSystem

    RD->>RD: _execute_reset_and_start
    RD->>RD: PRE_RUN, spawn_paused, block input
    RD->>RD: _disconnect_run_signals
    RD->>US: cancel_placement_mode
    RD->>GM: clear_infrastructure(sim)
    RD->>LS: reset subsystems (order below)
    RD->>US: reset_for_run + set_starting_inventory
    RD->>GM: place starting generator + sinks
    RD->>RD: _connect_run_signals, schedule spawn
    RD->>RD: RUNNING, simulation unpaused
```

### Subsystem reset order (`RunDirector._reset_subsystems`)

1. `packet_system.reset_for_run`
2. `dispatcher.reset_for_run`
3. `generator_system.reset_for_run`
4. `transformer_system.reset_for_run`
5. `sinks.reset_for_run`
6. `generators.clear`
7. `transformers.clear`
8. `binding.clear_all`
9. `graph.clear`
10. `progression_system.reset_for_run`

Then **`upgrade_service.reset_for_run`** (separate call) and starting inventory/infrastructure.

### Entity unregister (`GridManager.clear_infrastructure`)

For each entity: `level_simulation.unregister_infrastructure` → sink/generator/transformer registry cleanup → `GameState` list erase → `queue_free`.

### Signal lifecycle

Disconnect on reset: `sink_failed`, `delivery_completed`, `reward_ready`, `reward_resolved`, `super_reward_resolved`. Reconnect after infrastructure placed.
