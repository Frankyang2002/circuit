extends Node
# Takes care of round, progression etc, manages the flow of the game

const ABOVE = GameState.ABOVE
const BASE = GameState.BASE
const BELOW = GameState.BELOW


var legacy_progression_enabled: bool = false

var power_progression:int = 0
var power_checkpoints = [2, 5, 20, 100, 200]

var cycle:int = 0
var cycle_timer:float
var cycle_length:float = 5.0
var cycle_active:bool = true


var map_limit = Vector2i(4,2)

# Actually, choosing substation or a transformer allows the player to place it immediately and permanently so that it isnt too random for the player
# Will do adaptive reward pool if i finish the game
var reward_pool = {
	"Entity_Type": {
		"Wires": 0.0,
		"Substation": 0.6,
		"Transformer": 0.0
	},
	"Wires": {
		ABOVE: 0.0,
		BASE: 0.75,
		BELOW: 0.00
	},
	"Substation": {
		1: 0.05,
		2: 0.2,
		3: 0.5,
		4: 0.2,
		5: 0.05
	},
	"Transformer": {
		"Input_Tier": {
			1: 0.05,
			2: 0.2,
			3: 0.5,
			4: 0.2,
			5: 0.05
		},
		"Output_Tier": {
			1: 0.05,
			2: 0.2,
			3: 0.5,
			4: 0.2,
			5: 0.05
		}
	}
}

var ChoicePopupScene = preload("res://scenes/choices/choice_popup.tscn")
var choice_popup: ChoicePopup
var choice_amount = 3

func _ready() -> void:
	choice_popup = ChoicePopupScene.instantiate()
	add_child(choice_popup)
	choice_popup.hide()
	GameState.distance_calculation()

# Timer for each cycle
func _process(delta: float) -> void:
	if not legacy_progression_enabled:
		if cycle_active:
			_process_cycle_timer(delta)
		return
	if GameState.game_state == GameState.NORMAL:
		if power_progression in power_checkpoints:
			next_phase()
			power_checkpoints.erase(power_progression)
	if cycle_active:
		_process_cycle_timer(delta)


func _process_cycle_timer(delta: float) -> void:
	if GameState.game_state != GameState.NORMAL:
		return
	cycle_timer -= delta
	if cycle_timer <= 0.0:
		cycle_active = false
		next_cycle()

func next_cycle():
	#print("next cycle")
	cycle_timer = cycle_length
	cycle_active = true
	if cycle % 20 == 0:
		spawn_sink()

func next_phase():
	if not legacy_progression_enabled:
		return
	cycle_active = false
	generate_choices()

func generate_choices():
	GameState.game_state = GameState.NOGRID
	InputManager.is_dragging = false
	var choices:Array[Dictionary] = [] as Array[Dictionary]
	for choice in range(choice_amount):
		# Get an entity type
		var entity_type:String = choice_from_pool(reward_pool["Entity_Type"])
		var choice_text:String = ""
		var choice_name:String = ""
		match entity_type:
			"Wires":
				var wire_type:int = choice_from_pool(reward_pool["Wires"])
				var wire_amount:int = 0
				match wire_type:
					ABOVE:
						choice_name = "PowerLines"
						choice_text = "Allows High Voltage power to travel above the power grid. Power lines cannot cross or split off"
						wire_amount = 3
					BASE:
						choice_name = "GridLines"
						choice_text = "Can split off and have many inputs and outputs. Accepts all Voltage Levels"
						wire_amount = 5
					BELOW:
						choice_name = "UndergroundWires"
						choice_text = "Cannot support high Voltage Levels"
						wire_amount = 3
				
				choices.append({
					"type":wire_type,
					"entity_name": choice_name,
					"text": choice_text,
					"amount": wire_amount
				})
			"Substation":
				var output_tier:int = choice_from_pool(reward_pool["Substation"])
				choices.append({
					"tier":output_tier,
					"entity_name": "SubStation",
					"text": "A Power Source that outputs power, placed after chosen permanently on the grid"
				})
			"Transformer":
				var input_tier:int = choice_from_pool(reward_pool["Substation"]["Input_Tier"])
				var output_tier:int = choice_from_pool(reward_pool["Substation"]["Output_Tier"])
				choices.append({
					"tiers": {
						"Input_Tier": input_tier,
						"Output_Tier": output_tier
					},
					"entity_name": "Transformer",
					"text": "A device that either increases or decreases the voltage of the inputted power"
				})
	choice_popup.display_choice(choices)
	
	

# Give to player the reward when choosing a choice
func generate_rewards(dict:Dictionary):
	choice_popup.hide()
	match dict["entity_name"]:
		"GridLines": 
			GameState.wire_inventory[dict["type"]] += dict["amount"]
			transition_state_normal()
		"SubStation":
			var new_powersource:PowerSource = GridManager.PowerSourceScene.instantiate()
			GridManager.add_child(new_powersource)
			new_powersource.hide()
			new_powersource.set_tier(dict["tier"])
			entity_reward_placement(new_powersource)
		"Transformer":
			var new_transformer = 0
			new_transformer.input_tier = dict["tiers"]["Input_Tier"]
			new_transformer.output_tier = dict["tiers"]["Output_Tier"]
			entity_reward_placement(new_transformer)
	
	

# The state when the player chooses where to place the substation or transformer when getting the reward for it
func entity_reward_placement(entity:Entity): 
	GameState.game_state = GameState.CHOOSING
	GameState.chosen_entity = entity
	
	

func choice_from_pool(dict:Dictionary):
	var total_weight = 0.0
	for weight in dict.values():
		total_weight += weight
	var rand = randf() * total_weight
	var cumulative = 0.0
	for key in dict.keys():
		cumulative += dict[key]
		if rand < cumulative:
			return key
	return null


# Spawn sink algorithm,
func spawn_sink():
	var spawn_prob_dict= {
		"begin_prob": {
			3:0.5,
			4:0.5
		},
		"full_prob": {
			1:0.1,
			2:0.25,
			3:0.30,
			4:0.25,
			5:0.1
		}
	}
	var spawn_probs = {}
	var sink_tier = 3
	if cycle in [0,3,6,9]:
		sink_tier = 3
	elif cycle in [12,15]:
		sink_tier = 4
	elif cycle in [18,21]:
		sink_tier = choice_from_pool(spawn_prob_dict["begin_prob"])
	else:
		sink_tier = choice_from_pool(spawn_prob_dict["full_prob"])
	
	var power_sink:PowerSink = GridManager.PowerSinkScene.instantiate()
	power_sink.set_tier(sink_tier)
	while not place_sink(power_sink):
		continue
	
func place_sink(sink:PowerSink):
	var sink_position:Vector3i = Vector3i(randi_range(-map_limit.x,map_limit.x),randi_range(-map_limit.y,map_limit.y),0)
	# Do not place sink if it has already infrastructure
	if GridManager.get_infrastructure(sink_position):
		return false
	GridManager.add_entity(sink_position, sink)
	return true


# Legacy demand path disabled in Stage 3. Sink lifecycle is owned by LevelSimulation.sinks.
func create_demand() -> void:
	pass

func game_over():
	print("game_over")

func transition_state_normal():
	GameState.game_state = GameState.NORMAL
	cycle_active = true
