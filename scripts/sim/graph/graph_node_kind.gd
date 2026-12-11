class_name GraphNodeKind

enum Kind {
	GENERATOR,
	SINK,
	TRANSFORMER,
	JUNCTION,
	POWER_LINE_TOWER,
}


static func allows_incoming(kind: Kind) -> bool:
	return kind != Kind.GENERATOR


static func allows_outgoing(kind: Kind) -> bool:
	return kind != Kind.SINK


static func is_power_line_tower(kind: Kind) -> bool:
	return kind == Kind.POWER_LINE_TOWER
