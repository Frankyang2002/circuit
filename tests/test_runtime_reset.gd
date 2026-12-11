extends RefCounted
## Shared runtime reset for the headless suite.
##
## GridManager and MapRuntime are autoloads, so they live for the whole process
## and every suite inherits whatever the previous suite left behind. Without
## this, GridManager.draw_range widened by apply_map_definition() or
## expand_field() leaks forward and the single-process run diverges from the
## grouped runs.
##
## TestHarness and the reset regression suite both call reset(), so the contract
## is asserted directly rather than only observed as a side effect.
class_name TestRuntimeReset


static func grid_manager(tree: SceneTree = null) -> Node:
	return _autoload(tree, "GridManager")


static func map_runtime(tree: SceneTree = null) -> Node:
	return _autoload(tree, "MapRuntime")


## Bring the shared runtime autoloads back to their canonical clean state.
##
## Order matters. While MapRuntime is active GridManager delegates its bounds
## queries to it, so MapRuntime is deactivated first and the grid is then
## rebuilt against a plain draw_range.
static func reset(tree: SceneTree = null) -> void:
	var runtime := map_runtime(tree)
	if runtime != null and runtime.has_method("clear"):
		runtime.clear()
	var grid := grid_manager(tree)
	if grid == null:
		return
	_disconnect_orphaned_listeners(grid)
	if grid.has_method("reset_to_default_state"):
		grid.reset_to_default_state(null)
	_detach_pending_children(grid)


## Count of cells a freshly initialized grid holds, for assertions.
static func canonical_cell_count(grid: Node) -> int:
	var range_size: Vector2i = grid.DEFAULT_DRAW_RANGE
	var half_width: int = range_size.x / 2
	var half_height: int = range_size.y / 2
	return (half_width * 2 + 1) * (half_height * 2 + 1) * 3


## Runtime entities and visuals still parented to the autoload.
static func runtime_child_count(grid: Node) -> int:
	var count := 0
	for child in grid.get_children():
		if child.is_queued_for_deletion():
			continue
		count += 1
	return count


## Cells still holding an Infrastructure entry.
static func occupied_cell_count(grid: Node) -> int:
	var count := 0
	for cell in grid.grid.keys():
		var entities: Dictionary = grid.grid[cell]
		if entities.has("Infrastructure") and entities["Infrastructure"] != null:
			count += 1
	return count


## Resolved relative to root: an absolute path errors while the tree is still
## being brought up, which is the case during SceneTree._init().
static func _autoload(tree: SceneTree, autoload_name: String) -> Node:
	var loop = tree if tree != null else Engine.get_main_loop()
	if loop == null or not (loop is SceneTree) or loop.root == null:
		return null
	return loop.root.get_node_or_null(autoload_name)


## Drop field_expanded listeners owned by discarded test objects. Godot already
## removes connections to freed objects; what survives is a still-allocated node
## that was detached from the tree, which would keep reacting to the next suite.
static func _disconnect_orphaned_listeners(grid: Node) -> void:
	for connection in grid.field_expanded.get_connections():
		var callable: Callable = connection.get("callable")
		var target = callable.get_object()
		if target == null or not is_instance_valid(target):
			continue
		if target is Node and target.is_inside_tree():
			continue
		grid.field_expanded.disconnect(callable)


## Detach anything awaiting deferred deletion so the next suite cannot observe
## it through get_children() before the frame that actually frees it.
static func _detach_pending_children(grid: Node) -> void:
	for child in grid.get_children():
		if child.is_queued_for_deletion():
			grid.remove_child(child)
