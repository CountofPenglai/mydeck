extends RefCounted
class_name BattleThreat

## 单次绘制使用的公开快照。第一仇恨是实时查询，点名只读声明中的单位 ID。
var source: BattleUnitState
var first: Variant
var locks: Array[BattleUnitState] = []
var lost_lock := false
var fixed_area := false
var high_risk := false
var hidden := false
var wandering := false
var headline := ""
var steps: Array[Dictionary] = []


func _init(controller: BattleController, enemy: BattleUnitState) -> void:
	source = enemy
	first = EnemyTargetSelectionService.first_threat(controller, enemy)
	hidden = enemy.is_stealthed() and EnemyIntentPresentation.public_rows(enemy, true).is_empty()
	if hidden:
		headline = "潜行中"
		return
	var plan := enemy.enemy_state.intent_plan
	headline = EnemyIntentPresentation.compact(plan)
	wandering = plan != null and not plan.is_finished() and plan.move != null and plan.move.move_id == &"sprint_close"
	steps = EnemyIntentPresentation.public_rows(enemy, true)
	for row in steps:
		var d := row.declaration as EnemyIntentDeclaration
		if d != null and not d.high_risk_cells.is_empty():
			high_risk = true
			fixed_area = true
		if d == null or d.target_visibility != EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
			continue
		if d.target_kind == EnemyIntentDeclaration.TargetKind.AREA:
			if d.card_id == CardIds.ENEMY_ABYSS_MAW:
				first = AbyssScaleRules.maw_target(controller, enemy, d)
			fixed_area = fixed_area or not d.warning_cells.is_empty() or not d.target_cells.is_empty()
		elif d.target_kind == EnemyIntentDeclaration.TargetKind.UNIT:
			var targets := EnemyMoveWarning.locked_units(controller, d)
			lost_lock = lost_lock or targets.size() < d.target_ids.size()
			for target in targets:
				if not locks.has(target):
					locks.append(target)


func details() -> String:
	var lines := PackedStringArray(["%s · %s" % [source.get_display_name(), headline]])
	if first != null:
		lines.append("第一仇恨  " + first.get_display_name())
	if not locks.is_empty():
		var names := PackedStringArray()
		for target in locks:
			names.append(target.get_display_name())
		lines.append("点名  " + "、".join(names))
	if lost_lock:
		lines.append("点名目标已离场")
	if fixed_area:
		lines.append("高危区域内命中时强化，执行时索敌" if high_risk else "已锁定区域")
	for row in steps:
		lines.append(EnemyIntentPresentation.slot_text(row))
	return "\n".join(lines)
