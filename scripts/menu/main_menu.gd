extends Control

enum MenuScreen {
	MAIN,
	LEVEL_SELECT,
	FREE_PLAY,
	DAILY_CHALLENGE,
	OPTIONS,
}

const MenuPowerItemScene = preload("res://scenes/menu/menu_power_item.tscn")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const FreePlaySetupPanelScript = preload("res://scripts/menu/free_play_setup_panel.gd")
const OptionsSetupPanelScript = preload("res://scripts/menu/options_setup_panel.gd")
const DailySetupPanelScript = preload("res://scripts/menu/daily_setup_panel.gd")
const FreePlaySettingsScript = preload("res://scripts/run/free_play_settings.gd")
const LevelCarouselScript = preload("res://scripts/menu/level_select/level_carousel.gd")
const FakeGameplayDemoScript = preload("res://scripts/menu/fake_gameplay_demo.gd")
const MenuTransitionControllerScript = preload("res://scripts/menu/menu_transition_controller.gd")
const GlobalColoursScript = preload("res://autoloader/GlobalColours.gd")
const MenuStateScript = preload("res://scripts/menu/menu_state.gd")
const LevelSelectTransitionRouteScript = preload("res://scripts/menu/level_select_transition_route.gd")

@export var main_menu_option_font_size: int = 32
@export var main_menu_back_font_size: int = 28
@export var main_menu_secondary_font_size: int = 24

@export_group("Main Menu Layout")
@export var main_menu_items_position: Vector2 = Vector2(1100.0, 100.0)
@export var main_menu_items_separation: int = 100
@export var main_menu_align_play_to_transition_y: bool = false

@onready var title_label: Label = %TitleLabel
@onready var menu_items_root: VBoxContainer = %MenuItems
@onready var submenu_layer: Control = %SubmenuLayer
@onready var level_select_panel_root: Control = %LevelSelectPanel
@onready var free_play_panel: PanelContainer = %FreePlayPanel
@onready var daily_panel: PanelContainer = %DailyPanel
@onready var options_panel: PanelContainer = %OptionsPanel
@onready var map_list: VBoxContainer = %MapList
@onready var quit_dialog: ConfirmationDialog = %QuitDialog

var transition_in_progress: bool = false
var current_screen: MenuScreen = MenuScreen.MAIN
var _menu_items: Array[MenuPowerItem] = []
var _level_carousel: LevelCarousel = null
var _fake_gameplay_demo: FakeGameplayDemo = null
var _level_select_menu_item: MenuPowerItem = null
var _free_play_menu_item: MenuPowerItem = null
var _options_menu_item: MenuPowerItem = null
var _daily_menu_item: MenuPowerItem = null
var _quit_menu_item: MenuPowerItem = null

var _menu_world: Node2D
var _menu_camera: Camera2D
var _main_menu_section: Control
var _level_select_section: Control
var _free_play_section: Control
var _options_section: Control
var _daily_section: Control
var _free_play_setup_panel: FreePlaySetupPanel = null
var _options_setup_panel = null
var _daily_setup_panel = null
var _transition_power_layer: Node2D
var _transition_route: Node2D
var _main_menu_camera_anchor: Marker2D
var _level_select_camera_anchor: Marker2D
var _free_play_camera_anchor: Marker2D
var _options_camera_anchor: Marker2D
var _daily_camera_anchor: Marker2D
var _world_background: ColorRect
var _persistent_ui: CanvasLayer
var _transition_overlay: Control
var _card_expansion_layer: Control
var _quit_overlay_layer: CanvasLayer
var _quit_overlay: Control
var _quit_hexagon_host: Node2D
var _transition_controller: Node
var _power_off_label: Label
var _quit_outside_catcher: Control
var _quit_ui_tween: Tween
var _quit_confirm_hovered: bool = false
## Tests set false to assert quit without terminating the runner.
var allow_application_quit: bool = true
var application_quit_requested: bool = false
const _MENU_DIM_ALPHA := 0.34


func _ready() -> void:
	set_process_unhandled_input(true)
	title_label.text = "POWERGRID"
	_build_menu_world()
	_build_menu_items()
	_apply_menu_font_sizes()
	_build_level_carousel()
	_build_free_play_setup()
	_build_options_setup()
	_build_daily_setup()
	_build_quit_confirm_ui()
	_build_transition_controller()
	_apply_main_menu_items_layout()
	_show_screen(MenuScreen.MAIN)
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	## Legacy dialog kept in scene but unused; spatial Power Off replaces it.
	if quit_dialog != null:
		quit_dialog.hide()
	_consume_pending_free_play_return()
	_consume_pending_daily_return()
	_consume_pending_level_select_return()


func _exit_tree() -> void:
	if _transition_controller != null and is_instance_valid(_transition_controller):
		_transition_controller.queue_free()


func _build_menu_world() -> void:
	var root_background := get_node_or_null("Background")
	if root_background is CanvasItem:
		root_background.visible = false

	_persistent_ui = CanvasLayer.new()
	_persistent_ui.name = "PersistentUI"
	_persistent_ui.layer = 50
	add_child(_persistent_ui)

	_quit_overlay_layer = CanvasLayer.new()
	_quit_overlay_layer.name = "QuitOverlayLayer"
	_quit_overlay_layer.layer = 20
	add_child(_quit_overlay_layer)
	_quit_hexagon_host = Node2D.new()
	_quit_hexagon_host.name = "QuitHexagonHost"
	_quit_overlay_layer.add_child(_quit_hexagon_host)
	_quit_overlay = Control.new()
	_quit_overlay.name = "QuitOverlay"
	_quit_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quit_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quit_overlay_layer.add_child(_quit_overlay)

	var transition_layer := CanvasLayer.new()
	transition_layer.name = "TransitionOverlayLayer"
	transition_layer.layer = 40
	add_child(transition_layer)
	_transition_overlay = Control.new()
	_transition_overlay.name = "TransitionOverlay"
	_transition_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	transition_layer.add_child(_transition_overlay)
	_card_expansion_layer = Control.new()
	_card_expansion_layer.name = "CardExpansionLayer"
	_card_expansion_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card_expansion_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_overlay.add_child(_card_expansion_layer)

	_menu_world = Node2D.new()
	_menu_world.name = "MenuWorld"
	add_child(_menu_world)
	move_child(_menu_world, 0)

	_world_background = ColorRect.new()
	_world_background.name = "WorldBackground"
	_world_background.color = Color(0.047058824, 0.039215688, 0.10980392, 1)
	_world_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_background.z_index = 0
	_menu_world.add_child(_world_background)

	_main_menu_section = Control.new()
	_main_menu_section.name = "MainMenuSection"
	_main_menu_section.z_index = 10
	_menu_world.add_child(_main_menu_section)

	_level_select_section = Control.new()
	_level_select_section.name = "LevelSelectSection"
	_level_select_section.z_index = 10
	_menu_world.add_child(_level_select_section)

	_free_play_section = Control.new()
	_free_play_section.name = "FreePlaySection"
	_free_play_section.z_index = 10
	_menu_world.add_child(_free_play_section)

	_options_section = Control.new()
	_options_section.name = "OptionsSection"
	_options_section.z_index = 10
	_menu_world.add_child(_options_section)

	_daily_section = Control.new()
	_daily_section.name = "DailySection"
	_daily_section.z_index = 10
	_menu_world.add_child(_daily_section)

	_transition_power_layer = Node2D.new()
	_transition_power_layer.name = "TransitionPowerLayer"
	_transition_power_layer.z_index = 30
	_menu_world.add_child(_transition_power_layer)

	_transition_route = LevelSelectTransitionRouteScript.new()
	_transition_route.name = "LevelSelectTransitionRoute"
	_menu_world.add_child(_transition_route)

	_main_menu_camera_anchor = Marker2D.new()
	_main_menu_camera_anchor.name = "MainMenuCameraAnchor"
	_menu_world.add_child(_main_menu_camera_anchor)

	_level_select_camera_anchor = Marker2D.new()
	_level_select_camera_anchor.name = "LevelSelectCameraAnchor"
	_menu_world.add_child(_level_select_camera_anchor)

	_free_play_camera_anchor = Marker2D.new()
	_free_play_camera_anchor.name = "FreePlayCameraAnchor"
	_menu_world.add_child(_free_play_camera_anchor)

	_options_camera_anchor = Marker2D.new()
	_options_camera_anchor.name = "OptionsCameraAnchor"
	_menu_world.add_child(_options_camera_anchor)

	_daily_camera_anchor = Marker2D.new()
	_daily_camera_anchor.name = "DailyCameraAnchor"
	_menu_world.add_child(_daily_camera_anchor)

	_menu_camera = Camera2D.new()
	_menu_camera.name = "MenuCamera"
	_menu_camera.enabled = true
	_menu_world.add_child(_menu_camera)

	_fake_gameplay_demo = FakeGameplayDemoScript.new()
	_fake_gameplay_demo.name = "FakeGameplayLayer"
	_fake_gameplay_demo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fake_gameplay_demo.z_index = 1
	_main_menu_section.add_child(_fake_gameplay_demo)

	title_label.reparent(_main_menu_section)
	title_label.z_index = 2
	menu_items_root.reparent(_main_menu_section)
	menu_items_root.z_index = 3
	level_select_panel_root.reparent(_level_select_section)
	if has_node("%FreePlayPanel"):
		get_node("%FreePlayPanel").visible = false
	submenu_layer.visible = false
	submenu_layer.reparent(_persistent_ui)
	quit_dialog.reparent(_persistent_ui)

	_update_world_layout()


func _build_transition_controller() -> void:
	_transition_controller = MenuTransitionControllerScript.new()
	_transition_controller.name = "MenuTransitionController"
	add_child(_transition_controller)
	_transition_controller.configure({
		"menu_root": self,
		"menu_world": _menu_world,
		"menu_camera": _menu_camera,
		"transition_power_layer": _transition_power_layer,
		"quit_hexagon_host": _quit_hexagon_host,
		"transition_route": _transition_route,
		"card_expansion_layer": _card_expansion_layer,
		"main_menu_camera_anchor": _main_menu_camera_anchor,
		"level_select_camera_anchor": _level_select_camera_anchor,
		"free_play_camera_anchor": _free_play_camera_anchor,
		"options_camera_anchor": _options_camera_anchor,
		"free_play_menu_item": _free_play_menu_item,
		"free_play_setup_panel": _free_play_setup_panel,
		"options_menu_item": _options_menu_item,
		"options_setup_panel": _options_setup_panel,
		"daily_menu_item": _daily_menu_item,
		"daily_setup_panel": _daily_setup_panel,
		"daily_camera_anchor": _daily_camera_anchor,
		"quit_menu_item": _quit_menu_item,
		"level_carousel": _level_carousel,
		"level_select_menu_item": _level_select_menu_item,
		"menu_items": _menu_items,
	})
	_transition_controller.menu_state_changed.connect(_on_menu_state_changed)
	_update_section_input_blocking()


func _on_menu_state_changed(new_state: int) -> void:
	_update_section_input_blocking()
	_sync_quit_confirm_ui(new_state)


func _update_world_layout() -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	if viewport_size.x <= 1.0:
		return
	_main_menu_section.size = viewport_size
	_main_menu_section.position = Vector2.ZERO
	_level_select_section.size = viewport_size
	_level_select_section.position = Vector2(viewport_size.x, 0.0)
	_free_play_section.size = viewport_size
	_free_play_section.position = Vector2(-viewport_size.x, 0.0)
	if _options_section != null:
		_options_section.size = viewport_size
		_options_section.position = Vector2(0.0, viewport_size.y)
	if _daily_section != null:
		_daily_section.size = viewport_size
		_daily_section.position = Vector2(0.0, -viewport_size.y)
	_world_background.position = Vector2(-viewport_size.x, -viewport_size.y)
	_world_background.size = Vector2(viewport_size.x * 3.0, viewport_size.y * 3.0)
	_main_menu_camera_anchor.position = Vector2(viewport_size.x * 0.5, viewport_size.y * 0.5)
	_level_select_camera_anchor.position = Vector2(viewport_size.x * 1.5, viewport_size.y * 0.5)
	_free_play_camera_anchor.position = Vector2(-viewport_size.x * 0.5, viewport_size.y * 0.5)
	if _options_camera_anchor != null:
		_options_camera_anchor.position = Vector2(viewport_size.x * 0.5, viewport_size.y * 1.5)
	if _daily_camera_anchor != null:
		_daily_camera_anchor.position = Vector2(viewport_size.x * 0.5, -viewport_size.y * 0.5)
	if _free_play_setup_panel != null:
		_free_play_setup_panel.position = Vector2(64.0, 48.0)
		_free_play_setup_panel.size = Vector2(viewport_size.x - 128.0, viewport_size.y - 96.0)
	if _options_setup_panel != null:
		_options_setup_panel.position = Vector2(64.0, 36.0)
		_options_setup_panel.size = Vector2(viewport_size.x - 128.0, viewport_size.y - 72.0)
	if _daily_setup_panel != null:
		_daily_setup_panel.position = Vector2(48.0, 24.0)
		_daily_setup_panel.size = Vector2(viewport_size.x - 96.0, viewport_size.y - 48.0)
	if _transition_controller != null:
		_transition_controller.handle_viewport_resized()


func _update_section_input_blocking() -> void:
	var state: int = get_menu_state()
	var on_main_menu: bool = state == MenuStateScript.State.MAIN_MENU
	var in_quit_flow: bool = (
		_transition_controller != null and _transition_controller.is_quit_flow_active()
	)
	for item in _menu_items:
		if item == null:
			continue
		## Quit confirmation locks all main-menu shape activation.
		item.set_transition_input_blocked(not on_main_menu or in_quit_flow)
	if menu_items_root != null:
		menu_items_root.process_mode = (
			Node.PROCESS_MODE_INHERIT if on_main_menu or in_quit_flow else Node.PROCESS_MODE_DISABLED
		)
	if _main_menu_section != null:
		_main_menu_section.process_mode = (
			Node.PROCESS_MODE_INHERIT if on_main_menu or in_quit_flow else Node.PROCESS_MODE_DISABLED
		)
	if not on_main_menu and not in_quit_flow:
		get_viewport().gui_release_focus()
	if _level_carousel != null:
		_level_carousel.set_screen_active(state == MenuStateScript.State.LEVEL_SELECT)


func _on_viewport_size_changed() -> void:
	_update_world_layout()
	_apply_main_menu_items_layout()


func _apply_main_menu_items_layout() -> void:
	if menu_items_root == null:
		return
	menu_items_root.position = main_menu_items_position
	menu_items_root.add_theme_constant_override("separation", main_menu_items_separation)
	if main_menu_align_play_to_transition_y and _level_select_menu_item != null:
		var target_y: float = LevelSelectLogic.get_transition_power_y(get_viewport_rect().size.y)
		var delta: float = target_y - _level_select_menu_item.get_packet_global_position().y
		menu_items_root.position.y += delta
	if _level_carousel != null and _level_select_menu_item != null:
		_level_carousel.set_transition_power_y(_level_select_menu_item.get_packet_global_position().y)


func get_main_menu_draw_order() -> Dictionary:
	return {
		"fake_layer": 0,
		"logo_layer": 2,
		"menu_layer": 3,
		"world_canvas_layer": 0,
		"power_layer": 30,
		"quit_overlay": 20,
		"transition_overlay": 40,
		"persistent_ui": 50,
	}


func get_item_canvas_layer(node: Node) -> int:
	var current: Node = node
	while current != null:
		if current is CanvasLayer:
			return (current as CanvasLayer).layer
		current = current.get_parent()
	return 0


func count_fake_gameplay_layers() -> int:
	return 1 if _fake_gameplay_demo != null else 0


func get_menu_world() -> Node2D:
	return _menu_world


func get_transition_controller() -> Node:
	return _transition_controller


func get_menu_state() -> int:
	if _transition_controller != null:
		return _transition_controller.menu_state
	return MenuStateScript.State.MAIN_MENU


func _unhandled_input(event: InputEvent) -> void:
	if _transition_controller != null and _transition_controller.is_quit_flow_active():
		if event.is_action_pressed("ui_cancel"):
			_cancel_quit_confirm()
			get_viewport().set_input_as_handled()
			return
		if (
			_transition_controller.can_handle_quit_confirm_input()
			and event.is_action_pressed("ui_accept")
		):
			_confirm_quit_from_center()
			get_viewport().set_input_as_handled()
			return
	if _transition_controller != null:
		if _transition_controller.menu_state == MenuStateScript.State.MOVING_TO_MAIN_MENU:
			if event.is_action_pressed("ui_cancel"):
				_transition_controller.complete_return_to_main_menu_immediately()
				get_viewport().set_input_as_handled()
				return
		if _transition_controller.menu_state == MenuStateScript.State.MOVING_FROM_FREE_PLAY:
			if event.is_action_pressed("ui_cancel"):
				_transition_controller.complete_return_from_free_play_immediately()
				get_viewport().set_input_as_handled()
				return
		if _transition_controller.menu_state == MenuStateScript.State.MOVING_FROM_OPTIONS:
			if event.is_action_pressed("ui_cancel"):
				_transition_controller.complete_return_from_options_immediately()
				current_screen = MenuScreen.MAIN
				_update_section_input_blocking()
				get_viewport().set_input_as_handled()
				return
		if _transition_controller.menu_state == MenuStateScript.State.MOVING_TO_OPTIONS:
			if event.is_action_pressed("ui_cancel"):
				_transition_controller.complete_open_options_immediately()
				current_screen = MenuScreen.OPTIONS
				_update_section_input_blocking()
				get_viewport().set_input_as_handled()
				return
		if _transition_controller.menu_state == MenuStateScript.State.MOVING_FROM_DAILY:
			if event.is_action_pressed("ui_cancel"):
				_transition_controller.complete_return_from_daily_immediately()
				current_screen = MenuScreen.MAIN
				_update_section_input_blocking()
				get_viewport().set_input_as_handled()
				return
		if _transition_controller.menu_state == MenuStateScript.State.MOVING_TO_DAILY:
			if event.is_action_pressed("ui_cancel"):
				_transition_controller.complete_open_daily_immediately()
				current_screen = MenuScreen.DAILY_CHALLENGE
				_update_section_input_blocking()
				get_viewport().set_input_as_handled()
				return
		if transition_in_progress and _transition_controller.is_transition_state_active():
			if _transition_controller.can_handle_level_select_input():
				if current_screen == MenuScreen.LEVEL_SELECT and _level_carousel != null:
					if _level_carousel.handle_input(event):
						get_viewport().set_input_as_handled()
						return
			return
	if _transition_controller != null and _transition_controller.can_handle_level_select_input():
		if current_screen == MenuScreen.LEVEL_SELECT and _level_carousel != null:
			if _level_carousel.handle_input(event):
				get_viewport().set_input_as_handled()
				return
	if _transition_controller != null and _transition_controller.can_handle_options_input():
		if _options_setup_panel != null and _options_setup_panel.handle_input(event):
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel"):
			_on_options_back()
			get_viewport().set_input_as_handled()
			return
	if _transition_controller != null and _transition_controller.can_handle_daily_input():
		if _daily_setup_panel != null and _daily_setup_panel.handle_input(event):
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel"):
			_on_daily_back()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_cancel"):
		if _transition_controller != null and _transition_controller.can_handle_free_play_input():
			if _free_play_setup_panel != null and _free_play_setup_panel.handle_back_input():
				get_viewport().set_input_as_handled()
				return
			_on_free_play_back()
			get_viewport().set_input_as_handled()
			return
		if _transition_controller != null and _transition_controller.can_handle_level_select_input():
			_on_level_carousel_back()
			get_viewport().set_input_as_handled()
			return
		if (
			current_screen != MenuScreen.MAIN
			and current_screen != MenuScreen.LEVEL_SELECT
			and current_screen != MenuScreen.OPTIONS
			and current_screen != MenuScreen.DAILY_CHALLENGE
		):
			_show_screen(MenuScreen.MAIN)
			get_viewport().set_input_as_handled()


func _build_menu_items() -> void:
	var specs: Array[Dictionary] = [
		{
			"id": &"level_select",
			"text": "Play",
			"texture": TierVisuals.get_packet_texture(1),
			"colour": GlobalColoursScript.tier_fill(1),
			"screen": MenuScreen.LEVEL_SELECT,
		},
		{
			"id": &"free_play",
			"text": "Free Play",
			"texture": TierVisuals.get_packet_texture(2),
			"colour": GlobalColoursScript.tier_fill(2),
			"screen": MenuScreen.FREE_PLAY,
		},
		{
			"id": &"daily_challenge",
			"text": "Daily Challenge",
			"texture": TierVisuals.get_packet_texture(3),
			"colour": GlobalColoursScript.tier_fill(3),
			"screen": MenuScreen.DAILY_CHALLENGE,
		},
		{
			"id": &"options",
			"text": "Options",
			"texture": TierVisuals.get_packet_texture(4),
			"colour": GlobalColoursScript.tier_fill(4),
			"screen": MenuScreen.OPTIONS,
		},
		{
			"id": &"quit",
			"text": "Quit",
			"texture": TierVisuals.get_packet_texture(5),
			"colour": GlobalColoursScript.tier_fill(5),
			"screen": MenuScreen.MAIN,
			"action": &"quit",
		},
	]
	for spec in specs:
		var item: MenuPowerItem = MenuPowerItemScene.instantiate()
		item.item_id = spec.get("id", &"")
		item.display_text = spec.get("text", "")
		item.packet_texture = spec.get("texture")
		item.packet_colour = spec.get("colour", Color.WHITE)
		item.target_screen = int(spec.get("screen", MenuScreen.MAIN))
		item.direct_action = spec.get("action", &"")
		if item.direct_action == &"quit":
			item.get_node("DestinationVisual").texture = load("res://assets/icon/powerup/tokenicon.png")
			item.double_activated.connect(_on_quit_double_activated)
		item.activated.connect(_on_menu_item_activated)
		menu_items_root.add_child(item)
		_menu_items.append(item)
		if item.item_id == &"level_select":
			_level_select_menu_item = item
		if item.item_id == &"free_play":
			_free_play_menu_item = item
		if item.item_id == &"options":
			_options_menu_item = item
		if item.item_id == &"daily_challenge":
			_daily_menu_item = item
		if item.item_id == &"quit":
			_quit_menu_item = item


func _apply_menu_font_sizes() -> void:
	for item in _menu_items:
		if item != null and item.has_method("set_menu_font_size"):
			item.set_menu_font_size(main_menu_option_font_size)
	_apply_submenu_font_sizes()


func _apply_submenu_font_sizes() -> void:
	for panel in [free_play_panel, daily_panel, options_panel]:
		if panel == null:
			continue
		var back: Button = panel.find_child("BackButton", true, false) as Button
		if back != null:
			back.add_theme_font_size_override("font_size", main_menu_back_font_size)
		var header: Label = panel.find_child("Header", true, false) as Label
		if header != null:
			header.add_theme_font_size_override("font_size", main_menu_secondary_font_size + 4)


func _build_level_carousel() -> void:
	for child in level_select_panel_root.get_children():
		child.queue_free()
	_level_carousel = LevelCarouselScript.new()
	_level_carousel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_level_carousel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level_carousel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_level_carousel.back_requested.connect(_on_level_carousel_back)
	_level_carousel.level_launch_requested.connect(_on_level_launch_requested)
	_level_carousel.level_resume_requested.connect(_on_level_resume_requested)
	level_select_panel_root.add_child(_level_carousel)
	_level_carousel.rebuild()



func _on_level_carousel_back() -> void:
	if _transition_controller == null:
		return
	if _transition_controller.menu_state == MenuStateScript.State.MOVING_TO_MAIN_MENU:
		_transition_controller.complete_return_to_main_menu_immediately()
		current_screen = MenuScreen.MAIN
		_update_section_input_blocking()
		for menu_item in _menu_items:
			menu_item.reset_visual_state()
		transition_in_progress = false
		return
	if transition_in_progress:
		return
	transition_in_progress = true
	await _transition_controller.return_to_main_menu()
	current_screen = MenuScreen.MAIN
	_update_section_input_blocking()
	for menu_item in _menu_items:
		menu_item.reset_visual_state()
	transition_in_progress = false


func _on_level_launch_requested(level: LevelDefinition) -> void:
	if _transition_controller == null or level == null or transition_in_progress:
		return
	transition_in_progress = true
	await _transition_controller.start_selected_level(false)
	transition_in_progress = false


func _on_level_resume_requested(level: LevelDefinition) -> void:
	if _transition_controller == null or level == null or transition_in_progress:
		return
	transition_in_progress = true
	await _transition_controller.start_selected_level(true)
	transition_in_progress = false


func _build_free_play_setup() -> void:
	for child in _free_play_section.get_children():
		child.queue_free()
	_free_play_setup_panel = FreePlaySetupPanelScript.new()
	_free_play_setup_panel.name = "FreePlaySetupPanel"
	_free_play_setup_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_free_play_setup_panel.back_requested.connect(_on_free_play_back)
	_free_play_setup_panel.start_requested.connect(_on_free_play_start)
	_free_play_section.add_child(_free_play_setup_panel)


func _build_options_setup() -> void:
	for child in _options_section.get_children():
		child.queue_free()
	_options_setup_panel = OptionsSetupPanelScript.new()
	_options_setup_panel.name = "OptionsSetupPanel"
	_options_setup_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_options_setup_panel.back_requested.connect(_on_options_back)
	_options_section.add_child(_options_setup_panel)


func _build_daily_setup() -> void:
	for child in _daily_section.get_children():
		child.queue_free()
	_daily_setup_panel = DailySetupPanelScript.new()
	_daily_setup_panel.name = "DailySetupPanel"
	_daily_setup_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_daily_setup_panel.back_requested.connect(_on_daily_back)
	_daily_setup_panel.start_requested.connect(_on_daily_start)
	_daily_section.add_child(_daily_setup_panel)


func _consume_pending_free_play_return() -> void:
	var scene_manager = get_node_or_null("/root/SceneManager")
	if scene_manager == null or not scene_manager.has_method("consume_pending_menu_screen"):
		return
	## Peek without consuming if another screen is pending — consume only free_play.
	if scene_manager.pending_menu_screen != &"free_play":
		return
	scene_manager.consume_pending_menu_screen()
	if _transition_controller == null:
		return
	await get_tree().process_frame
	_transition_controller.complete_open_free_play_immediately()
	current_screen = MenuScreen.FREE_PLAY
	_update_section_input_blocking()


func _consume_pending_daily_return() -> void:
	var scene_manager = get_node_or_null("/root/SceneManager")
	if scene_manager == null or not scene_manager.has_method("consume_pending_menu_screen"):
		return
	if scene_manager.pending_menu_screen != &"daily":
		return
	scene_manager.consume_pending_menu_screen()
	if _transition_controller == null:
		return
	await get_tree().process_frame
	_transition_controller.complete_open_daily_immediately()
	current_screen = MenuScreen.DAILY_CHALLENGE
	_update_section_input_blocking()


func _consume_pending_level_select_return() -> void:
	var scene_manager = get_node_or_null("/root/SceneManager")
	if scene_manager == null or not scene_manager.has_method("consume_pending_menu_screen"):
		return
	if scene_manager.pending_menu_screen != &"level_select":
		return
	scene_manager.consume_pending_menu_screen()
	if _transition_controller == null:
		return
	await get_tree().process_frame
	_transition_controller.complete_open_level_select_immediately()
	current_screen = MenuScreen.LEVEL_SELECT
	_update_section_input_blocking()


func _on_menu_item_activated(item: MenuPowerItem) -> void:
	if _transition_controller != null:
		if item.target_screen == MenuScreen.LEVEL_SELECT:
			if _transition_controller.menu_state == MenuStateScript.State.MOVING_TO_LEVEL_SELECT:
				_transition_controller.complete_open_level_select_immediately()
				transition_in_progress = false
				_update_section_input_blocking()
				return
		if item.target_screen == MenuScreen.FREE_PLAY:
			if _transition_controller.menu_state == MenuStateScript.State.MOVING_TO_FREE_PLAY:
				_transition_controller.complete_open_free_play_immediately()
				transition_in_progress = false
				current_screen = MenuScreen.FREE_PLAY
				_update_section_input_blocking()
				return
		if item.target_screen == MenuScreen.OPTIONS:
			if _transition_controller.menu_state == MenuStateScript.State.MOVING_TO_OPTIONS:
				_transition_controller.complete_open_options_immediately()
				transition_in_progress = false
				current_screen = MenuScreen.OPTIONS
				_update_section_input_blocking()
				return
		if item.target_screen == MenuScreen.DAILY_CHALLENGE:
			if _transition_controller.menu_state == MenuStateScript.State.MOVING_TO_DAILY:
				_transition_controller.complete_open_daily_immediately()
				transition_in_progress = false
				current_screen = MenuScreen.DAILY_CHALLENGE
				_update_section_input_blocking()
				return
	if transition_in_progress:
		return
	if _transition_controller != null and _transition_controller.is_transition_state_active():
		return
	if item.target_screen != MenuScreen.LEVEL_SELECT and _transition_controller != null:
		if not _transition_controller.can_handle_main_menu_input():
			return
	if item.direct_action == &"quit":
		await _begin_quit_confirm()
		return
	if item.target_screen == MenuScreen.LEVEL_SELECT:
		await _open_level_select_from_item(item)
		return
	if item.target_screen == MenuScreen.FREE_PLAY:
		await _open_free_play_from_item(item)
		return
	if item.target_screen == MenuScreen.OPTIONS:
		await _open_options_from_item(item)
		return
	if item.target_screen == MenuScreen.DAILY_CHALLENGE:
		await _open_daily_from_item(item)
		return
	navigate_to(item.target_screen, item)


func _open_level_select_from_item(_item: MenuPowerItem) -> void:
	if _transition_controller == null or transition_in_progress:
		return
	transition_in_progress = true
	current_screen = MenuScreen.LEVEL_SELECT
	submenu_layer.visible = false
	await _transition_controller.open_level_select()
	for menu_item in _menu_items:
		if menu_item != _level_select_menu_item:
			menu_item.reset_visual_state()
	_update_section_input_blocking()
	transition_in_progress = false


func _open_free_play_from_item(_item: MenuPowerItem) -> void:
	if _transition_controller == null or transition_in_progress:
		return
	transition_in_progress = true
	current_screen = MenuScreen.FREE_PLAY
	submenu_layer.visible = false
	await _transition_controller.open_free_play()
	for menu_item in _menu_items:
		if menu_item != _free_play_menu_item:
			menu_item.reset_visual_state()
	_update_section_input_blocking()
	transition_in_progress = false


func _open_options_from_item(_item: MenuPowerItem) -> void:
	if _transition_controller == null or transition_in_progress:
		return
	transition_in_progress = true
	current_screen = MenuScreen.OPTIONS
	submenu_layer.visible = false
	await _transition_controller.open_options()
	for menu_item in _menu_items:
		if menu_item != _options_menu_item:
			menu_item.reset_visual_state()
	_update_section_input_blocking()
	transition_in_progress = false


func _on_options_back() -> void:
	if _transition_controller == null:
		return
	if _transition_controller.menu_state == MenuStateScript.State.MOVING_FROM_OPTIONS:
		_transition_controller.complete_return_from_options_immediately()
		current_screen = MenuScreen.MAIN
		_update_section_input_blocking()
		for menu_item in _menu_items:
			menu_item.reset_visual_state()
		transition_in_progress = false
		return
	if transition_in_progress:
		return
	transition_in_progress = true
	await _transition_controller.return_from_options()
	current_screen = MenuScreen.MAIN
	_update_section_input_blocking()
	for menu_item in _menu_items:
		menu_item.reset_visual_state()
	transition_in_progress = false


func _open_daily_from_item(_item: MenuPowerItem) -> void:
	if _transition_controller == null or transition_in_progress:
		return
	transition_in_progress = true
	current_screen = MenuScreen.DAILY_CHALLENGE
	submenu_layer.visible = false
	await _transition_controller.open_daily()
	for menu_item in _menu_items:
		if menu_item != _daily_menu_item:
			menu_item.reset_visual_state()
	_update_section_input_blocking()
	transition_in_progress = false


func _on_daily_back() -> void:
	if _transition_controller == null:
		return
	if _transition_controller.menu_state == MenuStateScript.State.MOVING_FROM_DAILY:
		_transition_controller.complete_return_from_daily_immediately()
		current_screen = MenuScreen.MAIN
		_update_section_input_blocking()
		for menu_item in _menu_items:
			menu_item.reset_visual_state()
		transition_in_progress = false
		return
	if transition_in_progress:
		return
	transition_in_progress = true
	await _transition_controller.return_from_daily()
	current_screen = MenuScreen.MAIN
	_update_section_input_blocking()
	for menu_item in _menu_items:
		menu_item.reset_visual_state()
	transition_in_progress = false


func _on_daily_start(challenge_config) -> void:
	if _transition_controller == null or challenge_config == null or transition_in_progress:
		return
	transition_in_progress = true
	await _transition_controller.start_daily_run(challenge_config)
	transition_in_progress = false


func _on_free_play_back() -> void:
	if _transition_controller == null:
		return
	if _free_play_setup_panel != null and _free_play_setup_panel.is_starting():
		return
	if _transition_controller.menu_state == MenuStateScript.State.MOVING_FROM_FREE_PLAY:
		_transition_controller.complete_return_from_free_play_immediately()
		current_screen = MenuScreen.MAIN
		_update_section_input_blocking()
		for menu_item in _menu_items:
			menu_item.reset_visual_state()
		transition_in_progress = false
		return
	if transition_in_progress:
		return
	transition_in_progress = true
	await _transition_controller.return_from_free_play()
	current_screen = MenuScreen.MAIN
	_update_section_input_blocking()
	for menu_item in _menu_items:
		menu_item.reset_visual_state()
	transition_in_progress = false


func _on_free_play_start(settings: FreePlaySettings) -> void:
	if transition_in_progress or settings == null:
		return
	transition_in_progress = true
	await _transition_controller.start_free_play_run(settings)
	transition_in_progress = false


func navigate_to(screen: MenuScreen, item: MenuPowerItem) -> void:
	if transition_in_progress:
		return
	transition_in_progress = true
	await item.play_select_animation()
	_show_screen(screen)
	for menu_item in _menu_items:
		menu_item.reset_visual_state()
	transition_in_progress = false


func _show_screen(screen: MenuScreen) -> void:
	current_screen = screen
	## All primary destinations are spatial; overlay panels stay hidden.
	submenu_layer.visible = false
	if free_play_panel != null:
		free_play_panel.visible = false
	if daily_panel != null:
		daily_panel.visible = false
	if options_panel != null:
		options_panel.visible = false
	_update_section_input_blocking()


func _on_back_pressed() -> void:
	_show_screen(MenuScreen.MAIN)


func _build_quit_confirm_ui() -> void:
	if _quit_overlay == null:
		return
	_quit_outside_catcher = Control.new()
	_quit_outside_catcher.name = "QuitOutsideCatcher"
	_quit_outside_catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quit_outside_catcher.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quit_outside_catcher.visible = false
	_quit_outside_catcher.z_index = 0
	_quit_outside_catcher.gui_input.connect(_on_quit_outside_gui_input)
	_quit_overlay.add_child(_quit_outside_catcher)

	_power_off_label = Label.new()
	_power_off_label.name = "PowerOffLabel"
	_power_off_label.text = "Power off?"
	_power_off_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_power_off_label.add_theme_font_size_override("font_size", 34)
	_power_off_label.add_theme_color_override("font_color", Color(0.92, 0.92, 0.92))
	_power_off_label.modulate.a = 0.0
	_power_off_label.visible = false
	_power_off_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power_off_label.z_index = 10
	_power_off_label.set_anchors_preset(Control.PRESET_CENTER)
	_power_off_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_power_off_label.offset_left = -160
	_power_off_label.offset_right = 160
	_power_off_label.offset_top = -96
	_power_off_label.offset_bottom = -48
	_quit_overlay.add_child(_power_off_label)


func _sync_quit_confirm_ui(state: int) -> void:
	var confirming: bool = state == MenuStateScript.State.QUIT_CONFIRM
	var entering: bool = state == MenuStateScript.State.QUIT_ENTERING
	var exiting: bool = state == MenuStateScript.State.QUIT_EXITING
	var committed: bool = state == MenuStateScript.State.QUIT_COMMITTED
	if _quit_outside_catcher != null:
		_quit_outside_catcher.visible = confirming or entering or exiting
		_quit_outside_catcher.mouse_filter = (
			Control.MOUSE_FILTER_STOP if confirming else Control.MOUSE_FILTER_IGNORE
		)
	if not confirming:
		_quit_confirm_hovered = false
	if confirming:
		_fade_power_off_label(true)
		_set_main_menu_dimmed(true)
		if _transition_controller != null:
			_transition_controller.set_quit_confirm_hover(false)
	elif exiting or state == MenuStateScript.State.MAIN_MENU:
		_fade_power_off_label(false)
		if not committed:
			_set_main_menu_dimmed(false)
	elif committed:
		_fade_power_off_label(false)


func _begin_quit_confirm() -> void:
	if _transition_controller == null or transition_in_progress:
		return
	if not _transition_controller.can_handle_main_menu_input():
		return
	transition_in_progress = true
	_sfx_quit_enter()
	_set_main_menu_dimmed(true)
	if _quit_outside_catcher != null:
		_quit_outside_catcher.visible = true
		_quit_outside_catcher.mouse_filter = Control.MOUSE_FILTER_IGNORE
	await _transition_controller.open_quit_confirm()
	_update_section_input_blocking()
	_sync_quit_confirm_ui(get_menu_state())
	transition_in_progress = false


func _on_quit_double_activated(_item: MenuPowerItem) -> void:
	if _transition_controller != null and _transition_controller.is_quit_flow_active():
		return
	if transition_in_progress:
		return
	if _transition_controller != null and not _transition_controller.can_handle_main_menu_input():
		return
	_sfx_quit_shutdown()
	request_application_quit()


func _confirm_quit_from_center() -> void:
	if _transition_controller == null:
		return
	if not _transition_controller.can_handle_quit_confirm_input():
		return
	if transition_in_progress:
		return
	transition_in_progress = true
	_sfx_quit_confirm()
	await _transition_controller.commit_quit_confirm()
	_fade_power_off_label(false)
	_set_main_menu_dimmed(true, 0.12)
	_sfx_quit_shutdown()
	request_application_quit()
	transition_in_progress = false


func _cancel_quit_confirm() -> void:
	if _transition_controller == null:
		return
	if not _transition_controller.is_quit_flow_active():
		return
	if _transition_controller.menu_state == MenuStateScript.State.QUIT_COMMITTED:
		return
	if (
		_transition_controller.menu_state == MenuStateScript.State.QUIT_EXITING
	):
		_transition_controller.complete_cancel_quit_confirm_immediately()
		_set_main_menu_dimmed(false)
		_fade_power_off_label(false)
		_update_section_input_blocking()
		for menu_item in _menu_items:
			menu_item.reset_visual_state()
		transition_in_progress = false
		return
	if transition_in_progress and _transition_controller.menu_state == MenuStateScript.State.QUIT_ENTERING:
		_transition_controller.complete_cancel_quit_confirm_immediately()
		_set_main_menu_dimmed(false)
		_fade_power_off_label(false)
		_update_section_input_blocking()
		for menu_item in _menu_items:
			menu_item.reset_visual_state()
		transition_in_progress = false
		return
	if transition_in_progress:
		return
	transition_in_progress = true
	_sfx_quit_cancel()
	_fade_power_off_label(false)
	await _transition_controller.cancel_quit_confirm()
	_set_main_menu_dimmed(false)
	_update_section_input_blocking()
	for menu_item in _menu_items:
		menu_item.reset_visual_state()
	transition_in_progress = false


func _on_quit_outside_gui_input(event: InputEvent) -> void:
	if _transition_controller == null or not _transition_controller.can_handle_quit_confirm_input():
		return
	if event is InputEventMouseMotion:
		var over_hexagon: bool = _transition_controller.is_point_over_quit_hexagon(
			get_global_mouse_position()
		)
		if over_hexagon != _quit_confirm_hovered:
			_quit_confirm_hovered = over_hexagon
			_transition_controller.set_quit_confirm_hover(over_hexagon)
			if over_hexagon:
				_sfx_quit_confirm_hover()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		## Second click on the glowing red power confirms; anywhere else cancels.
		if _transition_controller.is_point_over_quit_hexagon(get_global_mouse_position()):
			_confirm_quit_from_center()
		else:
			_cancel_quit_confirm()
		accept_event()


## Test helper: enter Power Off confirmation without waiting on route tweens.
func begin_quit_confirm_for_test() -> void:
	if _transition_controller == null:
		return
	if not _transition_controller.can_handle_main_menu_input():
		return
	_set_main_menu_dimmed(true)
	_transition_controller.set_menu_state(MenuStateScript.State.QUIT_ENTERING)
	_transition_controller.complete_open_quit_confirm_immediately()
	_update_section_input_blocking()
	_sync_quit_confirm_ui(get_menu_state())
	transition_in_progress = false


## Test helper: confirm quit without waiting on shutdown tweens.
func confirm_quit_for_test() -> void:
	if _transition_controller == null:
		return
	if not _transition_controller.can_handle_quit_confirm_input():
		return
	_transition_controller.complete_commit_quit_immediately()
	_fade_power_off_label(false)
	request_application_quit()
	transition_in_progress = false


func _fade_power_off_label(visible_on: bool) -> void:
	if _power_off_label == null:
		return
	if _quit_ui_tween != null and _quit_ui_tween.is_valid():
		_quit_ui_tween.kill()
	_power_off_label.visible = true
	_quit_ui_tween = create_tween()
	_quit_ui_tween.tween_property(
		_power_off_label,
		"modulate:a",
		1.0 if visible_on else 0.0,
		0.22,
	)
	if not visible_on:
		_quit_ui_tween.tween_callback(func() -> void:
			if _power_off_label != null and _power_off_label.modulate.a <= 0.01:
				_power_off_label.visible = false
		)


func _set_main_menu_dimmed(dimmed: bool, duration: float = 0.2) -> void:
	var target_alpha: float = _MENU_DIM_ALPHA if dimmed else 1.0
	var targets: Array = []
	## Title stays fully visible on the world canvas so the expanded hexagon occludes it.
	if title_label != null:
		title_label.visible = true
		title_label.modulate.a = 1.0
	for item in _menu_items:
		if item == null:
			continue
		## Dim labels/wires; keep the red Quit power fully bright for confirmation.
		if item.label != null:
			targets.append(item.label)
		if item.wire_visual != null:
			targets.append(item.wire_visual)
		if item == _quit_menu_item:
			continue
		if item.packet_visual != null and not item.is_packet_detached():
			targets.append(item.packet_visual)
	var tween := create_tween()
	tween.set_parallel(true)
	for node in targets:
		if node == null or not is_instance_valid(node):
			continue
		tween.tween_property(node, "modulate:a", target_alpha, duration)
	## Background power grid stays softly dimmed; deepen further during Power Off.
	if _fake_gameplay_demo != null:
		var demo_target: float = (
			_MENU_DIM_ALPHA * FakeGameplayDemo.DEMO_ALPHA if dimmed else FakeGameplayDemo.DEMO_ALPHA
		)
		tween.tween_property(_fake_gameplay_demo, "modulate:a", demo_target, duration)
	## Explicitly keep the confirmation hexagon undimmed / glowing.
	if _quit_menu_item != null and _quit_menu_item.packet_visual != null:
		_quit_menu_item.packet_visual.modulate.a = 1.0
	if _transition_controller != null:
		_transition_controller.keep_quit_hexagon_bright()


func request_application_quit() -> void:
	application_quit_requested = true
	if allow_application_quit:
		get_tree().quit()


func _on_quit_confirmed() -> void:
	## Legacy ConfirmationDialog hook retained for compatibility.
	request_application_quit()


func _on_quit_canceled() -> void:
	for item in _menu_items:
		if item.item_id == &"quit":
			item.reset_visual_state()


func _sfx_quit_enter() -> void:
	pass


func _sfx_quit_confirm_hover() -> void:
	pass


func _sfx_quit_confirm() -> void:
	pass


func _sfx_quit_cancel() -> void:
	pass


func _sfx_quit_shutdown() -> void:
	pass
