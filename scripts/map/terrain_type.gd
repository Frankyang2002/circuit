extends RefCounted
class_name TerrainType

## GROUND is the land/base-terrain value (maps may call this LAND).
enum Type {
	OUTSIDE,
	GROUND,
	RIVER,
}

const LAND := Type.GROUND
