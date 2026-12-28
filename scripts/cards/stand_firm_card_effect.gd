extends CardEffect
class_name StandFirmCardEffect

func requires_ordered_discard_choice(context: Dictionary = {}) -> bool:
	return context.get("play_mode") == CardEnums.CardPlayMode.MOMENTUM


func get_ordered_discard_choice_cards(context: Dictionary = {}) -> Array[CardData]:
	var cards: Array[CardData] = context.user.discard_pile.duplicate()
	cards.erase(context.card)
	return cards


func get_ordered_discard_choice_max_count(_context: Dictionary = {}) -> int:
	return 4


func get_ordered_discard_choice_prompt(_context: Dictionary = {}) -> String:
	return "选择至多4张其他弃牌放逐，每张获得2点护甲"


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var user := context.user as BattleUnitState
	if context.get("play_mode") != CardEnums.CardPlayMode.MOMENTUM:
		user.mill_cards(3, context)
		user.gain_armor(5, context)
		return
	var count := 0
	for card in context.get("ordered_discard_cards", []):
		if count < 4 and card != context.card and user.banish_discard_card(card):
			count += 1
	user.gain_armor(count * 2, context)
