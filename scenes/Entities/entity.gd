extends Node2D
class_name Entity

# Input and output is done entity to entity rather than grid so that i can do the 3 levels of grids
var input_entities:Array[Entity] = []
var output_entities:Array[Entity] = []

# Its own position on the grid
var grid_position:Vector3i

var entity_sprite:Sprite2D
var is_placed:bool = false
var placed_from_inventory: bool = false
var inventory_slot_id: String = ""
