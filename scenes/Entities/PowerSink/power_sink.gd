extends Entity
class_name PowerSink

# This is where we have factory, house, business etc where the power sinks are
var curr_demand:int # Amount of demand for the power to be assigned
var demand_amount:int # Amount of demand added each cycle
var patience_limit:int # How much time before death
var demand_tier:int # What power does it accept
var power_assigned:Dictionary = {
	# Power:Patient amount
}

@onready var label = $Label

var tier_textures = {
	1: preload("res://assets/circle/circle_sink.png"),
	2: preload("res://assets/triangle/triangle_sink.png"),
	3: preload("res://assets/diamond/diamond_sink.png"),
	4: preload("res://assets/pentagon/pentagon_sink.png"),
	5: preload("res://assets/hexagon/hexagon_sink.png"),
}

@onready var sprite:Sprite2D = $Sprite2D

func _ready() -> void:
	demand_amount = 1
	curr_demand = 0
	patience_limit = 30
	z_index = 2
	label.text = str(0)

func _process(delta: float) -> void:
	if GameState.game_state == GameState.NORMAL:
		for power in power_assigned.keys():
			power_assigned[power] -= delta
			if power_assigned[power] < 0:
				GameManager.game_over()

func cycle_pass():
	prepare_demand()

func prepare_demand():
	curr_demand += demand_amount
	label.text = str(curr_demand)

func recieve_power(power: Power):
	power_assigned.erase(power)
	curr_demand -= 1
	GameManager.power_progression += 1
	label.text = str(curr_demand)
	
func set_tier(value:int):
	demand_tier = value
	update_sprite()
	
func update_sprite():
	if tier_textures.has(demand_tier):
		sprite.texture = tier_textures[demand_tier]
	else:
		print("No sprite defined for tier:", demand_tier)
		sprite.texture = null  # or a default fallback
