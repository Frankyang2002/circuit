# Codebase Overview

**PowerGrid** (Godot project `circuit`) is a 2D grid game: place wires, deliver packets to sinks, take upgrades, and complete a run.

This file tells a developer or agent **where a feature lives**. It is not a full design spec.

---

## Layout

```
autoloader/            # Autoload singletons (see project.godot)
scenes/                # Menu, gameplay, entities, UI
scripts/sim/           # Graph, placement, dispatch, packets, sinks, transformers
scripts/run/           # RunDirector, bootstrap, spawn, free play
scripts/level/         # LevelDefinition, LevelPresets lookup, presets/
scripts/map/           # MapCatalog, MapPresets lookup, MapDefinition, presets/
scripts/upgrades/      # UpgradeService, UpgradeInventory
scripts/balance/       # GameBalance
scripts/progression/   # Cycles, milestones, reward queue
tests/sim/             # Headless suites
docs/                  # Start here for architecture
```

There is no `GameManager` autoload. `GameState` gates input, game speed, and debug UI. It does not own inventory or entity lists.

Campaign levels and maps are **code presets**: one builder script per level/map under `presets/`, shared helpers in `level_preset_helpers.gd` / `map_preset_helpers.gd`, and thin lookup façades (`LevelPresets`, `MapPresets`). There is no `resources/levels/` or `resources/maps/` tree.

```
scripts/level/
  level_presets.gd           # Lookup: get_by_id, all_levels; retired-id aliases for tutorials/old campaign saves
  level_preset_helpers.gd    # Shared spawn_phase / starting-entity / upgrade-pool builders
  presets/level_<id>.gd      # One campaign level each (static build())
scripts/map/
  map_presets.gd             # Lookup: get_by_id (includes Free Play-only maps)
  map_preset_helpers.gd      # Shared zone/expansion/island builders
  presets/map_<id>.gd        # One map each (static build())
```

---

## Autoloads (`project.godot`)

| Name | Script | Role |
|------|--------|------|
| `GameState` | `autoloader/GameState.gd` | `game_state` (`NORMAL` / `REWARD_SELECT`), game speed, debug UI |
| `GridManager` | `autoloader/GridManager.gd` | Spatial cells, entity nodes, world↔grid |
| `InputManager` | `autoloader/InputManager.gd` | Wire / power-line / building / delete input → sim |
| `MapRuntime` | `autoloader/MapRuntime.gd` | Active map rules; `blocks_wire`, `blocks_entity`, `blocks_power_line_endpoint` |
| `SceneManager` | `autoloader/SceneManager.gd` | Menu↔gameplay; `pending_bootstrap` (`RunBootstrap`) |
| `GlobalColours` | `autoloader/GlobalColours.gd` | Palette |
| `MapTerrainColours` | `autoloader/MapTerrainColours.gd` | Map fill colours |

---

## Subsystem ownership

| Subsystem | File | Owns | Does not own |
|-----------|------|------|----------------|
| **LevelSimulation** | `scripts/sim/level_simulation.gd` | Child systems, graph, binding, placement; `notify_topology_changed` | Spatial cells (`GridManager`); run lifecycle (`RunDirector`) |
| **PlacementController** | `scripts/sim/placement_controller.gd` | Ordinary wire draft / commit / delete; public placement façade | Inventory store; power-line internals |
| **PowerLinePlacement** | `scripts/sim/power_line_placement.gd` | Power-line begin / update / cancel / commit | Invoked from `PlacementController`; range from `GameBalance` |
| **GridGraph** | `scripts/sim/graph/grid_graph.gd` | Logical nodes, directed edges, splits / merges | Scene visuals |
| **RouteFinder** | `scripts/sim/route/route_finder.gd` | Best path on the graph (tiers, transformers) | Committed routes |
| **DemandDispatcher** | `scripts/sim/dispatch/demand_dispatcher.gd` | Committed routes; assigning unmet demand | Packet motion; generator job clocks |
| **GeneratorSystem** | `scripts/sim/generator/generator_system.gd` | Production jobs and queues | Generator node list (`GeneratorRegistry`) |
| **TransformerSystem** | `scripts/sim/transformer/transformer_system.gd` | Conversion jobs; packet admission | Transformer registry |
| **PacketSystem** | `scripts/sim/packet/packet_system.gd` | Packet motion, occupancy, merge | Route choice |
| **SinkSystem** | `scripts/sim/sink/sink_system.gd` | Sink lifecycle, demand requests, failure countdown | Spawn placement (`RunDirector` / spawn system) |
| **UpgradeService / UpgradeInventory** | `scripts/upgrades/upgrade_service.gd`, `upgrade_inventory.gd` | Wire / power-line / token counts, upgrade levels, placement mode | Graph topology |
| **GameBalance** | `scripts/balance/game_balance.gd` | Tunables, including `power_line_max_range_cells`, applied at sim start | Per-run starting stock from level / run config |
| **RunDirector** | `scripts/run/run_director.gd` | `run_state`, spawn phases, win / loss, restart | Committed routes; progression totals |
| **LevelPresets** | `scripts/level/level_presets.gd` | `get_all_levels()` / `get_by_id()` | Per-level data in `presets/level_*.gd` |
| **MapCatalog** | `scripts/map/map_catalog.gd` | Map IDs, display names, Free Play pool, Daily lookup | Layout data in `MapPresets` |

Gameplay scene: `scenes/main.tscn` (`LevelSimulation`). Menu runs set `SceneManager.pending_bootstrap`; `RunDirector.start_from_bootstrap()` applies it. Opening the gameplay scene directly can autostart via `LevelSimulation.autostart_run`.

---

## Common feature → files to inspect

| Feature | Start here |
|---------|------------|
| **Ordinary wire placement** | `autoloader/InputManager.gd` → `scripts/sim/placement_controller.gd` → `scripts/sim/graph/grid_graph.gd`; stock `UpgradeService.get_wire_length_available()` |
| **Power-line placement** | `InputManager` → `PlacementController` façade → `scripts/sim/power_line_placement.gd`; range `GameBalance.power_line_max_range_cells` |
| **Demand / packet delivery** | `SinkSystem` (request) → `DemandDispatcher` + `RouteFinder` → `GeneratorSystem` → `PacketSystem` → sink delivery |
| **Transformers** | `TransformerSystem` + `scripts/sim/transformer/`; routing in `RouteFinder` |
| **Run startup** | `SceneManager` + `scripts/run/run_bootstrap.gd` → `RunDirector.start_from_bootstrap`; or `autostart_run` + `RunDefaults` |
| **Upgrades** | `scripts/progression/progression_system.gd` (milestones) → `UpgradeService` / apply service; HUD under `scenes/ui/upgrades/` |
| **Campaign level / map editing** | Level: `scripts/level/presets/level_<id>.gd`. Map geometry: `scripts/map/presets/map_<id>.gd`. Lookup: `level_presets.gd`, `map_presets.gd`, `map_catalog.gd`. See `docs/GAMEPLAY_TUNING_GUIDE.md` → Editing a campaign level. |

---

## Tests

Headless suites live in `tests/sim/`. Runners: `tests/run_tests.gd` (all), plus `run_simulation.gd`, `run_gameplay.gd`, `run_campaign.gd`, `run_progression.gd`, `run_ui.gd`. Placement harness: `tests/sim/sim_test_factory.gd`. Gameplay numbers: `docs/GAMEPLAY_TUNING_GUIDE.md`.
