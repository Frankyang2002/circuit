class_name GraphNodeKind

enum Kind {
	GENERATOR,
	SINK,
	TRANSFORMER,
	JUNCTION,
}


static func allows_incoming(kind: Kind) -> bool:
	return kind != Kind.GENERATOR


static func allows_outgoing(kind: Kind) -> bool:
	return kind != Kind.SINK
