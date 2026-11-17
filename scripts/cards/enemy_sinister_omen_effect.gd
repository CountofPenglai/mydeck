extends EnemyBasicStrikeEffect
class_name EnemySinisterOmenEffect

## 定向抽取真实牌库实体；种类等概率，手中缺少的种类优先，不重洗弃牌。
@export var damage_bonus: int = 0

static func candidate_ids(user: BattleUnitState) -> Array[StringName]:
	var all: Array[StringName] = []
	var missing: Array[StringName] = []
	if user.enemy_state == null:
		return all
	var in_hand := {}
	for card in user.hand:
		in_hand[card.card_id] = true
	for card in user.draw_pile:
		if user.enemy_state.enemy_data.unique_card_ids.has(String(card.card_id)) and not all.has(card.card_id):
			all.append(card.card_id)
			if not in_hand.has(card.card_id):
				missing.append(card.card_id)
	var result := missing if not missing.is_empty() else all
	result.sort()
	return result

func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if c == null or u == null or targets.size() != 1:
		return
	c.resolution_runner.begin_attack_scope()
	if targets[0] is BattleUnitState:
		c.perform_strike_with_modifier(u, targets[0], card, damage_bonus, card.card_name, card.resolve_equipment_slot(context))
	elif targets[0] is BattleObjectState:
		c.perform_object_strike_with_modifier(u, targets[0], card, damage_bonus, card.card_name, card.resolve_equipment_slot(context))
	c.resolution_runner.end_attack_scope()
	c.enqueue_effect(Callable(self, "_draw_unique"), [c, u, context], 0, "险恶预兆：攻击后抽牌", context)

func _draw_unique(c: BattleController, u: BattleUnitState, context: Dictionary) -> void:
	if not u.is_alive():
		return
	var ids := candidate_ids(u)
	if ids.is_empty():
		return
	var id := ids[c.rng.randi_range(0, ids.size() - 1)]
	for candidate in u.draw_pile:
		if candidate.card_id == id:
			u.draw_specific_card(candidate, context.merged({"reason": "sinister_omen"}, true))
			break
