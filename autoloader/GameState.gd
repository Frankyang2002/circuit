extends Node
# Autoload mirror for entity lists, input-mode enum, and legacy wire inventory.
# Authoritative gameplay state lives in LevelSimulation subsystems and UpgradeInventory.

# ----- Constants ------ #
# Constant for z axis definitions for posiiton of things
const ABOVE = 1
const BASE = 0
const BELOW = -1

# Constants for GameState
const NOGRID = -1
const NORMAL = 0
const CHOOSING = 1
const REWARD_SELECT = 2

# ------ Entities ------- #
var sources:Array[PowerSource] = []
var transformers: Array[Transformer]= [] 
var sinks: Array[PowerSink] = []
var powers: Array[Power]

# ----- Ingame Variables ----- #
# Variables
var game_state = NORMAL
var chosen_entity:Entity

# --------- Inventory  ------- #
var wire_inventory: Dictionary = {
	BASE: 10,
	ABOVE: 5,
	BELOW: 5
}


# ---------- Distance Map Section ------------ #
# Legacy BFS used by GameManager (disabled) and scenes/Entities/power/power.gd only.
# The simulation path uses GridGraph reachability, not distance_map.
var distance_map = {
	# distancemap[source.id][sink.id]
}

# ID map for the distance map so that the dictionary keys can be objects, for now wont use it
var id_map = {
	
}


# For each source, BDS through the network to every sink, this creates the shortest distance
func distance_calculation():
	for source in sources:
		distance_map[source.get_instance_id()] = {}
		# We are doing things as if we are a power entity travelling through the wires
		var queue = [{"curr_entity": source, "tier":source.supply_tier, "path":[] as Array[Vector3i]}]
		while queue.size() > 0:
			var current = queue.pop_front()
			var curr_entity:Entity = current["curr_entity"]
			var curr_position:Vector3i = curr_entity.grid_position
			var curr_path:Array[Vector3i] = current["path"].duplicate()
			var curr_tier:int = current["tier"]
			
			# no need to search for a longer path or repeat with an equally same distance path, continue basically should delete the current path
			if curr_path.has(curr_position):
				continue
			else:
				curr_path.append(curr_position)
			
			
			var next_entities = []
			if curr_entity is PowerSink:
				# If sink, we add shortest distance from source to sink to the distance map
				if curr_entity.demand_tier == curr_tier:
					# Initialise source dictionary so that the indexation works
					var source_map:Dictionary = distance_map[source.get_instance_id()]
					if source_map.has(curr_entity.get_instance_id()):
						if distance_map[source.get_instance_id()][curr_entity.get_instance_id()]["distance"] >= curr_path.size():
							distance_map[source.get_instance_id()][curr_entity.get_instance_id()]  = {"path": curr_path, "distance": curr_path.size()}
					else:
						distance_map[source.get_instance_id()][curr_entity.get_instance_id()]  = {"path": curr_path, "distance": curr_path.size()}
			elif curr_entity is Transformer:
				if curr_entity.input_tier == curr_tier:
					next_entities = curr_entity.output_entities
					curr_tier = curr_entity.output_tier
					for queue_entity in entities_to_queue(next_entities, curr_tier, curr_path):
						queue.append(queue_entity)
			elif curr_entity is Wire or curr_entity is PowerSource:
				if curr_entity.output_entities:
					next_entities = curr_entity.output_entities
					# Continues the queue,
					for queue_entity in entities_to_queue(next_entities, curr_tier, curr_path):
						queue.append(queue_entity)

			
			

# Quickly makes it suitable to be used
func entities_to_queue(entities:Array[Entity], tier:int, path:Array[Vector3i]) -> Array[Dictionary]:
	var queue_entity  = [] as Array[Dictionary]
	for entity in entities:
		queue_entity.append({"curr_entity": entity, "tier":tier, "path":path})
	return queue_entity

func get_entity_from_id(id:int):
	return id_map[id]
