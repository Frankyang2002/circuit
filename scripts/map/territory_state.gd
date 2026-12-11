extends RefCounted

## Independent of terrain type. A river cell may be PLAYABLE, NEXT_EXPANSION, or LOCKED.

enum State {
	PLAYABLE,
	NEXT_EXPANSION,
	LOCKED,
}
