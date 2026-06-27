extends CanvasLayer
class_name RewardSelection

const RewardType = preload("../../../scripts/progression/reward_type.gd")
const UpgradeRewardCatalog = preload("../../../scripts/ui/rewards/upgrade_reward_catalog.gd")

signal choice_selected(upgrade_id: String)

@onready var dim_overlay: ColorRect = $Root/DimOverlay
@onready var title_label: Label = $Root/TitleLabel
@onready var columns_row: HBoxContainer = $Root/ColumnsRow
@onready var column_panels: Array = [
	$Root/ColumnsRow/Column0,
	$Root/ColumnsRow/Column1,
	$Root/ColumnsRow/Column2,
]

var _current_entry = null
var _candidate_ids: Array[String] = []


func _ready() -> void:
	visible = false
	for i in range(column_panels.size()):
		var panel: PanelContainer = column_panels[i] as PanelContainer
		if panel == null:
			continue
		panel.gui_input.connect(_on_column_gui_input.bind(i))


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
		title_label.text = "%s Reward — choose one" % type_name

	for i in range(column_panels.size()):
		_configure_column(i, registry)

	show()


func hide_selection() -> void:
	_current_entry = null
	_candidate_ids.clear()
	hide()


func _configure_column(index: int, registry) -> void:
	if index >= column_panels.size():
		return
	var panel: PanelContainer = column_panels[index] as PanelContainer
	if panel == null:
		return
	var name_label: Label = panel.get_node_or_null("Margin/VBox/NameLabel") as Label
	var icon_rect: TextureRect = panel.get_node_or_null("Margin/VBox/Icon") as TextureRect
	var desc_label: Label = panel.get_node_or_null("Margin/VBox/DescLabel") as Label
	if index >= _candidate_ids.size():
		panel.visible = false
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	panel.visible = true
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var upgrade_id: String = _candidate_ids[index]
	var display_name: String = upgrade_id
	var description: String = ""
	var icon: Texture2D = null
	if registry != null:
		if registry.has_method("get_display"):
			var display: Dictionary = registry.get_display(upgrade_id)
			display_name = String(display.get("display_name", upgrade_id))
			description = String(display.get("description", ""))
		if registry.has_method("get_definition"):
			icon = UpgradeRewardCatalog.icon_for_upgrade(registry.get_definition(upgrade_id))
	if name_label != null:
		name_label.text = display_name
	if desc_label != null:
		desc_label.text = description
	if icon_rect != null:
		icon_rect.texture = icon
		icon_rect.visible = icon != null


func _on_column_gui_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_choice_pressed(index)


func _on_choice_pressed(choice_index: int) -> void:
	if choice_index < 0 or choice_index >= _candidate_ids.size():
		return
	var upgrade_id: String = _candidate_ids[choice_index]
	choice_selected.emit(upgrade_id)
