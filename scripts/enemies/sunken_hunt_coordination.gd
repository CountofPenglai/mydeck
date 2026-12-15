extends RefCounted
class_name SunkenHuntCoordination

## 只读取存活伙伴已公开、尚未结算的重击区域，不窥视手牌或重新规划伙伴。
static func get_pending_area(c: BattleController, hunter: BattleUnitState) -> Dictionary:
	for ally in c.enemy_units:
		if ally == hunter or not ally.is_deployed or ally.is_stealthed() or not ally.is_alive() or ally.enemy_state.enemy_data.archetype_id != &"sunken_anchor":
			continue
		var plan := ally.enemy_state.intent_plan
		if plan == null or plan.is_finished():
			continue
		for d in plan.declarations:
			if d.card_id == CardIds.ENEMY_ANCHOR_SLAM and d.status == &"pending" and d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT and d.target_cells.size() == 1:
				return {"unit_id": ally.unit_id, "serial": d.declaration_serial, "center": d.target_cells[0], "cells": c.map_data.get_cells_in_range(d.target_cells[0], 1)}
	return {}

## 每次从候选施力点预判。入围要求从圈外拉到圈内；切割按近战模组射程判断。
static func permits(c: BattleController, u: BattleUnitState, id: StringName, origin: Vector2i, target: Variant) -> bool:
	if not target is BattleUnitState:
		return false
	var landing := BattleForcedMovement.projected_pull(c, target, origin, 2, u)
	if id == &"hunter_cut":
		return c.map_data.get_distance(origin, landing) <= u.get_attack_range("weapon")
	var area := get_pending_area(c, u)
	return not area.is_empty() and not area.cells.has(target.cell) and area.cells.has(landing)


## 轰落先比较已覆盖人数，其次比较猎手无需先移动就能拉进来的目标，最后优先直接瞄准有人格。
## 只保留几何结果；不代替猎手选择招式或预留 AP。
static func preview(c: BattleController, u: BattleUnitState, centers: Array) -> Dictionary:
	var opponents := c.get_hostile_target_candidates(u)
	var pulls := _possible_pulls(c)
	var best := {"center": BattleHexGrid.INVALID_CELL, "bonus": 0}
	var best_score := -1
	for center in centers:
		var hits := 0
		var direct := false
		for target in opponents:
			if target is BattleUnitState and not target.is_deployed:
				continue
			if c.map_data.get_distance(center, target.cell) <= 1:
				hits += 1
				direct = direct or target.cell == center
		var assist := false
		for start in pulls:
			if c.map_data.get_distance(center, start) > 1 and c.map_data.get_distance(center, pulls[start]) <= 1:
				assist = true
				break
		var score := hits * 4 + int(assist) * 2 + int(direct)
		if score > best_score:
			best_score = score
			best = {"center": center, "bonus": 10 if hits >= 2 or assist else 0}
	return best


static func _possible_pulls(c: BattleController) -> Dictionary:
	var result := {}
	for hunter in c.enemy_units:
		if not hunter.is_deployed or not hunter.is_alive() or hunter.enemy_state.enemy_data.archetype_id != &"drowned_hunter":
			continue
		if not EnemyMoveAuthority.available(hunter, CardIds.ENEMY_HUNTER_PULL):
			continue
		var card := CardRegistry.get_card(CardIds.ENEMY_HUNTER_PULL)
		for choice in EnemyMovePosition.options(c, hunter, card, hunter.cell):
			var target: Variant = choice.targets[0]
			if target is BattleUnitState:
				result[target.cell] = BattleForcedMovement.projected_pull(c, target, hunter.cell, 2, hunter)
	return result


static func adjust_weight(c: BattleController, u: BattleUnitState, id: StringName, targets: Array, weight: int) -> int:
	match id:
		&"anchor_slam":
			return weight + int(preview(c, u, targets).bonus)
		&"anchor_hold", &"anchor_double":
			var neighbors := 0
			for t in c.get_hostile_target_candidates(u):
				if t is BattleUnitState and not t.is_deployed:
					continue
				if c.map_data.get_distance(u.cell, t.cell) == 1:
					neighbors += 1
			if neighbors >= (2 if id == &"anchor_hold" else 1):
				weight += 10
			# 声明连用的惩罚最后应用，连锤贴身从 20 变为 10。
			if u.enemy_state.last_move_id == id:
				weight = floori(weight * 0.5)
		&"hunter_cut":
			for t in targets:
				if c.map_data.get_distance(u.cell, t.cell) > 1:
					return weight + 10
	return weight


static func declaration_order(units: Array[BattleUnitState]) -> Array[BattleUnitState]:
	var result := units.duplicate()
	result.sort_custom(func(a: BattleUnitState, b: BattleUnitState) -> bool:
		var aa := a.enemy_state.enemy_data.archetype_id == &"sunken_anchor"
		var ba := b.enemy_state.enemy_data.archetype_id == &"sunken_anchor"
		return aa if aa != ba else a.unit_id < b.unit_id)
	return result
