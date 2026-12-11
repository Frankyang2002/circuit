extends RefCounted
class_name PowerLineCost

## Central rule for power-line inventory: one item per completed connection.
const ITEMS_PER_CONNECTION: int = 1


static func placement_cost(_from_cell: Vector3i, _to_cell: Vector3i) -> int:
	return ITEMS_PER_CONNECTION


static func refund_for_edge(_edge) -> int:
	return ITEMS_PER_CONNECTION
