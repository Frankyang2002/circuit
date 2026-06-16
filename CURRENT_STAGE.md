# Current Stage — Handoff

**Last updated:** 2026-06-16  
**Completed:** Stage 1–11  
**Next:** Post-Stage-11 codebase audit and comment pass

---

## Stage 11 verified

Full suite command (repository root):

```powershell
Get-Process godot* -ErrorAction SilentlyContinue | Stop-Process -Force

& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" `
  --headless `
  --path "C:\Users\yangf\OneDrive\Documents\circuit" `
  -s res://tests/run_tests.gd `
  *> tests/full_suite_run.log
```

**Latest full-suite result:** `803 / 803` assertions, `0` failures, exit `0`.

**Stage 11-only runner** (`res://tests/run_stage11_only.gd`): `94` assertions, `0` failures.

---

## Autostart policy

- `LevelSimulation.autostart_run: bool = true` (default for main scene)
- `RunDirector` autostarts only when `autostart_run` is true on `startup_ready`
- Tests disable via `sim.autostart_run = false` before `add_child(sim)`
- `RunTestContext.scene_tree` provides SceneTree access during `run_tests.gd` `_init`
- Integration sims use `PROCESS_MODE_DISABLED` to avoid `_process` during tests

---

## Run-layer serialization

Honest run-layer only: `entity_snapshot_included: false`. Load warns when spatial state is absent.

---

## Expected nonfatal log output

- `[DemandCreated]`, `[ProductionQueued]`, etc. from sim subsystem tests
- `WARNING: ObjectDB instances leaked` / `RID allocations` after LevelSimulation integration tests (nodes queued for free at process exit)

---

## Manual verification (editor)

1. Open `scenes/main.tscn` — one autostart, universal generator at `(0,0,0)`, GREEN sinks at `(3,0,0)` and `(-3,0,0)`, 20 standard wire
2. Pause/resume and restart from RunHud
3. Connect generator to sink, confirm wire inventory and progress
4. Upgrade tools remain available during `RUNNING`
