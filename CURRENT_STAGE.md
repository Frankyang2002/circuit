# Current Stage — Handoff

**Last updated:** 2026-06-15  
**Completed:** Stage 1–9, **Stage 10 (real upgrade effects and reward pools)**  
**Next:** Stage 11 (level loop, win/loss, spawn pacing, polished toolbar)

---

## Stage 10 implemented

### Upgrade stack (`scripts/upgrades/`)
- Definitions, balance config, registry, state, inventory, modifiers
- Demand-weighted deterministic `RewardGenerator` with persisted `RewardCandidateSet`
- Transactional `UpgradeApplicationService` with rollback
- `UpgradeService` facade wired into `LevelSimulation`

### Wire model
- Inventory measured in cardinal path length (`PathInterpolator.edge_length_cells`)
- `GridGraphEdge.WireType` (`STANDARD`, `FAST`) serialized on edges
- Split rules: upstream/continuation keep original type; branch uses selected type
- No inventory refund on delete (MVP)
- Fast wire distinct visual (amber core, wider stroke) on normal wire z-layer

### Speed and duration
- Single `UpgradeModifiers` API for packet speed and production duration
- Route scoring and packet movement share the same effective speed formula
- Active generator/transformer jobs retain stored duration; future jobs use new modifiers
- Tier powered duration applies on next successful delivery

### Generators
- Dedicated: `producible_tiers = [N]`, no universal penalty
- Universal: all five tiers, `universal_generator_duration_multiplier = 1.25`
- `PowerSource` default universal with distinct visual modulation

### Rewards
- `ProgressionSystem.resolve_current_reward_by_upgrade_id()` applies upgrade before resolving queue
- Candidate sets owned by `UpgradeService.candidate_sets_by_milestone_key`
- `RewardSelection` shows 1–3 real upgrade choices with metadata
- Failed application keeps reward pending with same candidates

### UX (minimal MVP)
- `UpgradeToolsPanel` (top-right): wire placement, speed token, transformer/generator tokens
- Speed token targeting: panel button + `U` key / click on generator or transformer
- `InputManager` uses upgrade wire inventory when available

### Serialization (in-memory)
- Progression save includes `upgrade_state` payload (levels, inventory, candidates, edge wire types)
- No disk I/O

## Tests

```powershell
& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --headless --path "C:\Users\yangf\OneDrive\Documents\circuit" -s res://tests/run_tests.gd
```

Added `tests/sim/test_upgrade_stage10.gd` covering wire cost, split types, modifiers, generators, rewards, and local assignments.

## Stage 11 boundary (not implemented)

- Sink spawning and escalating demand
- Level start/end, failure limit, win/loss, restart
- Final MVP run loop and reward cadence balancing
- Polished player-facing toolbar (replace debug upgrade panel)
