# PowerGrid Architecture

## Layers

| Layer | Owner | Authority |
|-------|-------|-----------|
| Input | `InputManager` | Pointer, draft, preview, deletion UX |
| Placement | `PlacementController` | Rules, transactions, inventory timing |
| Simulation | `LevelSimulation` on `Main` | Session `GridGraph` + binding |
| Spatial | `GridManager` (autoload) | Cell occupancy, coords, entity host |
| Visual wires | `Wire` + `GridGraphBinding` weak refs | Path-context rendering |

**Topology authority:** `GridGraph` only.

## LevelSimulation ownership

```
Main (Node2D)
  └── LevelSimulation (Node)
        ├── graph: GridGraph
        ├── binding: GridGraphBinding
        └── placement: PlacementController
```

- Not an autoload.
- `GridManager.register_level_simulation(sim)` stores a reference for spatial hooks only.
- `GridManager.add_entity()` → `register_infrastructure()` (idempotent).

## GridGraphBinding

Maps `graph_node_id` / `graph_edge_id` → weak scene refs only. Spatial queries use `GridGraph.get_node_at_cell()`, `find_interior_wire_cell_edge_id()`.

## Graph API additions (Stage 2)

```gdscript
enum SplitDirection { BRANCH_OUT, MERGE_IN }

func validate_split_and_add_edge(
    existing_edge_id: int,
    split_cell: Vector3i,
    direction: SplitDirection,
    external_node_id: int,
    new_edge_path: Array[Vector3i],
) -> GraphOpResult

func split_and_add_edge(...) -> GraphOpResult  # same parameters
```

## Tests

- `tests/project.godot` — isolated runner with stub autoloads
- Graph: 103 tests; Placement: 20 tests

## References

- `POWERGRID_MVP.md`, `AGENTS.md`, `CURRENT_STAGE.md`
