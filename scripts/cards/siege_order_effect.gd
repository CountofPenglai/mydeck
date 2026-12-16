extends CardEffect
class_name SiegeOrderEffect

## 盾兵的步行在本行动之前按正常费用结算。站位被阻挡时不支付架盾费用。
func validates_target_geometry(context: Dictionary = {}) -> bool:
	return context.card.card_id == CardIds.ENEMY_SIEGE_CHARGE


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var u := context.user as BattleUnitState
	var order := u.enemy_state.intent_plan.order
	if order == null:
		return false
	match context.card.card_id:
		CardIds.ENEMY_SIEGE_BRACE:
			return u.cell == order.shield
		CardIds.ENEMY_SIEGE_CHARGE:
			return targets.size() == 1 and targets[0] is BattleUnitState and ChargeMovementRules.get_legal_landings(context, targets[0], 4).has(order.landing)
	return true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var u := context.user as BattleUnitState
	var c := context.controller as BattleController
	var card := context.card as CardData
	var order := u.enemy_state.intent_plan.order
	match card.card_id:
		CardIds.ENEMY_SIEGE_BRACE:
			u.enemy_state.runtime_state.braced = c.battle_round
		CardIds.ENEMY_SIEGE_COVER:
			u.gain_armor(6, context)
			u.add_status(GuardStatus.new())
		CardIds.ENEMY_SIEGE_WATCH:
			u.add_status(OpportunityStatus.new())
		CardIds.ENEMY_SIEGE_BASH:
			c.perform_strike(u, targets[0], card, card.card_name)
			u.add_status(OpportunityStatus.new())
		CardIds.ENEMY_SIEGE_FLAIL:
			c.force_move_toward(targets[0], u.cell, 1, u)
		CardIds.ENEMY_SIEGE_CHARGE:
			var t := targets[0] as BattleUnitState
			var move := ChargeMovementRules.move_to_landing(context, order.landing, 5, card.card_name)
			c.enqueue_effect(func():
				if move.reached and u.cell == order.landing and ChargeMovementRules.can_strike_from(context, t, u.cell):
					c.perform_strike(u, t, card, card.card_name), [], 0, "跟进冲锋·打击")
		CardIds.ENEMY_SIEGE_FEINT:
			_feint(c, u, card, order)
		CardIds.ENEMY_SIEGE_SWEEP:
			for t in BattleHexLines.opponents(c, u, HolySpearEffect.aim(c, u, u.cell, false)):
				c.perform_strike_with_options(u, t, card, 0, 1.0, card.card_name, "weapon", {"area_strike": true})


func _feint(c: BattleController, u: BattleUnitState, card: CardData, order: SiegeOrder) -> void:
	var h := SiegeOrders.team(c).get(SiegeOrders.H) as BattleUnitState
	var best := -1
	var t: BattleUnitState
	for other in SiegeGeometry.players(c, u):
		if u.cell_distance_to(other) > 2:
			continue
		var score := 2 if h != null and h.cell_distance_to(other) == 1 else int(order.route.has(other.cell))
		if score > best:
			t = other
			best = score
	if t != null:
		var bonus := u.get_damage_bonus({"controller": c, "target": t, "card": card, "resolved_damage_type": CardEnums.DamageType.STRENGTH})
		c.apply_damage(u, t, 4 + bonus, card.card_name, {"source_card": card, "attack": true})
		c.enqueue_effect(func():
			if t.is_alive() and not c.is_hostile_action_cancelled(u,t):
				c.force_move_away(t, u.cell, 1, u), [], 0, "掩护击退")
	c.enqueue_effect(func():
		if u.is_alive():
			BattleCardPathMovement.execute(c, u, SiegeGeometry.closest(c, u, order.gather, 2), "掩护撤退"), [], 0, "向盾兵回撤")
