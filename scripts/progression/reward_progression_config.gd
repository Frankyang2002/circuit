extends RefCounted
class_name RewardProgressionConfig
## Minor/Major/Super score curve. Designer values live on GameBalance.

const ProgressionCycleLibrary = preload("progression_cycle_library.gd")
const ProgressionCycleConfig = preload("progression_cycle_config.gd")
const ProgressMilestoneConfig = preload("progress_milestone_config.gd")
const RewardType = preload("reward_type.gd")


static func _balance() -> GameBalance:
	return GameBalance.load_default()


static func minors_per_cycle() -> int:
	return _balance().minors_per_cycle


## Cadence source of truth: every Nth major-cycle endpoint is Super.
static func majors_per_super() -> int:
	return maxi(1, _balance().majors_per_super)


static func majors_before_super() -> int:
	return majors_per_super()


static func authored_cycle_count() -> int:
	return _balance().authored_cycle_count


static func listed_minor_costs() -> Array[int]:
	return _balance().minor_reward_costs


static func minor_cost(minor_index: int) -> int:
	if minor_index < 0:
		return 0
	var listed: Array[int] = listed_minor_costs()
	if listed.is_empty():
		return 0
	if minor_index < listed.size():
		return listed[minor_index]
	var cost: int = listed[listed.size() - 1]
	for index in range(listed.size(), minor_index + 1):
		cost += _increment_after(index - 1)
		cost = round_cost(cost)
	return cost


## Increment added to cost[i] to obtain cost[i + 1].
static func _increment_after(from_index: int) -> int:
	if from_index < 2:
		return 10
	if from_index < 4:
		return 15
	return 20+ 2*(from_index - 4)


static func round_cost(value: int) -> int:
	if value < 250:
		return _ceil_to(value, 5)
	if value < 500:
		return _ceil_to(value, 10)
	return _ceil_to(value, 25)


static func _ceil_to(value: int, step: int) -> int:
	if step <= 1:
		return maxi(1, value)
	if value <= 0:
		return step
	var remainder: int = value % step
	if remainder == 0:
		return value
	return value + (step - remainder)


static func global_minor_index(cycle_index: int, slot: int) -> int:
	return cycle_index * minors_per_cycle() + slot


static func cycle_minor_cost(cycle_index: int, slot: int) -> int:
	return minor_cost(global_minor_index(cycle_index, slot))


static func cycle_width(cycle_index: int) -> int:
	var total: int = 0
	for slot in range(minors_per_cycle()):
		total += cycle_minor_cost(cycle_index, slot)
	return total


static func cycle_start_score(cycle_index: int) -> int:
	if cycle_index <= 0:
		return 0
	var total: int = 0
	for index in range(cycle_index):
		total += cycle_width(index)
	return total


static func cycle_end_score(cycle_index: int) -> int:
	return cycle_start_score(cycle_index) + cycle_width(cycle_index)


static func cumulative_in_cycle(cycle_index: int, slot: int) -> int:
	var total: int = 0
	for index in range(clampi(slot, 0, minors_per_cycle() - 1) + 1):
		total += cycle_minor_cost(cycle_index, index)
	return total


static func minor_threshold(cycle_index: int, slot: int) -> int:
	return cycle_start_score(cycle_index) + cumulative_in_cycle(cycle_index, slot)


static func tick_ratio(cycle_index: int, slot: int) -> float:
	var width: int = cycle_width(cycle_index)
	if width <= 0:
		return 0.0
	return float(cumulative_in_cycle(cycle_index, slot)) / float(width)


static func cycle_id_for_index(cycle_index: int) -> String:
	return "cycle_%02d" % (cycle_index + 1)


static func cycle_index_from_id(cycle_id: String) -> int:
	var suffix: String = cycle_id.trim_prefix("cycle_")
	var number: int = int(suffix)
	if number <= 0:
		return 0
	return number - 1


static func endpoint_is_super(super_enabled: bool, majors_earned_toward_super: int) -> bool:
	if not super_enabled:
		return false
	var cadence: int = majors_per_super()
	if cadence <= 0:
		return false
	return ((majors_earned_toward_super + 1) % cadence) == 0


static func cycle_would_be_super(cycle_index: int) -> bool:
	if cycle_index < 0:
		return false
	var cadence: int = majors_per_super()
	if cadence <= 0:
		return false
	return ((cycle_index + 1) % cadence) == 0


static func is_endpoint_id(milestone_id: String) -> bool:
	return milestone_id == "major" or milestone_id == "super"


static func is_final_minor_id(milestone_id: String) -> bool:
	return milestone_id == "minor_%d" % minors_per_cycle()


static func minor_slot_from_id(milestone_id: String) -> int:
	if not milestone_id.begins_with("minor_"):
		return 0
	return clampi(int(milestone_id.trim_prefix("minor_")) - 1, 0, minors_per_cycle() - 1)


static func build_cycle(cycle_index: int) -> ProgressionCycleConfig:
	var cycle := ProgressionCycleConfig.new()
	cycle.cycle_id = cycle_id_for_index(cycle_index)
	cycle.super_target = cycle_end_score(cycle_index)
	var width: int = cycle_width(cycle_index)
	for slot in range(minors_per_cycle()):
		var milestone := ProgressMilestoneConfig.new()
		milestone.milestone_id = "minor_%d" % (slot + 1)
		milestone.reward_type = RewardType.Type.MINOR
		if slot == minors_per_cycle() - 1 or width <= 0:
			milestone.normalized_position = 1.0
		else:
			milestone.normalized_position = float(cumulative_in_cycle(cycle_index, slot)) / float(width)
		cycle.milestones.append(milestone)
	return cycle


static func build_library() -> ProgressionCycleLibrary:
	var library := ProgressionCycleLibrary.new()
	for cycle_index in range(authored_cycle_count()):
		library.cycles.append(build_cycle(cycle_index))
	return library
