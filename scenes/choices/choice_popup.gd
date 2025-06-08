extends CanvasLayer
class_name ChoicePopup

@onready var Choice1:ChoiceCard = $Choice1
@onready var Choice2:ChoiceCard = $Choice2
@onready var Choice3:ChoiceCard = $Choice3

var visuals = {
	"substation": {
		1: preload("res://assets/circle/circle_generator.png"),
		2: preload("res://assets/triangle/triangle_generator.png"),
		3: preload("res://assets/diamond/diamond_generator.png"),
		4: preload("res://assets/pentagon/pentagon_generator.png"),
		5: preload("res://assets/hexagon/hexagon_generator.png"),
	},
	"wires": {
		GameState.BASE: preload("res://assets/additional/Screenshot 2025-05-15 080708.png")
	},
	"Transformer": {
		"up": 0,
		"down": 0
	}
}

func display_choice(choices:Array[Dictionary]):
	show()
	print(choices)
	fill_choice(Choice1,choices[0])
	fill_choice(Choice2,choices[1])
	fill_choice(Choice3,choices[2])


func fill_choice(choice_card:ChoiceCard,choice_dictionary:Dictionary):
	choice_card.stored_choice = choice_dictionary
	match choice_dictionary["entity_name"]:
		"SubStation":
			choice_card.title.text = "Substation"
			choice_card.icon.texture_normal = visuals["substation"][choice_dictionary["tier"]]
			choice_card.description.text = "Generates Power"
		"GridLines":
			choice_card.title.text = "Wires"
			choice_card.icon.texture_normal = visuals["wires"][GameState.BASE] # Placeholder
			choice_card.description.text = "Allows power to move through"
		"Transformer":
			return
