# Runtime Architecture

---

## Scene Tree at Runtime

```
/root (Viewport)
├── GameState          [autoload Node]
├── GridManager        [autoload Node]
├── GameManager        [autoload Node]
├── InputManager       [autoload Node2D]
└── Main               [Node2D, scenes/main.tscn]
    ├── LevelSimulation [Node]
    │   ├── SinkSystem           [Node]
    │   ├── GeneratorSystem      [Node]
    │   ├── DemandDispatcher     [Node]
    │   ├── PacketSystem         [Node]
    │       └── PacketBinding    [Node]
    │   ├── TransformerSystem    [Node]
    │   ├── ProgressionSystem    [Node]
    │   ├── UpgradeService       [Node]
    │   └── RunDirector          [Node]
    ├── PacketVisuals    [Node2D, created deferred by PacketSystem]
    ├── ProgressionHud   [CanvasLayer, layer 15]
    │   ├── ProgressionBar
    │   ├── RewardSelection
    │   ├── UpgradeToolsPanel
    │   └── RunHud               [CanvasLayer, layer 11]
    ├── PlacementDebugOverlay
    ├── GridDrawer
    └── Camera2D
```

Entity nodes (generators, sinks, wires, transformers) are children of **`GridManager`** after placement.

---

## Ownership Diagram

```mermaid
flowchart TB
    subgraph Autoloads
        GS[GameState]
        GM[GridManager]
        GMgr[GameManager legacy]
        IM[InputManager]
    end

    subgraph Main
        LS[LevelSimulation Node]
        PH[ProgressionHud CanvasLayer]
    end

    subgraph LevelSimulationChildren
        SS[SinkSystem]
        DD[DemandDispatcher]
        GENS[GeneratorSystem]
        TS[TransformerSystem]
        PS[PacketSystem]
        PROG[ProgressionSystem]
        US[UpgradeService]
        RD[RunDirector]
    end

    subgraph RefCountedOwnedByLS
        GG[GridGraph]
        BIND[GridGraphBinding]
        PC[PlacementController]
        GR[GeneratorRegistry]
        TR[TransformerRegistry]
    end

    GM -->|register_level_simulation| LS
    LS --> GG
    LS --> BIND
    LS --> PC
    LS --> GR
    LS --> TR
    LS --> SS & DD & GENS & TS & PS & PROG & US & RD
    IM -->|get_level_simulation| LS
    RD -->|configure| LS
    PROG -->|delivery_completed| SS
    PH -->|bind_simulation| LS
    GS -->|entity lists mirror| GM
```

---

## Object Categories

| Object | Type | Lifetime | Notes |
|--------|------|----------|-------|
| `GameState`, `GridManager`, `GameManager`, `InputManager` | Autoload `Node` | App session | Persist across scene changes |
| `LevelSimulation` + child systems | `Node` | Main scene | Created with `main.tscn` |
| `GridGraph`, `GridGraphBinding`, `PlacementController` | `RefCounted` | Owned by `LevelSimulation` vars | Recreated only on full sim rebuild |
| `GeneratorRegistry`, `TransformerRegistry` | `RefCounted` | Owned by `LevelSimulation` | Cleared on run reset |
| `RunConfig`, phase/sink configs | `Resource` | Loaded per run | Duplicated on restart |
| `UpgradeDefinition` | `Resource` | Registry at configure | Code-built, not scene assets |
| Entity scenes | `Node2D`/`Entity` | Per placement | `queue_free` on reset |

---

## Reference Configuration

| From | To | Mechanism |
|------|-----|-----------|
| `LevelSimulation._ready` | All subsystems | `configure(self)` |
| `GridManager` | `LevelSimulation` | `register_level_simulation(self)` via `/root/GridManager` lookup |
| `RunDirector` | `LevelSimulation` | `configure` + `bind_startup` → `startup_ready` signal |
| `ProgressionHud` | `LevelSimulation` | `Main/LevelSimulation` node path in `_bind_simulation` |
| `InputManager` | `LevelSimulation` | `GridManager.get_level_simulation()` |
| `PacketSystem` | `Main/PacketVisuals` | Deferred `add_child` in `configure` |

**Scene-tree lookups:** `RunDirector`, `ProgressionSystem`, and tests use `/root/GridManager`, `/root/GameState` rather than global `class_name` references (avoids parse-order issues).

---

## Persistence vs Reset

| Persists entire main scene | Reset between runs |
|---------------------------|-------------------|
| Autoload shells (`GridManager.grid` structure, empty after `clear_infrastructure`) | `GridGraph`, bindings, routes, packets |
| `LevelSimulation` node instances | Sink/generator/transformer registries |
| UI canvases | Progression, upgrades, run director counters |
| | Spatial entities (generators, sinks, wires) |
| | `GameState` entity lists (cleared in `clear_infrastructure`) |

---

## Startup Sequence

```mermaid
sequenceDiagram
    participant AL as Autoloads
    participant Main
    participant LS as LevelSimulation
    participant GM as GridManager
    participant RD as RunDirector
    participant Sub as Subsystems

    AL->>AL: _ready (GameState, GridManager, GameManager, InputManager)
    Main->>LS: _ready
    LS->>Sub: create graph, binding, placement, systems
    LS->>Sub: configure(self), wire signals
    LS->>RD: configure, bind_startup
    LS->>GM: register_level_simulation
    LS->>LS: _register_existing_infrastructure
    LS->>RD: startup_ready.emit
    alt autostart_run == true
        RD->>RD: start_new_run(mvp_config)
        RD->>RD: _execute_reset_and_start
        RD->>Sub: reset_for_run, clear graph
        RD->>GM: clear_infrastructure, place starting gen/sinks
        RD->>Sub: set_starting_inventory, connect signals
        RD->>RD: RUNNING
    end
    LS->>LS: _process each frame: RD.advance, then sim subsystems
```

### Step detail

1. **Autoload init** — `GridManager.initialize_grid()` builds empty layer dicts; `GameManager` instantiates legacy `ChoicePopup` (inactive when `legacy_progression_enabled = false`).
2. **Main scene** — `LevelSimulation._ready` constructs all RefCounted + Node children.
3. **Subsystem configure** — Each system receives `LevelSimulation` reference; `sinks.delivery_completed` → `progression_system.on_delivery_completed`.
4. **`startup_ready`** — Emitted after `GridManager.register_level_simulation`.
5. **RunDirector autostart** — If `autostart_run` (default `true`), `start_new_run(RunDefaults.mvp_config())`.
6. **Reset/new-run** — See `docs/RESET_AND_PAUSE_GUIDE.md` and Flow F in `docs/SYSTEM_FLOW_GUIDE.md`.
7. **Starting inventory** — `upgrade_service.set_starting_inventory(20, 0)` from config.
8. **Starting infrastructure** — Universal generator at `(0,0,0)`; two tier-1 sinks at `(3,0,0)` and `(-3,0,0)`.
9. **`RUNNING`** — `run_state = RUNNING`, simulation unpaused, `GameState.game_state = NORMAL`.

---

## Per-Frame Tick Order (`LevelSimulation._process`)

1. `run_director.advance(delta)` — phase timer, spawn timer, failed-sink cleanup
2. Guard: skip sim if `run_state != RUNNING` or sinks paused or `GameState != NORMAL`
3. `sinks.advance`
4. `dispatcher.advance`
5. `generator_system.advance`
6. `transformer_system.advance`
7. `packet_system.advance`

Reward pause and player pause set subsystem `paused = true`, stopping steps 3–7.
