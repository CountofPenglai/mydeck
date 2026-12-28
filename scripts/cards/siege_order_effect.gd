extends CardEffect
class_name SiegeOrderEffect

## 点名随目标移动。贯喉只复核原目标，不允许换人或隔空追斩。
func are_targets_valid(context: Dictionary = {}, _targets: Array = [], _write_log: bool = true) -> bool:
	var id: StringName = context.card.card_id
	if id != CardIds.ENEMY_SIEGE_THROAT and id not in SiegeGeometry.TRACKED_SECTORS:
		return true
	var u := context.user as BattleUnitState
	var t := SiegeGeometry.target(context.controller, u.enemy_state.intent_plan.order.target)
	return t != null and (id != CardIds.ENEMY_SIEGE_THROAT or u.cell_distance_to(t) <= 2)


func get_target_declaration(context: Dictionary = {}, _targets: Array = []) -> Array[BattleUnitState]:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var o := u.enemy_state.intent_plan.order
	var id: StringName = context.card.card_id
	if id == CardIds.ENEMY_SIEGE_DEFENSE:
		return []
	if id == CardIds.ENEMY_SIEGE_THROAT:
		var t := SiegeGeometry.target(c, o.target)
		return [t] if t != null else []
	return BattleHexLines.opponents(c, u, SiegeGeometry.sector(c, u, o, id))


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	var o := u.enemy_state.intent_plan.order
	var id := card.card_id
	if id == CardIds.ENEMY_SIEGE_THROAT:
		var target := SiegeGeometry.target(c, o.target)
		if target == null:
			return
		EnemyActionCue.show(c, u, id, target.cell)
		c.perform_strike_with_modifier(u, target, card, 5, card.card_name)
		return
	var aim := SiegeGeometry.sector_aim(c, u, o, id)
	if aim == BattleHexGrid.INVALID_CELL:
		return
	if id == CardIds.ENEMY_SIEGE_DEFENSE:
		EnemyActionCue.show(c, u, id, aim)
		u.gain_armor(8, context)
		u.add_status(OpportunityStatus.new())
		u.add_status(SiegeCounterStatus.new())
		return
	var cells := SiegeGeometry.sector(c, u, o, id)
	if id == CardIds.ENEMY_SIEGE_EARTH:
		EnemyActionCue.show(c, u, id, aim, cells)
		c.enqueue_effect(_stomp, [c, u, card, cells], 0, card.card_name, context)
		return
	var group := BattleHexLines.opponents(c, u, cells)
	EnemyActionCue.show(c, u, id, aim, EnemyActionCue.positions(group))
	match id:
		CardIds.ENEMY_SIEGE_BREACH:
			BattleHexCharge.area_strike(context, group, 0, card.card_name)
			for t in group:
				c.enqueue_effect(_push, [c, u, t, o.push_direction], 0, "破阵击退", context)
		CardIds.ENEMY_SIEGE_HAND:
			group.sort_custom(func(a: BattleUnitState, b: BattleUnitState):
				if a.unit_id == o.target or b.unit_id == o.target:
					return a.unit_id == o.target and b.unit_id != o.target
				return u.cell_distance_to(a) < u.cell_distance_to(b))
			for t in group:
				c.enqueue_effect(c.force_move_toward, [t, u.cell, 2, u], 0, card.card_name, context)
		_:
			# 第一刀定朝向，第二刀严格偏转 60°。普攻连舞共用扇形但不带强化。
			if o.sweep_direction < 0:
				o.sweep_direction = SiegeGeometry.direction(c, u, u.cell, o)
			BattleHexCharge.area_strike(context, group, 2 if card.card_id == CardIds.ENEMY_SIEGE_RIGHT else 0, card.card_name)
			if card.card_id == CardIds.ENEMY_SIEGE_LEFT:
				for t in group:
					c.enqueue_effect(_slow, [c, u, t], 0, "盾扫缓慢", context)


func _stomp(c: BattleController, u: BattleUnitState, card: CardData, cells: Array[Vector2i]) -> void:
	for t in BattleHexLines.opponents(c, u, cells):
		var bonus := u.get_damage_bonus({"controller": c, "target": t, "card": card, "resolved_damage_type": CardEnums.DamageType.STRENGTH})
		c.apply_damage(u, t, 5 + bonus, card.card_name, {"source_card": card, "attack": true, "area": true})
	for cell in cells:
		c.apply_base_surface_element(cell, BattleSurfaceState.Element.EARTH, {"source": u, "source_cell": u.cell})


func _slow(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> void:
	if t.is_alive() and not c.is_hostile_action_cancelled(u, t):
		t.add_status(SlowStatus.new())


func _push(c: BattleController, u: BattleUnitState, t: BattleUnitState, direction: int) -> void:
	if t.is_alive() and not c.is_hostile_action_cancelled(u, t):
		BattleMovableObject.push_direction(c, t, direction, 2, u)
