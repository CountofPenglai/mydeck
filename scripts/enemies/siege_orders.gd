extends RefCounted
class_name SiegeOrders

## 开局整队一次声明。此后等本轮每一名幸存者都结束行动，再统一制定下一轮。
const S := SiegeStrategy.S
const K := SiegeStrategy.K
const H := SiegeStrategy.H
const LOCKED := [&"siege_press", &"siege_flail", &"siege_charge", &"siege_crush", &"siege_bash", &"siege_pursue"]


static func member(u: BattleUnitState) -> bool:
	return u != null and u.enemy_state != null and u.enemy_state.enemy_data.archetype_id in [S, K, H]


static func prepare(c: BattleController, u: BattleUnitState) -> void:
	var state := u.enemy_state
	if state.enemy_data.archetype_id == H:
		u.gain_armor(10, {"controller": c, "reason": "重甲"})
	elif state.enemy_data.archetype_id == K and state.curse_move != null:
		state.curse_move.allow_opening = false
		state.curse_move.stand_after = true
		u.add_status(LastOrderStatus.new())


static func team(c: BattleController) -> Dictionary:
	var result := {}
	for other in c.enemy_units:
		if member(other) and other.is_deployed and other.is_alive():
			result[other.enemy_state.enemy_data.archetype_id] = other
	return result


static func finish(c: BattleController, u: BattleUnitState) -> void:
	if c.battle_round > 0:
		u.enemy_state.runtime_state.finished_round = c.battle_round
	try_lock(c)


static func on_death(c: BattleController, u: BattleUnitState) -> void:
	if not member(u):
		return
	var survivors := team(c)
	var k := survivors.get(K) as BattleUnitState
	if k != null:
		var status := k.get_status("last_order") as LastOrderStatus
		if status != null:
			status.arm()
	# 最后行动的成员可能在自己的回合之前阵亡。
	if c.battle_round > 0 and not survivors.is_empty():
		try_lock(c)


static func try_lock(c: BattleController) -> void:
	var group := team(c)
	if group.is_empty():
		return
	for t in group.values():
		if t.enemy_state.runtime_state.get("issued_round", -1) > c.battle_round or t.enemy_state.runtime_state.get("finished_round", 0) < c.battle_round:
			return
	if group.has(K) and group.size() > 1:
		var order := SiegeStrategy.choose(c, SiegeStrategy.coordinated(c, group))
		for t in group.values():
			assign(c, t, order)
	else:
		for t in group.values():
			assign(c, t, SiegeStrategy.choose(c, SiegeStrategy.independent(c, t, group)))
	c.state_changed.emit()


static func assign(c: BattleController, u: BattleUnitState, order: SiegeOrder) -> void:
	var state := u.enemy_state
	var role := state.enemy_data.archetype_id
	var selected: EnemyMoveDefinition
	if order != null:
		for move in state.enemy_data.moves:
			if move.move_id == order.moves.get(role):
				selected = move
				break
		if selected == null:
			push_error("军令 %s 缺少 %s 的行动 %s" % [order.id, role, order.moves.get(role)])
	state.runtime_state.last_order = order.id if order != null else &"wander"
	state.runtime_state.issued_round = c.battle_round + 1
	var plan := EnemyMovePlanner.commit(c, u, selected, c.battle_round + 1)
	state.intent_plan = plan
	if selected == null:
		return
	plan.order = order
	if selected.move_id in LOCKED:
		for d in plan.declarations:
			var key := order.blocker if d.card_id == CardIds.ENEMY_SIEGE_FLAIL else order.target
			d.target_ids = PackedInt64Array([key])
			d.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
			d.target_source = EnemyIntentDeclaration.TargetSource.DECLARATION
			d.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
	else:
		var step := plan.declarations[0]
		match selected.move_id:
			&"siege_brace":
				step.warning_cells = [order.shield]
			&"siege_leap", &"siege_fury":
				step.warning_cells = [order.shield]
				if order.small_hit != order.shield:
					step.warning_cells.append(order.small_hit)
			&"siege_retreat":
				step.warning_cells = order.route.duplicate()
			&"siege_cover":
				if order.gather != BattleHexGrid.INVALID_CELL:
					step.warning_cells = [order.gather]
		if not step.warning_cells.is_empty():
			step.warning_origin = step.warning_cells[0]
			step.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
			step.target_kind = EnemyIntentDeclaration.TargetKind.AREA


static func opening(c: BattleController, u: BattleUnitState, plan: EnemyIntentPlan) -> EnemyIntentAction:
	var goal := plan.order.shield if plan.move.move_id == &"siege_brace" else plan.order.gather
	var budget := maxi(0, u.current_ap - 2)
	if plan.move.move_id == &"siege_brace" and (c.get_unit_at_cell(goal) != null and goal != u.cell or u.current_ap < 2):
		budget = u.current_ap
	var path := SiegeGeometry.closest(c, u, goal, 3, budget)
	if path.size() < 2:
		return null
	return EnemyOpeningMovementPlanner._move(path.back(), u.get_move_ap_cost(c._get_path_movement_cost(u, path), c.config), path)


static func warnings(c: BattleController, u: BattleUnitState, plan: EnemyIntentPlan) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var o := plan.order
	if o == null:
		return result
	var cells: Array[Vector2i] = []
	var arrows := {}
	var conditional := false
	match plan.move.move_id:
		&"siege_leap", &"siege_fury":
			if o.landing != BattleHexGrid.INVALID_CELL:
				cells.assign(o.smash)
				cells.append(o.landing)
				conditional = plan.move.move_id == &"siege_leap"
		&"siege_charge":
			cells.append(o.landing)
		&"siege_flail":
			var t := SiegeGeometry.target(c, o.blocker)
			if t != null and o.pull_end != BattleHexGrid.INVALID_CELL:
				cells.append(o.pull_end)
				arrows[t.cell] = o.pull_end
		&"siege_retreat":
			arrows = o.arrows
			cells.assign(arrows.values())
	if not cells.is_empty():
		result.append({"owner": u, "cells": cells, "center": cells.back(), "label": plan.move.label, "conditional": conditional, "arrows": arrows})
	return result
