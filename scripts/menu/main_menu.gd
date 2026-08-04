extends Control

enum MenuScreen {
	MAIN,
	LEVEL_SELECT,
	FREE_PLAY,
	DAILY_CHALLENGE,
	OPTIONS,
}

const MenuPowerItemScene = preload("res://scenes/menu/menu_power_item.tscn")
const MapRegistry = preload("res://scripts/map/map_registry.gd")
const LevelCarouselScript = preload("res://scripts/menu/level_select/level_carousel.gd")
const FakeGameplayDemoScript = preload("res://scripts/menu/fake_gameplay_demo.gd")
const MenuTransitionControllerScript = preload("res://scripts/menu/menu_transition_controller.gd")
const MenuStateScript = preload("res://scripts/menu/menu_state.gd")
const LevelSelectTransitionRouteScript = preload("res://scripts/menu/level_select_transition_route.gd")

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

var _menu_world: Node2D
var _menu_camera: Camera2D
var _main_menu_section: Control
var _level_select_section: Control
var _transition_power_layer: Node2D
var _transition_route: Node2D
var _main_menu_camera_anchor: Marker2D
var _level_select_camera_anchor: Marker2D
var _world_background: ColorRect
var _persistent_ui: CanvasLayer
var _transition_overlay: Control
var _transition_free_layer: Control
var _transition_controller: Node


func _ready() -> void:
	title_label.text = "POWERGRID"
	_build_menu_world()
	_build_menu_items()
	_build_level_carousel()
	_build_transition_controller()
	_show_screen(MenuScreen.MAIN)
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	quit_dialog.confirmed.connect(_on_quit_confirmed)
	quit_dialog.canceled.connect(_on_quit_canceled)
	_populate_free_play()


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

	var transition_layer := CanvasLayer.new()
	transition_layer.name = "TransitionOverlayLayer"
	transition_layer.layer = 40
	add_child(transition_layer)
	_transition_overlay = Control.new()
	_transition_overlay.name = "TransitionOverlay"
	_transition_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	transition_layer.add_child(_transition_overlay)
	_transition_free_layer = Control.new()
	_transition_free_layer.name = "FreePositionLayer"
	_transition_free_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition_free_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_overlay.add_child(_transition_free_layer)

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
		"transition_route": _transition_route,
		"transition_free_layer": _transition_free_layer,
		"main_menu_camera_anchor": _main_menu_camera_anchor,
		"level_select_camera_anchor": _level_select_camera_anchor,
		"level_carousel": _level_carousel,
		"level_select_menu_item": _level_select_menu_item,
		"menu_items": _menu_items,
	})
	_transition_controller.menu_state_changed.connect(_on_menu_state_changed)
	_update_section_input_blocking()


func _on_menu_state_changed(_new_state: int) -> void:
	_update_section_input_blocking()


func _update_world_layout() -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	if viewport_size.x <= 1.0:
		return
	_main_menu_section.size = viewport_size
	_main_menu_section.position = Vector2.ZERO
	_level_select_section.size = viewport_size
	_level_select_section.position = Vector2(viewport_size.x, 0.0)
	_world_background.position = Vector2.ZERO
	_world_background.size = Vector2(viewport_size.x * 2.0, viewport_size.y)
	_main_menu_camera_anchor.position = Vector2(viewport_size.x * 0.5, viewport_size.y * 0.5)
	_level_select_camera_anchor.position = Vector2(viewport_size.x * 1.5, viewport_size.y * 0.5)
	if _transition_controller != null:
		_transition_controller.handle_viewport_resized()


func _update_section_input_blocking() -> void:
	var state: int = get_menu_state()
	var block_main_menu: bool = state != MenuStateScript.State.MAIN_MENU
	for item in _menu_items:
		if item == null:
			continue
		if item.item_id == &"level_select":
			item.set_transition_input_blocked(block_main_menu and state != MenuStateScript.State.MOVING_TO_LEVEL_SELECT)
		else:
			item.set_transition_input_blocked(block_main_menu)


func _on_viewport_size_changed() -> void:
	_update_world_layout()


func get_main_menu_draw_order() -> Dictionary:
	return {
		"fake_layer": 0,
		"logo_layer": 2,
		"menu_layer": 3,
		"power_layer": 30,
		"transition_overlay": 40,
		"persistent_ui": 50,
	}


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
	if _transition_controller != null:
		if _transition_controller.menu_state == MenuStateScript.State.MOVING_TO_MAIN_MENU:
			if event.is_action_pressed("ui_cancel"):
				_transition_controller.complete_return_to_main_menu_immediately()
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
	if event.is_action_pressed("ui_cancel"):
		if _transition_controller != null and _transition_controller.can_handle_level_select_input():
			_on_level_carousel_back()
			get_viewport().set_input_as_handled()
			return
		if current_screen != MenuScreen.MAIN and current_screen != MenuScreen.LEVEL_SELECT:
			_show_screen(MenuScreen.MAIN)
			get_viewport().set_input_as_handled()


func _build_menu_items() -> void:
	var specs: Array[Dictionary] = [
		{
			"id": &"level_select",
			"text": "Level Select",
			"texture": load("res://assets/place/power/circlepower.png"),
			"colour": GlobalColours.tier_fill(1),
			"screen": MenuScreen.LEVEL_SELECT,
		},
		{
			"id": &"free_play",
			"text": "Free Play",
			"texture": load("res://assets/place/power/trianglepower.png"),
			"colour": GlobalColours.tier_fill(2),
			"screen": MenuScreen.FREE_PLAY,
		},
		{
			"id": &"daily_challenge",
			"text": "Daily Challenge",
			"texture": load("res://assets/place/power/diamondpower.png"),
			"colour": GlobalColours.tier_fill(3),
			"screen": MenuScreen.DAILY_CHALLENGE,
		},
		{
			"id": &"options",
			"text": "Options",
			"texture": load("res://assets/place/power/pentagonpower.png"),
			"colour": GlobalColours.tier_fill(4),
			"screen": MenuScreen.OPTIONS,
		},
		{
			"id": &"quit",
			"text": "Quit",
			"texture": load("res://assets/place/power/hexagonpower.png"),
			"colour": GlobalColours.tier_fill(5),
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
		item.activated.connect(_on_menu_item_activated)
		menu_items_root.add_child(item)
		_menu_items.append(item)
		if item.item_id == &"level_select":
			_level_select_menu_item = item


func _build_level_carousel() -> void:
	for child in level_select_panel_root.get_children():
		child.queue_free()
	_level_carousel = LevelCarouselScript.new()
	_level_carousel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_level_carousel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level_carousel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_level_carousel.back_requested.connect(_on_level_carousel_back)
	_level_carousel.level_launch_requested.connect(_on_level_launch_requested)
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
	await _transition_controller.start_selected_level()
	transition_in_progress = false


func _on_menu_item_activated(item: MenuPowerItem) -> void:
	if _transition_controller != null:
		if item.target_screen == MenuScreen.LEVEL_SELECT:
			if _transition_controller.menu_state == MenuStateScript.State.MOVING_TO_LEVEL_SELECT:
				_transition_controller.complete_open_level_select_immediately()
				transition_in_progress = false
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
		transition_in_progress = true
		await item.play_select_animation()
		transition_in_progress = false
		quit_dialog.popup_centered()
		return
	if item.target_screen == MenuScreen.LEVEL_SELECT:
		await _open_level_select_from_item(item)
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
	submenu_layer.visible = screen != MenuScreen.MAIN and screen != MenuScreen.LEVEL_SELECT
	free_play_panel.visible = screen == MenuScreen.FREE_PLAY
	daily_panel.visible = screen == MenuScreen.DAILY_CHALLENGE
	options_panel.visible = screen == MenuScreen.OPTIONS
	_update_section_input_blocking()


func _populate_free_play() -> void:
	for child in map_list.get_children():
		child.queue_free()
	for map_def in MapRegistry.get_all_maps():
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = map_def.display_name
		row.add_child(label)
		var play := Button.new()
		play.text = "Start"
		play.pressed.connect(_start_free_play.bind(map_def))
		row.add_child(play)
		map_list.add_child(row)


func _start_free_play(map_def: MapDefinition) -> void:
	if transition_in_progress:
		return
	SceneManager.start_free_play(map_def)


func _on_back_pressed() -> void:
	_show_screen(MenuScreen.MAIN)


func _on_quit_confirmed() -> void:
	get_tree().quit()


func _on_quit_canceled() -> void:
	for item in _menu_items:
		if item.item_id == &"quit":
			item.reset_visual_state()
