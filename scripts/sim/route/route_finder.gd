extends RefCounted
class_name RouteFinder

const GraphNodeKind = preload("../graph/graph_node_kind.gd")
const RouteScorer = preload("route_scorer.gd")
const RouteStep = preload("route_step.gd")
const TransformerRules = preload("../transformer/transformer_rules.gd")
const TransformerTimingConfig = preload("../transformer/transformer_timing_config.gd")
const TransformerQueueCostEstimator = preload("../transformer/transformer_queue_cost_estimator.gd")

const NOT_FOUND_ID: int = -1
const INF: float = 1.0e30


class _SearchState:
	var node_id: int
	var tier: int

	func _init(node_id_value: int, tier_value: int) -> void:
		node_id = node_id_value
		tier = tier_value

	func key() -> String:
		return "%d:%d" % [node_id, tier]


class _Candidate:
	var generator_node_id: int = NOT_FOUND_ID
	var node_ids: Array[int] = []
	var edge_ids: Array[int] = []
	var steps: Array = []
	var score: float = INF
	var edge_count: int = 0
	var production_tier: int = 1


func find_best_route(
	graph,
	generators,
	generator_system,
	sinks,
	transformer_registry,
	transformer_system,
	request_id: int,
	sink_node_id: int,
	required_tier: int,
	modifiers = null,
) -> Dictionary:
	var start := _SearchState.new(sink_node_id, required_tier)
	var sink_node = graph.get_node(sink_node_id)
	if sink_node == null or sink_node.get_kind() != GraphNodeKind.Kind.SINK:
		return {"ok": false, "reason": "invalid_sink"}

	var request = sinks.get_request(request_id) if sinks != null else null
	var request_deadline: float = request.failure_deadline_sim_time if request != null else 0.0

	var best := _Candidate.new()

	var cost_by_state: Dictionary = {}
	var hops_by_state: Dictionary = {}
	var parent_state_key: Dictionary = {}
	var parent_edge_by_state: Dictionary = {}

	var queue: Array = []
	var start_key := start.key()
	cost_by_state[start_key] = 0.0
	hops_by_state[start_key] = 0
	queue.append(start)

	while queue.size() > 0:
		queue.sort_custom(func(a: _SearchState, b: _SearchState) -> bool:
			var a_key: String = a.key()
			var b_key: String = b.key()
			var a_cost: float = cost_by_state.get(a_key, INF)
			var b_cost: float = cost_by_state.get(b_key, INF)
			if a_cost != b_cost:
				return a_cost < b_cost
			var a_hops: int = hops_by_state.get(a_key, 0)
			var b_hops: int = hops_by_state.get(b_key, 0)
			if a_hops != b_hops:
				return a_hops < b_hops
			if a.node_id != b.node_id:
				return a.node_id < b.node_id
			return a.tier < b.tier
		)
		var current: _SearchState = queue.pop_front()
		var current_key: String = current.key()
		var current_cost: float = cost_by_state.get(current_key, INF)

		var current_node = graph.get_node(current.node_id)
		if current_node == null:
			continue

		if current_node.get_kind() == GraphNodeKind.Kind.GENERATOR:
			var runtime = generators.get_runtime(current.node_id) if generators != null else null
			var is_universal: bool = runtime.is_universal if runtime != null else false
			var source_tiers: Array[int] = _source_tiers_for_generator_terminal(
				generators,
				current,
				is_universal,
				cost_by_state,
				hops_by_state,
				parent_state_key,
				parent_edge_by_state,
				start_key,
			)
			for source_tier in source_tiers:
				if not generators.can_produce(current.node_id, source_tier):
					continue
				var queue_delay: float = RouteScorer.queue_start_delay(
					generator_system,
					current.node_id,
					request_deadline,
					request_id,
					source_tier,
					modifiers,
					generators,
				)
				var terminal_score: float = RouteScorer.total_score(
					queue_delay,
					source_tier,
					current_cost,
					current.node_id,
					modifiers,
					is_universal,
				)
				var terminal_state := _SearchState.new(current.node_id, source_tier)
				_consider_candidate(
					best,
					terminal_state,
					current_cost,
					terminal_score,
					cost_by_state,
					hops_by_state,
					parent_state_key,
					parent_edge_by_state,
					start_key,
				)
			continue

		if current_node.get_kind() == GraphNodeKind.Kind.TRANSFORMER:
			var runtime = transformer_registry.get_runtime(current.node_id) if transformer_registry != null else null
			if runtime == null or not runtime.enabled:
				continue
			# Conversion is applied when entering from the output side. Here the
			# search state is the input-side tier; only walk upstream at that tier.
			if not runtime.accepts_input_side_tier(current.tier):
				continue
			if not runtime.is_generic and current.tier != runtime.input_tier:
				continue

		for edge_id in graph.get_incoming_edge_ids(current.node_id):
			var edge = graph.get_edge(edge_id)
			if edge == null:
				continue
			var prev_node_id: int = edge.get_from_node_id()
			var prev_node = graph.get_node(prev_node_id)
			if prev_node == null or prev_node.get_kind() == GraphNodeKind.Kind.SINK:
				continue
			if prev_node.get_kind() == GraphNodeKind.Kind.TRANSFORMER:
				var runtime = transformer_registry.get_runtime(prev_node_id) if transformer_registry != null else null
				if runtime == null or not runtime.enabled:
					continue
				var upstream_tiers: Array[int] = runtime.get_input_tiers_for_output_tier(current.tier)
				if not upstream_tiers.is_empty():
					var travel: float = RouteScorer.edge_travel_time(
						edge.get_grid_path(),
						current.tier,
						edge_id,
						modifiers,
						int(edge.get_wire_type()) if edge.has_method("get_wire_type") else 0,
					)
					var queue_cost: float = TransformerQueueCostEstimator.estimate_wait(
						transformer_system,
						prev_node_id,
						request_deadline,
						request_id,
					)
					for upstream_tier in upstream_tiers:
						var processing_cost: float = _transformer_processing_cost(
							modifiers,
							upstream_tier,
							current.tier,
							prev_node_id,
						)
						var next_cost: float = current_cost + travel + queue_cost + processing_cost
						var next := _SearchState.new(prev_node_id, upstream_tier)
						_relax_state(
							queue,
							cost_by_state,
							hops_by_state,
							parent_state_key,
							parent_edge_by_state,
							current_key,
							next,
							next_cost,
							edge_id,
							prev_node_id,
						)
					continue
				if not runtime.accepts_input_side_tier(current.tier):
					continue
				# Input-side passthrough so upstream transformers can feed this tier.
			var travel: float = RouteScorer.edge_travel_time(
				edge.get_grid_path(),
				current.tier,
				edge_id,
				modifiers,
				int(edge.get_wire_type()) if edge.has_method("get_wire_type") else 0,
			)
			var next_cost: float = current_cost + travel
			var next := _SearchState.new(prev_node_id, current.tier)
			_relax_state(
				queue,
				cost_by_state,
				hops_by_state,
				parent_state_key,
				parent_edge_by_state,
				current_key,
				next,
				next_cost,
				edge_id,
				prev_node_id,
			)

	if best.generator_node_id == NOT_FOUND_ID:
		return {"ok": false, "reason": "no_generator_path"}

	if _should_log_debug_route():
		_log_debug_route(best)

	return {
		"ok": true,
		"generator_node_id": best.generator_node_id,
		"node_ids": best.node_ids,
		"edge_ids": best.edge_ids,
		"steps": best.steps,
		"score": best.score,
		"request_id": request_id,
		"production_tier": best.production_tier,
	}


func _relax_state(
	queue: Array,
	cost_by_state: Dictionary,
	hops_by_state: Dictionary,
	parent_state_key: Dictionary,
	parent_edge_by_state: Dictionary,
	current_key: String,
	next: _SearchState,
	next_cost: float,
	edge_id: int,
	prev_node_id: int,
) -> void:
	var next_key := next.key()
	var next_hops: int = hops_by_state.get(current_key, 0) + 1
	if not _should_relax(
		cost_by_state,
		hops_by_state,
		parent_edge_by_state,
		parent_state_key,
		next_key,
		next_cost,
		next_hops,
		edge_id,
		prev_node_id,
	):
		return
	cost_by_state[next_key] = next_cost
	hops_by_state[next_key] = next_hops
	parent_state_key[next_key] = current_key
	parent_edge_by_state[next_key] = edge_id
	queue.append(next)


func _should_relax(
	cost_by_state: Dictionary,
	hops_by_state: Dictionary,
	parent_edge_by_state: Dictionary,
	parent_state_key: Dictionary,
	next_key: String,
	next_cost: float,
	next_hops: int,
	edge_id: int,
	parent_node_id: int,
) -> bool:
	if not cost_by_state.has(next_key):
		return true
	var existing_cost: float = cost_by_state[next_key]
	if next_cost < existing_cost:
		return true
	if next_cost > existing_cost:
		return false
	var existing_hops: int = hops_by_state.get(next_key, 0)
	if next_hops < existing_hops:
		return true
	if next_hops > existing_hops:
		return false
	var existing_edge: int = parent_edge_by_state.get(next_key, NOT_FOUND_ID)
	if edge_id < existing_edge:
		return true
	if edge_id > existing_edge:
		return false
	var existing_parent_key: String = parent_state_key.get(next_key, "")
	var existing_parent_parts: PackedStringArray = existing_parent_key.split(":")
	var existing_parent_node_id: int = (
		int(existing_parent_parts[0]) if existing_parent_parts.size() == 2 else NOT_FOUND_ID
	)
	return parent_node_id < existing_parent_node_id


func _consider_candidate(
	best: _Candidate,
	terminal_state: _SearchState,
	_travel_cost: float,
	terminal_score: float,
	cost_by_state: Dictionary,
	hops_by_state: Dictionary,
	parent_state_key: Dictionary,
	parent_edge_by_state: Dictionary,
	start_key: String,
) -> void:
	var path := _reconstruct_path(
		terminal_state,
		start_key,
		parent_state_key,
		parent_edge_by_state,
	)
	if path.is_empty():
		return
	var edge_ids: Array[int] = path["edge_ids"]
	var node_ids: Array[int] = path["node_ids"]
	if not _is_better_candidate(
		terminal_score,
		edge_ids.size(),
		terminal_state.node_id,
		edge_ids,
		best.score,
		best.edge_count,
		best.generator_node_id,
		best.edge_ids,
	):
		return
	best.generator_node_id = terminal_state.node_id
	best.node_ids = node_ids
	best.edge_ids = edge_ids
	best.steps = path["steps"]
	best.score = terminal_score
	best.edge_count = edge_ids.size()
	best.production_tier = terminal_state.tier


func _source_tiers_for_generator_terminal(
	generators,
	terminal_state: _SearchState,
	is_universal: bool,
	_cost_by_state: Dictionary,
	_hops_by_state: Dictionary,
	parent_state_key: Dictionary,
	parent_edge_by_state: Dictionary,
	start_key: String,
) -> Array[int]:
	if not is_universal:
		return [terminal_state.tier]
	var runtime = generators.get_runtime(terminal_state.node_id) if generators != null else null
	if runtime == null:
		return [terminal_state.tier]
	var tiers: Array[int] = []
	for tier in runtime.producible_tiers:
		if not generators.can_produce(terminal_state.node_id, tier):
			continue
		var candidate_state := _SearchState.new(terminal_state.node_id, tier)
		if _terminal_production_tier_matches_path(
			candidate_state,
			tier,
			start_key,
			parent_state_key,
			parent_edge_by_state,
		):
			if tier not in tiers:
				tiers.append(tier)
	if terminal_state.tier in tiers:
		return tiers
	if _terminal_production_tier_matches_path(
		terminal_state,
		terminal_state.tier,
		start_key,
		parent_state_key,
		parent_edge_by_state,
	):
		return [terminal_state.tier]
	return tiers


func _terminal_production_tier_matches_path(
	terminal_state: _SearchState,
	source_tier: int,
	start_key: String,
	parent_state_key: Dictionary,
	parent_edge_by_state: Dictionary,
) -> bool:
	var path := _reconstruct_path(
		terminal_state,
		start_key,
		parent_state_key,
		parent_edge_by_state,
	)
	if path.is_empty():
		return false
	var steps: Array = path.get("steps", [])
	if steps.is_empty():
		return false
	var first_step = steps[0]
	if first_step is RouteStep:
		return first_step.get_energy_tier() == source_tier
	return false


func _is_better_candidate(
	score: float,
	edge_count: int,
	generator_node_id: int,
	edge_ids: Array[int],
	best_score: float,
	best_edge_count: int,
	best_generator_node_id: int,
	best_edge_ids: Array[int],
) -> bool:
	if score < best_score:
		return true
	if score > best_score:
		return false
	if edge_count < best_edge_count:
		return true
	if edge_count > best_edge_count:
		return false
	if generator_node_id < best_generator_node_id:
		return true
	if generator_node_id > best_generator_node_id:
		return false
	for i in range(mini(edge_ids.size(), best_edge_ids.size())):
		if edge_ids[i] < best_edge_ids[i]:
			return true
		if edge_ids[i] > best_edge_ids[i]:
			return false
	return edge_ids.size() < best_edge_ids.size()


func _reconstruct_path(
	terminal_state: _SearchState,
	start_key: String,
	parent_state_key: Dictionary,
	parent_edge_by_state: Dictionary,
) -> Dictionary:
	var node_ids_path: Array[int] = [terminal_state.node_id]
	var edge_ids_path: Array[int] = []
	var tiers_path: Array[int] = [terminal_state.tier]
	var walker_key: String = terminal_state.key()
	while walker_key != start_key:
		var edge_id: int = parent_edge_by_state.get(walker_key, NOT_FOUND_ID)
		if edge_id == NOT_FOUND_ID:
			return {}
		edge_ids_path.append(edge_id)
		if not parent_state_key.has(walker_key):
			return {}
		var parent_key: String = parent_state_key[walker_key]
		var parent_parts: PackedStringArray = parent_key.split(":")
		if parent_parts.size() != 2:
			return {}
		var parent_node_id: int = int(parent_parts[0])
		var parent_tier: int = int(parent_parts[1])
		node_ids_path.append(parent_node_id)
		tiers_path.append(parent_tier)
		walker_key = parent_key

	var steps: Array = []
	for i in range(node_ids_path.size()):
		var node_id: int = node_ids_path[i]
		var incoming_edge: int = NOT_FOUND_ID if i == 0 else edge_ids_path[i - 1]
		var wire_tier: int = int(tiers_path[i])
		if i > 0:
			var prev_node_id: int = node_ids_path[i - 1]
			var prev_tier: int = int(tiers_path[i - 1])
			if prev_tier != wire_tier:
				steps.append(
					RouteStep.new(
						prev_node_id,
						edge_ids_path[i - 1],
						prev_tier,
						RouteStep.StepKind.TRANSFORMER,
						prev_node_id,
						prev_tier,
						wire_tier,
					)
				)
		steps.append(RouteStep.new(node_id, incoming_edge, wire_tier))
	return {
		"node_ids": node_ids_path,
		"edge_ids": edge_ids_path,
		"steps": steps,
	}


func _transformer_processing_cost(
	modifiers,
	input_tier: int,
	output_tier: int,
	transformer_node_id: int,
) -> float:
	if modifiers != null and modifiers.has_method("get_transformer_conversion_duration"):
		return modifiers.get_transformer_conversion_duration(
			input_tier,
			output_tier,
			transformer_node_id,
		)
	return TransformerTimingConfig.duration_for_conversion(input_tier, output_tier)


func _should_log_debug_route() -> bool:
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		var game_state = tree.root.get_node_or_null("GameState")
		if game_state != null:
			return bool(game_state.show_debug_ui)
	return false


func _log_debug_route(best: _Candidate) -> void:
	var parts: PackedStringArray = []
	for step in best.steps:
		if step is RouteStep and step.is_transformer():
			var direction_label := "Step-Up" if step.get_tier_after() > step.get_tier_before() else "Step-Down"
			parts.append(
				"%s T%d: %d → %d"
				% [
					direction_label,
					step.get_tier_before(),
					step.get_tier_before(),
					step.get_tier_after(),
				]
			)
		elif step is RouteStep:
			parts.append("Node %d tier %d" % [step.get_node_id(), step.get_energy_tier()])
	if parts.is_empty():
		return
	print("[RouteFinder] %s" % " -> ".join(parts))
