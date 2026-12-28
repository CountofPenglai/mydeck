extends CardEffect
class_name PenitentEffect

## 每种行动由本次实际支付的牌决定范围与阵营，失控不改写已声明行动。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


## 奔踏以当前的预告方向重算命中，血路以预计落脚点取范围。响应和协攻后实际路径仍须重新检查。
func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	match context.card.card_id:
		CardIds.ENEMY_PENITENT_BLOOD:
			var path := BattleApproachPath.approach(c, u, 3, true)
			return BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(path.back(), 1))
		CardIds.ENEMY_PENITENT_RIDE, CardIds.ENEMY_PENITENT_STAMPEDE:
			var line := _charge_line(context)
			var victims := BattleHexLines.opponents(c, u, line.cells)
			# 冲锋路线落空仍可在落点追斩。这里只预告当前可见目标，追斩时重新按仇恨选取。
			var slash := _slash_target(c, u, line.path.back())
			if slash != null and not victims.has(slash):
				victims.append(slash)
			return victims
	return super.get_target_declaration(context, targets)


static func _charge_line(context: Dictionary) -> Dictionary:
	var u: BattleUnitState = context.user
	var step := u.enemy_state.intent_plan.pending_declaration
	var wide: bool = context.card.card_id == CardIds.ENEMY_PENITENT_STAMPEDE
	return BattleHexCharge.trace(context.controller, u, step.warning_direction, 4, u.cell, PenitentRules.charge_options(wide))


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
			BattleHexCharge.resolve(context, _charge_line(context), func(_cells, _reef): _slash(context))


static func _slash_target(c: BattleController, u: BattleUnitState, origin: Vector2i) -> BattleUnitState:
	var adjacent := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(origin, 1))
	adjacent.sort_custom(func(a, b): return EnemyTargetSelectionService.precedes(c, u, a, b, origin, origin))
	return adjacent.front() if not adjacent.is_empty() else null


func _slash(context: Dictionary) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if not u.is_alive() or not u.is_deployed:
		return
	var target := _slash_target(c, u, u.cell)
	if target != null:
		c.perform_strike(u, target, context.card, "奔踏追斩")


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
		c.apply_damage(u, t, (13 if center.has(t.cell) else base) + bonus, card.card_name, {"source_card": card, "attack": true})
	c.resolution_runner.end_attack_scope()
