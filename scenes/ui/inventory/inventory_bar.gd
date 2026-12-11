extends CanvasLayer
class_name InventoryBar

const InventorySlotScene = preload("res://scenes/ui/inventory/inventory_slot.tscn")
const InventoryCatalog = preload("res://scripts/ui/inventory/inventory_catalog.gd")
const GlobalColoursScript = preload("res://autoloader/GlobalColours.gd")

@onready var slots_row: HBoxContainer = $Root/BottomPanel/Margin/Content/SlotsRow
@onready var title_label: Label = $Root/BottomPanel/Margin/Content/TitleLabel
@onready var tooltip_panel: PanelContainer = $Root/TooltipPanel
@onready var tooltip_label: Label = $Root/TooltipPanel/Margin/TooltipLabel
@onready var drag_preview: TextureRect = $Root/DragPreview

const HOTKEY_LABELS: Array[String] = ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"]

var _sim = null
var _slot_nodes: Dictionary = {}
var _selected_slot_id: String = ""
var _drag_slot_id: String = ""
var _drag_origin_slot: InventorySlot = null
var _highlighted_entity: Entity = null

signal layout_changed


func apply_ui_scale_factor(factor: float) -> void:
	var root := get_node_or_null("Root")
	if root is Control:
		(root as Control).scale = Vector2(factor, factor)


func _ready() -> void:
	layer = 16
	add_to_group("inventory_bar")
	add_to_group("ui_scale_root")
	process_mode = Node.PROCESS_MODE_ALWAYS
	var GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
	apply_ui_scale_factor(GameSettingsScript.get_settings().ui_scale)
	if tooltip_panel != null:
		tooltip_panel.visible = false
		var tip_style := StyleBoxFlat.new()
		tip_style.bg_color = GlobalColoursScript.BG_PANEL_RAISED
		tip_style.border_color = GlobalColoursScript.BORDER
		tip_style.set_border_width_all(1)
		tip_style.set_corner_radius_all(6)
		tooltip_panel.add_theme_stylebox_override("panel", tip_style)
	if tooltip_label != null:
		tooltip_label.add_theme_color_override("font_color", GlobalColoursScript.TEXT_PRIMARY)
	if drag_preview != null:
		drag_preview.visible = false
	if title_label != null:
		title_label.text = "Inventory"
		title_label.add_theme_color_override("font_color", GlobalColoursScript.TEXT_SECONDARY)
	set_process_unhandled_input(true)


func _unhandled_input(event: InputEvent) -> void:
	if not _can_use_inventory_hotkeys():
		return
	for index in range(HOTKEY_LABELS.size()):
		var action := "inventory_slot_%d" % (index + 1)
		if event.is_action_pressed(action):
			_select_visible_slot_index(index)
			get_viewport().set_input_as_handled()
			return


func bind_simulation(level_simulation) -> void:
	_sim = level_simulation
	if _sim == null or _sim.upgrade_service == null:
		return
	var service = _sim.upgrade_service
	if not service.inventory_changed.is_connected(_refresh_slots):
		service.inventory_changed.connect(_refresh_slots)
	if not service.summary_changed.is_connected(_refresh_slots):
		service.summary_changed.connect(_refresh_slots)
	_refresh_slots()


func _refresh_slots() -> void:
	if slots_row == null or _sim == null or _sim.upgrade_service == null:
		return
	for child in slots_row.get_children():
		child.queue_free()
	_slot_nodes.clear()
	var slots: Array = _sim.upgrade_service.get_inventory_slots()
	for slot_index in range(slots.size()):
		var slot_data: Dictionary = slots[slot_index].duplicate()
		if slot_index < HOTKEY_LABELS.size():
			slot_data["hotkey"] = HOTKEY_LABELS[slot_index]
		var slot = InventorySlotScene.instantiate() as InventorySlot
		slots_row.add_child(slot)
		slot.configure(slot_data)
		slot.slot_pressed.connect(_on_slot_pressed)
		slot.slot_drag_started.connect(_on_slot_drag_started)
		slot.slot_drag_moved.connect(_on_slot_drag_moved)
		slot.slot_drag_ended.connect(_on_slot_drag_ended)
		slot.mouse_entered.connect(_on_slot_mouse_entered.bind(slot))
		slot.mouse_exited.connect(_on_slot_mouse_exited)
		_slot_nodes[slot_data.get("slot_id", "")] = slot
	_update_selection_highlight()
	call_deferred("_notify_layout_changed")


func get_bottom_reserved_height() -> float:
	var panel = get_node_or_null("Root/BottomPanel")
	if panel is Control:
		return panel.size.y
	return 112.0


func _notify_layout_changed() -> void:
	layout_changed.emit()


func _on_slot_pressed(slot_id: String) -> void:
	_select_inventory_slot(slot_id)


func _select_visible_slot_index(index: int) -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	var slots: Array = _sim.upgrade_service.get_inventory_slots()
	if index < 0 or index >= slots.size():
		return
	var slot_data: Dictionary = slots[index]
	var slot_id: String = String(slot_data.get("slot_id", ""))
	if slot_id.is_empty() or int(slot_data.get("count", 0)) <= 0:
		return
	_select_inventory_slot(slot_id)


func _select_inventory_slot(slot_id: String) -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	_selected_slot_id = slot_id
	_sim.upgrade_service.begin_inventory_slot(slot_id)
	_debug_log_inventory("selected slot=%s mode=%s" % [slot_id, _sim.upgrade_service.placement_mode])
	_update_selection_highlight()


func _can_use_inventory_hotkeys() -> bool:
	if _sim == null or _sim.upgrade_service == null:
		return false
	if not _sim.is_placement_input_allowed():
		return false
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner != null:
		if focus_owner is LineEdit or focus_owner is TextEdit:
			return false
	return true


func _on_slot_drag_started(slot_id: String, slot: InventorySlot) -> void:
	_drag_slot_id = slot_id
	_drag_origin_slot = slot
	GameState.set_token_drag_active(true, slot_id)
	if drag_preview == null:
		return
	drag_preview.texture = InventoryCatalog.icon_for_slot(slot_id)
	drag_preview.visible = true


func _on_slot_drag_moved(slot_id: String, global_pos: Vector2) -> void:
	_update_drag_highlight(slot_id, global_pos)


func _on_slot_drag_ended(slot_id: String, global_pos: Vector2) -> void:
	_clear_drag_highlight()
	GameState.set_token_drag_active(false)
	if drag_preview != null:
		drag_preview.visible = false
	_drag_slot_id = ""
	_drag_origin_slot = null
	if _sim == null or _sim.upgrade_service == null:
		return
	if not _sim.upgrade_service.is_draggable_slot(slot_id):
		return
	var cell: Vector3i = _world_to_grid(global_pos)
	var tokens_before: int = _slot_token_count(slot_id)
	var can_apply: bool = _sim.upgrade_service.can_apply_inventory_to_cell(slot_id, cell)
	_debug_log_inventory(
		"drag_end slot=%s cell=%s can_apply=%s tokens_before=%d mode=%s"
		% [
			slot_id,
			str(cell),
			str(can_apply).to_lower(),
			tokens_before,
			_sim.upgrade_service.placement_mode,
		]
	)
	var result: Dictionary = _sim.upgrade_service.try_apply_inventory_to_cell(slot_id, cell)
	if result.get("ok", false):
		_debug_log_inventory(
			"drag_placed slot=%s tokens_after=%d"
			% [slot_id, _slot_token_count(slot_id)]
		)
		_selected_slot_id = ""
		_update_selection_highlight()
		return
	_debug_log_inventory(
		"drag_rejected slot=%s reason=%s tokens_after=%d"
		% [slot_id, String(result.get("reason", "unknown")), _slot_token_count(slot_id)]
	)
	if _drag_origin_slot != null and is_instance_valid(_drag_origin_slot):
		_drag_origin_slot.restore_after_cancelled_drag()


func _process(_delta: float) -> void:
	if drag_preview != null and drag_preview.visible:
		drag_preview.global_position = get_viewport().get_mouse_position() - Vector2(20, 20)
	if not _drag_slot_id.is_empty():
		_update_drag_highlight(_drag_slot_id, get_viewport().get_mouse_position())


func _update_drag_highlight(slot_id: String, global_pos: Vector2) -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	var cell: Vector3i = _world_to_grid(global_pos)
	var can_apply: bool = _sim.upgrade_service.can_apply_inventory_to_cell(slot_id, cell)
	var entity: Entity = _get_entity_at_cell(cell)
	if can_apply and entity != null and entity != _highlighted_entity:
		_clear_drag_highlight()
		_highlighted_entity = entity
		if _highlighted_entity.has_method("loop_indication"):
			_highlighted_entity.loop_indication()
		else:
			_highlighted_entity.modulate = Color(1.2, 1.25, 1.0, 1.0)
	elif not can_apply:
		_clear_drag_highlight()


func _clear_drag_highlight() -> void:
	if _highlighted_entity != null and is_instance_valid(_highlighted_entity):
		_highlighted_entity.modulate = Color.WHITE
	_highlighted_entity = null


func _on_slot_mouse_entered(slot: InventorySlot) -> void:
	if tooltip_panel == null or tooltip_label == null:
		return
	if slot.slot_description.is_empty():
		tooltip_panel.visible = false
		return
	tooltip_label.text = slot.slot_description
	tooltip_panel.visible = true
	tooltip_panel.global_position = slot.global_position + Vector2(0, -tooltip_panel.size.y - 8)


func _on_slot_mouse_exited() -> void:
	if tooltip_panel != null:
		tooltip_panel.visible = false


func _update_selection_highlight() -> void:
	for slot_id in _slot_nodes.keys():
		var slot = _slot_nodes[slot_id]
		if slot != null:
			slot.set_selected(slot_id == _selected_slot_id)


func _world_to_grid(global_pos: Vector2) -> Vector3i:
	var grid = get_node_or_null("/root/GridManager")
	if grid == null:
		return Vector3i.ZERO
	var canvas_transform: Transform2D = get_viewport().get_canvas_transform()
	var world_pos: Vector2 = canvas_transform.affine_inverse() * global_pos
	return grid.world_to_grid(world_pos, GameState.BASE)


func _get_entity_at_cell(cell: Vector3i) -> Entity:
	var grid = get_node_or_null("/root/GridManager")
	if grid == null:
		return null
	return grid.get_infrastructure(cell)


func _slot_token_count(slot_id: String) -> int:
	if _sim == null or _sim.upgrade_service == null or _sim.upgrade_service.inventory == null:
		return 0
	var inventory = _sim.upgrade_service.inventory
	match slot_id:
		"universal_generator":
			return inventory.universal_generator_tokens
		"transformer_up":
			return inventory.generic_step_up_tokens
		"transformer_down":
			return inventory.generic_step_down_tokens
		_:
			if slot_id.begins_with("generator_t"):
				return inventory.get_generator_token_count(
					int(slot_id.substr("generator_t".length()))
				)
	return 0


func _debug_log_inventory(message: String) -> void:
	if not GameState.show_debug_ui:
		return
	print("[InventoryInput] %s" % message)
