# Cursor handoff (paste into next chat)

```
Read CURRENT_STAGE.md and ARCHITECTURE.md first.

Stage 1 is done (GridGraph + 62 tests in tests/project.godot). Stage 2 plan
was written but NOT implemented — await plan approval before coding.

Next work: (1) fix graph script errors noted in CURRENT_STAGE.md, then
(2) implement Stage 2 Step 1 — LevelSimulation + GridGraphBinding +
register level generators/sinks. Do not touch demand/packets/production.

Do not use Entity.input_entities/output_entities as authoritative topology.
GridGraph must be level-owned, not an autoload.

Test command (from repository root; uses main project.godot so res:// resolves to production paths):
  godot --headless --path . -s res://tests/run_tests.gd
```

Prior chat: [Stage 1 + Stage 2 plan](f9ec0738-7c25-40d7-a091-91aba5eca0d6)
