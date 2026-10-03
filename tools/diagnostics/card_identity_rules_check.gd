extends Node

func _ready() -> void:
	var failures := 0
	var charge := CardRegistry.get_card(CardIds.BATTLE_CHARGE)
	charge.card_name = "任意新名称"
	var entry := EnemyTacticalCardCatalog.create_entry(charge)
	var rating := entry.get_intent_rating(EnemyIntentCategory.Type.APPROACH)
	if rating == null or rating.base_score != 12:
		printerr("CARD_IDENTITY_RULES: FAIL renamed charge lost its tactical rating")
		failures += 1
	var other := CardRegistry.get_card(CardIds.BATTLE_SLAM)
	other.card_name = charge.card_name
	if entry.matches_card(other):
		printerr("CARD_IDENTITY_RULES: FAIL same name substituted a different card")
		failures += 1
	var unit := BattleUnitState.new()
	unit.hand.assign([charge, other])
	var matches := EnemyIntentCardMatcher.find_in_hand(unit, charge.card_id)
	if matches.size() != 1 or matches[0] != charge:
		printerr("CARD_IDENTITY_RULES: FAIL matcher did not return selected real entity")
		failures += 1
	if failures == 0:
		print("CARD_IDENTITY_RULES: PASS")
	get_tree().quit(failures)
