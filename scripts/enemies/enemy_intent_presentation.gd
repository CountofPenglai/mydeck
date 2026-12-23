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
		result.append({"move": p.move != null, "index": 0 if fallback else i, "fallback": fallback, "label": label, "category": category,
			"base_cap": base, "cap": maxi(0, base - reduction), "allocated": group != null,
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
		return "意图已结束" if p.is_finished() else p.move.label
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


## 头像、悬停和详情共用公开边界。潜行期间连追加行动和暂存的常规招式也不能展示。
static func public_rows(u: BattleUnitState, pending_only := false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if u.is_stealthed() or not has_turn(u):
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
		if not unit.is_deployed or not unit.is_alive() or unit.is_stealthed() or not has_turn(unit):
			continue
		for plan: EnemyIntentPlan in [unit.enemy_state.intent_plan, unit.enemy_state.regular_plan]:
			if plan != null and not plan.is_finished() and plan.order != null:
				result.append_array(SiegeOrders.warnings(c, unit, plan))
		for row in public_rows(unit, true):
			var d := row.declaration as EnemyIntentDeclaration
			if d == null or d.target_visibility != EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
				continue
			var warning := EnemyMoveWarning.cells(c, unit, d)
			if not warning.is_empty():
				result.append(warning)
			elif d.target_kind == EnemyIntentDeclaration.TargetKind.AREA:
				for center in d.target_cells:
					result.append({"owner": unit, "center": center, "cells": c.map_data.get_cells_in_range(center, 1), "label": d.card_label})
	return result
