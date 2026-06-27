extends RefCounted
class_name SpawnPositionFinder

const EnergyTier = preload("../sim/energy/energy_tier.gd")
const GridGraph = preload("../sim/graph/grid_graph.gd")
const GraphNodeKind = preload("../sim/graph/graph_node_kind.gd")
const SinkAccessibilityValidator = preload("sink_accessibility_validator.gd")

var _sim
var _config: RunConfig
var _grid_half_width: int = 5
var _grid_half_height: int = 3
var _accessibility: SinkAccessibilityValidator = SinkAccessibilityValidator.new()


func configure(level_simulation, config: RunConfig, grid_half_width: int = 5, grid_half_height: int = 3) -> void:
	_sim = level_simulation
	_config = config
	_grid_half_width = grid_half_width
	_grid_half_height = grid_half_height
	_accessibility.configure(level_simulation, config, grid_half_width, grid_half_height)


func is_valid_spawn_cell(
	cell: Vector3i,
	occupied_cells: Dictionary = {},
	extra_blocked: Dictionary = {},
) -> bool:
	if not _cell_in_bounds(cell):
		return false
	if occupied_cells.has(cell):
		return false
	if extra_blocked.has(cell):
		return false
	if _is_permanent_building_at_cell(cell):
		return false
	if _is_central_grid_cell(cell):
		return false
	if not _respects_building_distance(cell, occupied_cells):
		return false
	if not _accessibility.all_sinks_can_reach_central_grid(cell, extra_blocked):
		return false
	return true


func find_spawn_cell(
	rng: RandomNumberGenerator,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary = {},
	max_attempts: int = 64,
) -> Vector3i:
	return find_spawn_cell_for_tier(0, rng, occupied_cells, extra_blocked, max_attempts)


func find_spawn_cell_for_tier(
	required_tier: int,
	rng: RandomNumberGenerator,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary = {},
	max_attempts: int = 64,
) -> Vector3i:
	var candidates: Array[Vector3i] = []
	for x in range(-_grid_half_width, _grid_half_width + 1):
		for y in range(-_grid_half_height, _grid_half_height + 1):
			var cell := Vector3i(x, y, _base_layer())
			if not is_valid_spawn_cell(cell, occupied_cells, extra_blocked):
				continue
			if not _cell_allows_sink_tier(cell, required_tier):
				continue
			candidates.append(cell)
	if candidates.is_empty():
		return Vector3i(999999, 999999, 999999)
	if candidates.size() == 1:
		return candidates[0]
	var index: int = rng.randi_range(0, candidates.size() - 1)
	return candidates[index]


func _cell_allows_sink_tier(cell: Vector3i, required_tier: int) -> bool:
	var zone_tier: int = _get_zone_tier(cell)
	if zone_tier <= 0:
		return true
	if required_tier <= 0:
		return true
	return zone_tier == required_tier


func _get_zone_tier(cell: Vector3i) -> int:
	if _sim == null or _sim.upgrade_service == null:
		return 0
	return _sim.upgrade_service.state.get_zone_tier(cell)


func occupied_cells_from_grid() -> Dictionary:
	var occupied: Dictionary = {}
	var grid = _grid_manager()
	if grid == null or grid.grid == null:
		return occupied
	for cell in grid.grid.keys():
		var entity = grid.get_infrastructure(cell)
		if entity != null and not (entity is Wire):
			occupied[cell] = true
	return occupied


func _is_central_grid_cell(cell: Vector3i) -> bool:
	if _config == null:
		return false
	return cell == _config.get_starting_generator_cell()


func _cell_in_bounds(cell: Vector3i) -> bool:
	var base_layer: int = _base_layer()
	if cell.z != base_layer:
		return false
	var grid = _grid_manager()
	if grid != null and grid.has_method("is_base_cell_in_bounds"):
		return grid.is_base_cell_in_bounds(cell)
	return (
		cell.x >= -_grid_half_width
		and cell.x <= _grid_half_width
		and cell.y >= -_grid_half_height
		and cell.y <= _grid_half_height
	)


func _is_permanent_building_at_cell(cell: Vector3i) -> bool:
	var grid = _grid_manager()
	if grid != null:
		var entity = grid.get_infrastructure(cell)
		if entity != null and not (entity is Wire):
			return true
	if _sim != null and _sim.graph != null:
		var node = _sim.graph.get_node_at_cell(cell)
		if node != null:
			var kind = node.get_kind()
			return (
				kind == GraphNodeKind.Kind.GENERATOR
				or kind == GraphNodeKind.Kind.SINK
				or kind == GraphNodeKind.Kind.TRANSFORMER
			)
	return false


func _respects_building_distance(cell: Vector3i, occupied_cells: Dictionary) -> bool:
	var min_distance: int = _config.min_building_distance if _config != null else 2
	for other_cell in occupied_cells.keys():
		if _manhattan_distance(cell, other_cell) < min_distance:
			return false
	var grid = _grid_manager()
	if grid != null:
		for other_cell in grid.grid.keys():
			var entity = grid.get_infrastructure(other_cell)
			if entity == null:
				continue
			if entity is Wire:
				continue
			if _manhattan_distance(cell, other_cell) < min_distance:
				return false
	return true


static func _manhattan_distance(a: Vector3i, b: Vector3i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _base_layer() -> int:
	var gs = _game_state()
	if gs != null:
		return gs.BASE
	return 0


func _grid_manager():
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		return tree.root.get_node_or_null("GridManager")
	return null


func _game_state():
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		return tree.root.get_node_or_null("GameState")
	return null
