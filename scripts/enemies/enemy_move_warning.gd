extends RefCounted
class_name EnemyMoveWarning

## 显式目标只在公开的一刻写入，界面刷新只读。潜行期间连目标本身也不提前锁定。
static func publish(c: BattleController, u: BattleUnitState, plan: EnemyIntentPlan, selected_targets: Array = []) -> void:
	if c == null or plan == null or plan.move == null or (u.is_stealthed() and plan.move.move_id != &"abyss_gluttony") or plan.declarations.is_empty():
		return
	var d := plan.declarations[0]
	if d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
		return
	if plan.move.high_risk_radius >= 0 and d.high_risk_cells.is_empty():
		var candidates := selected_targets
		if candidates.is_empty():
			candidates = EnemyMovePlanner.reachable(c, u, plan.move, EnemyMovementCosts.new(c, u, true, true))
		var reference := EnemyTargetSelectionService.select(c, u, candidates) as BattleUnitState
		if reference != null:
			d.mark_high_risk(reference.cell, c.map_data.get_cells_in_range(reference.cell, plan.move.high_risk_radius))
	var kind := plan.move.warning_kind
	if kind == EnemyIntentDeclaration.TargetKind.NONE:
		return
	d.target_kind = kind
	d.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
	d.target_source = EnemyIntentDeclaration.TargetSource.DECLARATION
	if u.enemy_state.enemy_data.archetype_id == &"phalanx":
		if plan.move.move_id in PhalanxAttackEffect.BROKEN:
			var revealed: Dictionary = u.enemy_state.runtime_state.get_or_add("revealed_faults", {})
			revealed[plan.move.move_id] = true
		PhalanxAttackEffect.publish(c, u, d, selected_targets)
	elif d.card_id in CathedralMoves.WARNED:
		CathedralMoves.warn(c, u, d, d.card_id)
	elif d.card_id == CardIds.ENEMY_MARTIN_BANDAGE:
		for ally in BastionInfantry.bandages(c, u):
			d.target_ids.append(ally.unit_id)
	elif d.card_id == CardIds.ENEMY_PENITENT_STAMPEDE:
		var lane := PenitentRules.lane(c, u)
		d.warning_origin = u.cell
		d.warning_cells.assign(lane.area)
		d.warning_direction = lane.direction
	elif d.card_id == CardIds.ENEMY_RELIC_LANCE:
		d.warning_direction = int(u.enemy_state.runtime_state.get("direction", 0))
		d.warning_origin = u.cell
		d.warning_cells.assign(BattleHexCharge.trace(c, u, d.warning_direction, 6, u.cell, {"bonus": 3}).cells)
		if u.enemy_state.runtime_state.get("immediate", false):
			d.card_label += "（紧随骑士）"
	elif d.card_id == CardIds.ENEMY_SPECTRAL_RANK:
		plan.relic_destinations = SpectralKnightRules.formation(c, u)
		d.warning_origin = u.cell
		for point: Vector2i in plan.relic_destinations.values():
			d.target_cells.append(point)
			for cell in c.map_data.get_cells_in_range(point, 1):
				if not d.warning_cells.has(cell):
					d.warning_cells.append(cell)
	elif kind == EnemyIntentDeclaration.TargetKind.UNIT:
		# 刚选出的招式已有同一局面的候选集合。潜行解除后才公开时则重新查询。
		var targets := selected_targets
		if targets.is_empty():
			targets = BattlePlanningQueries.evaluate(c, func(): return EnemyMovePlanner.reachable(c, u, plan.move, EnemyMovementCosts.new(c, u, true, true)))
		var selected: Variant
		match d.card_id:
			CardIds.ENEMY_PENITENT_SENTENCE:
				selected = PenitentRules.grab_target(c, u, targets)
			CardIds.ENEMY_SPECTRAL_VOLLEY:
				selected = SpectralKnightRules.volley_target(c, u, targets)
			CardIds.ENEMY_GUARD_COVER:
				selected = FishFormationRules.cover_target(c, targets)
			CardIds.ENEMY_HUNTER_NET:
				selected = SunkenHuntCoordination.net_target(c, u, targets)
			CardIds.ENEMY_CHAMPION_CHARGE:
				selected = FishChampionRules.charge_target(c, u, targets, u.enemy_state.runtime_state.get("breakout", false))
			CardIds.ENEMY_LAKE_HEAL:
				selected = HighPriestRules.heal_target(targets)
			_:
				selected = EnemyTargetSelectionService.select(c, u, targets)
		if selected is BattleUnitState:
			d.target_ids = PackedInt64Array([selected.unit_id])
			if d.card_id == CardIds.ENEMY_ABYSS_CHARGE and plan.declarations.size() > 1:
				AbyssScaleRules.lock_turn(c, u, plan, selected)
	elif d.card_id in [CardIds.ENEMY_ANCHOR_CALL, CardIds.ENEMY_ANCHOR_RECALL]:
		SunkenHuntCoordination.publish(c, u, plan, d)
	elif d.card_id == CardIds.ENEMY_ABYSS_MAW:
		d.warning_origin = AbyssScaleRules.maw_center(c, u)
		d.warning_cells = c.map_data.get_cells_in_range(d.warning_origin, 3)
	elif d.card_id == CardIds.ENEMY_CHAMPION_CLEAVE:
		d.warning_origin = u.cell
		d.warning_cells = FishChampionRules.cleave(c, u)
	elif plan.move == u.enemy_state.curse_move:
		EnemyCurseRules.publish(c, u, d, plan.move)
	elif d.card_id in [CardIds.ENEMY_PRIEST_TIDE, CardIds.ENEMY_ABYSS_SINK]:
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
		if center != BattleHexGrid.INVALID_CELL:
			d.target_cells = [center]
			d.warning_origin = center
			d.warning_cells = c.map_data.get_cells_in_range(center, AbyssScaleRules.SINK_RADIUS if d.card_id == CardIds.ENEMY_ABYSS_SINK else 2)
	elif d.card_id == CardIds.ENEMY_LAKE_WAVE:
		d.warning_origin = u.cell
		var wave := HighPriestRules.wave_plan(c, u)
		d.warning_direction = wave.direction
		d.warning_cells = wave.area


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
	if d.card_id in CathedralMoves.WARNED:
		return CathedralMoves.warning(c, u, d)
	if d.card_id == CardIds.ENEMY_ANCHOR_RECALL:
		var arc := SunkenHuntCoordination.sweep(c, u, d.warning_direction)
		return {"owner": u, "center": u.cell, "cells": arc.area, "strong_cells": arc.outer, "tracking": true, "label": d.card_label}
	if d.card_id in [CardIds.ENEMY_ABYSS_CHARGE, CardIds.ENEMY_ABYSS_RETURN]:
		return AbyssScaleRules.charge_warning(c, u, d)
	if d.target_kind == EnemyIntentDeclaration.TargetKind.AREA and not d.warning_cells.is_empty():
		var fixed := {"owner": u, "center": d.warning_origin, "cells": d.warning_cells.duplicate(), "label": d.card_label, "tracking": false, "direct_hit": d.card_id == CardIds.ENEMY_ABYSS_SINK}
		if d.card_id in PhalanxAttackEffect.HAMMER:
			fixed.strong_cells = PhalanxAttackEffect.hammer_zone(c, u, d, d.warning_origin).inner
		elif d.card_id == CardIds.ENEMY_PHALANX_BRAKE:
			fixed.strong_cells = d.warning_path
		return fixed
	var named := locked_units(c, d)
	if named.is_empty():
		return {}
	# 点名者、实际撞击点和各档伤害区域分别记录。被拦截时锁标仍留在原目标身上。
	var target := named[0]
	var warning := {"owner": u, "center": target.cell, "target": target, "label": d.card_label,
		"tracking": true, "marker_only": false}
	match d.card_id:
		CardIds.ENEMY_SIEGE_BREACH, CardIds.ENEMY_SIEGE_EARTH, CardIds.ENEMY_SIEGE_HAND, CardIds.ENEMY_SIEGE_LEFT, CardIds.ENEMY_SIEGE_RIGHT:
			warning.cells = SiegeGeometry.sector(c, u, u.enemy_state.intent_plan.order, d.card_id)
		CardIds.ENEMY_SIEGE_FIRE, CardIds.ENEMY_SIEGE_FRAGMENT:
			warning.cells = c.map_data.get_cells_in_range(target.cell, 1)
		CardIds.ENEMY_SPECTRAL_CHARGE:
			var line := SpectralKnightRules.charge(c, u, target)
			warning.cells = line.cells
			warning.strong_cells = BattleHexCharge.center_hits(line)
		CardIds.ENEMY_PENITENT_RIDE:
			warning.cells = PenitentRoutes.preview(c, u, d, target)
		CardIds.ENEMY_ANCHOR_THROW:
			var line := SunkenHuntCoordination.trajectory(c, u, target)
			warning.center = line.impact
			warning.cells = line.area
		CardIds.ENEMY_CHAMPION_CHARGE:
			warning.cells = FishChampionRules.route(c, u, target).cells
		CardIds.ENEMY_PHALANX_PRESS:
			if d.warning_origin == BattleHexGrid.INVALID_CELL:
				warning.cells = PhalanxAttackEffect.forecast(c, u, target, d.card_id).area
			else:
				warning.cells = d.warning_cells
		CardIds.ENEMY_PHALANX_HAMMER, CardIds.ENEMY_PHALANX_DERAIL, CardIds.ENEMY_PHALANX_BRAKE:
			var zone := PhalanxAttackEffect.forecast(c, u, target, d.card_id)
			warning.cells = zone.area
			if zone.has("inner"):
				warning.strong_cells = zone.inner
		_:
			# 单体点名只保留目标标记，不能因范围恰好余一格而误判为单体。
			var marker: Array[Vector2i] = [target.cell]
			warning.cells = marker
			warning.marker_only = true
	return warning
