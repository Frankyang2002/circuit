# Testing Guide

---

## Verified Baseline

```text
Full suite: 803 / 803 assertions, 0 failures
Stage 11-only: 94 assertions, 0 failures
```

---

## Correct Repository-Root Command

```powershell
Get-Process godot* -ErrorAction SilentlyContinue | Stop-Process -Force

& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" `
  --headless `
  --path "C:\Users\yangf\OneDrive\Documents\circuit" `
  -s res://tests/run_tests.gd `
  *> tests/full_suite_run.log
```

Summarize without loading full log:

```powershell
Select-String `
  -Path tests/full_suite_run.log `
  -Pattern "Total:|FAIL|SCRIPT ERROR|Parse Error|ERROR:"
```

Stage 11 only:

```powershell
& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" `
  --headless `
  --path "C:\Users\yangf\OneDrive\Documents\circuit" `
  -s res://tests/run_stage11_only.gd
```

---

## Why Individual Suites Cannot Run with `-s` Directly

- Suite files (e.g. `test_sink_system.gd`) extend **`RefCounted`**, not `SceneTree`
- Godot `-s` expects a script with `_init` on a scene tree entry point
- Suites expose **`run_all() -> Dictionary`** with `{failures, tests_started, tests_completed}`
- **`run_tests.gd`** extends `SceneTree`, instantiates each suite, aggregates counts, calls `quit(code)`

---

## Full Runner Architecture

**`tests/run_tests.gd`**:

1. `RunTestContext.scene_tree = self` — provides `Engine.get_main_loop()` access during `_init`
2. Preloads 33 suite constants
3. Sequential `Suite.new().run_all()` — order matters for human readability, not dependencies
4. Exit `1` if `failures > 0` or `started != completed`, else `0`

**`tests/sim/test_suite_runner.gd`** — shared assertion helpers (`assert_eq`, `assert_true`, etc.)

**`tests/sim/run_test_context.gd`** — static `scene_tree` ref for integration tests needing nodes

---

## Stage-Specific Runners

| Runner | Scope |
|--------|-------|
| `run_tests.gd` | All 33 suites |
| `run_stage11_only.gd` | 6 Stage 11 suites |

---

## Assertion Reporting

Suites increment `tests_started` per case, `tests_completed` on finish, `failures` on assertion mismatch. Runner prints:

```text
Total: started=N completed=N failures=F
```

---

## Test Stubs and Dictionary Harnesses

| Stub | Purpose |
|------|---------|
| `stubs/grid_manager_stub.gd` | Minimal grid without autoload |
| `stubs/game_state_stub.gd` | Game state enum |
| `stubs/progression_sim_stub.gd` | Lightweight LevelSimulation stand-in |

Many suites build **dictionary-backed** fake graphs/inventories via `PlacementController.test_*` overrides.

---

## Deterministic RNG Testing

- Run config `run_seed = 1337`
- Reward seeds: `hash(run_seed:milestone_key:generation_index)`
- Sink timing: `SimRandom` with explicit seeds in sink tests

---

## Expected-Error Testing

- `PlacementRejection` logging — tests assert rejection **codes**, not console silence
- `push_warning` on serialization load without spatial snapshot — expected in RS* tests

---

## Test Teardown

Integration tests (Stage 11 reset/state):

- `autostart_run = false`
- `PROCESS_MODE_DISABLED` on sim
- `grid.clear_infrastructure(sim)` in teardown
- `sim.queue_free()` — may produce **nonfatal** `ObjectDB instances leaked` at process exit

---

## Manual editor verification

Automated baseline is **803 / 803** from headless `run_tests.gd`. The checklist in `CURRENT_STAGE.md` (pause, restart, connect generator, upgrade tools) is **not** covered by automated tests and remains a separate manual step unless explicitly performed in the editor.

Background tasks exiting `4294967295` indicate killed/overlapping Godot processes, not test failures. Always **`Stop-Process godot*`** before headless runs.

---

## Adding a New Suite Safely

1. Create `tests/sim/test_<feature>.gd` extending `RefCounted`
2. Implement `run_all() -> Dictionary` using `test_suite_runner` helpers
3. Add `const` preload + `run_all()` call in **`run_tests.gd`** (and stage runner if applicable)
4. Run full suite once from repo root; grep summary only
5. Do not rely on autoloads unless using stubs or explicit `RunTestContext.scene_tree`

### Checklist

- [ ] No interaction with stale global autoload state without reset
- [ ] Integration tests disable autostart and `_process`
- [ ] Assertions target behavior, not log strings (unless testing rejection codes)
- [ ] Register in `run_tests.gd`

---

## Suite Inventory (33)

Graph/placement (9), sink, dispatch, generator, packet (4), visual/merge/congestion/anim/topology (5), transformer (3), progression (5), upgrade/startup stage10 (2), run stage11 (6).
