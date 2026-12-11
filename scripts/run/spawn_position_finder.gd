extends RefCounted
class_name SpawnPositionFinder

const EnergyTier = preload("../sim/energy/energy_tier.gd")
const GridGraph = preload("../sim/graph/grid_graph.gd")
const GraphNodeKind = preload("../sim/graph/graph_node_kind.gd")
const SinkAccessibilityValidator = preload("sink_accessibility_validator.gd")
const MapRuntimeAccess = preload("../map/map_runtime_access.gd")

const RELAX_NONE := 0
const RELAX_BUILDING_DISTANCE := 1
const RELAX_UNZONED_REQUIREMENT := 2

var _sim
var _config: RunConfig
var _grid_half_width: int = 5
var _grid_half_height: int = 3
var _accessibility: SinkAccessibilityValidator = SinkAccessibilityValidator.new()
## Test hook: treat these cells as removable wires when GridManager is absent.
var debug_wire_cells: Dictionary = {}

## Debug counters for spawn-performance tests. Not printed during play.
var debug_bfs_calls: int = 0
var debug_candidates_considered: int = 0
var debug_path_lookups: int = 0
var debug_reachability_cache_hits: int = 0
var debug_attempt_cache_hits: int = 0

var _cached_attempts_key: String = ""
var _cached_attempts: Array[Dictionary] = []
var _cached_attempts_valid: bool = false
var _cached_reachable_key: String = ""
var _cached_reachable: Dictionary = {}
var _cached_distance_key: String = ""
var _cached_distance_blockers: Dictionary = {}


func configure(level_simulation, config: RunConfig, grid_half_width: int = 5, grid_half_height: int = 3) -> void:
	_sim = level_simulation
	_config = config
	_grid_half_width = grid_half_width
	_grid_half_height = grid_half_height
	_accessibility.configure(level_simulation, config, grid_half_width, grid_half_height)
	invalidate_spawn_cache()


func reset_debug_metrics() -> void:
	debug_bfs_calls = 0
	debug_candidates_considered = 0
	debug_path_lookups = 0
	debug_reachability_cache_hits = 0
	debug_attempt_cache_hits = 0


func is_valid_spawn_cell(
	cell: Vector3i,
	occupied_cells: Dictionary = {},
	extra_blocked: Dictionary = {},
	relax_flags: int = RELAX_NONE,
) -> bool:
	if occupied_cells.has(cell) or extra_blocked.has(cell):
		return false
	if not _cell_in_bounds(cell):
		return false
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		var xy := Vector2i(cell.x, cell.y)
		if map_runtime.is_outside_playable_grid(xy):
			return false
		if map_runtime.blocks_sink_spawn(xy):
			return false
		if not map_runtime.is_spawn_zone_active(xy):
			return false
	if _is_permanent_building_at_cell(cell):
		return false
	if _is_central_grid_cell(cell):
		return false
	if not _respects_building_distance(cell, occupied_cells, relax_flags):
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
	var pick: Dictionary = pick_spawn_attempt_for_tier(required_tier, rng, occupied_cells, extra_blocked)
	if not bool(pick.get("ok", false)):
		return Vector3i(999999, 999999, 999999)
	return pick.get("cell", Vector3i(999999, 999999, 999999))


func pick_spawn_attempt_for_tier(
	required_tier: int,
	rng: RandomNumberGenerator,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary = {},
) -> Dictionary:
	return pick_from_attempts(
		collect_spawn_attempts_with_fallback(required_tier, occupied_cells, extra_blocked),
		rng,
	)


func pick_from_attempts(attempts: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	if attempts.is_empty():
		return {"ok": false}
	var best_priority: int = int(attempts[0].get("priority", 1))
	var bucket: Array[Dictionary] = []
	for attempt in attempts:
		if int(attempt.get("priority", 1)) != best_priority:
			break
		bucket.append(attempt)
	if bucket.size() == 1:
		var only: Dictionary = bucket[0]
		only["ok"] = true
		return only
	var index: int = rng.randi_range(0, bucket.size() - 1)
	var chosen: Dictionary = bucket[index]
	chosen["ok"] = true
	return chosen


func collect_spawn_attempts_with_fallback(
	required_tier: int,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary = {},
) -> Array[Dictionary]:
	var relax_stages: Array[int] = [
		RELAX_NONE,
		RELAX_BUILDING_DISTANCE,
		RELAX_BUILDING_DISTANCE | RELAX_UNZONED_REQUIREMENT,
	]
	for relax_flags in relax_stages:
		var attempts: Array[Dictionary] = collect_prioritized_spawn_attempts(
			required_tier,
			occupied_cells,
			extra_blocked,
			relax_flags,
		)
		if not attempts.is_empty():
			return attempts
	return []


func collect_prioritized_spawn_attempts(
	required_tier: int,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary = {},
	relax_flags: int = RELAX_NONE,
) -> Array[Dictionary]:
	_sync_bounds_from_grid()
	var attempts_key: String = _attempt_cache_key(required_tier, occupied_cells, extra_blocked, relax_flags)
	if _cached_attempts_valid and attempts_key == _cached_attempts_key:
		debug_attempt_cache_hits += 1
		return _copy_attempts(_cached_attempts)
	var reachable_cells: Array[Vector3i] = []
	var fallback: Array[Vector3i] = []
	var bounds: Dictionary = _playable_range()
	var reachable_from_generators: Dictionary = _generator_reachable_cells(
		occupied_cells,
		extra_blocked,
		required_tier,
	)
	for x in range(int(bounds["min_x"]), int(bounds["max_x"]) + 1):
		for y in range(int(bounds["min_y"]), int(bounds["max_y"]) + 1):
			var cell := Vector3i(x, y, _base_layer())
			if occupied_cells.has(cell) or extra_blocked.has(cell):
				continue
			if not is_valid_spawn_cell(cell, occupied_cells, extra_blocked, relax_flags):
				continue
			if not _cell_allows_sink_tier(cell, required_tier, relax_flags):
				continue
			debug_candidates_considered += 1
			if _is_adjacent_to_reachable(cell, reachable_from_generators):
				reachable_cells.append(cell)
			else:
				fallback.append(cell)
	var attempts: Array[Dictionary] = []
	for cell in reachable_cells:
		attempts.append({
			"cell": cell,
			"priority": 1,
			"allow_path_break": false,
			"replaces_wire": _has_removable_wire(cell),
			"reachable": true,
		})
	for cell in fallback:
		attempts.append({
			"cell": cell,
			"priority": 2,
			"allow_path_break": true,
			"replaces_wire": _has_removable_wire(cell),
			"reachable": false,
		})
	_cached_attempts_key = attempts_key
	_cached_attempts = _copy_attempts(attempts)
	_cached_attempts_valid = true
	return attempts


func collect_spawn_candidates(
	required_tier: int,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary = {},
) -> Array[Vector3i]:
	_sync_bounds_from_grid()
	var candidates: Array[Vector3i] = []
	var bounds: Dictionary = _playable_range()
	for x in range(int(bounds["min_x"]), int(bounds["max_x"]) + 1):
		for y in range(int(bounds["min_y"]), int(bounds["max_y"]) + 1):
			var cell := Vector3i(x, y, _base_layer())
			if occupied_cells.has(cell) or extra_blocked.has(cell):
				continue
			if not is_valid_spawn_cell(cell, occupied_cells, extra_blocked):
				continue
			if not _cell_allows_sink_tier(cell, required_tier):
				continue
			candidates.append(cell)
	return candidates


func has_legal_spawn_cell(
	required_tier: int,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary = {},
) -> bool:
	return not collect_spawn_attempts_with_fallback(
		required_tier,
		occupied_cells,
		extra_blocked,
	).is_empty()


func debug_spawn_candidate_report(
	required_tier: int = 0,
	occupied_cells: Dictionary = {},
	extra_blocked: Dictionary = {},
) -> Dictionary:
	_sync_bounds_from_grid()
	var original_count: int = 0
	var expanded_count: int = 0
	var original_half: Vector2i = Vector2i(5, 3)
	for x in range(-_grid_half_width, _grid_half_width + 1):
		for y in range(-_grid_half_height, _grid_half_height + 1):
			var cell := Vector3i(x, y, _base_layer())
			if not is_valid_spawn_cell(cell, occupied_cells, extra_blocked):
				continue
			if not _cell_allows_sink_tier(cell, required_tier):
				continue
			var in_original: bool = (
				x >= -original_half.x and x <= original_half.x
				and y >= -original_half.y and y <= original_half.y
			)
			if in_original:
				original_count += 1
			else:
				expanded_count += 1
	return {
		"original_region_candidates": original_count,
		"expanded_region_candidates": expanded_count,
		"total_candidates": original_count + expanded_count,
		"grid_half_width": _grid_half_width,
		"grid_half_height": _grid_half_height,
	}


func invalidate_spawn_cache() -> void:
	_sync_bounds_from_grid()
	_clear_spawn_caches()


func _sync_bounds_from_grid() -> void:
	var grid = _grid_manager()
	if grid == null or not grid.has_method("get_half_extents"):
		return
	var halves: Vector2i = grid.get_half_extents()
	if halves.x != _grid_half_width or halves.y != _grid_half_height:
		_grid_half_width = halves.x
		_grid_half_height = halves.y
		_clear_spawn_caches()
	if _accessibility != null:
		_accessibility.configure(_sim, _config, _grid_half_width, _grid_half_height)


func _clear_spawn_caches() -> void:
	_cached_attempts_key = ""
	_cached_attempts = []
	_cached_attempts_valid = false
	_cached_reachable_key = ""
	_cached_reachable = {}
	_cached_distance_key = ""
	_cached_distance_blockers = {}


func debug_cell_spawn_rejection(
	cell: Vector3i,
	required_tier: int,
	occupied_cells: Dictionary = {},
	extra_blocked: Dictionary = {},
) -> String:
	if not _cell_in_bounds(cell):
		return "out_of_bounds"
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active and map_runtime.is_outside_playable_grid(Vector2i(cell.x, cell.y)):
		return "outside_playable_grid"
	if map_runtime != null and map_runtime.active and map_runtime.blocks_sink_spawn(Vector2i(cell.x, cell.y)):
		return "blocks_sink_spawn"
	if map_runtime != null and map_runtime.active and not map_runtime.is_spawn_zone_active(Vector2i(cell.x, cell.y)):
		return "spawn_zone_inactive"
	if extra_blocked.has(cell):
		return "extra_blocked"
	if occupied_cells.has(cell):
		return "occupied"
	if _is_permanent_building_at_cell(cell):
		return "permanent_building"
	if _is_central_grid_cell(cell):
		return "starting_infrastructure"
	if not _respects_building_distance(cell, occupied_cells):
		return "building_distance"
	var zone_tier: int = _get_zone_tier(cell)
	if _config != null and _config.spawn_requires_placed_zone and zone_tier <= 0:
		return "requires_placed_zone"
	if not EnergyTier.is_sink_zone_compatible(required_tier, zone_tier):
		return "zone_mismatch"
	return ""


func _cell_allows_sink_tier(cell: Vector3i, required_tier: int, relax_flags: int = RELAX_NONE) -> bool:
	var zone_tier: int = _get_zone_tier(cell)
	if _config != null and _config.spawn_requires_placed_zone:
		if zone_tier <= 0 and (relax_flags & RELAX_UNZONED_REQUIREMENT) == 0:
			return false
	return EnergyTier.is_sink_zone_compatible(required_tier, zone_tier)


func _get_zone_tier(cell: Vector3i) -> int:
	if _sim != null:
		var upgrade_service = null
		if _sim is Dictionary:
			upgrade_service = _sim.get("upgrade_service", null)
		else:
			upgrade_service = _sim.get("upgrade_service")
		if upgrade_service != null and upgrade_service.state != null:
			var sim_tier: int = int(upgrade_service.state.get_zone_tier(cell))
			if sim_tier > 0:
				return sim_tier
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active and map_runtime.map_definition != null:
		return map_runtime.map_definition.get_zone_tier_at(Vector2i(cell.x, cell.y))
	return 0


func _has_potential_generator_path(
	cell: Vector3i,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary,
	required_tier: int,
) -> bool:
	var reachable: Dictionary = _generator_reachable_cells(
		occupied_cells,
		extra_blocked,
		required_tier,
	)
	return _is_adjacent_to_reachable(cell, reachable)


func _is_adjacent_to_reachable(cell: Vector3i, reachable: Dictionary) -> bool:
	debug_path_lookups += 1
	for offset in SinkAccessibilityValidator.CARDINAL_OFFSETS:
		if reachable.has(cell + offset):
			return true
	return false


func _generator_reachable_cells(
	occupied_cells: Dictionary,
	extra_blocked: Dictionary,
	required_tier: int,
) -> Dictionary:
	var key: String = _reachability_cache_key(required_tier, occupied_cells, extra_blocked)
	if key == _cached_reachable_key:
		debug_reachability_cache_hits += 1
		return _cached_reachable
	debug_bfs_calls += 1
	var blocked: Dictionary = _build_path_blocked_cells(occupied_cells, extra_blocked)
	var origins: Array[Vector3i] = _compatible_generator_cells(required_tier)
	if origins.is_empty():
		origins.append(_accessibility.get_central_grid_cell())
	var reachable: Dictionary = {}
	var queue: Array[Vector3i] = []
	var head: int = 0
	for origin in origins:
		if not _cell_in_bounds(origin):
			continue
		if reachable.has(origin):
			continue
		reachable[origin] = true
		queue.append(origin)
	while head < queue.size():
		var current: Vector3i = queue[head]
		head += 1
		for offset in SinkAccessibilityValidator.CARDINAL_OFFSETS:
			var next_cell: Vector3i = current + offset
			if reachable.has(next_cell):
				continue
			if blocked.has(next_cell):
				continue
			if not _cell_in_bounds(next_cell):
				continue
			reachable[next_cell] = true
			queue.append(next_cell)
	_cached_reachable_key = key
	_cached_reachable = reachable
	return reachable


func _build_path_blocked_cells(occupied_cells: Dictionary, extra_blocked: Dictionary) -> Dictionary:
	var blocked: Dictionary = extra_blocked.duplicate()
	for occupied_cell in occupied_cells.keys():
		blocked[occupied_cell] = true
	var grid = _grid_manager()
	if grid != null and grid.grid != null:
		for cell in grid.grid.keys():
			if blocked.has(cell):
				continue
			var entity = grid.get_infrastructure(cell)
			if entity == null or (entity is Wire):
				continue
			if _has_removable_wire(cell):
				continue
			blocked[cell] = true
	var graph = _sim_graph()
	if graph != null:
		for node_id in graph.get_all_node_ids():
			var node = graph.get_node(node_id)
			if node == null:
				continue
			var kind = node.get_kind()
			if (
				kind != GraphNodeKind.Kind.GENERATOR
				and kind != GraphNodeKind.Kind.SINK
				and kind != GraphNodeKind.Kind.TRANSFORMER
			):
				continue
			var anchor: Vector3i = node.get_anchor_cell()
			if _has_removable_wire(anchor):
				continue
			blocked[anchor] = true
	return blocked


func _compatible_generator_cells(required_tier: int) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	var graph = _sim_graph()
	var generators = _sim_generators()
	if generators == null or graph == null:
		return cells
	if not generators.has_method("get_generator_node_ids"):
		return cells
	for node_id in generators.get_generator_node_ids():
		if required_tier > 0 and generators.has_method("can_produce"):
			if not generators.can_produce(node_id, required_tier):
				continue
		var node = graph.get_node(node_id)
		if node == null:
			continue
		var anchor: Vector3i = node.get_anchor_cell()
		if anchor not in cells:
			cells.append(anchor)
	return cells


func _is_legally_occupiable_sink_cell(
	cell: Vector3i,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary,
) -> bool:
	if not _cell_in_bounds(cell):
		return false
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active and map_runtime.is_outside_playable_grid(Vector2i(cell.x, cell.y)):
		return false
	if map_runtime != null and map_runtime.active and map_runtime.blocks_sink_spawn(Vector2i(cell.x, cell.y)):
		return false
	if map_runtime != null and map_runtime.active and not map_runtime.is_spawn_zone_active(Vector2i(cell.x, cell.y)):
		return false
	if extra_blocked.has(cell):
		return false
	if occupied_cells.has(cell):
		return false
	if _is_permanent_building_at_cell(cell):
		return false
	if _is_central_grid_cell(cell):
		return false
	return true


func _has_removable_wire(cell: Vector3i) -> bool:
	if debug_wire_cells.has(cell):
		return true
	var grid = _grid_manager()
	if grid == null:
		return false
	var entity = grid.get_infrastructure(cell)
	return entity != null and (entity is Wire)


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
	return _config.is_starting_infrastructure_cell(cell)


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


func _respects_building_distance(
	cell: Vector3i,
	occupied_cells: Dictionary,
	relax_flags: int = RELAX_NONE,
) -> bool:
	if (relax_flags & RELAX_BUILDING_DISTANCE) != 0:
		return true
	var min_distance: int = _config.min_building_distance if _config != null else 2
	var blockers: Dictionary = _distance_blocker_cells(occupied_cells)
	for other_cell in blockers.keys():
		if _manhattan_distance(cell, other_cell) < min_distance:
			return false
	return true


func _is_sink_at_cell(cell: Vector3i) -> bool:
	var grid = _grid_manager()
	if grid != null:
		var entity = grid.get_infrastructure(cell)
		if entity is PowerSink:
			return true
	if _sim == null:
		return false
	var graph = _sim.graph if not (_sim is Dictionary) else _sim.get("graph")
	if graph == null:
		return false
	var node = graph.get_node_at_cell(cell)
	if node == null:
		return false
	return node.get_kind() == GraphNodeKind.Kind.SINK


static func _manhattan_distance(a: Vector3i, b: Vector3i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _distance_blocker_cells(occupied_cells: Dictionary) -> Dictionary:
	var key: String = "%s:%d" % [_topology_cache_token(), _fingerprint_cells(occupied_cells)]
	if key == _cached_distance_key:
		return _cached_distance_blockers
	var blockers: Dictionary = {}
	for other_cell in occupied_cells.keys():
		if _is_sink_at_cell(other_cell):
			continue
		blockers[other_cell] = true
	var grid = _grid_manager()
	if grid != null and grid.grid != null:
		for other_cell in grid.grid.keys():
			var entity = grid.get_infrastructure(other_cell)
			if entity == null:
				continue
			if entity is Wire:
				continue
			if entity is PowerSink:
				continue
			blockers[other_cell] = true
	_cached_distance_key = key
	_cached_distance_blockers = blockers
	return blockers


func _playable_range() -> Dictionary:
	var min_x: int = -_grid_half_width
	var max_x: int = _grid_half_width
	var min_y: int = -_grid_half_height
	var max_y: int = _grid_half_height
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		var origin: Vector2i = map_runtime.get_playable_min_cell()
		var max_cell: Vector2i = map_runtime.get_playable_max_cell()
		min_x = origin.x
		min_y = origin.y
		max_x = max_cell.x
		max_y = max_cell.y
	return {
		"min_x": min_x,
		"min_y": min_y,
		"max_x": max_x,
		"max_y": max_y,
	}


func _attempt_cache_key(
	required_tier: int,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary,
	relax_flags: int = RELAX_NONE,
) -> String:
	return "%s:%d:%d:%d:%d" % [
		_reachability_cache_key(required_tier, occupied_cells, extra_blocked),
		_config.min_building_distance if _config != null else 2,
		1 if (_config != null and _config.spawn_requires_placed_zone) else 0,
		debug_wire_cells.size(),
		relax_flags,
	]


func _reachability_cache_key(
	required_tier: int,
	occupied_cells: Dictionary,
	extra_blocked: Dictionary,
) -> String:
	return "%s:%d:%d:%d" % [
		_topology_cache_token(),
		required_tier,
		_fingerprint_cells(occupied_cells),
		_fingerprint_cells(extra_blocked),
	]


func _topology_cache_token() -> String:
	var graph_rev: int = 0
	var gen_rev: int = 0
	var graph = _sim_graph()
	if graph != null and graph.has_method("get_topology_revision"):
		graph_rev = int(graph.get_topology_revision())
	var generators = _sim_generators()
	if generators != null and generators.has_method("get_revision"):
		gen_rev = int(generators.get_revision())
	var xf_rev: int = 0
	var transformers = _sim_transformers()
	if transformers != null and transformers.has_method("get_revision"):
		xf_rev = int(transformers.get_revision())
	var playable: String = "%d:%d" % [_grid_half_width, _grid_half_height]
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		var size: Vector2i = map_runtime.get_playable_size()
		var stage: int = 0
		if map_runtime.has_method("get_expansion_stage"):
			stage = int(map_runtime.get_expansion_stage())
		playable = "%d:%d:%d" % [size.x, size.y, stage]
	return "%d:%d:%d:%s" % [graph_rev, gen_rev, xf_rev, playable]


func _fingerprint_cells(cells: Dictionary) -> int:
	var hashed: int = cells.size()
	for cell in cells.keys():
		hashed ^= int(cell.x) * 73856093
		hashed ^= int(cell.y) * 19349663
		hashed ^= int(cell.z) * 83492791
	return hashed


func _copy_attempts(attempts: Array[Dictionary]) -> Array[Dictionary]:
	var copied: Array[Dictionary] = []
	for attempt in attempts:
		copied.append(attempt.duplicate())
	return copied


func _sim_graph():
	if _sim == null:
		return null
	return _sim.get("graph")


func _sim_generators():
	if _sim == null:
		return null
	return _sim.get("generators")


func _sim_transformers():
	if _sim == null:
		return null
	return _sim.get("transformers")


func _base_layer() -> int:
	var gs = _game_state()
	if gs != null:
		return gs.BASE
	return 0


func _grid_manager():
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		var grid = tree.root.get_node_or_null("/root/GridManager")
		if grid != null:
			return grid
		return tree.root.get_node_or_null("GridManager")
	return null


func _game_state():
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		return tree.root.get_node_or_null("GameState")
	return null
