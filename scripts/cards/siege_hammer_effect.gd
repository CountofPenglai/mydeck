extends CardEffect
class_name SiegeHammerEffect

## 普通肩撞和追斩执行时取向，摧城碾压只认已公开的起点和方向。
func are_targets_valid(context: Dictionary = {}, _targets: Array = [], _write_log: bool = true) -> bool:
	var u := context.user as BattleUnitState
	var o := u.enemy_state.intent_plan.order
	match context.card.card_id:
		CardIds.ENEMY_SIEGE_ROLL:
			return u.cell == o.origin
		CardIds.ENEMY_SIEGE_CHASE, CardIds.ENEMY_SIEGE_SHOULDER:
			return SiegeGeometry.target(context.controller, o.target) != null
	return true


## 冲锋几何在目标响应前后按同一规则读取，追斩只在实际命中后触发。
func _route(c: BattleController, u: BattleUnitState, id: StringName) -> Dictionary:
	var o := u.enemy_state.intent_plan.order
	if id == CardIds.ENEMY_SIEGE_ROLL:
		return BattleHexCharge.trace(c, u, o.direction, 7, u.cell, {"width": 3, "piercing": true, "bonus": 4})
	if id == CardIds.ENEMY_SIEGE_SHOULDER:
		return BattleHexCharge.trace(c, u, SiegeGeometry.direction(c, u, u.cell, o), 4, u.cell, {"piercing": false, "stun": 2})
	return BattleHexCharge.aim(c, u, SiegeGeometry.target(c, o.target).cell, 4, u.cell, {"piercing": false, "bonus": 3})


func get_target_declaration(context: Dictionary = {}, _targets: Array = []) -> Array[BattleUnitState]:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var id: StringName = context.card.card_id
	var area: Array[Vector2i] = c.map_data.get_cells_in_range(u.cell, 2) if id == CardIds.ENEMY_SIEGE_SLAM else _route(c, u, id).cells
	return BattleHexLines.opponents(c, u, area)


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	if card.card_id == CardIds.ENEMY_SIEGE_SLAM:
		var group := get_target_declaration(context)
		EnemyActionCue.show(c, u, card.card_id, u.cell, EnemyActionCue.positions(group))
		BattleHexCharge.area_strike(context, group, 3, card.card_name)
		return
	var line := _route(c, u, card.card_id)
	if card.card_id == CardIds.ENEMY_SIEGE_CHASE:
		var extra := func(t: BattleUnitState, _lost: int):
			if u.is_alive() and t.is_alive() and not c.is_hostile_action_cancelled(u, t) and EnemyTendencyRules.health_ratio(t) <= 0.5:
				EnemyActionCue.show(c, u, EnemyActionCue.FOLLOW, t.cell)
				c.perform_strike(u, t, card, "追斩")
		line.options.after_hit = extra
	BattleHexCharge.resolve(context, line)
