extends "res://scripts/cards/self_enchantment_card_effect.gd"
class_name BloodiedBattleCardEffect


## 只在附魔区生效，预览和实际攻击都读取当前生命，不保存半血快照。
func get_zone_owner_damage_bonus(owner: BattleUnitState, _zone_card: CardData, context: Dictionary = {}) -> int:
	if context.get("zone_name") != "enchant":
		return 0
	return 5 if owner.get_current_health() * 2 <= owner.get_max_health() else 2
