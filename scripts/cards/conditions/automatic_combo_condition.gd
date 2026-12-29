extends CardPlayCondition
class_name AutomaticComboCondition

## 只检查打出前的局面。主动回收和余势的费用由各自入口支付。
enum Check { CLEAR_RADIUS, FIRST_COPY, PREVIOUS_COMBO, HAND_AT_MOST, DISCARD_AT_LEAST }

@export var check: Check
@export var threshold: int


func can_pay(context: Dictionary = {}) -> bool:
	var user := _get_user(context)
	var card := context.get("card") as CardData
	if user == null or card == null:
		return false
	match check:
		Check.CLEAR_RADIUS:
			var controller := _get_controller(context)
			if controller == null:
				return false
			for enemy in controller.get_hostile_target_candidates(user):
				if enemy is BattleUnitState and not enemy.is_deployed:
					continue
				var distance := user.cell_distance_to(enemy) if enemy is BattleUnitState else BattleHexGrid.distance(user.cell, enemy.cell)
				if distance <= threshold:
					return false
			return true
		Check.FIRST_COPY:
			return not user.ranger_state.played_ids.has(card.card_id)
		Check.PREVIOUS_COMBO:
			return user.ranger_state.last_play_was_combo
		Check.HAND_AT_MOST:
			return user.hand.size() <= threshold
		Check.DISCARD_AT_LEAST:
			return user.discard_pile.size() >= threshold
	return false
