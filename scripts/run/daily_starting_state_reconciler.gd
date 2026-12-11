extends RefCounted
class_name DailyStartingStateReconciler

## Deterministic, RNG-free starting-state repair for Daily v2.
## Does not change sinks, zones, map, variant, colour mapping, or authored geography.

const DailyColourMapping = preload("daily_colour_mapping.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")
const GameBalanceScript = preload("../balance/game_balance.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const TransformerRules = preload("../sim/transformer/transformer_rules.gd")

const ADD_GENERATOR := "generator"
const ADD_TRANSFORMER := "transformer"
const ADD_POWER_LINE := "power_line"

const DIRECTION_STEP_UP := "step_up"
const DIRECTION_STEP_DOWN := "step_down"


static func reconcile(config) -> Array:
	if config == null or int(config.generator_version) < 2:
		return []
	config.starting_state_additions = []
	var map = DailyColourMapping.map_for_challenge(config)
	if map == null:
		return []
	var additions: Array = []
	additions.append_array(_apply_tier_fixes(config, map))
	additions.append_array(_apply_physical_fixes(config, map))
	config.starting_state_additions = additions.duplicate(true)
	return additions


static func apply_tier_inventory_floors(config) -> void:
	if config == null or int(config.generator_version) < 2:
		return
	var map = DailyColourMapping.map_for_challenge(config)
	if map == null:
		return
	_apply_tier_fixes(config, map)


static func evaluate(config, map = null) -> Dictionary:
	var empty := {
		"sinks": [],
		"all_theoretically_supplied": true,
		"all_physically_reachable": true,
		"power_lines_needed": 0,
		"power_lines_have": 0,
		"power_lines_deficit": 0,
		"missing_power_line_impossibility": false,
		"additions": [],
	}
	if config == null:
		empty["all_theoretically_supplied"] = false
		empty["all_physically_reachable"] = false
		return empty
	if map == null:
		map = DailyColourMapping.map_for_challenge(config)
	var sinks: Array = _sink_records(config, map)
	var sources: Dictionary = _source_snapshot(config)
	var all_tier := true
	for sink in sinks:
		var steps: int = _min_conversion_steps(int(sink.get("tier", 0)), sources)
		sink["min_steps"] = steps
		sink["theoretically_supplied"] = steps >= 0
		if steps < 0:
			all_tier = false
	var physical: Dictionary = _physical_plan(config, map, sinks, sources)
	var have_pl: int = _count(config.starting_power_line_count)
	var needed_pl: int = int(physical.get("power_lines_needed", 0))
	var deficit: int = maxi(0, needed_pl - have_pl)
	var all_physical: bool = bool(physical.get("all_reachable", false)) and deficit <= 0
	var opened: Dictionary = physical.get("opened", {})
	for sink in sinks:
		var component: int = int(sink.get("component", -1))
		sink["physically_reachable"] = component >= 0 and (
			opened.has(component) or (deficit <= 0 and bool(physical.get("all_reachable", false)))
		)
	var additions: Array = []
	if config.starting_state_additions is Array:
		additions = config.starting_state_additions.duplicate(true)
	return {
		"sinks": sinks,
		"all_theoretically_supplied": all_tier,
		"all_physically_reachable": all_physical,
		"power_lines_needed": needed_pl,
		"power_lines_have": have_pl,
		"power_lines_deficit": deficit,
		"missing_power_line_impossibility": (
			bool(physical.get("needs_crossing", false)) and deficit > 0
		),
		"additions": additions,
		"separated": bool(physical.get("separated", false)),
	}


static func _apply_tier_fixes(config, map) -> Array:
	var additions: Array = []
	var sinks: Array = _sink_records(config, map)
	var needed_tiers: Array[int] = []
	for sink in sinks:
		var tier: int = int(sink.get("tier", 0))
		if EnergyTier.is_valid(tier) and tier not in needed_tiers:
			needed_tiers.append(tier)
	needed_tiers.sort()
	for tier in needed_tiers:
		var sources: Dictionary = _source_snapshot(config)
		if _min_conversion_steps(tier, sources) >= 0:
			continue
		var fix: Dictionary = _cheapest_tier_fix(tier, sources)
		_apply_addition(config, fix)
		additions.append(fix)
	return additions


static func _apply_physical_fixes(config, map) -> Array:
	var additions: Array = []
	var sinks: Array = _sink_records(config, map)
	var sources: Dictionary = _source_snapshot(config)
	var plan: Dictionary = _physical_plan(config, map, sinks, sources)
	var extra_gens: int = int(plan.get("extra_generators", 0))
	if extra_gens > 0:
		var host_tiers: Array = plan.get("extra_generator_tiers", [])
		for index in range(extra_gens):
			var tier: int = 1
			if index < host_tiers.size():
				tier = int(host_tiers[index])
			var fix := {
				"type": ADD_GENERATOR,
				"tier": tier,
				"amount": 1,
			}
			_apply_addition(config, fix)
			additions.append(fix)
		sources = _source_snapshot(config)
		plan = _physical_plan(config, map, sinks, sources)
	var have_pl: int = _count(config.starting_power_line_count)
	var needed_pl: int = int(plan.get("power_lines_needed", 0))
	var deficit: int = maxi(0, needed_pl - have_pl)
	if deficit > 0:
		var fix := {
			"type": ADD_POWER_LINE,
			"amount": deficit,
		}
		_apply_addition(config, fix)
		additions.append(fix)
	return additions


static func _cheapest_tier_fix(tier: int, sources: Dictionary) -> Dictionary:
	var best: Dictionary = {
		"type": ADD_GENERATOR,
		"tier": tier,
		"amount": 1,
	}
	var best_cost: int = 1
	var best_rank: int = 2
	for source_tier in range(EnergyTier.MIN_TIER, EnergyTier.MAX_TIER + 1):
		if _available_count_for_tier(source_tier, sources) <= 0:
			continue
		var hops: int = TransformerRules.hop_count(source_tier, tier)
		if hops <= 0:
			continue
		var direction := DIRECTION_STEP_UP if tier > source_tier else DIRECTION_STEP_DOWN
		var rank: int = 0 if direction == DIRECTION_STEP_UP else 1
		if hops < best_cost or (hops == best_cost and rank < best_rank):
			best_cost = hops
			best_rank = rank
			best = {
				"type": ADD_TRANSFORMER,
				"direction": direction,
				"amount": hops,
			}
	return best


static func _apply_addition(config, addition: Dictionary) -> void:
	var amount: int = maxi(0, int(addition.get("amount", 0)))
	if amount <= 0:
		return
	match String(addition.get("type", "")):
		ADD_GENERATOR:
			_add_generator_tokens(config, int(addition.get("tier", 1)), amount)
		ADD_TRANSFORMER:
			if String(addition.get("direction", "")) == DIRECTION_STEP_DOWN:
				config.starting_step_down_transformer_tokens = (
					_count(config.starting_step_down_transformer_tokens) + amount
				)
			else:
				config.starting_step_up_transformer_tokens = (
					_count(config.starting_step_up_transformer_tokens) + amount
				)
		ADD_POWER_LINE:
			config.starting_power_line_count = _count(config.starting_power_line_count) + amount


static func _add_generator_tokens(config, tier: int, amount: int) -> void:
	match EnergyTier.clamp_energy_tier(tier):
		1:
			config.starting_generator_tokens_t1 = _count(config.starting_generator_tokens_t1) + amount
		2:
			config.starting_generator_tokens_t2 = _count(config.starting_generator_tokens_t2) + amount
		3:
			config.starting_generator_tokens_t3 = _count(config.starting_generator_tokens_t3) + amount
		4:
			config.starting_generator_tokens_t4 = _count(config.starting_generator_tokens_t4) + amount
		5:
			config.starting_generator_tokens_t5 = _count(config.starting_generator_tokens_t5) + amount


static func _physical_plan(config, map, sinks: Array, sources: Dictionary) -> Dictionary:
	var components: Dictionary = _land_components(map)
	var cell_to_component: Dictionary = components.get("cell_to_id", {})
	var cell_lists: Array = components.get("cells", [])
	var occupied: Dictionary = _occupied_cells(config)
	for sink in sinks:
		var cell: Vector2i = sink.get("cell", Vector2i.ZERO)
		sink["component"] = int(cell_to_component.get(cell, -1))
	var sink_components: Array[int] = []
	var sink_tier_by_component: Dictionary = {}
	for sink in sinks:
		var component: int = int(sink.get("component", -1))
		if component < 0:
			continue
		if component not in sink_components:
			sink_components.append(component)
		if not sink_tier_by_component.has(component):
			sink_tier_by_component[component] = []
		var tiers: Array = sink_tier_by_component[component]
		var tier: int = int(sink.get("tier", 0))
		if tier not in tiers:
			tiers.append(tier)
	sink_components.sort()
	var placed_components: Array[int] = []
	for placed in sources.get("placed", []):
		var cell: Vector2i = placed.get("cell", Vector2i.ZERO)
		var component: int = int(cell_to_component.get(cell, -1))
		if component >= 0 and component not in placed_components:
			placed_components.append(component)
	var openable: Array[int] = []
	for component in range(cell_lists.size()):
		if _component_can_host_generator(map, cell_lists[component], occupied):
			openable.append(component)
	var mobile_gens: int = _mobile_generator_count(sources)
	var opened: Dictionary = {}
	for component in placed_components:
		opened[component] = true
	var remaining_mobile: int = mobile_gens
	for component in sink_components:
		if opened.has(component):
			continue
		if remaining_mobile > 0 and component in openable:
			opened[component] = true
			remaining_mobile -= 1
	var graph: Dictionary = _region_graph(map, cell_lists)
	var extra_gens: int = 0
	var extra_tiers: Array[int] = []
	var unsupplied: Array[int] = []
	for component in sink_components:
		if opened.has(component):
			continue
		unsupplied.append(component)
	unsupplied.sort()
	while not unsupplied.is_empty():
		var reachable: Dictionary = _multi_source_reachable(graph, opened.keys())
		var connectable: Array[int] = []
		var isolated: Array[int] = []
		for component in unsupplied:
			if reachable.has(component):
				connectable.append(component)
			else:
				isolated.append(component)
		if isolated.is_empty():
			break
		var hosted := false
		for component in isolated:
			if remaining_mobile > 0 and component in openable:
				opened[component] = true
				remaining_mobile -= 1
				hosted = true
			elif component in openable:
				opened[component] = true
				extra_gens += 1
				extra_tiers.append(_first_sink_tier(sink_tier_by_component, component))
				hosted = true
			else:
				var host: int = _nearest_openable_host(graph, component, openable)
				if host >= 0:
					opened[host] = true
					if remaining_mobile > 0:
						remaining_mobile -= 1
					else:
						extra_gens += 1
						extra_tiers.append(_first_sink_tier(sink_tier_by_component, component))
					hosted = true
		if not hosted:
			break
		unsupplied = []
		for component in sink_components:
			if not opened.has(component):
				unsupplied.append(component)
		unsupplied.sort()
	var needed: int = 0
	var all_reachable := true
	if not sink_components.is_empty():
		needed = _facility_forest_edge_count(graph, opened, unsupplied)
		if needed < 0:
			all_reachable = false
			needed = 0
		for component in sink_components:
			if not _can_reach_opened(graph, component, opened):
				all_reachable = false
	var separated := sink_components.size() > 1
	return {
		"power_lines_needed": needed,
		"all_reachable": all_reachable,
		"extra_generators": extra_gens,
		"extra_generator_tiers": extra_tiers,
		"needs_crossing": separated and needed > 0,
		"separated": separated,
		"sink_components": sink_components,
		"opened": opened,
	}


static func _first_sink_tier(sink_tier_by_component: Dictionary, component: int) -> int:
	var tiers: Array = sink_tier_by_component.get(component, [])
	if tiers.is_empty():
		return 1
	var copy: Array = tiers.duplicate()
	copy.sort()
	return int(copy[0])


static func _can_reach_opened(graph: Dictionary, start: int, opened: Dictionary) -> bool:
	if opened.has(start):
		return true
	var reachable: Dictionary = _multi_source_reachable(graph, opened.keys())
	return reachable.has(start)


static func _nearest_openable_host(graph: Dictionary, start: int, openable: Array[int]) -> int:
	var distances: Dictionary = _bfs_distances(graph, start)
	var best: int = -1
	var best_distance: int = 1 << 30
	for component in openable:
		if not distances.has(component):
			continue
		var distance: int = int(distances[component])
		if distance < best_distance:
			best_distance = distance
			best = component
	return best


static func _mobile_generator_count(sources: Dictionary) -> int:
	var count: int = int(sources.get("universal", 0))
	var tokens: Array = sources.get("tokens", [])
	for amount in tokens:
		count += maxi(0, int(amount))
	return count


static func _component_can_host_generator(map, cells, occupied: Dictionary) -> bool:
	if cells == null:
		return false
	for cell in cells:
		if occupied.has(cell):
			continue
		if _can_place_generator(map, cell):
			return true
	return false


static func _can_place_generator(map, cell: Vector2i) -> bool:
	if map == null or not map.is_land_cell(cell):
		return false
	var rules = map.get_cell_rules_at(cell)
	if rules != null:
		if bool(rules.blocks_entities) or bool(rules.blocks_infrastructure):
			return false
	return true


static func _occupied_cells(config) -> Dictionary:
	var occupied: Dictionary = {}
	if config == null:
		return occupied
	for entity in config.starting_entities:
		if entity == null:
			continue
		occupied[Vector2i(int(entity.cell_x), int(entity.cell_y))] = true
	return occupied


static func _land_components(map) -> Dictionary:
	var cell_to_id: Dictionary = {}
	var cells: Array = []
	if map == null:
		return {"cell_to_id": cell_to_id, "cells": cells}
	var min_x: int = -int(map.grid_width) / 2
	var min_y: int = -int(map.grid_height) / 2
	var max_x: int = min_x + int(map.grid_width) - 1
	var max_y: int = min_y + int(map.grid_height) - 1
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0),
		Vector2i(-1, 0),
		Vector2i(0, 1),
		Vector2i(0, -1),
	]
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var origin := Vector2i(x, y)
			if cell_to_id.has(origin) or not map.is_land_cell(origin):
				continue
			var component_id: int = cells.size()
			var bucket: Array[Vector2i] = []
			var queue: Array[Vector2i] = [origin]
			cell_to_id[origin] = component_id
			while not queue.is_empty():
				var cell: Vector2i = queue.pop_front()
				bucket.append(cell)
				for dir in dirs:
					var next: Vector2i = cell + dir
					if cell_to_id.has(next):
						continue
					if next.x < min_x or next.x > max_x or next.y < min_y or next.y > max_y:
						continue
					if not map.is_land_cell(next):
						continue
					cell_to_id[next] = component_id
					queue.append(next)
			cells.append(bucket)
	return {"cell_to_id": cell_to_id, "cells": cells}


static func _region_graph(map, cell_lists: Array) -> Dictionary:
	var graph: Dictionary = {}
	for index in range(cell_lists.size()):
		graph[index] = []
	var max_range: float = _power_line_range()
	for i in range(cell_lists.size()):
		for j in range(i + 1, cell_lists.size()):
			if _power_line_can_connect(map, cell_lists[i], cell_lists[j], max_range):
				graph[i].append(j)
				graph[j].append(i)
	for index in graph.keys():
		var neighbors: Array = graph[index]
		neighbors.sort()
		graph[index] = neighbors
	return graph


static func _power_line_range() -> float:
	var balance: GameBalance = GameBalanceScript.load_default()
	if balance == null:
		return 5.0
	return float(maxi(1, int(balance.power_line_max_range_cells)))


static func _power_line_can_connect(map, cells_a, cells_b, max_range: float) -> bool:
	if cells_a == null or cells_b == null:
		return false
	for cell_a in cells_a:
		if _blocks_power_line_endpoint(map, cell_a):
			continue
		for cell_b in cells_b:
			if _blocks_power_line_endpoint(map, cell_b):
				continue
			if _geometric_distance(cell_a, cell_b) > max_range:
				continue
			if _power_line_segment_blocked(map, cell_a, cell_b):
				continue
			return true
	return false


static func _blocks_power_line_endpoint(map, cell: Vector2i) -> bool:
	if map == null or not map.is_land_cell(cell):
		return true
	var rules = map.get_cell_rules_at(cell)
	return rules != null and bool(rules.blocks_power_line_endpoints)


static func _power_line_segment_blocked(map, start: Vector2i, end: Vector2i) -> bool:
	for cell in _cells_on_segment(start, end):
		if cell == start or cell == end:
			continue
		var rules = map.get_cell_rules_at(cell) if map != null else null
		if rules != null and bool(rules.blocks_power_line_crossing):
			return true
	return false


static func _cells_on_segment(start: Vector2i, end: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var dx: int = absi(end.x - start.x)
	var dy: int = absi(end.y - start.y)
	var sx: int = 1 if start.x < end.x else -1
	var sy: int = 1 if start.y < end.y else -1
	var err: int = dx - dy
	var x: int = start.x
	var y: int = start.y
	while true:
		cells.append(Vector2i(x, y))
		if x == end.x and y == end.y:
			break
		var e2: int = err * 2
		if e2 > -dy:
			err -= dy
			x += sx
		if e2 < dx:
			err += dx
			y += sy
	return cells


static func _geometric_distance(a: Vector2i, b: Vector2i) -> float:
	var dx: float = float(b.x - a.x)
	var dy: float = float(b.y - a.y)
	return sqrt(dx * dx + dy * dy)


static func _facility_forest_edge_count(
	graph: Dictionary,
	opened: Dictionary,
	clients: Array[int],
) -> int:
	if clients.is_empty():
		return 0
	if opened.is_empty():
		return -1
	var used: Dictionary = {}
	for client in clients:
		var best_path: Array[int] = []
		var best_cost: int = 1 << 30
		for facility in opened.keys():
			var path: Array[int] = _bfs_path(graph, client, int(facility))
			if path.size() < 2:
				if client == int(facility):
					best_path = [client]
					best_cost = 0
					break
				continue
			var cost: int = path.size() - 1
			if cost < best_cost:
				best_cost = cost
				best_path = path
		if best_path.is_empty():
			return -1
		for index in range(best_path.size() - 1):
			used[_edge_key(best_path[index], best_path[index + 1])] = true
	return used.size()


static func _multi_source_reachable(graph: Dictionary, sources) -> Dictionary:
	var reachable: Dictionary = {}
	var queue: Array[int] = []
	for source in sources:
		var id: int = int(source)
		if reachable.has(id):
			continue
		reachable[id] = true
		queue.append(id)
	while not queue.is_empty():
		var node: int = queue.pop_front()
		for neighbor in graph.get(node, []):
			var next: int = int(neighbor)
			if reachable.has(next):
				continue
			reachable[next] = true
			queue.append(next)
	return reachable


static func _bfs_distances(graph: Dictionary, start: int) -> Dictionary:
	var distances: Dictionary = {start: 0}
	var queue: Array[int] = [start]
	while not queue.is_empty():
		var node: int = queue.pop_front()
		var distance: int = int(distances[node])
		for neighbor in graph.get(node, []):
			var next: int = int(neighbor)
			if distances.has(next):
				continue
			distances[next] = distance + 1
			queue.append(next)
	return distances


static func _bfs_path(graph: Dictionary, start: int, goal: int) -> Array[int]:
	if start == goal:
		return [start]
	var parent: Dictionary = {start: start}
	var queue: Array[int] = [start]
	while not queue.is_empty():
		var node: int = queue.pop_front()
		if node == goal:
			break
		for neighbor in graph.get(node, []):
			var next: int = int(neighbor)
			if parent.has(next):
				continue
			parent[next] = node
			queue.append(next)
	if not parent.has(goal):
		return []
	var path: Array[int] = [goal]
	var cursor: int = goal
	while cursor != start:
		cursor = int(parent[cursor])
		path.append(cursor)
	path.reverse()
	return path


static func _edge_key(a: int, b: int) -> String:
	if a <= b:
		return "%d-%d" % [a, b]
	return "%d-%d" % [b, a]


static func _sink_records(config, map) -> Array:
	var sinks: Array = []
	if config == null:
		return sinks
	for entity in config.starting_entities:
		if entity == null:
			continue
		if int(entity.entity_type) != StartingEntityPlacementScript.EntityType.SINK:
			continue
		var cell := Vector2i(int(entity.cell_x), int(entity.cell_y))
		sinks.append(
			{
				"cell": cell,
				"tier": int(entity.tier),
				"zone": int(map.get_zone_tier_at(cell)) if map != null else 0,
			}
		)
	return sinks


static func _source_snapshot(config) -> Dictionary:
	var tokens: Array[int] = [
		_count(config.starting_generator_tokens_t1) if config != null else 0,
		_count(config.starting_generator_tokens_t2) if config != null else 0,
		_count(config.starting_generator_tokens_t3) if config != null else 0,
		_count(config.starting_generator_tokens_t4) if config != null else 0,
		_count(config.starting_generator_tokens_t5) if config != null else 0,
	]
	var universal: int = 0
	var step_up: int = _count(config.starting_step_up_transformer_tokens) if config != null else 0
	var step_down: int = _count(config.starting_step_down_transformer_tokens) if config != null else 0
	var placed: Array = []
	if config != null:
		for entity in config.starting_entities:
			if entity == null:
				continue
			if int(entity.entity_type) == StartingEntityPlacementScript.EntityType.GENERATOR:
				if bool(entity.is_universal):
					universal += 1
				placed.append(
					{
						"cell": Vector2i(int(entity.cell_x), int(entity.cell_y)),
						"tier": int(entity.tier),
						"universal": bool(entity.is_universal),
					}
				)
			elif int(entity.entity_type) == StartingEntityPlacementScript.EntityType.TRANSFORMER:
				if int(entity.transformer_direction) == TransformerRules.Direction.STEP_DOWN:
					step_down += 1
				else:
					step_up += 1
	return {
		"tokens": tokens,
		"universal": universal,
		"step_up": step_up,
		"step_down": step_down,
		"placed": placed,
	}


static func _min_conversion_steps(sink_tier: int, sources: Dictionary) -> int:
	if int(sources.get("universal", 0)) > 0:
		return 0
	if _available_count_for_tier(sink_tier, sources) > 0:
		return 0
	var best: int = -1
	for gen_tier in range(EnergyTier.MIN_TIER, EnergyTier.MAX_TIER + 1):
		if _available_count_for_tier(gen_tier, sources) <= 0:
			continue
		var hops: int = TransformerRules.hop_count(gen_tier, sink_tier)
		if hops <= 0:
			return 0
		var tokens: int = (
			int(sources.get("step_up", 0))
			if sink_tier > gen_tier
			else int(sources.get("step_down", 0))
		)
		if tokens < hops:
			continue
		if best < 0 or hops < best:
			best = hops
	return best


static func _available_count_for_tier(tier: int, sources: Dictionary) -> int:
	if not EnergyTier.is_valid(tier):
		return 0
	var count: int = 0
	var tokens: Array = sources.get("tokens", [])
	var index: int = tier - 1
	if index >= 0 and index < tokens.size():
		count += maxi(0, int(tokens[index]))
	for placed in sources.get("placed", []):
		if bool(placed.get("universal", false)):
			continue
		if int(placed.get("tier", 0)) == tier:
			count += 1
	return count


static func _count(value) -> int:
	return maxi(0, int(value))
