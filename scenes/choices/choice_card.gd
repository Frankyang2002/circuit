extends Control

class_name ChoiceCard

@onready var title:Label = $VBoxContainer/Title
@onready var icon:TextureButton = $VBoxContainer/CenterContainer/Icon
@onready var description:Label = $VBoxContainer/Description

# The choice that comes from
var stored_choice:Dictionary

func _process(delta: float) -> void:
	if icon.button_pressed:
		GameManager.generate_rewards(stored_choice)
