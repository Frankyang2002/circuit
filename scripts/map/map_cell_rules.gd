extends Resource
class_name MapCellRules

@export var blocks_wires: bool = false
@export var blocks_entities: bool = false
@export var blocks_sink_spawn: bool = false
@export var blocks_power_line_endpoints: bool = false
@export var blocks_power_line_crossing: bool = false


func duplicate_rules() -> MapCellRules:
	var copy := MapCellRules.new()
	copy.blocks_wires = blocks_wires
	copy.blocks_entities = blocks_entities
	copy.blocks_sink_spawn = blocks_sink_spawn
	copy.blocks_power_line_endpoints = blocks_power_line_endpoints
	copy.blocks_power_line_crossing = blocks_power_line_crossing
	return copy
