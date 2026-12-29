extends CardEffect
class_name WarriorUnfinishedGuardCardEffect

@export_range(1, 99, 1) var normal_armor: int = 5
const LIMIT := 2


func requires_ordered_discard_choice(context: Dictionary = {}) -> bool:
	return not context.has("ordered_discard_cards") and not context.user.exiled_pile.is_empty()


func get_ordered_discard_choice_cards(context: Dictionary = {}) -> Array[CardData]:
	return context.user.exiled_pile.duplicate()


func get_ordered_discard_choice_max_count(_context: Dictionary = {}) -> int:
	return LIMIT


func get_ordered_discard_choice_prompt(_context: Dictionary = {}) -> String:
	return "选择至多2张放逐牌移回弃牌堆，每张额外获得1点护甲"


func are_targets_valid(context: Dictionary = {}, _targets: Array = [], _write_log := true) -> bool:
	var cards: Array = context.get("ordered_discard_cards", [])
	var seen := {}
	for card in cards:
		if seen.has(card) or not context.user.has_card_in_exile(card):
			return false
		seen[card] = true
	return cards.size() <= LIMIT


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var user := context.user as BattleUnitState
	var armor := normal_armor
	for card in context.get("ordered_discard_cards", []):
		if user.move_exiled_card_to_discard(card, context):
			armor += 1
	user.gain_armor(armor, context)
