extends RefCounted
class_name RangerComboRules

## 手牌预览、选牌、提交和执行前复验使用同一判断。余势是独立来源。
static func guaranteed(user: BattleUnitState, card: CardData, mode: int) -> bool:
	return mode == CardEnums.CardPlayMode.COMBO and card != null and card.has_combo and user != null and (
		RangerTalentRules.free_combo(user, card, mode) or user.has_status("ranger_universal_combo"))


static func hand_mode(c: BattleController, user: BattleUnitState, card: CardData) -> int:
	if user != null and card != null and card.has_combo:
		var mode := CardEnums.CardPlayMode.COMBO
		if guaranteed(user, card, mode) or card.can_pay_special_conditions({
			"controller": c, "user": user, "card": card, "play_mode": mode,
		}, mode):
			return mode
	return CardEnums.CardPlayMode.NORMAL


## 支付提交后才占用首次机会。移动、启动武器和主动回收不算出牌。
static func committed(user: BattleUnitState, card: CardData, mode: int) -> void:
	if not user.is_ranger():
		return
	user.ranger_state.last_play_was_combo = mode == CardEnums.CardPlayMode.COMBO
	if card.has_combo:
		user.ranger_state.played_ids[card.card_id] = true
	if mode == CardEnums.CardPlayMode.COMBO and user.has_status("ranger_universal_combo"):
		user.remove_status("ranger_universal_combo")
