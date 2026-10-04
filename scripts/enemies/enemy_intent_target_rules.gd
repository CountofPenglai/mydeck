extends RefCounted
class_name EnemyIntentTargetRules

# 只验证公开承诺与前步实际结果；距离、存活和牌的目标权限仍由战斗目标校验负责。
static func matches(d: EnemyIntentDeclaration, targets: Array, plan: EnemyIntentPlan) -> bool:
	var ids := d.target_ids
	var cells := d.target_cells
	if d.target_source == EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL:
		if plan == null or d.inherit_slot < 0 or d.inherit_slot >= plan.declarations.size():
			return false
		var previous := plan.declarations[d.inherit_slot]
		if previous.completed_action_count == 0:
			return false
		# 来源与公开承诺取交集；前步实际目标不能替换已明确公布的单位/区域。
		if d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
			if d.target_kind == EnemyIntentDeclaration.TargetKind.UNIT and ids != previous.actual_target_ids:
				return false
			if d.target_kind == EnemyIntentDeclaration.TargetKind.AREA and cells != previous.actual_target_cells:
				return false
		ids = previous.actual_target_ids
		cells = previous.actual_target_cells
	elif d.target_visibility != EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
		return true
	if targets.is_empty():
		return false
	var found_ids := PackedInt64Array()
	var found_cells: Array[Vector2i] = []
	for target in targets:
		if target is BattleUnitState or target is BattleObjectState:
			found_ids.append(target.unit_id if target is BattleUnitState else target.object_id)
		elif target is Vector2i:
			found_cells.append(target)
	match d.target_kind:
		EnemyIntentDeclaration.TargetKind.UNIT:
			return not ids.is_empty() and found_ids == ids and found_cells.is_empty()
		EnemyIntentDeclaration.TargetKind.AREA:
			return not cells.is_empty() and found_cells == cells and found_ids.is_empty()
	return false
