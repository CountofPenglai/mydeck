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
var movement := -1
var headline := ""
var steps: Array[Dictionary] = []


func _init(controller: BattleController, enemy: BattleUnitState, damage_cache: Dictionary = {}) -> void:
	source = enemy
	movement = EnemyIntentPresentation.movement(controller, enemy)
	first = EnemyTargetSelectionService.first_threat(controller, enemy)
	steps = EnemyIntentPresentation.public_rows(enemy, true)
	hidden = enemy.is_stealthed() and steps.is_empty()
	if hidden:
		headline = "潜行中"
		return
	var plan := enemy.enemy_state.intent_plan
	headline = EnemyIntentPresentation.compact(plan)
	wandering = plan != null and not plan.is_finished() and plan.move != null and plan.move.move_id == &"sprint_close"
	for row in steps:
		var d := row.declaration as EnemyIntentDeclaration
		decorate_step(row, controller, enemy, first, damage_cache)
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


## 头顶、行动栏和详情页只标识已经公开的牌面，绝不从敌人手牌猜测普通意图。
static func decorate_step(row: Dictionary, controller: BattleController, enemy: BattleUnitState, target: Variant, damage_cache: Dictionary = {}) -> void:
	var d := row.declaration as EnemyIntentDeclaration
	row.motion = &"path" if row.get("approach", false) else &""
	if d != null and d.mode == EnemyIntentDeclaration.Mode.CORE and not d.any_card and not d.card_id.is_empty():
		var kind := CardRegistry.movement_kind(d.card_id)
		if kind != &"":
			row.motion = kind
	row.damage = Vector2i.ZERO
	row.estimate = d == null or d.mode == EnemyIntentDeclaration.Mode.NORMAL
	if controller == null or row.category not in [EnemyIntentCategory.Type.ATTACK, EnemyIntentCategory.Type.HARVEST]:
		return
	if d != null and (d.any_card or d.mode == EnemyIntentDeclaration.Mode.WAIT or d.status not in [&"pending", &"executing"]):
		return
	var key: Object = d if d != null else enemy
	if not damage_cache.has(key):
		damage_cache[key] = BattleWarningDamage.intent(controller, enemy, d, target)
	row.damage = damage_cache[key]


func details() -> String:
	var lines := PackedStringArray(["%s · %s" % [source.get_display_name(), headline]])
	if movement >= 0:
		lines.append("可移动 %d 格（普通地面，不含招式位移）" % movement)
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
		var line := EnemyIntentPresentation.slot_text(row)
		if row.motion != &"":
			line += " · 冲锋" if row.motion == &"charge" else " · 附带位移"
		var damage: Vector2i = row.damage
		if damage.x > 0:
			line += " · 武器参考 %d" % damage.x if row.estimate else " · 伤害 %d" % damage.x
			if damage.y > 0:
				line += " · 次伤 %d" % damage.y
		lines.append(line)
	return "\n".join(lines)
