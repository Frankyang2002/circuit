# Current Stage — Handoff

**Last updated:** 2026-06-15  
**Completed:** Stage 1 graph, Stage 2 placement, Stage 3 sink lifecycle, Stage 4 dispatch & routing, Stage 5 generator production, Stage 6 packet release & movement, Stage 7 merge arbitration & congestion metrics, Stage 8 topology preservation & transformer conversion, **Stage 9 progression foundation**  
**Next:** Stage 10 (real upgrade effects and reward pools)

---

## Stage 9 implemented

### Progression core
- `ProgressionSystem` with cumulative `total_progress`, cycle-relative milestone thresholds, reward queue, serialization
- `ProgressionCycleConfig` / `ProgressionCycleLibrary` with full-library validation
- Cycle-qualified milestone keys (`cycle_id:milestone_id`)
- `cycle_entry_progress` guard prevents immediate next-cycle milestone triggers
- Super reward resolves before cycle advance; queued rewards processed in threshold order

### Delivery integration
- `SinkSystem.delivery_completed` emitted only from `deliver_request()`
- Wired in `LevelSimulation`; debug delivery does not grant progress

### Pause integration
- `SimulationPauseSnapshot` captures game state + all five simulation `paused` flags
- Snapshot captured once when reward queue goes 0→1; restored individually when queue empties

### UI
- Top-centre `ProgressionHud` with `ProgressionBar` (tweened fill, super zoom-out) and `TickOverlay` absolute positioning
- `RewardSelection` placeholder modal; `ProgressionHud` owns presentation, `ProgressionSystem` owns queue

### Legacy disabled
- `GameManager.legacy_progression_enabled = false` gates old checkpoint flow

### Initial cycles
- Cycle 1: 0→100 (8 milestones + super)
- Cycle 2: 100→250 (same normalized pattern, cycle-relative thresholds)

## Stage 10 boundary (not implemented)

- Real upgrade effects (generator speed, queue capacity, transformer buffers, packet speed, wire capacity, route scoring)
- Reward pools and specialised generator bonuses
- Dynamic congestion-aware rerouting
- Polished UI, audio, tutorial, win/loss flow
- Disk save/load I/O

## Tests

```powershell
& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --headless --path "C:\Users\yangf\OneDrive\Documents\circuit\tests" -s res://run_tests.gd
```

**Last run:** 558 started / 558 completed, **0 failures**

Progression suites: config (16), system (22), pause (20), bar math (24), integration (15)

## Tick ordering

Frame: sinks → dispatcher → generator → transformer → packet fixed steps

Per packet fixed step: transformer outputs → generator release → movement → transfers → transformer admissions → arrivals → cleanup
