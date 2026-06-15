extends RefCounted
class_name GeneratorRuntimeState

var generator_node_id: int = -1
var producible_tiers: Array[int] = []
var enabled: bool = true
var production_slot_count: int = 1
var static_queue_cost: float = 0.0
var is_universal: bool = false
var dedicated_tier: int = 0
