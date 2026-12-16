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
	elif plan.move == u.enemy_state.curse_move:
		EnemyCurseRules.publish(c, u, d, plan.move)
	elif d.card_id in [CardIds.ENEMY_PRIEST_TIDE, CardIds.ENEMY_ANCHOR_SLAM, CardIds.ENEMY_ABYSS_SINK]:
		var centers: Array = BattlePlanningQueries.evaluate(c, func(): return EnemyMovePlanner.reachable(c, u, plan.move, EnemyMovementCosts.new(c, u, false)))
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
			d.warning_cells = c.map_data.get_cells_in_range(center, 1)
	elif d.card_id == CardIds.ENEMY_LAKE_WAVE:
		d.warning_origin = u.cell
		d.warning_cells = HighPriestRules.wave_cells(c, u)
	elif d.card_id == CardIds.ENEMY_PHALANX_ECHO:
		d.warning_origin = u.cell
		d.warning_cells = PhalanxAttackEffect.rings(c.map_data, u.cell)


static func cells(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration) -> Dictionary:
	if d.target_kind == EnemyIntentDeclaration.TargetKind.AREA and not d.warning_cells.is_empty():
		return {"owner": u, "center": d.warning_origin, "cells": d.warning_cells.duplicate(), "label": d.card_label, "tracking": false}
	if d.target_kind == EnemyIntentDeclaration.TargetKind.UNIT and d.card_id in [CardIds.ENEMY_PENITENT_SENTENCE, CardIds.ENEMY_PHALANX_PRESS, CardIds.ENEMY_PHALANX_HAMMER, CardIds.ENEMY_ABYSS_CHARGE]:
		for target in c.units:
			if target.is_alive() and target.is_deployed and d.target_ids.has(target.unit_id):
				if d.card_id == CardIds.ENEMY_PENITENT_SENTENCE:
					return {"owner": u, "center": target.cell, "target": target, "cells": c.map_data.get_cells_in_range(target.cell, 1), "label": d.card_label, "tracking": true}
				var area: Array[Vector2i] = BattleHexCharge.towards(c, u, target, 6).cells if d.card_id == CardIds.ENEMY_ABYSS_CHARGE else PhalanxAttackEffect.aimed(c.map_data, u.cell, target.cell, d.card_id)
				return {"owner": u, "center": target.cell, "target": target, "cells": area, "label": d.card_label, "tracking": true}
	if d.target_kind == EnemyIntentDeclaration.TargetKind.UNIT and d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
		for target in c.units:
			if target.is_alive() and target.is_deployed and d.target_ids.has(target.unit_id):
				return {"owner": u, "center": target.cell, "target": target, "cells": [target.cell], "label": d.card_label, "tracking": true}
	return {}
