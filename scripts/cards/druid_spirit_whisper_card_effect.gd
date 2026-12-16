extends CardEffect
class_name DruidSpiritWhisperCardEffect


func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return int(context.get("druid_orientation", 0)) == CardEnums.DruidOrientation.INVERTED


func uses_weapon_target_geometry(context: Dictionary = {}) -> bool:
	return requires_weapon_choice(context)


func is_unit_target_allowed(_context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	return target != null


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if requires_weapon_choice(context):
		if targets.size() == 1 and targets[0] is BattleUnitState:
			_return_to_deck(context, targets[0])
		return
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if controller == null or user == null or card == null:
		return
	var discarded_count := 0
	controller.resolution_runner.begin_descendant_scope()
	for hand_card in user.hand.duplicate():
		if hand_card != null and hand_card != card and user.discard_card(hand_card, {
			"controller": controller,
			"source": user,
			"source_card": card,
			"reason": "druid_spirit_whisper_discard",
		}):
			discarded_count += 1
	controller.resolution_runner.enqueue_after_current_effect_queue(Callable(self, "_after_discard"), [controller, user, card, discarded_count], "万灵低语：弃牌后展示")
	controller.resolution_runner.end_descendant_scope()

func _after_discard(controller: BattleController, user: BattleUnitState, card: CardData, discarded_count: int) -> void:
	if not user.is_alive() or not user.has_card_in_hand(card):
		return
	var revealed_cards := user.reveal_top_cards(discarded_count, controller.rng, {
		"controller": controller,
		"source": user,
		"source_card": card,
		"reason": "druid_spirit_whisper_reveal",
	})
	var counts := _count(revealed_cards)
	for target in controller.units:
		if target == null or not target.is_deployed or not target.is_alive() or user.cell_distance_to(target) > 3:
			continue
		if target.faction == user.faction:
			if counts.x > 0:
				controller.heal_unit(user, target, 3 * counts.x, "万灵低语")
		elif counts.y > 0:
			DruidSpellDamage.deal(controller, user, target, card, 3 * counts.y, "万灵低语")
	user.add_revealed_cards_to_hand(revealed_cards, {"controller": controller, "source": user, "source_card": card})


## 双词条分别计数，但选牌和移动都以实体为单位。
func _count(cards: Array) -> Vector2i:
	var count := Vector2i.ZERO
	for card in cards:
		count.x += int(card.has_guidance(CardData.Guidance.DAWN))
		count.y += int(card.has_guidance(CardData.Guidance.MOON))
	return count


func _return_to_deck(context: Dictionary, target: BattleUnitState) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var returned: Array[CardData] = []
	for card in u.discard_pile.duplicate():
		if card.has_guidance(CardData.Guidance.DAWN) or card.has_guidance(CardData.Guidance.MOON):
			returned.append(card)
			u.discard_pile.erase(card)
			u.draw_pile.append(card)
	if not returned.is_empty():
		u.shuffle_draw_pile(c.rng)
	var counts := _count(returned)
	if target.faction == u.faction:
		c.heal_unit(u, target, 4 + counts.x * 4, "盘根守望")
	else:
		c.perform_strike_with_modifier(u, target, context.card, counts.y * 4, "盘根守望", context.get("equipment_slot", ""))
