extends Node2D
class_name Entity

var grid_position: Vector3i

var entity_sprite: Sprite2D
var is_placed: bool = false
var placed_from_inventory: bool = false
var inventory_slot_id: String = ""
var is_fixed_infrastructure: bool = false


func infrastructure_zone_tier() -> int:
	return 0
