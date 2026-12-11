# Progression and Upgrades

---

## Progression Cycles

Built in **`RewardProgressionConfig.build_library()`**:

| Cycle ID | Super target | Milestones |
|----------|--------------|------------|
| `cycle_01` | 100 | 6 minor, 2 major, 1 super |
| `cycle_02` | 250 | Same pattern |

### Milestone formula

```text
threshold = cycle_start_progress + round((super_target - cycle_start_progress) * normalized_position)
```

- `cycle_start_progress` = previous cycle's `super_target` (0 for cycle_01)
- `normalized_position` per milestone: 0.12, 0.24, 0.38, 0.50, 0.62, 0.76, 0.88, 1.00
- **Milestone key:** `"%s:%s" % [cycle_id, milestone_id]` via `ProgressionValidator.milestone_key`

### Cumulative progress

- **`total_progress`** never resets during a run (only on `reset_for_run`)
- Progress per delivery: default **sink tier** (`ProgressAmountConfig.Mode.SINK_TIER`)

### Super zoom-out

- Bar display: `ProgressionBarMath.display_ratio(total_progress, current_super_target)`
- SUPER milestone at `normalized_position = 1.0` → threshold equals `super_target`

### Reward queue ordering

- FIFO queue (`RewardQueue`); multiple milestones crossed in one delivery enqueue in threshold sort order
- One modal at a time: `peek()` current entry

### Cycle advance timing

**Cycles advance only after SUPER resolution**, not when SUPER is queued:

```gdscript
# progression_system.gd _finalize_reward_resolution
if was_super:
    super_reward_resolved.emit(...)
    _advance_cycle_after_super(resolved_cycle_index)
```

### Candidate persistence

- Stored in `UpgradeService.candidate_sets_by_milestone_key` until selection or reset
- Regenerated via `ensure_candidates` if missing

### Deterministic reward RNG

```gdscript
seed = hash("%d:%s:%d" % [run_seed, milestone_key, generation_index])
```

Uses `UpgradeState.run_seed` (set from run config) and `reward_generation_counter`.

### Demand-weighted tier selection

- **`RewardContextBuilder`** collects active sink tier distribution
- **`RewardWeightConfig`** scales tier-specific minor/major weights
- **`RewardGenerator._pick_tier_specific`**, `_pick_generator` use weighted random from eligible defs

### Reward slot composition

| Type | Slots (3 choices) |
|------|-------------------|
| MINOR | connectivity tag → tier-specific / transformer pair → flexible minor |
| MAJOR | generator token → generator / zone / infrastructure → generator token |
| SUPER | all non-maxed supers (production speed, packet speed, universal generator) |

---

## MVP Upgrade Catalog

Balance values from **`UpgradeBalanceConfig`**.

### Minor upgrades

| ID | State changed | Application | Runtime reader | Stacking | Cap | Serialized |
|----|---------------|-------------|------------------|----------|-----|------------|
| `minor_standard_wire_bundle` | `inventory.standard_wire_length` | `UpgradeApplicationService` WIRE_BUNDLE_STANDARD | `UpgradeService.get_wire_length_available` | Repeatable +10 | None | Yes |
| `minor_fast_wire_bundle` | `inventory.fast_wire_length` | WIRE_BUNDLE_FAST (+4) | Placement draft_wire_type=1 | Repeatable | None | Yes |
| `minor_production_speed_token` | `inventory.production_speed_tokens` | Grant token | `UpgradeService.begin_speed_token_mode` | Repeatable | None | Yes |
| `minor_tier_duration_t1..t5` | `state.tier_duration_level[tier]` | increment +0.15/tier | `UpgradeModifiers.get_tier_powered_duration_multiplier` → `SinkSystem._powered_duration_for_delivery` | +15%/level | 5 | Yes |
| `minor_tier_packet_speed_t1..t5` | `state.tier_packet_speed_level[tier]` | increment | `UpgradeModifiers` → `PacketSystem` speed | +15%/level | 5 | Yes |
| `minor_transformer_pair` | `generic_step_up/down_tokens` | TRANSFORMER_PAIR | `begin_transformer_placement` | Repeatable pair grant | None | Yes |

### Major upgrades

| ID | State changed | Application | Runtime reader | Stacking | Cap | Serialized |
|----|---------------|-------------|------------------|----------|-----|------------|
| `major_generator_t1..t5` | `inventory.generator_tokens_by_tier` | GENERATOR_TOKEN | `UpgradeService.begin_generator_placement` | Repeatable | None | Yes |

### Super upgrades

| ID | State changed | Application | Runtime reader | Stacking | Cap | Serialized |
|----|---------------|-------------|------------------|----------|-----|------------|
| `super_global_production_speed` | `state.global_production_speed_level` | increment | `UpgradeModifiers` → `GeneratorSystem`/`TransformerSystem` duration | +15%/level | 5 | Yes |
| `super_global_packet_speed` | `state.global_packet_speed_level` | increment | `UpgradeModifiers` → packet movement | +15%/level | 5 | Yes |
| `super_universal_generator` | `inventory.universal_generator_tokens` | UNIVERSAL_GENERATOR_TOKEN | Placement → `PowerSource.is_universal=true` | Repeatable | None | Yes |

### Modifier stacking rules

- **Local production speed:** 20% per token, max 3 per building (`max_local_speed_tokens_per_building`)
- **Global production:** multiplicative with local; applies to **future jobs only** (active job duration fixed at enqueue)
- **Fast wire:** `fast_wire_speed_multiplier` 1.5× on edges with wire_type=1
- **Tier duration:** multiplies post-delivery `powered_remaining`

### Universal generator note

Starting run generator and `super_universal_generator` reward use the same **`PowerSource`** scene with `configure_generator_visual(true, 0)` / `is_universal=true`.

---

## Reward Flow Diagram

```mermaid
flowchart TD
    A[delivery_completed] --> B[total_progress += 1]
    B --> C{crossed milestones?}
    C -->|yes| D[enqueue RewardQueueEntry]
    D --> E[capture SimulationPauseSnapshot]
    E --> F[set_simulation_paused + REWARD_SELECT]
    F --> G[reward_ready signal]
    G --> H[ensure_candidates]
    H --> I[UI RewardSelection]
    I --> J[apply_selected_reward]
    J --> K{queue empty?}
    K -->|no| G
    K -->|yes| L[RunDirector._finish_reward_pause_restore]
    J --> M{SUPER?}
    M -->|yes| N[super_reward_resolved → advance cycle]
    N --> O{final cycle?}
    O -->|yes| P[WON]
```

---

## Serialization (progression + upgrades)

Included in **`RunDirector.to_dictionary`**:

- `progression_state` — `ProgressionSystem.to_dictionary`
- `upgrade_state` — `UpgradeService.to_dictionary`

Does **not** include graph, routes, or entity positions.
