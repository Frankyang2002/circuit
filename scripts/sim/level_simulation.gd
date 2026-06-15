extends Node
class_name LevelSimulation

const GridGraph = preload("graph/grid_graph.gd")
const GridGraphBinding = preload("grid_graph_binding.gd")
const PlacementController = preload("placement_controller.gd")
const GraphNodeKind = preload("graph/graph_node_kind.gd")

var graph: GridGraph
var binding: GridGraphBinding
var placement: PlacementController


func _ready() -> void:
	graph = GridGraph.new()
	binding = GridGraphBinding.new()
	placement = PlacementController.new(self)
	GridManager.register_level_simulation(self)
	_register_existing_infrastructure()


func _register_existing_infrastructure() -> void:
	for cell in GridManager.grid.keys():
		var entity: Entity = GridManager.get_infrastructure(cell)
		if entity != null:
			register_infrastructure(entity)


func register_infrastructure(entity: Entity) -> void:
	if entity == null or binding.has_entity(entity):
		return

	var kind = _kind_for_entity(entity)
	if kind == null:
		return

	var existing = graph.get_node_at_cell(entity.grid_position)
	if existing != null:
		binding.bind_node(existing.get_id(), entity)
		return

	var result = graph.add_node(kind, entity.grid_position)
	if result.ok:
		binding.bind_node(result.node_id, entity)


func _kind_for_entity(entity: Entity):
	if entity is PowerSource:
		return GraphNodeKind.Kind.GENERATOR
	if entity is PowerSink:
		return GraphNodeKind.Kind.SINK
	if entity is Transformer:
		return GraphNodeKind.Kind.TRANSFORMER
	return null
