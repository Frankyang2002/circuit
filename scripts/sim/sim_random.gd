extends RefCounted
class_name SimRandom

var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		_rng.seed = seed_value


func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func next_float() -> float:
	return _rng.randf()


func jittered_duration(base_duration: float, jitter_fraction: float) -> float:
	if jitter_fraction <= 0.0:
		return base_duration
	var spread: float = base_duration * jitter_fraction
	return base_duration + spread * (next_float() * 2.0 - 1.0)
