extends RefCounted
class_name UpgradeDisplayText

const UpgradeType = preload("upgrade_type.gd")
const UpgradeBalanceConfig = preload("upgrade_balance_config.gd")
const ProductionTimingConfig = preload("../sim/generator/production_timing_config.gd")
const SinkPoweredDurationConfig = preload("../sim/sink/sink_powered_duration_config.gd")
const GameBalanceScript = preload("../balance/game_balance.gd")

const TIER_DISPLAY_NAMES: Dictionary = {
	1: "Green Circle",
	2: "Blue Triangle",
	3: "Cyan Diamond",
	4: "Orange Pentagon",
	5: "Red Hexagon",
}

const VAGUE_WORDS: Array[String] = [
	"more wires",
	"increase duration",
	"increase score",
	"faster production",
	"improve speed",
	"upgrade generator",
]


static func get_tier_display_name(tier: int) -> String:
	return String(TIER_DISPLAY_NAMES.get(tier, "Tier %d" % tier))


static func format_percentage(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


static func format_percentage_delta(value: float) -> String:
	var prefix := "+" if value >= 0.0 else ""
	return "%s%s" % [prefix, format_percentage(absf(value))]


static func format_seconds(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return "%ds" % int(roundf(value))
	return "%.1fs" % value


static func inventory_amount_for(definition, balance: UpgradeBalanceConfig) -> int:
	if definition == null:
		return 0
	if definition.inventory_amount > 0:
		return definition.inventory_amount
	var config := balance if balance != null else UpgradeBalanceConfig.new()
	match definition.effect_type:
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD:
			return maxi(1, config.standard_wire_bundle_amount)
		UpgradeType.EffectType.POWER_LINE_BUNDLE:
			return maxi(1, config.power_line_bundle_amount)
		UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN:
			return maxi(1, config.production_speed_tokens_per_reward)
		UpgradeType.EffectType.DEMOLISH_TOKEN:
			return maxi(1, config.demolish_tokens_per_reward)
		UpgradeType.EffectType.GENERATOR_TOKEN:
			return maxi(1, config.generator_tokens_per_reward)
		UpgradeType.EffectType.TRANSFORMER_PAIR:
			return maxi(1, config.transformer_pairs_per_reward)
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN:
			return maxi(1, config.universal_generator_tokens_per_reward)
		UpgradeType.EffectType.ZONE_TOKEN:
			return maxi(1, config.zone_tokens_per_reward)
	return 1


static func inventory_count_for(definition, inventory) -> int:
	if definition == null or inventory == null:
		return -1
	if not inventory.has_method("count_for_slot"):
		return -1
	match definition.effect_type:
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD:
			return inventory.count_for_slot("wire_standard")
		UpgradeType.EffectType.POWER_LINE_BUNDLE:
			return inventory.count_for_slot("power_line")
		UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN:
			return inventory.count_for_slot("speed_token")
		UpgradeType.EffectType.DEMOLISH_TOKEN:
			return inventory.count_for_slot("demolish")
		UpgradeType.EffectType.GENERATOR_TOKEN:
			return inventory.count_for_slot("generator_t%d" % definition.tier)
		UpgradeType.EffectType.TRANSFORMER_PAIR:
			return inventory.count_for_slot("transformer_up")
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN:
			return inventory.count_for_slot("universal_generator")
		UpgradeType.EffectType.ZONE_TOKEN:
			return inventory.count_for_slot("zone_t%d" % definition.tier)
	return -1


static func current_inventory_line(definition, inventory) -> String:
	if not UpgradeType.is_inventory_quantity_effect(definition.effect_type if definition != null else -1):
		return ""
	var count: int = inventory_count_for(definition, inventory)
	if count < 0:
		return ""
	return "Currently: %d" % count


static func get_display_title(
	definition,
	balance: UpgradeBalanceConfig = null,
	state = null,
) -> String:
	if definition == null:
		return ""
	var config := balance if balance != null else UpgradeBalanceConfig.new()
	var amount := inventory_amount_for(definition, config)
	var tier_name := get_tier_display_name(definition.tier)
	match definition.effect_type:
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD:
			return "%d Wires" % amount
		UpgradeType.EffectType.POWER_LINE_BUNDLE:
			if amount == 1:
				return "1 Power Line"
			return "%d Power Lines" % amount
		UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN:
			return "Production Speed +%s" % format_percentage(config.local_production_speed_bonus)
		UpgradeType.EffectType.DEMOLISH_TOKEN:
			if amount == 1:
				return "1 Demolish Token"
			return "%d Demolish Tokens" % amount
		UpgradeType.EffectType.GENERATOR_TOKEN:
			if amount == 1:
				return "%s Generator" % tier_name
			return "%d %s Generators" % [amount, tier_name]
		UpgradeType.EffectType.TRANSFORMER_PAIR:
			if amount == 1:
				return "1 Step-Up + 1 Step-Down"
			return "%d Step-Up + %d Step-Down" % [amount, amount]
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			return "Production %s" % format_percentage_delta(
				config.global_production_speed_bonus_per_level,
			)
		UpgradeType.EffectType.GLOBAL_DURATION:
			return "Duration %s" % format_percentage_delta(
				config.global_duration_bonus_per_level,
			)
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			return "Transport %s" % format_percentage_delta(
				config.global_packet_speed_bonus_per_level,
			)
		UpgradeType.EffectType.TIER_PRODUCTION_SPEED:
			return "Power Production"
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			return "Powered Duration"
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			return "Infrastructure Efficiency"
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN:
			if amount == 1:
				return "Universal Generator"
			return "%d Universal Generators" % amount
		UpgradeType.EffectType.ZONE_TOKEN:
			return "%s Zoning" % tier_name
		UpgradeType.EffectType.INFRASTRUCTURE_BUNDLE:
			return "Infrastructure"
	return definition.display_name if String(definition.display_name) != "" else definition.upgrade_id


static func get_display_description(
	definition,
	balance: UpgradeBalanceConfig = null,
	state = null,
	modifiers = null,
) -> String:
	if definition == null:
		return ""
	var config := balance if balance != null else UpgradeBalanceConfig.new()
	var amount := inventory_amount_for(definition, config)
	var tier_name := get_tier_display_name(definition.tier)
	var lines: Array[String] = []
	match definition.effect_type:
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD:
			lines.append("Gain %d additional wire tiles." % amount)
		UpgradeType.EffectType.POWER_LINE_BUNDLE:
			lines.append(
				"Gain %d power-line token(s). Each token places one straight connection." % amount
			)
			lines.append(
				"Maximum range: %d cells."
				% GameBalanceScript.load_default().power_line_max_range_cells
			)
		UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN:
			lines.append(
				"Apply to a generator or transformer. Production becomes %s faster per token (max %d)."
				% [
					format_percentage(config.local_production_speed_bonus),
					config.max_local_speed_tokens_per_building,
				]
			)
			lines.append(_production_time_line(definition.tier, config, state, modifiers, true))
		UpgradeType.EffectType.DEMOLISH_TOKEN:
			lines.append("Gain %d demolish token(s)." % amount)
			lines.append("Click a sink to remove it from the grid.")
		UpgradeType.EffectType.GENERATOR_TOKEN:
			lines.append("Gain %d %s generator token(s)." % [amount, tier_name])
			var base_duration := ProductionTimingConfig.base_duration_for_tier(definition.tier)
			if base_duration > 0.0:
				lines.append("Base production time: %s." % format_seconds(base_duration))
		UpgradeType.EffectType.TRANSFORMER_PAIR:
			lines.append(
				"Gain %d step-up and %d step-down transformer token(s)." % [amount, amount]
			)
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			lines.append(
				"All generators produce %s faster per level."
				% format_percentage(config.global_production_speed_bonus_per_level)
			)
			lines.append(
				"Sink powered duration is %s shorter per level."
				% format_percentage(config.global_production_duration_penalty_per_level)
			)
			lines.append("Packet travel speed and transformer speed are unchanged.")
			lines.append(_level_progress_line(state, definition.effect_type, definition.tier))
			lines.append(_global_production_line(config, state, modifiers))
		UpgradeType.EffectType.GLOBAL_DURATION:
			lines.append(
				"Sinks stay powered %s longer per level."
				% format_percentage(config.global_duration_bonus_per_level)
			)
			lines.append(
				"Each delivered packet awards %s more score per level."
				% format_percentage(config.global_duration_score_bonus_per_level)
			)
			lines.append(_level_progress_line(state, definition.effect_type, definition.tier))
			lines.append(_powered_duration_line(config, state, modifiers))
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			lines.append(
				"All packets travel %s faster per level."
				% format_percentage(config.global_packet_speed_bonus_per_level)
			)
			lines.append(
				"Transformers process and convert %s faster per level."
				% format_percentage(config.global_transformer_speed_bonus_per_level)
			)
			lines.append(
				"Sink powered duration is %s shorter per level."
				% format_percentage(config.global_transport_duration_penalty_per_level)
			)
			lines.append(_level_progress_line(state, definition.effect_type, definition.tier))
		UpgradeType.EffectType.TIER_PRODUCTION_SPEED:
			lines.append(
				"%s Production Speed +%s"
				% [tier_name, format_percentage(config.global_production_speed_bonus_per_level)]
			)
			lines.append(
				"%s Powered Duration -%s"
				% [tier_name, format_percentage(config.global_production_duration_penalty_per_level)]
			)
			lines.append(_level_progress_line(state, definition.effect_type, definition.tier))
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			lines.append(
				"%s Powered Duration +%s"
				% [tier_name, format_percentage(config.global_duration_bonus_per_level)]
			)
			lines.append(
				"%s Power Points +%s"
				% [tier_name, format_percentage(config.global_duration_score_bonus_per_level)]
			)
			lines.append(_level_progress_line(state, definition.effect_type, definition.tier))
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			lines.append(
				"%s Infrastructure Efficiency +%s"
				% [tier_name, format_percentage(config.infrastructure_efficiency_bonus_per_level)]
			)
			lines.append(
				"%s Packet Speed +%s"
				% [tier_name, format_percentage(config.global_packet_speed_bonus_per_level)]
			)
			lines.append(
				"%s Powered Duration -%s"
				% [tier_name, format_percentage(config.infrastructure_efficiency_duration_penalty_per_level)]
			)
			lines.append(_level_progress_line(state, definition.effect_type, definition.tier))
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN:
			lines.append("Gain %d universal generator token(s)." % amount)
			lines.append("Produces any energy tier from one generator.")
			lines.append(
				"Production speed ×%.2f vs colour-specific generators."
				% config.universal_generator_production_speed_multiplier
			)
		UpgradeType.EffectType.ZONE_TOKEN:
			lines.append("Gain %d %s zone tile(s)." % [amount, tier_name])
			lines.append("Gain %d additional wire tiles." % maxi(0, config.zone_bonus_wire_amount))
			var zone_lines: int = maxi(0, config.zone_bonus_power_line_amount)
			if zone_lines == 1:
				lines.append("Gain 1 power line.")
			else:
				lines.append("Gain %d power lines." % zone_lines)
			lines.append("Drag a rectangle to place matching-tier spawn zones.")
		UpgradeType.EffectType.INFRASTRUCTURE_BUNDLE:
			lines.append("Gain %d additional wire tiles." % maxi(0, config.infrastructure_wire_amount))
			lines.append(
				"Gain %d power line(s)." % maxi(0, config.infrastructure_power_line_amount)
			)
			lines.append(
				"Gain %d removers." % maxi(0, config.infrastructure_demolish_amount)
			)
	return "\n".join(lines)


static func get_display(
	definition,
	balance: UpgradeBalanceConfig = null,
	state = null,
	modifiers = null,
	inventory = null,
) -> Dictionary:
	if definition == null:
		return {}
	return {
		"upgrade_id": definition.upgrade_id,
		"display_name": get_display_title(definition, balance, state),
		"description": get_display_description(definition, balance, state, modifiers),
		"current_inventory_line": current_inventory_line(definition, inventory),
		"reward_type": definition.reward_type,
		"tier": definition.tier,
		"effect_type": definition.effect_type,
		"target_scope": definition.target_scope,
		"max_level": definition.max_level,
		"repeatable": definition.repeatable,
	}


static func is_vague_description(text: String) -> bool:
	var lowered := text.to_lower()
	for phrase in VAGUE_WORDS:
		if lowered.find(phrase) >= 0:
			return true
	return false


static func _level_progress_line(state, effect_type: int, tier: int = 0) -> String:
	var level := _current_level(state, effect_type, tier)
	return "Level %d → %d." % [level, level + 1]


static func _current_level(state, effect_type: int, tier: int = 0) -> int:
	if state == null:
		return 0
	match effect_type:
		UpgradeType.EffectType.GLOBAL_DURATION:
			return state.global_duration_level
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			return state.global_production_speed_level
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			return state.global_packet_speed_level
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			return state.get_tier_duration_level(tier)
		UpgradeType.EffectType.TIER_PRODUCTION_SPEED:
			return state.get_tier_production_speed_level(tier)
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			return state.get_tier_packet_speed_level(tier)
	return 0


static func _powered_duration_line(
	balance: UpgradeBalanceConfig,
	state,
	modifiers,
	tier: int = 1,
) -> String:
	var resolved_tier: int = tier if tier > 0 else 1
	var base := SinkPoweredDurationConfig.base_duration_for_tier(resolved_tier)
	var current := base
	if modifiers != null and modifiers.has_method("get_powered_duration_for_tier"):
		current = modifiers.get_powered_duration_for_tier(resolved_tier)
	else:
		var current_level := _current_level(state, UpgradeType.EffectType.GLOBAL_DURATION)
		if tier > 0:
			current_level += _current_level(state, UpgradeType.EffectType.TIER_POWERED_DURATION, resolved_tier)
		current = base * pow(1.0 + balance.global_duration_bonus_per_level, current_level)
	var next := current * (1.0 + balance.global_duration_bonus_per_level)
	return "%s powered duration: %s → %s" % [
		get_tier_display_name(resolved_tier),
		format_seconds(current),
		format_seconds(next),
	]


static func _production_time_line(
	tier: int,
	_balance: UpgradeBalanceConfig,
	_state,
	_modifiers,
	_local_token: bool,
) -> String:
	var resolved_tier: int = tier if tier > 0 else 1
	var base := ProductionTimingConfig.base_duration_for_tier(resolved_tier)
	if base <= 0.0:
		return ""
	return "Example tier production time: %s." % format_seconds(base)


static func _global_production_line(balance: UpgradeBalanceConfig, state, _modifiers) -> String:
	var base := ProductionTimingConfig.base_duration_for_tier(1)
	var bonus := balance.global_production_speed_bonus_per_level
	var current_level := _current_level(state, UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED)
	var current := base / pow(1.0 + bonus, current_level)
	var next := base / pow(1.0 + bonus, current_level + 1)
	return "Example production time: %s → %s" % [format_seconds(current), format_seconds(next)]
