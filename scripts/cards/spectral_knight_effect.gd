extends CardEffect
class_name SpectralKnightEffect

## 先执行本体动作。后续命令各占一个独立的出牌步骤。
func are_targets_valid(context: Dictionary = {}, _targets: Array = [], _write_log := true) -> bool:
	return context.card.card_id != CardIds.ENEMY_SPECTRAL_VOLLEY or SpectralKnightRules.destination(context.controller, context.user) != BattleHexGrid.INVALID_CELL


func get_target_declaration(context: Dictionary = {}, _targets: Array = []) -> Array[BattleUnitState]:
	if context.card.card_id == CardIds.ENEMY_SPECTRAL_VOLLEY:
		return []
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	return BattleHexLines.opponents(c, u, HolySpearEffect.aim(c, u, u.cell, false))


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if context.card.card_id == CardIds.ENEMY_SPECTRAL_VOLLEY:
		u.gain_armor(6, context)
		c.apply_transfer_to_cell(u, SpectralKnightRules.destination(c, u), "幽冥齐射")
		return
	for t in get_target_declaration(context, targets):
		c.perform_strike_with_options(u, t, context.card, 0, 1.0, "亡者列阵", "weapon", {"area_strike": true})
		if t.is_alive() and not c.is_hostile_action_cancelled(u, t):
			t.add_status(StunStatus.new())
