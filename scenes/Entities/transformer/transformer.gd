extends Entity
class_name Transformer

var input_tier:int
var output_tier:int
var power:Power

func _ready() -> void:
	z_index = 2
	return

func transform_power():
	power.tier = output_tier
	
func can_input(input_power: Power):
	return input_power.tier == input_tier 

func set_transformation(input_tier:int, output_tier:int):
	
	return
