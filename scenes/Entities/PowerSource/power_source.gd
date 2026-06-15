extends Entity
class_name PowerSource

var supply_tier: int

# Remember to have the sprite for generating power to appear
var create_timer_amount:float = 1.0
var create_timer_remain:float

@onready var sprite:Sprite2D = $Sprite2D

var tier_textures = {
	1: preload("res://assets/circle/circle_generator.png"),
	2: preload("res://assets/triangle/triangle_generator.png"),
	3: preload("res://assets/diamond/diamond_generator.png"),
	4: preload("res://assets/pentagon/pentagon_generator.png"),
	5: preload("res://assets/hexagon/hexagon_generator.png"),
}

# The source creates energy passively with a timer, and power assignment is done when power is created, when wires are placed or demand is created
func _ready() -> void:
	entity_sprite = $Sprite2D
	create_timer_remain = create_timer_amount
	z_index = 5

func _process(delta: float) -> void:
	# Creation only occurs when power is not on the power
	if is_placed:
		if not GridManager.get_power(grid_position):
			create_timer_remain -= delta

		# If we have space, we generate power
		if create_timer_remain <= 0:
			create_timer_remain = create_timer_amount
			var power:Power = GridManager.PowerScene.instantiate()
			power.source = self
			GridManager.add_entity(grid_position,power)

func set_tier(value:int):
	supply_tier = value
	update_sprite()

func update_sprite():
	if tier_textures.has(supply_tier):
		sprite.texture = tier_textures[supply_tier]
	else:
		print("No sprite defined for tier:", supply_tier)
		sprite.texture = null  # or a default fallback
	
