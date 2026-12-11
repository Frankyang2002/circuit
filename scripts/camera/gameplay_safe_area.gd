extends RefCounted
class_name GameplaySafeArea

const DEFAULT_BOTTOM_INVENTORY_HEIGHT := 112.0
const BOTTOM_MARGIN := 24.0
const DEFAULT_TOP_HUD_HEIGHT := 0.0


static func get_gameplay_safe_rect(viewport: Viewport = null) -> Rect2:
	if viewport == null:
		var tree := Engine.get_main_loop()
		if tree is SceneTree:
			viewport = tree.root.get_viewport()
	if viewport == null:
		return Rect2()
	var full := viewport.get_visible_rect()
	var top_inset := _top_hud_height(viewport)
	var bottom_inset := _bottom_inventory_height(viewport) + BOTTOM_MARGIN
	return Rect2(
		Vector2(full.position.x, full.position.y + top_inset),
		Vector2(full.size.x, maxf(1.0, full.size.y - top_inset - bottom_inset)),
	)


static func get_bottom_reserved_height(viewport: Viewport = null) -> float:
	return _bottom_inventory_height(viewport) + BOTTOM_MARGIN


static func find_inventory_bar(viewport: Viewport) -> Node:
	if viewport == null:
		return null
	var tree := viewport.get_tree()
	if tree == null or tree.root == null:
		return null
	var main = tree.root.get_node_or_null("Main")
	if main != null:
		var progression_hud = main.get_node_or_null("ProgressionHud")
		if progression_hud != null:
			var bar = progression_hud.get_node_or_null("InventoryBar")
			if bar != null:
				return bar
	for node in tree.get_nodes_in_group("inventory_bar"):
		return node
	return _find_node_by_class(tree.root, "InventoryBar")


static func _bottom_inventory_height(viewport: Viewport) -> float:
	var bar = find_inventory_bar(viewport)
	if bar != null and bar.has_method("get_bottom_reserved_height"):
		return float(bar.call("get_bottom_reserved_height"))
	if bar != null:
		var panel = bar.get_node_or_null("Root/BottomPanel")
		if panel is Control:
			return maxf(panel.size.y, DEFAULT_BOTTOM_INVENTORY_HEIGHT)
	return DEFAULT_BOTTOM_INVENTORY_HEIGHT


static func _top_hud_height(viewport: Viewport) -> float:
	if viewport == null:
		return DEFAULT_TOP_HUD_HEIGHT
	var tree := viewport.get_tree()
	if tree == null or tree.root == null:
		return DEFAULT_TOP_HUD_HEIGHT
	var main = tree.root.get_node_or_null("Main")
	if main == null:
		return DEFAULT_TOP_HUD_HEIGHT
	var top_height := 0.0
	var progression_hud = main.get_node_or_null("ProgressionHud")
	if progression_hud != null:
		var run_hud = progression_hud.get_node_or_null("RunHud")
		if run_hud != null:
			if run_hud.has_method("get_top_reserved_height"):
				top_height = maxf(top_height, float(run_hud.call("get_top_reserved_height")))
			else:
				var top_bar = run_hud.get_node_or_null("TopBarRoot")
				if top_bar is Control and top_bar.visible:
					top_height = maxf(top_height, top_bar.size.y + top_bar.position.y)
		var progression_bar = progression_hud.get_node_or_null("ProgressionBar")
		if progression_bar is Control and progression_bar.visible:
			top_height = maxf(top_height, progression_bar.size.y + progression_bar.position.y)
	return top_height


static func _find_node_by_class(root: Node, class_name_text: String) -> Node:
	if root == null:
		return null
	if root.get_class() == class_name_text or (
		root.get_script() != null and String(root.get_script().get_global_name()) == class_name_text
	):
		return root
	for child in root.get_children():
		var found = _find_node_by_class(child, class_name_text)
		if found != null:
			return found
	return null
