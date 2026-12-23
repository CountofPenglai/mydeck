extends RefCounted
class_name EnemyMoveWarning

## 显式目标只在公开的一刻写入，界面刷新只读。潜行期间连目标本身也不提前锁定。
static func publish(c: BattleController, u: BattleUnitState, plan: EnemyIntentPlan, selected_targets: Array = []) -> void:
	if c == null or plan == null or plan.move == null or u.is_stealthed() or plan.declarations.is_empty():
		return
	var d := plan.declarations[0]
	if d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
		return
	var kind := plan.move.warning_kind
	if kind == EnemyIntentDeclaration.TargetKind.NONE:
		return
	d.target_kind = kind
	d.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
	d.target_source = EnemyIntentDeclaration.TargetSource.DECLARATION
	if d.card_id in [CardIds.ENEMY_PALADIN_VERDICT, CardIds.ENEMY_GOD_WING, CardIds.ENEMY_GOD_RAIN, CardIds.ENEMY_GOD_FALL]:
		CathedralMoves.warn(c, u, d, d.card_id)
	elif d.card_id == CardIds.ENEMY_MARTIN_BANDAGE:
		for ally in BastionInfantry.bandages(c, u):
			d.target_ids.append(ally.unit_id)
	elif d.card_id in [CardIds.ENEMY_PENITENT_RIDE, CardIds.ENEMY_PENITENT_STAMPEDE]:
		var lane := PenitentRules.lane(c, u, d.card_id == CardIds.ENEMY_PENITENT_STAMPEDE)
		d.warning_origin = u.cell
		d.warning_cells.assign(lane.area)
		d.warning_direction = lane.direction
	elif d.card_id == CardIds.ENEMY_RELIC_LANCE:
		d.warning_direction = SpectralRelics.direction(c, u, u.cell)
		d.warning_origin = u.cell
		d.warning_cells = BattleHexLines.cells(c.map_data, u.cell, d.warning_direction, 4)
	elif d.card_id == CardIds.ENEMY_HOLY_BLOOM:
		d.warning_origin = u.cell
		d.warning_cells = HolySpearEffect.aim(c, u, u.cell, true)
	elif kind == EnemyIntentDeclaration.TargetKind.UNIT:
		# 刚选出的招式已有同一局面的候选集合。潜行解除后才公开时则重新查询。
		var targets := selected_targets
		if targets.is_empty():
			targets = BattlePlanningQueries.evaluate(c, func(): return EnemyMovePlanner.reachable(c, u, plan.move, EnemyMovementCosts.new(c, u, true, true)))
		var selected: Variant
		match d.card_id:
			CardIds.ENEMY_GUARD_COVER:
				selected = FishFormationRules.cover_target(u, targets)
			CardIds.ENEMY_ABYSS_GLUTTONY:
				selected = AbyssScaleRules.gluttony_target(c, u, targets)
			CardIds.ENEMY_LAKE_HEAL:
				selected = HighPriestRules.heal_target(targets)
			_:
				selected = EnemyTargetSelectionService.select(c, u, targets)
		if selected is BattleUnitState:
			d.target_ids = PackedInt64Array([selected.unit_id])
			if d.card_id == CardIds.ENEMY_ABYSS_CHARGE and plan.declarations.size() > 1:
				var other := AbyssScaleRules.return_target(c, u, selected, targets)
				if other == null:
					# 单人战没有折返步骤，不改共享招式资源，也不留下空预算槽。
					plan.declarations.resize(1)
					plan.primary_intents.resize(1)
					plan.primary_budget_caps.resize(1)
				else:
					var second := plan.declarations[1]
					second.target_visibility = d.target_visibility
					second.target_kind = d.target_kind
					second.target_source = d.target_source
					second.target_ids = PackedInt64Array([other.unit_id])
	elif plan.move == u.enemy_state.curse_move:
		EnemyCurseRules.publish(c, u, d, plan.move)
	elif d.card_id in [CardIds.ENEMY_PRIEST_TIDE, CardIds.ENEMY_ANCHOR_SLAM, CardIds.ENEMY_ABYSS_SINK]:
		# 破隐可能发生在出牌过程中，此时公开已提交的落点，避免触发效果改变局面后另选一格。
		var centers: Array
		if plan.pending_declaration == d and plan.pending_action != null:
			centers = plan.pending_action.targets
		else:
			centers = BattlePlanningQueries.evaluate(c, func(): return EnemyMovePlanner.reachable(c, u, plan.move, EnemyMovementCosts.new(c, u, false)))
		var center := BattleHexGrid.INVALID_CELL
		if d.card_id == CardIds.ENEMY_ABYSS_SINK:
			center = AbyssScaleRules.sink_center(c, u, centers)
		elif d.card_id == CardIds.ENEMY_PRIEST_TIDE:
			center = FishFormationRules.tide_center(c, u, centers)
		else:
			center = SunkenHuntCoordination.preview(c, u, centers).center
		if center != BattleHexGrid.INVALID_CELL:
			d.target_cells = [center]
			d.warning_origin = center
			d.warning_cells = c.map_data.get_cells_in_range(center, AbyssScaleRules.SINK_RADIUS if d.card_id == CardIds.ENEMY_ABYSS_SINK else 1)
	elif d.card_id == CardIds.ENEMY_LAKE_WAVE:
		d.warning_origin = u.cell
		var wave := HighPriestRules.wave_plan(c, u)
		d.warning_direction = wave.direction
		d.warning_cells = wave.area
	elif d.card_id == CardIds.ENEMY_PHALANX_ECHO:
		d.warning_origin = u.cell
		d.warning_cells = PhalanxAttackEffect.rings(c.map_data, u.cell)


## 只解析声明中的单位，不把已离场的点名对象替换为第一仇恨，也不把同号物件当成单位。
static func locked_units(c: BattleController, d: EnemyIntentDeclaration) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	if d.target_kind != EnemyIntentDeclaration.TargetKind.UNIT or d.target_visibility != EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
		return result
	for target in c.units:
		if target.is_alive() and target.is_deployed and d.target_ids.has(target.unit_id):
			result.append(target)
	return result


static func cells(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration) -> Dictionary:
	if d.target_kind == EnemyIntentDeclaration.TargetKind.AREA and not d.warning_cells.is_empty():
		return {"owner": u, "center": d.warning_origin, "cells": d.warning_cells.duplicate(), "label": d.card_label, "tracking": false, "direct_hit": d.card_id == CardIds.ENEMY_ABYSS_SINK}
	var named := locked_units(c, d)
	if named.is_empty():
		return {}
	var target := named[0]
	var area: Array[Vector2i] = []
	var marker_only := false
	match d.card_id:
		CardIds.ENEMY_PENITENT_SENTENCE:
			area = c.map_data.get_cells_in_range(target.cell, 1)
		CardIds.ENEMY_ABYSS_CHARGE, CardIds.ENEMY_ABYSS_RETURN:
			return _charge_warning(c, u, d, target)
		CardIds.ENEMY_PHALANX_PRESS, CardIds.ENEMY_PHALANX_HAMMER:
			area = PhalanxAttackEffect.forecast(c, u, target, d.card_id).area
		_:
			# 单体点名只保留目标标记，不能因范围恰好余一格而误判为单体。
			area.append(target.cell)
			marker_only = true
	return {"owner": u, "center": target.cell, "target": target, "cells": area, "label": d.card_label, "tracking": true, "marker_only": marker_only}


## 第二段从首段可停留的格子起算。撞礁仅隐藏预览，第一段实际碰撞才会取消折返。
static func _charge_warning(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, target: BattleUnitState) -> Dictionary:
	var plan := u.enemy_state.intent_plan
	var first := plan.declarations[0]
	var returning := d.card_id == CardIds.ENEMY_ABYSS_RETURN
	var origin := u.cell
	if returning:
		if plan.followup_cancelled or first.status == &"failed":
			return {}
		if first.status in [&"pending", &"executing"]:
			var named := locked_units(c, first)
			if named.is_empty():
				return {}
			var predicted := BattleHexCharge.towards(c, u, named[0], 6, first.warning_origin)
			if predicted.reef:
				return {}
			origin = predicted.path.back()
	if d.status == &"executing" and d.warning_origin != BattleHexGrid.INVALID_CELL:
		origin = d.warning_origin
	var line := BattleHexCharge.towards(c, u, target, 6, origin)
	return {"owner": u, "center": target.cell, "target": target, "cells": line.cells, "tracking": true,
		"label": d.card_label, "charge_index": 2 if returning else 1, "origin": origin, "landing": line.path.back(),
		"reef": line.reef, "cancels_return": line.reef and not returning and plan.declarations.size() > 1}
