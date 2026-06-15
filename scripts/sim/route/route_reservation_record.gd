extends RefCounted
class_name RouteReservationRecord

const CommittedRoute = preload("committed_route.gd")

var route: CommittedRoute
var last_validated_graph_revision: int = -1
var last_validated_generator_revision: int = -1


func _init(
	committed_route: CommittedRoute,
	graph_revision: int,
	generator_revision: int,
) -> void:
	route = committed_route
	last_validated_graph_revision = graph_revision
	last_validated_generator_revision = generator_revision
