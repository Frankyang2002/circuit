extends CanvasLayer
class_name RewardSelection

const RewardType = preload("../../../scripts/progression/reward_type.gd")

signal choice_selected(choice_index: int)

@onready var panel: PanelContainer = $Panel
@onready var title_label: Label = $Panel/VBox/TitleLabel
@onready var choice_buttons: Array = []

var _current_entry = null


func _ready() -> void:
	visible = false
	var vbox = panel.get_node_or_null("VBox")
	if vbox != null:
		for i in range(3):
			var button: Button = vbox.get_node_or_null("Choice%d" % (i + 1)) as Button
			if button != null:
				choice_buttons.append(button)
				var index: int = i
				button.pressed.connect(func() -> void:
					_on_choice_pressed(index)
				)


func show_for_entry(entry) -> void:
	_current_entry = entry
	if entry == null:
		hide()
		return
	var type_name: String = RewardType.type_name(entry.reward_type)
	if title_label != null:
		title_label.text = "%s Reward" % type_name
	for i in range(choice_buttons.size()):
		var button: Button = choice_buttons[i] as Button
		if button != null:
			button.text = "Placeholder %s" % char(65 + i)
	show()


func hide_selection() -> void:
	_current_entry = null
	hide()


func _on_choice_pressed(choice_index: int) -> void:
	choice_selected.emit(choice_index)
	hide_selection()
