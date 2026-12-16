extends CardEffect
class_name PenitentEffect

## 每种行动由本次实际支付的牌决定范围与阵营，失控不改写已声明行动。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	match card.card_id:
		CardIds.ENEMY_PENITENT_MARCH, CardIds.ENEMY_PENITENT_BLOOD:
			var blood := card.card_id == CardIds.ENEMY_PENITENT_BLOOD
			if not blood:
				u.gain_armor(5, context)
			BattleCardPathMovement.execute(c, u, BattleApproachPath.approach(c, u, 3 if blood else 2, blood), card.card_name)
			if blood:
				c.enqueue_effect(func():
					if u.is_alive():
						_damage(context, c.map_data.get_cells_in_range(u.cell, 1), 5), [], 0, "血路", context)
		CardIds.ENEMY_PENITENT_VERDICT, CardIds.ENEMY_PENITENT_SENTENCE:
			var t := targets[0] as BattleUnitState
			var center := t.cell
			c.perform_strike_with_modifier(u, t, card, 3, card.card_name)
			if card.card_id == CardIds.ENEMY_PENITENT_SENTENCE:
				c.enqueue_effect(func():
					var area := c.map_data.get_cells_in_range(center, 1)
					area.erase(center)
					_damage(context, area, 4, [], t), [], 0, "连坐", context)
		_:
			var step := u.enemy_state.intent_plan.pending_declaration
			var wide := card.card_id == CardIds.ENEMY_PENITENT_STAMPEDE
			var line := BattleHexCharge.trace(c, u, step.warning_direction, 4)
			BattleHexCharge.execute(c, u, line, card.card_name, func(cells, _reef):
				var area := BattleHexLines.cells(c.map_data, step.warning_origin, step.warning_direction, cells.size(), 3 if wide else 1)
				area = area.filter(func(cell): return step.warning_cells.has(cell))
				_damage(context, area, 6 if wide else 8, cells if wide else []))


func _damage(context: Dictionary, area: Array, base: int, center: Array = [], excluded: BattleUnitState = null) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	c.resolution_runner.begin_attack_scope()
	for t in c.units:
		if t == u or t == excluded or not t.is_alive() or not t.is_deployed or not area.has(t.cell):
			continue
		if card.card_id == CardIds.ENEMY_PENITENT_RIDE and t.faction == u.faction:
			continue
		var bonus := u.get_damage_bonus({"controller": c, "target": t, "card": card, "resolved_damage_type": CardEnums.DamageType.STRENGTH})
		c.apply_damage(u, t, (10 if center.has(t.cell) else base) + bonus, card.card_name, {"source_card": card, "attack": true})
	c.resolution_runner.end_attack_scope()
