extends RefCounted
class_name SiegeOrders

## 所有存活成员完成上一轮行动后统一声明。阵亡只影响下一轮的配合，不撤回现有招式。
const S := SiegeStrategy.S
const K := SiegeStrategy.K
const H := SiegeStrategy.H
const B := SiegeStrategy.B


static func member(u: BattleUnitState) -> bool:
	return u != null and u.enemy_state != null and u.enemy_state.enemy_data.archetype_id in [S, K, H, B]


static func team(c: BattleController) -> Dictionary:
	var result := {}
	for unit in c.enemy_units:
		if member(unit) and unit.is_alive() and unit.is_deployed:
			result[unit.enemy_state.enemy_data.archetype_id] = unit
	return result


static func finish(c: BattleController, u: BattleUnitState) -> void:
	u.enemy_state.runtime_state.finished_round = c.battle_round
	try_lock(c)


static func on_death(c: BattleController, u: BattleUnitState) -> void:
	if member(u) and c.battle_round > 0:
		try_lock(c)


static func try_lock(c: BattleController) -> void:
	var group := team(c)
	for t in group.values():
		var state: Dictionary = t.enemy_state.runtime_state
		if state.get("issued_round", -1) > c.battle_round or state.get("finished_round", 0) < c.battle_round:
			return
	var order := SiegeStrategy.coordinated(c, group) if group.has(K) else null
	for role in group:
		if order != null and role in [K, order.recipient]:
			assign(c, group[role], order)
		else:
			assign(c, group[role], SiegeStrategy.independent(c, group[role]))
	c.state_changed.emit()


static func assign(c: BattleController, u: BattleUnitState, order: SiegeOrder) -> void:
	var state := u.enemy_state
	var role := state.enemy_data.archetype_id
	var key: StringName = SiegeStrategy.FOLLOW[role] if role == order.recipient else order.id
	if role != K and role != order.recipient:
		state.runtime_state.last_regular = key
	state.runtime_state.issued_round = c.battle_round + 1
	var selected: EnemyMoveDefinition
	for move in state.enemy_data.moves:
		if move.move_id == key:
			selected = move
			break
	var plan := EnemyMovePlanner.commit(c, u, selected, c.battle_round + 1)
	state.intent_plan = plan
	plan.order = order
	for step in plan.declarations:
		if key == &"siege_roll":
			step.target_kind = EnemyIntentDeclaration.TargetKind.AREA
			step.warning_origin = order.origin
			step.warning_cells.assign(order.route)
		elif key in [&"siege_execution", &"siege_assist", &"siege_fragment", &"siege_fire"] and order.target >= 0:
			step.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
			step.target_ids = PackedInt64Array([order.target])
		else:
			continue
		step.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
		step.target_source = EnemyIntentDeclaration.TargetSource.DECLARATION


static func arrange(c: BattleController) -> void:
	var group := team(c)
	var leader := group.get(K) as BattleUnitState
	if leader == null or leader.enemy_state.intent_plan == null:
		return
	var order := leader.enemy_state.intent_plan.order
	if order != null and group.has(order.recipient):
		var partner: BattleUnitState = group[order.recipient]
		c.turn_order.erase(partner)
		c.turn_order.insert(c.turn_order.find(leader) + 1, partner)


static func warnings(c: BattleController, unit: BattleUnitState, plan: EnemyIntentPlan) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if plan.move.move_id in [&"siege_breach", &"siege_earth"]:
		var cells := SiegeGeometry.sector(c, unit, plan.order, plan.declarations[0].card_id)
		result.append({"owner": unit, "cells": cells, "center": unit.cell, "label": plan.move.label, "tracking": true})
	elif plan.move.move_id == &"siege_fire":
		for cell in plan.order.centers:
			result.append({"owner": unit, "cells": c.map_data.get_cells_in_range(cell, 1), "center": cell, "label": "烈火齐投"})
	return result
