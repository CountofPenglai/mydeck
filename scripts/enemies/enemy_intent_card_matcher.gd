extends RefCounted
class_name EnemyIntentCardMatcher

# 按稳定种类标识查询当前手牌；不按显示名匹配，不查牌库／弃牌堆，也不移走实体。

static func find_in_hand(unit: BattleUnitState, key: StringName) -> Array[CardData]:
	var result: Array[CardData] = []
	if unit == null or key.is_empty():
		return result
	for card in unit.hand:
		if card != null and card.intent_card_key == key:
			result.append(card)
	return result
