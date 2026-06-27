extends RefCounted
class_name PlacementSnap

## Legacy constant kept for wire-deletion segment proximity (not wire placement snap).
const DEFAULT_THRESHOLD_PX := 32.0


static func resolve_grid_cell(
	mouse_world: Vector2,
	world_to_grid: Callable,
) -> Dictionary:
	var cell: Vector3i = world_to_grid.call(mouse_world)
	return {
		"cell": cell,
		"snapped": true,
		"kind": "grid",
	}


static func dominant_cardinal_step(from_world: Vector2, to_world: Vector2) -> Vector2i:
	var delta := to_world - from_world
	if absf(delta.x) >= absf(delta.y):
		if absf(delta.x) < 0.001:
			return Vector2i.ZERO
		return Vector2i(int(sign(delta.x)), 0)
	if absf(delta.y) < 0.001:
		return Vector2i.ZERO
	return Vector2i(0, int(sign(delta.y)))
