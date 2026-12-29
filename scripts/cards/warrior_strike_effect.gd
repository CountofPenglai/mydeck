extends CardEffect

## 连斩的两次打击各自消耗武器次数，但仍属于同一张牌的行动。
func _init() -> void:
	uses_strike = true


func weapon_bonus(context: Dictionary) -> int:
	return 4 if context.card.card_id == CardIds.WARRIOR_HEAVY_SLASH else 0


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var card: CardData = context.card
	var u: BattleUnitState = context.user
	var flurry := card.card_id == CardIds.WARRIOR_BLOOD_FLURRY
	if flurry:
		c.lose_life(u, u, 4, card.card_name, {"source_card": card})
	for i in (2 if flurry else 1):
		c.enqueue_effect(c.perform_strike_with_options, [u, targets[0], card, weapon_bonus(context),
			1.0, card.card_name, context.get("equipment_slot", ""), {"allow_pending_death_target": true}],
			effect_priority, card.card_name, context)
