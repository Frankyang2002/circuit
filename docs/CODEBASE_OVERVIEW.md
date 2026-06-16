# Codebase Overview

**PowerGrid (project name: `circuit`)** is a 2D Godot 4 grid-based power-routing game. The player draws wires to connect generators to sinks, satisfies tiered energy demand, earns progression rewards, and manages a run until win or loss.

**Verified baseline:** 803 / 803 assertions, 0 failures (full suite); Stage 11-only: 94 assertions.

---

## Game Summary

Players place **standard** or **fast** wire on a cardinal grid, branch from existing edges, and route power through **dedicated** or **universal** generators and **transformers**. **Sinks** cycle through powered → requesting → critical → failed states. Successful deliveries increase **total progress**, crossing **milestones** that queue **minor / major / super** upgrade choices. **RunDirector** orchestrates spawn phases, failure limits, pause, restart, and win/loss.

---

## Current Feature Set (Stages 1–11)

| Area | Capability |
|------|------------|
| Grid & graph | Logical `GridGraph` + spatial `GridManager` binding |
| Placement | Draft → validate → commit; edge split/merge; orphan prune; inventory billing |
| Routing | `RouteFinder` + committed routes; topology migration on splits |
| Production | Generator queues, EDF scheduling, production jobs |
| Transit | Packet movement, edge occupancy, merge arbitration, congestion metrics |
| Transformers | Tier conversion queues and admission |
| Sinks | Lifecycle, demand requests, failure countdown |
| Progression | Two cycles, 8 milestones each, reward queue, pause on reward |
| Upgrades | 22 MVP definitions; inventory, modifiers, placement tokens |
| Run loop | Config-driven autostart, phases, dynamic sink spawn, restart |
| UI | Progression bar, reward modal, upgrade tools, run HUD |
| Tests | 33 headless suites via `run_tests.gd` |

---

## Folder Tree and Responsibilities

```
circuit/
├── autoloader/          # Godot autoload singletons (4)
├── scenes/              # Main scene, entities, UI
├── scripts/
│   ├── sim/             # Core simulation (graph, placement, dispatch, etc.)
│   ├── progression/     # Cycles, milestones, reward queue
│   ├── run/             # RunDirector, spawn, serialization
│   ├── upgrades/        # Definitions, inventory, reward generation
│   └── visual/          # z-index layering, tier sprites
├── resources/run/       # MVP RunConfig .tres files
├── tests/sim/           # Headless test suites + stubs
├── addons/              # Third-party (antialiased_line2d) — not wired into main flow
├── assets/              # Sprites and imports
└── docs/                # Architecture documentation (this pass)
```

### `autoloader/`

| Belongs | Must not belong | Dependents |
|---------|-----------------|------------|
| Global singletons: grid spatial dict, legacy game state, input routing, disabled legacy progression | Simulation logic, run state, graph topology | All scenes; `InputManager` → `LevelSimulation`; `GridManager` → entity placement |

### `scripts/sim/`

| Belongs | Must not belong | Dependents |
|---------|-----------------|------------|
| `LevelSimulation`, graph, placement, dispatch, generators, transformers, packets, sinks, routing, topology | UI, run lifecycle, upgrade definitions | `LevelSimulation._process`; tests; `RunDirector` reset |
| `graph/` | Node2D visuals | Placement, dispatcher, packet system |
| `route/`, `topology/` | Reward logic | Dispatcher, `LevelSimulation.validate_topology_split` |
| `placement_controller.gd` | Run spawn logic | `InputManager` |

### `scripts/progression/`

| Belongs | Must not belong | Dependents |
|---------|-----------------|------------|
| Cycle library, milestone math, reward queue, pause snapshots | Wire placement, packet physics | `ProgressionHud`, `RunDirector` (super win) |

### `scripts/run/`

| Belongs | Must not belong | Dependents |
|---------|-----------------|------------|
| Run config, spawn, director, serialization | Graph algorithms | `LevelSimulation`, `RunHud`, Stage 11 tests |

### `scripts/upgrades/`

| Belongs | Must not belong | Dependents |
|---------|-----------------|------------|
| Definitions, inventory, modifiers, reward candidates, application | Sink lifecycle | `ProgressionSystem`, `UpgradeToolsPanel`, placement gating |

### `scenes/`

| Belongs | Must not belong | Dependents |
|---------|-----------------|------------|
| Entity scenes (PowerSource, PowerSink, Wire, Transformer), UI canvases | Business rules (keep in scripts) | `GridManager.add_entity`, HUD binding |

### `resources/run/`

| Belongs | Must not belong | Dependents |
|---------|-----------------|------------|
| `RunConfig`, phase, starting-sink `.tres` | Code-defined upgrade defs | `RunDefaults.mvp_config()` |

### `tests/sim/`

| Belongs | Must not belong | Dependents |
|---------|-----------------|------------|
| RefCounted suite classes with `run_all()` | Production gameplay | `run_tests.gd` only |

---

## Important Scenes

| Scene | Role |
|-------|------|
| `scenes/main.tscn` | Root: `LevelSimulation`, `ProgressionHud`, `GridDrawer`, `Camera2D` |
| `scenes/Entities/PowerSource/PowerSource.tscn` | Generator entity (universal + dedicated) |
| `scenes/Entities/PowerSink/PowerSink.tscn` | Sink entity |
| `scenes/Entities/wire/wire.tscn` | Wire segment visual |
| `scenes/ui/progression/progression_hud.tscn` | Composes bar, rewards, tools, run HUD |
| `scenes/ui/run/run_hud.tscn` | Phase, failures, inventory, pause/restart, win/loss panels |

---

## Autoloads (`project.godot`)

| Name | Script | Role |
|------|--------|------|
| `GameState` | `autoloader/GameState.gd` | Entity lists, `game_state` enum, legacy wire inventory, distance map |
| `GridManager` | `autoloader/GridManager.gd` | Spatial grid, entity parenting, world/grid conversion |
| `GameManager` | `autoloader/GameManager.gd` | **Legacy** cycle/reward (`legacy_progression_enabled = false`) |
| `InputManager` | `autoloader/InputManager.gd` | Wire drag/delete, placement draft UI, speed-token clicks |

### Upgrade tools UI

`UpgradeToolsPanel` (`scenes/ui/upgrades/upgrade_tools_panel.gd`) binds to `UpgradeService` via `ProgressionHud.bind_simulation`. It listens to `summary_changed` and `inventory_changed` for label refresh. Button presses call `begin_wire_placement`, `begin_speed_token_mode`, `begin_transformer_placement`, `begin_generator_placement`, or `cancel_placement_mode` — which emit `placement_mode_changed` for HUD display only. Placement commits still flow through `InputManager` → `PlacementController`.

---

## Major Resources

| Path | Type | Purpose |
|------|------|---------|
| `resources/run/mvp_run_config.tres` | `RunConfig` | MVP run defaults |
| `resources/run/phase_01..04.tres` | `SpawnPhaseConfig` | Spawn timing, caps, tier weights |
| `resources/run/starting_sink_a/b.tres` | `StartingSinkConfig` | Starting sink positions/tiers |
| Upgrade definitions | Code in `UpgradeDefaults` | Not `.tres`; built at runtime |
| Progression cycles | Code in `ProgressionDefaults` | `cycle_01` (super 100), `cycle_02` (super 250) |

---

## Major Test Suites

| Group | Files | Focus |
|-------|-------|-------|
| Graph & placement | 9 suites | `GridGraph`, drafts, rejection, inventory, topology |
| Simulation core | 4 suites | Sink, dispatch, generator, packet |
| Visual & congestion | 4 suites | Layers, merge, congestion, sink animation |
| Transformer | 3 suites | Routing, system, integration |
| Progression | 5 suites | Config, system, pause, bar math, integration |
| Stage 10 | 2 suites | Upgrades, startup |
| Stage 11 | 6 suites | Run config, spawn, state, reset, serialization, UI |

Runner: `tests/run_tests.gd` (extends `SceneTree`). Stage filter: `tests/run_stage11_only.gd`.

---

## Recommended Reading Order

1. `docs/RUNTIME_ARCHITECTURE.md` — scene tree and ownership
2. `scripts/sim/level_simulation.gd` — subsystem wiring
3. `scripts/run/run_director.gd` — run lifecycle
4. `docs/SYSTEM_FLOW_GUIDE.md` — end-to-end flows
5. `docs/STATE_OWNERSHIP.md` — authoritative state table
6. `docs/RESET_AND_PAUSE_GUIDE.md` — reset order and pause types
7. `docs/PROGRESSION_AND_UPGRADES.md` — rewards and upgrades
8. `docs/RUN_LOOP_GUIDE.md` — MVP config and spawn
9. `docs/TESTING_GUIDE.md` — how to run tests
10. `docs/EXTENSION_GUIDE.md` — safe extension points
11. `docs/TECHNICAL_DEBT_AUDIT.md` — risks and debt
