# Testing Guide

## Runners

```text
res://tests/run_tests.gd          all suites
res://tests/run_simulation.gd     graph / routing / placement / packets / transformers
res://tests/run_gameplay.gd       sinks, upgrades, run lifecycle
res://tests/run_campaign.gd       campaign levels, maps, free play, daily
res://tests/run_progression.gd    score curve, rewards, endless
res://tests/run_ui.gd             menus, HUD, tutorials, visuals
```

Diagnostic (not the unit suite): `run_level_pacing.gd`, `run_campaign_pacing.gd`.

## Command

```powershell
Get-Process godot* -ErrorAction SilentlyContinue | Stop-Process -Force

& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" `
    --headless `
    --path "C:\Users\yangf\OneDrive\Documents\circuit" `
    -s res://tests/run_tests.gd
```

Category example: `-s res://tests/run_progression.gd`

Verbose: set environment variable `TEST_VERBOSE=1`.

## Why suites are not `-s` entry points

Suite files extend `RefCounted` and expose `run_all() -> Dictionary`. Godot `-s` needs a `SceneTree` script. `tests/test_harness.gd` plus `tests/run_*.gd` instantiate suites and `quit(code)`.
