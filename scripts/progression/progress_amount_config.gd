extends Resource
class_name ProgressAmountConfig

enum Mode {
	FIXED_ONE,
	SINK_TIER,
}

@export var mode: Mode = Mode.FIXED_ONE
@export var fixed_amount: int = 1
