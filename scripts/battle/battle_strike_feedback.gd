extends RefCounted
class_name BattleStrikeFeedback

# 纯表现配置：每一段已结算伤害各自分档，绝不累加多段伤害或消费战斗随机数。
enum Motion { AUTO = -1, SLASH = 0, IMPACT = 1, THRUST = 2 }
const DAMAGE_THRESHOLDS := [1, 6, 12, 20]
const SCALES := [0.65, 0.82, 1.0, 1.2, 1.4]
const COLORS := [Color("9ba8ac"), Color("eee6cf"), Color("e8ce91"), Color("dfaa66"), Color("cf8059")]


static func damage_tier(actual_damage: int) -> int:
	var tier := 0
	for threshold in DAMAGE_THRESHOLDS:
		if actual_damage >= threshold:
			tier += 1
	return tier


static func style_for_damage(actual_damage: int) -> Dictionary:
	var tier := damage_tier(actual_damage)
	return {"tier": tier, "scale": SCALES[tier], "color": COLORS[tier]}


static func resolve_motion(source, equipment: EquipmentData, range_type: int) -> int:
	if source is CardData and source.effect != null:
		var override_motion: int = source.effect.get_strike_motion()
		if override_motion != Motion.AUTO:
			return override_motion
	if equipment != null and equipment.strike_motion != Motion.AUTO:
		return equipment.strike_motion
	var resolved_range := equipment.range_type if equipment != null else range_type
	if resolved_range == EquipmentData.WeaponRangeType.RANGED:
		return Motion.THRUST
	return Motion.SLASH if equipment != null else Motion.IMPACT
