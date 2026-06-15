# PowerGrid development instructions

This is a small 2D game made with Godot 4 and typed GDScript.

## Priorities

- Prefer the simplest working implementation.
- Use Godot 4 APIs only.
- Do not use Godot 3 syntax.
- Do not add plugins without approval.
- Do not refactor unrelated code.
- Keep gameplay logic separate from visual effects.
- Avoid unnecessary autoloads and complex architecture.
- Explain any manual scene-tree changes required in Godot.

## Scene files

- Read `.tscn` files to understand node structure.
- Avoid large scene-file rewrites.
- Prefer editing scripts instead of manually generating complex scenes.

## Workflow

- Inspect relevant files before editing.
- Implement one feature at a time.
- Report files changed.
- Mention any manual steps required in Godot.