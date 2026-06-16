# Technical Debt Audit

Classification: **Critical** | **High** | **Medium** | **Low** | **Intentional limitation** | **Legacy but disabled**

---

## Critical

*None identified that block compilation or cause data corruption in the verified 803/803 baseline.*

---

## High

### H1: Dual spatial vs logical entity state

| Field | Value |
|-------|-------|
| **Severity** | High |
| **Files** | `autoloader/GameState.gd`, `autoloader/GridManager.gd`, `Entity` connection lists |
| **Risk** | `GameState` lists and `input_entities`/`output_entities` can desync from `GridGraph` if cleanup paths differ |
| **Evidence** | Sim uses graph; `GameManager.distance_calculation` and `loop_check` use entity lists |
| **Action** | Route all reachability through `GridGraph`; deprecate entity list BFS |
| **Before playtesting?** | Medium priority — sim path is authoritative today |

### H2: Scene-tree lookups instead of injection

| Field | Value |
|-------|-------|
| **Severity** | High |
| **Files** | `RunDirector._grid_manager()`, `ProgressionSystem._get_game_state()`, `InputManager._get_sim()` |
| **Risk** | Brittle in multi-scene or test harness without full autoload tree |
| **Evidence** | `get_node_or_null("/root/GridManager")` pattern throughout |
| **Action** | Inject references at `configure` time; keep lookups as fallback only |
| **Before playtesting?** | No — works in single main scene |

### H3: Reward pause restore split across two owners

| Field | Value |
|-------|-------|
| **Severity** | High |
| **Files** | `progression_system.gd` `_restore_pause_after_rewards`, `run_director.gd` `_finish_reward_pause_restore` |
| **Risk** | Progression-only tests differ from production; double-restore if both paths fire |
| **Evidence** | RunDirector path clears snapshot without restoring when `run_director` present |
| **Action** | Single pause coordinator owned by RunDirector |
| **Before playtesting?** | Yes — verify reward→resume in editor |

### H4: Run save without spatial state

| Field | Value |
|-------|-------|
| **Severity** | High (if save feature expected) |
| **Files** | `run_serialization.gd` |
| **Risk** | Players loading mid-run get broken/unplayable grid |
| **Evidence** | `entity_snapshot_included: false`, explicit warning on load |
| **Action** | Document as unsupported or implement full snapshot |
| **Before playtesting?** | Yes — label save/load “metadata only” in UI |

### H5: `placement_controller.gd` size (~1600 lines)

| Field | Value |
|-------|-------|
| **Severity** | High |
| **Files** | `scripts/sim/placement_controller.gd` |
| **Risk** | Hard to change placement rules safely; merge conflicts |
| **Evidence** | Commit, delete, visuals, inventory in one RefCounted |
| **Action** | Extract visual attach + delete into helpers when next touched |
| **Before playtesting?** | No |

---

## Medium

### M1: Legacy `GameState.wire_inventory` fallback

| **Files** | `GameState.gd`, `InputManager._can_begin_wire_placement` |
| **Risk** | Wrong inventory source if `UpgradeService` not configured |
| **Evidence** | `GameState` header documents mirror role; `UpgradeInventory` is authoritative |
| **Action** | Remove fallback after confirming all paths use `UpgradeInventory` |
| **Before playtesting?** | Low |

### M1b: `GameState.distance_map` legacy path

| **Files** | `autoloader/GameState.gd`, `scenes/Entities/power/power.gd`, `GameManager.distance_calculation` |
| **Risk** | Stale if entity lists desync; not used by `RouteFinder` / `DemandDispatcher` |
| **Evidence** | Only populated when `GameManager._ready` runs `distance_calculation`; `legacy_progression_enabled = false` skips normal use |
| **Action** | Remove or gate behind legacy flag when cleaning pre-Stage-3 code |
| **Before playtesting?** | No |

### M2: `GameManager` legacy progression still in tree

| **Files** | `autoloader/GameManager.gd` |
| **Risk** | Confusion; `ChoicePopup` still instantiated |
| **Evidence** | `legacy_progression_enabled = false` |
| **Action** | Delete or move to `legacy/` folder |
| **Before playtesting?** | No |

### M3: Dictionary/object dual APIs

| **Files** | Dispatch attempts, run summaries, test harnesses |
| **Risk** | Typo keys silent at runtime |
| **Action** | Typed small records where hot path |
| **Before playtesting?** | No |

### M4: Signal lifecycle on RunDirector only

| **Files** | `run_director.gd` |
| **Risk** | Subsystem signals to sinks persist; RunDirector signals toggled — correct but easy to break on new run-scoped listeners |
| **Action** | Document required connect/disconnect list |
| **Before playtesting?** | No |

### M5: Integration test leaks at exit

| **Files** | `test_run_reset_stage11.gd`, `test_run_state_stage11.gd` |
| **Risk** | Noise in CI logs; masks real leaks |
| **Evidence** | `ObjectDB instances leaked` documented in `CURRENT_STAGE.md` |
| **Action** | `await` frame + `queue_free` tree in teardown |
| **Before playtesting?** | No |

### M6: Hard-coded resource paths

| **Files** | `RunDirector` PowerSource/Sink preloads, `RunDefaults.MVP_CONFIG_PATH` |
| **Risk** | Rename breaks run start |
| **Action** | Central `RunScenes` constants |
| **Before playtesting?** | No |

### M7: Tier count assumptions (5 tiers)

| **Files** | `UpgradeDefaults`, `RewardGenerator`, `EnergyTier` |
| **Risk** | Incomplete extension when adding tier 6 |
| **Action** | Drive loops from `EnergyTier.all_tiers()` everywhere |
| **Before playtesting?** | No |

---

## Low

### L1: `main.gd` empty

| **Files** | `scenes/main.gd` |
| **Risk** | None functional |
| **Action** | Remove script or add scene-level notes |

### L2: Debug keys in InputManager (D deliver, U speed token)

| **Files** | `autoloader/InputManager.gd` |
| **Risk** | Accidental cheat in playtest |
| **Action** | Gate behind `OS.is_debug_build()` |

### L3: Print statements in GridManager `_ready`

| **Files** | `autoloader/GridManager.gd` |
| **Risk** | Log noise |
| **Action** | Remove or use debug flag |

### L4: `ProgressionBarMath` minimal

| **Files** | `progression_bar_math.gd` |
| **Risk** | Bar edge cases undocumented |
| **Action** | Add tests for zero super_target |

---

## Intentional Limitation

| Item | Evidence |
|------|----------|
| Committed routes not continuously rerouted | `DemandDispatcher` revalidates on revision; active jobs keep duration |
| Active production job duration fixed at enqueue | `GeneratorSystem.enqueue_for_request` snapshots duration |
| Original edge IDs survive splits | `EdgeSplitMigration` + `RouteTopologyMigrator` |
| SUPER advances cycle only after resolution | `_finalize_reward_resolution` |
| Run-layer serialization excludes spatial state | `RunSerialization` |
| Starting universal gen == super universal token | Same `PowerSource` scene/API |

---

## Legacy but Disabled

| Item | Location |
|------|----------|
| GameManager cycle timer / spawn_sink | `legacy_progression_enabled = false` |
| GameManager choice popup rewards | Same flag |
| GameState distance map for AI routing | `distance_calculation` unused by sim |
| `LevelSimulation.notify_topology_changed_legacy` | Fallback finalize only |

---

## Top Risks Summary

1. Mirrored `GameState` entity lists vs `GridGraph`
2. `/root/` lookups vs injected dependencies
3. Split pause restore (Progression vs RunDirector)
4. Non-restorable spatial save/load
5. Monolithic `placement_controller.gd`

---

## Performance Notes

| Area | Assessment |
|------|------------|
| Dispatch tick 0.5s | Low frequency; OK for MVP |
| Packet fixed-step cap per frame | `MAX_STEPS_PER_FRAME` bounds spiral |
| Route revalidation all committed | Could grow with many active routes — monitor in playtest |
| Full suite ~6s | Healthy |

---

## UI Changing Simulation State?

| UI | Writes sim? |
|----|-------------|
| `RewardSelection` | No — calls `ProgressionSystem.resolve_*` |
| `UpgradeToolsPanel` | Indirect via `UpgradeService` placement modes (intended) |
| `RunHud` | Only `RunDirector.player_pause/restart` |
| `InputManager` | Placement commits via `PlacementController` |

**Risk:** Low — no UI directly mutates graph without service layer.

---

## Tests with Weaker Assertions

| Suite | Note |
|-------|------|
| `test_run_ui_stage11` | Documentation-style binding checks |
| Some RS8 tests | Cell assertion dropped; tier RNG restore kept |

Not failures at 803/803 — acceptable for integration smoke.

---

## Recommended Comment Pass

Prioritise **why** comments, not what. Do not start until documentation approved.

### Class-level documentation needed

| File | Topic |
|------|-------|
| `level_simulation.gd` | Subsystem ownership, tick order, topology orchestration |
| `run_director.gd` | State machine, autostart policy, signal connect list |
| `placement_controller.gd` | Transaction kinds, billing rules, split validation |
| `demand_dispatcher.gd` | Commitment model, revalidation, no-route categories |
| `progression_system.gd` | Pause restore delegation to RunDirector |
| `upgrade_service.gd` | Placement modes vs inventory |
| `grid_graph.gd` | Edge ID lifecycle across splits |

### Public APIs needing `##` docs

- `LevelSimulation.validate_topology_split` / `apply_topology_change`
- `RunDirector.start_new_run` / `restart_run` / `is_placement_input_allowed`
- `ProgressionSystem.resolve_current_reward_by_upgrade_id`
- `UpgradeService.ensure_candidates` / `apply_selected_reward`
- `PlacementController.commit_draft` / `delete_connection_selection`
- `SinkSystem.deliver_request` / `register_sink`

### Non-obvious invariants

| Invariant | File |
|-----------|------|
| Original edge IDs survive splits | `route_topology_migrator.gd`, `edge_split_migration.gd` |
| Committed routes not continuously rerouted | `demand_dispatcher.gd` |
| Active jobs retain enqueue duration | `generator_system.gd` |
| Reward pause snapshot restore path | `progression_system.gd` + `run_director.gd` |
| Player pause vs reward pause | `run_director.gd`, `run_pause_snapshot.gd` |
| SUPER → cycle advance only after resolution | `progression_system.gd` |
| Run serialization excludes spatial state | `run_serialization.gd` |
| Universal starting gen == super token | `run_director.gd`, `PowerSource.gd` |
| Restart registry clearing order | `run_director.gd` `_reset_subsystems` |

### Formulas needing intent comments

- `ProgressionValidator.compute_milestone_threshold`
- `draft_wire_cost` / `_wire_cost_for_transaction`
- `RewardGenerator._seed_for`
- `SpawnPhaseConfig` trigger evaluation

### Already self-explanatory (minimal comments)

- `run_state.gd` enum
- `visual_layers.gd` constants
- `energy_tier.gd` (if thin wrappers)
- `test_suite_runner.gd` assertions

### Stale comments to remove

- `GameState.gd` header claiming full game hub — sim moved to LevelSimulation
- `GameManager.gd` adaptive reward pool comment — legacy path
- `GridManager` “starter generator” era comments if any remain

### TODOs → tracked debt

| TODO pattern | Convert to |
|--------------|------------|
| Any “will use distance map” | H1 dual state |
| Save/load completion notes | H4 spatial serialization |
| Legacy CHOOSING placement in InputManager | M2 legacy GameManager |

### Comment pass priority order

1. `run_director.gd` + `progression_system.gd` (pause/win)
2. `placement_controller.gd` + `level_simulation.gd` (topology)
3. `demand_dispatcher.gd` + `generator_system.gd` (commitment)
4. `run_serialization.gd` (honest limitations)
5. Autoload headers (legacy vs active)
