extends Control
class_name MenuPowerItem

const GlobalColoursScript = preload("res://autoloader/GlobalColours.gd")

signal activated(item: MenuPowerItem)
signal double_activated(item: MenuPowerItem)

@export var item_id: StringName = &""
@export var display_text: String = ""
@export var packet_texture: Texture2D
@export var packet_colour: Color = Color.WHITE
@export var target_screen: int = 0
@export var direct_action: StringName = &""
@export var menu_font_size: int = 32
## Delay before single-click activates Quit, so a double-click can cancel it.
@export var quit_double_click_delay: float = 0.22

@onready var wire_visual: Line2D = $WireVisual
@onready var packet_visual: Sprite2D = $PacketVisual
@onready var destination_visual: Sprite2D = $DestinationVisual
@onready var label: Label = $Label
@onready var interaction_area: Control = $InteractionArea

var _home_position: Vector2 = Vector2.ZERO
var _highlighted: bool = false
var _selected: bool = false
var _transition_input_blocked: bool = false
var _packet_original_parent: Node
var _packet_original_index: int = -1
var _packet_home_local_position: Vector2 = Vector2.ZERO
var _packet_home_local_scale: Vector2 = Vector2.ONE
var _packet_home_local_rotation: float = 0.0
var _packet_detached: bool = false
var _pending_single_click: bool = false
var _single_click_token: int = 0
var _packet_base_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	_home_position = packet_visual.position
	label.text = display_text
	label.add_theme_font_size_override("font_size", menu_font_size)
	if packet_texture != null:
		packet_visual.texture = packet_texture
	_fit_packet_visual()
	packet_visual.modulate = packet_colour
	_hide_wire_accent()
	destination_visual.visible = false
	interaction_area.mouse_entered.connect(_on_hover_enter)
	interaction_area.mouse_exited.connect(_on_hover_exit)
	interaction_area.gui_input.connect(_on_gui_input)
	interaction_area.focus_entered.connect(_on_focus_enter)
	interaction_area.focus_exited.connect(_on_focus_exit)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_visual_state()


func _hide_wire_accent() -> void:
	if wire_visual == null:
		return
	wire_visual.visible = false
	wire_visual.points = PackedVector2Array()
	wire_visual.width = 0.0


func configure_from_exports() -> void:
	label.text = display_text
	label.add_theme_font_size_override("font_size", menu_font_size)
	if packet_texture != null:
		packet_visual.texture = packet_texture
	_fit_packet_visual()
	_hide_wire_accent()
	_apply_visual_state()
	packet_visual.modulate = packet_colour


func set_transition_input_blocked(blocked: bool) -> void:
	_transition_input_blocked = blocked
	if interaction_area != null:
		interaction_area.disabled = blocked
		interaction_area.mouse_filter = (
			Control.MOUSE_FILTER_IGNORE if blocked else Control.MOUSE_FILTER_STOP
		)
		if blocked:
			interaction_area.focus_mode = Control.FOCUS_NONE
			if interaction_area.has_focus():
				interaction_area.release_focus()
		else:
			interaction_area.focus_mode = Control.FOCUS_ALL


func get_packet_visual() -> Sprite2D:
	return packet_visual


func detach_packet_for_transition(transition_layer: Node2D) -> Sprite2D:
	if packet_visual == null or transition_layer == null:
		return null
	if _packet_detached:
		return packet_visual
	_packet_original_parent = packet_visual.get_parent()
	_packet_original_index = packet_visual.get_index()
	_packet_home_local_position = packet_visual.position
	_packet_home_local_scale = packet_visual.scale
	_packet_home_local_rotation = packet_visual.rotation
	var preserved_global: Transform2D = packet_visual.global_transform
	_packet_original_parent.remove_child(packet_visual)
	transition_layer.add_child(packet_visual)
	packet_visual.global_transform = preserved_global
	_packet_detached = true
	return packet_visual


func reattach_packet_from_transition() -> void:
	if packet_visual == null or not _packet_detached or _packet_original_parent == null:
		return
	var transition_parent: Node = packet_visual.get_parent()
	if transition_parent != null:
		transition_parent.remove_child(packet_visual)
	_packet_original_parent.add_child(packet_visual)
	if _packet_original_index >= 0:
		_packet_original_parent.move_child(packet_visual, _packet_original_index)
	packet_visual.position = _packet_home_local_position
	packet_visual.scale = _packet_home_local_scale
	packet_visual.rotation = _packet_home_local_rotation
	packet_visual.visible = true
	packet_visual.modulate.a = 1.0
	_packet_detached = false


func get_packet_global_position() -> Vector2:
	if packet_visual == null:
		return global_position
	return packet_visual.global_position


func is_packet_detached() -> bool:
	return _packet_detached


func play_select_animation() -> void:
	if _packet_detached:
		return
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	var target := _home_position + Vector2(48, 0)
	if direct_action == &"quit":
		target = destination_visual.position
		destination_visual.visible = true
	tween.tween_property(packet_visual, "position", target, 0.35)
	await tween.finished


func reset_visual_state() -> void:
	if _packet_detached:
		return
	packet_visual.position = _home_position
	destination_visual.visible = false
	_selected = false
	if packet_visual != null:
		packet_visual.visible = true
		packet_visual.modulate.a = 1.0
	if wire_visual != null:
		wire_visual.modulate = Color.WHITE if not _highlighted else Color(1.2, 1.2, 1.2, 1.0)
	_apply_visual_state()


func _on_hover_enter() -> void:
	_set_highlight(true)


func _on_hover_exit() -> void:
	if not interaction_area.has_focus():
		_set_highlight(false)


func _on_focus_enter() -> void:
	_set_highlight(true)


func _on_focus_exit() -> void:
	if not interaction_area.get_global_rect().has_point(get_global_mouse_position()):
		_set_highlight(false)


func _on_gui_input(event: InputEvent) -> void:
	if _transition_input_blocked:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if direct_action == &"quit":
			_handle_quit_mouse_click(event)
			return
		activated.emit(self)
	if event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE):
		## Keyboard confirm on Quit uses the single-click (Power Off) path.
		_cancel_pending_single_click()
		activated.emit(self)


func _handle_quit_mouse_click(event: InputEventMouseButton) -> void:
	if event.double_click:
		_cancel_pending_single_click()
		double_activated.emit(self)
		return
	_pending_single_click = true
	_single_click_token += 1
	var token: int = _single_click_token
	await get_tree().create_timer(quit_double_click_delay).timeout
	if token != _single_click_token or not _pending_single_click:
		return
	if _transition_input_blocked:
		_pending_single_click = false
		return
	_pending_single_click = false
	activated.emit(self)


func _cancel_pending_single_click() -> void:
	_pending_single_click = false
	_single_click_token += 1


func _set_highlight(on: bool) -> void:
	_highlighted = on
	_apply_visual_state()


func _fit_packet_visual() -> void:
	if packet_visual == null or packet_visual.texture == null:
		_packet_base_scale = Vector2.ONE
		return
	TierVisuals.fit_sprite_to_content(
		packet_visual,
		TierVisuals.MENU_PACKET_CONTENT_TARGET_PIXELS,
	)
	_packet_base_scale = packet_visual.scale


func _apply_visual_state() -> void:
	var scale_value := 1.08 if _highlighted or _selected else 1.0
	packet_visual.scale = _packet_base_scale * scale_value
	wire_visual.modulate = Color(1.2, 1.2, 1.2, 1.0) if _highlighted else Color.WHITE
	if _highlighted:
		label.modulate = packet_colour.lightened(0.12)
	else:
		label.modulate = Color(0.92, 0.92, 0.92)


func set_selected(on: bool) -> void:
	_selected = on
	_apply_visual_state()


func set_menu_font_size(size: int) -> void:
	menu_font_size = size
	if label != null:
		label.add_theme_font_size_override("font_size", size)
		label.offset_top = 18.0
		label.offset_bottom = 18.0 + float(size) + 8.0
