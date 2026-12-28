extends RefCounted
class_name EnemyIntentPresentation

# 战场摘要、详情和游侠选槽列表共享同一只读模型；不调用规划器或行动解析器。
const STATUS := {&"pending": "待执行", &"executing": "执行中", &"completed": "已完成", &"failed": "未能执行"}
const REASONS := {&"no_legal_action": "无可支付的合法行动", &"no_legal_target": "无合法目标", &"missing_card": "缺少指定牌", &"unpayable": "资源不足", &"submission_failed": "行动条件已变化", &"coordination_unmet": "协作条件未满足", &"wait": "观望"}

static func rows(p: EnemyIntentPlan) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if p == null:
		return result
	for i in range(p.primary_intents.size() + int(p.move == null)):
		var fallback := i == p.primary_intents.size()
		var d := p.fallback_declaration if fallback else (p.declarations[i] if i < p.declarations.size() else null)
		var group := p._find_fallback_execution_group() if fallback else p._find_primary_execution_group(i)
		var base := 2 if fallback else p.get_slot_cap(i)
		var reduction := p.fallback_ap_reduction if fallback else (p.primary_ap_reductions[i] if i < p.primary_ap_reductions.size() else 0)
		var status: StringName = d.status if d != null else &"pending"
		if p.is_finished() and status in [&"pending", &"executing"]:
			status = &"completed"
		var category := p.fallback_intent if fallback else p.primary_intents[i]
		var label := d.card_label if d != null and d.mode == EnemyIntentDeclaration.Mode.CORE else EnemyIntentCategory.get_label(category)
		if d != null and d.any_card:
			label = "任意牌"
		# 疾跑追击、迫阵都在出牌前用普通步数逼近，卡牌本身没有移动标签。
		var approach := i == 0 and (p.sprint_followup or (p.move != null and p.move.move_id == &"paladin_press"))
		result.append({"move": p.move != null, "index": 0 if fallback else i, "fallback": fallback, "label": label, "category": category,
			"approach": approach, "base_cap": base, "cap": maxi(0, base - reduction), "allocated": group != null,
			"allocation": group.allocated_ap if group != null else 0, "remaining": group.remaining_ap if group != null else 0,
			"status": STATUS.get(status, "待执行"), "reason": REASONS.get(d.failure_reason, "行动条件未满足") if d != null and status == &"failed" else "",
			"target": "执行时选择", "declaration": d})
	return result

static func slot_text(row: Dictionary) -> String:
	var budget := "%d/%d AP" % [row.remaining, row.allocation] if row.allocated else "上限 %d AP" % row.cap
	if row.get("move", false):
		budget = "基础 %d AP" % row.cap
	if row.fallback and not row.allocated:
		budget = "最多 %d AP（取剩余）" % row.cap
	return "%s · %s · %s%s" % [row.label, budget, row.status, "：" + row.reason if not row.reason.is_empty() else ""]

static func compact(p: EnemyIntentPlan) -> String:
	if p != null and p.move != null:
		return "意图已结束" if p.is_finished() else p.get_headline()
	if p == null or p.primary_intents.is_empty():
		return "无主动意图"
	if p.is_finished():
		return "意图已结束"
	var parts := PackedStringArray()
	for row in rows(p):
		var amount: int = row.remaining if row.allocated else row.cap
		parts.append("%s%s%d" % ["备" if row.fallback else "", row.label, amount])
	return " → ".join(parts)

static func has_turn(u: BattleUnitState) -> bool:
	return u.faction == BattleUnitState.Faction.ENEMY and u.enemy_state != null \
		and u.enemy_state.enemy_data.archetype_id != &"triumph_statue"


## 普通走位与招式位移分开显示。未轮到该敌人时按其将开始的回合算，
## 轮到后按实耗更新。隐藏的计划不能从步数反推是否驻足。
static func movement(c: BattleController, u: BattleUnitState) -> int:
	if c == null or not has_turn(u) or u.is_stealthed():
		return -1
	var next_turn := c.current_unit != u
	var stun := u.get_status("stun") as StunStatus
	if next_turn and stun != null and stun.skip_turn == u.turn_serial + 1:
		return 0
	var state := u.enemy_state
	var allowance := 0
	for plan: EnemyIntentPlan in [state.intent_plan, state.regular_plan]:
		if plan == null or plan.is_finished():
			continue
		var move := plan.move
		# 起手与收尾共用同一份距离。失锚横扫恢复前后走位。
		var limit := -1
		if move != null and (plan.closing_started or (move.stand_after and not plan.anchor_sweep)):
			if plan.opening_movement_started or not (move.allow_opening or plan.anchor_sweep):
				continue
			limit = move.opening_limit
		var sprint := (plan.sprint_followup and not plan.sprint_attempted) or (move != null and move.move_id == &"sprint_close")
		var distance := c.movement_service.walk_allowance(c, u, next_turn, sprint)
		if limit >= 0:
			distance = mini(distance, limit)
		allowance = maxi(allowance, distance)
	return allowance


## 头像、悬停和详情共用公开边界。潜行期间连追加行动和暂存的常规招式也不能展示。
static func public_rows(u: BattleUnitState, pending_only := false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not has_turn(u):
		return result
	var feast := u.enemy_state.runtime_state.get("next_feast") as EnemyIntentPlan
	if feast != null:
		result.append_array(rows(feast))
	if u.is_stealthed():
		var hidden := u.enemy_state.intent_plan
		if hidden != null and not hidden.is_finished() and hidden.move != null and hidden.move.move_id == &"abyss_gluttony":
			result.append_array(rows(hidden))
		return result
	var oracle := u.get_status("oracle") as OracleStatus
	if oracle != null and oracle.warning != null and not oracle.attempted:
		result.append({"move": true, "index": 0, "fallback": false, "label": "虔信之业·" + oracle.warning.card_label,
			"category": EnemyIntentCategory.Type.CURSE, "base_cap": 0, "cap": 0, "allocated": false, "allocation": 0,
			"remaining": 0, "status": "下回合追加", "reason": "", "target": "执行时选择", "declaration": oracle.warning})
	for plan: EnemyIntentPlan in [u.enemy_state.intent_plan, u.enemy_state.regular_plan]:
		if plan == null or (pending_only and plan.is_finished()):
			continue
		for row in rows(plan):
			var d := row.declaration as EnemyIntentDeclaration
			if pending_only and d != null and d.status not in [&"pending", &"executing"]:
				continue
			# 追加神谕沿用触发时已公开的奇迹目标，执行状态仍取自这次施咒。
			if d != null and d.card_id == CardIds.ENEMY_GOD_ORACLE and oracle != null and oracle.warning != null:
				row.declaration = oracle.warning
			result.append(row)
	return result


## 预警只读公开声明。追加行动执行期间，常规招式原有的锁定区域、跟踪目标和军令仍保留。
static func area_warnings(c: BattleController) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for unit in c.enemy_units:
		if not unit.is_deployed or not unit.is_alive() or not has_turn(unit):
			continue
		if not unit.is_stealthed() and unit.enemy_state.runtime_state.has("hammer_cell"):
			var hammer: Vector2i = unit.enemy_state.runtime_state.hammer_cell
			result.append({"owner": unit, "center": hammer, "cells": PhalanxAttackEffect.return_lane(c.map_data, unit.cell, hammer), "label": "槌头回收", "tracking": true, "hammer": hammer})
		for plan: EnemyIntentPlan in [unit.enemy_state.intent_plan, unit.enemy_state.regular_plan]:
			if plan != null and not plan.is_finished() and plan.order != null and not unit.is_stealthed():
				for order_warning in SiegeOrders.warnings(c, unit, plan):
					order_warning.declaration = plan.declarations[0]
					result.append(order_warning)
		for row in public_rows(unit, true):
			var d := row.declaration as EnemyIntentDeclaration
			if d != null and not d.high_risk_cells.is_empty():
				result.append({"owner": unit, "center": d.high_risk_center, "cells": d.high_risk_cells.duplicate(),
					"label": d.card_label + "·高危区域", "tracking": false, "high_risk": true, "declaration": d})
			if d == null or d.target_visibility != EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
				continue
			if d.card_id == CardIds.ENEMY_LAKE_BLESS:
				for ally in HighPriestRules.wet_allies(c, unit):
					result.append({"owner": unit, "center": ally.cell, "cells": c.map_data.get_cells_in_range(ally.cell, LakeBlessEffect.RADIUS), "label": d.card_label, "tracking": true, "declaration": d})
				continue
			if d.card_id == CardIds.ENEMY_CHAMPION_CHARGE and WarriorStanceService.has_stance(unit):
				var named := EnemyMoveWarning.locked_units(c, d)
				if not named.is_empty():
					var end: Vector2i = FishChampionRules.route(c, unit, named[0]).path.back()
					result.append({"owner": unit, "center": end, "cells": c.map_data.get_cells_in_range(end, 2), "label": "回旋斩", "tracking": true, "conditional": true, "card_id": CardIds.ENEMY_CHAMPION_THRUST})
			var warning := EnemyMoveWarning.cells(c, unit, d)
			if not warning.is_empty():
				warning.declaration = d
				result.append(warning)
			elif d.target_kind == EnemyIntentDeclaration.TargetKind.AREA:
				for center in d.target_cells:
					result.append({"owner": unit, "center": center, "cells": c.map_data.get_cells_in_range(center, 1), "label": d.card_label, "declaration": d})
	return result
