# Current Stage — Handoff

**Last updated:** 2026-06-15  
**Completed:** Stage 1 fixes + Stage 2 wire placement integration  
**Next:** Stage 3+ (demand, packets, production) — not started

---

## Stage 1 bug fixes (pre-Stage 2)

| Bug | Location | Exact error | Root cause |
|-----|----------|-------------|------------|
| Cycle path walk | `grid_graph.gd` ~264 | `Out of bounds get index '-1' (on base: 'Dictionary')` | `parents[to_node_id] = NOT_FOUND_ID` (-1); walk used `parents[walker]` including sentinel |
| Nil `add_edge` result | `grid_graph.gd` ~117 | `Invalid access to property 'ok' on Nil` | `_validate_edge_add` called crashing `get_cycle_if_edge_added`; validation returned nothing |
| Split result typing | `grid_graph.gd` ~389 | `Invalid assignment of 'edge_ids' with type 'Array'` | Untyped literal assigned to `Array[int]` on `GraphOpResult` |

**Why 62 tests reported 0 failures:** assertions like `_assert_false(reverse.ok)` threw when `reverse` was `Nil`, aborting the assertion before `_failures` incremented. Script errors did not fail the suite.

**Regression tests added:** R1–R3 in `test_grid_graph.gd`; split-and-add tests S1–S2.

---

## Stage 2 implemented

- `LevelSimulation` node on `Main` — owns `GridGraph`, `GridGraphBinding`, `PlacementController`
- Single registration path: `GridManager.add_entity()` → `LevelSimulation.register_infrastructure()` (idempotent); one-time grid backfill on sim `_ready` for autoload ordering
- `PlacementController` — node↔node, wire↔node, node↔wire; rejects wire↔wire; BASE-only; inventory after commit
- `GridGraph.validate_split_and_add_edge` / `split_and_add_edge` — matching params, `GraphOpResult` returns, atomic validate-then-commit
- Path-derived wire visuals via `Wire.set_path_context()` — no adjacency mirroring
- Junction markers as infrastructure visuals (no inventory)
- Degree-zero junction cleanup on delete
- ABOVE/BELOW placement disabled in `InputManager`

---

## Tests

```powershell
& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --headless --path "C:\Users\yangf\OneDrive\Documents\circuit\tests" -s res://run_tests.gd
```

**Last run:** Graph 103 pass, Placement 20 pass, **Total failures: 0**

Main project loads headless without script errors (`--quit-after 3`).

---

## Files created

- `scripts/sim/level_simulation.gd`
- `scripts/sim/grid_graph_binding.gd`
- `scripts/sim/placement_draft.gd`
- `scripts/sim/placement_controller.gd`
- `scenes/Entities/junction/junction_marker.gd`
- `tests/sim/test_placement_controller.gd`
- `tests/sim/stubs/game_state_stub.gd`
- `tests/sim/stubs/grid_manager_stub.gd`

## Files modified

- `scripts/sim/graph/grid_graph.gd` — Stage 1 fixes + split-and-add API
- `tests/sim/test_grid_graph.gd` — regression + split-and-add tests
- `tests/run_tests.gd`, `tests/project.godot`
- `scenes/main.tscn`
- `autoloader/GridManager.gd`, `autoloader/InputManager.gd`
- `scenes/Entities/wire/wire.gd`
- `scenes/Entities/PowerSource/power_source.gd` — `z_index` parse fix

---

## Legacy dependencies (temporary)

| Dependency | Status |
|------------|--------|
| `Entity.input_entities` / `output_entities` | Unused by Stage 2 placement; may remain on entities for unreached code paths |
| `GameState.distance_calculation()` | Not called from wire placement (removed from `InputManager`) |
| `GridManager.loop_check()` | Unused by placement |
| `Power` / packet routing | Unchanged; still legacy |
| ABOVE/BELOW layers | Disabled for player wires in Stage 2 |

---

## Exact next task

Stage 3 planning: demand dispatcher and packet flow per `POWERGRID_MVP.md` — do not extend placement topology further without explicit approval.
