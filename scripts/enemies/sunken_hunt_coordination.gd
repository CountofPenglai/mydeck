extends RefCounted
class_name SunkenHuntCoordination

## 只读取存活伙伴已公开、尚未结算的重击区域，不窥视手牌或重新规划伙伴。
static func get_pending_area(c: BattleController, hunter: BattleUnitState) -> Dictionary:
	for ally in c.enemy_units:
		if ally == hunter or not ally.is_alive() or ally.enemy_state.enemy_data.archetype_id != &"sunken_anchor":
			continue
		var plan := ally.enemy_state.intent_plan
		if plan == null or plan.is_finished():
			continue
		for d in plan.declarations:
			if d.card_id == CardIds.ENEMY_ANCHOR_SLAM and d.status == &"pending" and d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT and d.target_cells.size() == 1:
				return {"unit_id": ally.unit_id, "serial": d.declaration_serial, "center": d.target_cells[0], "cells": c.map_data.get_cells_in_range(d.target_cells[0], 1)}
	return {}

static func score_pull_endpoint(c: BattleController, hunter: BattleUnitState, _target: BattleUnitState, landing: Vector2i, origin: Variant = null) -> float:
	var area := get_pending_area(c, hunter)
	var score := 1000.0 if not area.is_empty() and area.cells.has(landing) else 0.0
	var source: Vector2i = hunter.cell if origin == null else origin
	return score + (20.0 if c.map_data.get_distance(source, landing) <= 1 else 0.0)

static func action_score(c: BattleController, hunter: BattleUnitState, action: EnemyIntentAction, origin: Vector2i) -> float:
	if action.card == null or action.card.card_id != CardIds.ENEMY_HUNTER_PULL or action.targets.size() != 1 or not action.targets[0] is BattleUnitState:
		return 0.0
	var target: BattleUnitState = action.targets[0]
	return score_pull_endpoint(c, hunter, target, EnemySchemeProjection.pull_endpoint(c, target, origin, 2, hunter), origin)

static func declaration_order(units: Array[BattleUnitState]) -> Array[BattleUnitState]:
	var result := units.duplicate()
	result.sort_custom(func(a: BattleUnitState, b: BattleUnitState) -> bool:
		var aa := a.enemy_state.enemy_data.archetype_id == &"sunken_anchor"
		var ba := b.enemy_state.enemy_data.archetype_id == &"sunken_anchor"
		return aa if aa != ba else a.unit_id < b.unit_id)
	return result
