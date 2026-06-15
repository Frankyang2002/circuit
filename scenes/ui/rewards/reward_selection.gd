extends CanvasLayer
class_name RewardSelection

const RewardType = preload("../../../scripts/progression/reward_type.gd")

signal choice_selected(upgrade_id: String)

@onready var panel: PanelContainer = $Panel
@onready var title_label: Label = $Panel/VBox/TitleLabel
@onready var choice_buttons: Array = []

var _current_entry = null
var _candidate_ids: Array[String] = []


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


func show_for_entry(entry, candidate_ids: Array, registry = null) -> void:
	_current_entry = entry
	_candidate_ids.clear()
	for raw in candidate_ids:
		_candidate_ids.append(String(raw))

	if entry == null:
		hide_selection()
		return

	var type_name: String = RewardType.type_name(entry.reward_type)
	if title_label != null:
		title_label.text = "%s Reward" % type_name

	for i in range(choice_buttons.size()):
		var button: Button = choice_buttons[i] as Button
		if button == null:
			continue
		if i < _candidate_ids.size():
			button.visible = true
			var upgrade_id: String = _candidate_ids[i]
			var label: String = upgrade_id
			if registry != null and registry.has_method("get_display"):
				var display: Dictionary = registry.get_display(upgrade_id)
				label = String(display.get("display_name", upgrade_id))
				var description: String = String(display.get("description", ""))
				if not description.is_empty():
					button.tooltip_text = description
			button.text = label
		else:
			button.visible = false
	show()


func hide_selection() -> void:
	_current_entry = null
	_candidate_ids.clear()
	hide()


func _on_choice_pressed(choice_index: int) -> void:
	if choice_index < 0 or choice_index >= _candidate_ids.size():
		return
	var upgrade_id: String = _candidate_ids[choice_index]
	choice_selected.emit(upgrade_id)
