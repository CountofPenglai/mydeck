extends RefCounted
class_name EnemyIntentPresentation

# 战场摘要、详情和游侠选槽列表共享同一只读模型；不调用规划器或行动解析器。
const STATUS := {&"pending": "待执行", &"executing": "执行中", &"completed": "已完成", &"failed": "未能执行"}
const REASONS := {&"no_legal_action": "无可支付的合法行动", &"no_legal_target": "无合法目标", &"missing_card": "缺少指定牌", &"unpayable": "资源不足", &"submission_failed": "行动条件已变化", &"coordination_unmet": "协作条件未满足", &"wait": "观望"}

static func rows(p: EnemyIntentPlan) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if p == null:
		return result
	for i in range(p.primary_intents.size() + 1):
		var fallback := i == p.primary_intents.size()
		var d := p.fallback_declaration if fallback else (p.declarations[i] if i < p.declarations.size() else null)
		var group := p._find_fallback_execution_group() if fallback else p._find_primary_execution_group(i)
		var base := 2 if fallback else p.get_slot_cap(i)
		var reduction := p.fallback_ap_reduction if fallback else (p.primary_ap_reductions[i] if i < p.primary_ap_reductions.size() else 0)
		var status: StringName = d.status if d != null else &"pending"
		if p.is_finished() and status in [&"pending", &"executing"]:
			status = &"completed"
		var category := p.fallback_intent if fallback else p.primary_intents[i]
		result.append({"index": 0 if fallback else i, "fallback": fallback, "label": EnemyIntentCategory.get_label(category), "category": category,
			"base_cap": base, "cap": maxi(0, base - reduction), "allocated": group != null,
			"allocation": group.allocated_ap if group != null else 0, "remaining": group.remaining_ap if group != null else 0,
			"status": STATUS.get(status, "待执行"), "reason": REASONS.get(d.failure_reason, "行动条件未满足") if d != null and status == &"failed" else "",
			"target": "执行时选择", "declaration": d})
	return result

static func slot_text(row: Dictionary) -> String:
	var budget := "%d/%d AP" % [row.remaining, row.allocation] if row.allocated else "上限 %d AP" % row.cap
	if row.fallback and not row.allocated:
		budget = "最多 %d AP（取剩余）" % row.cap
	return "%s · %s · %s%s" % [row.label, budget, row.status, "：" + row.reason if not row.reason.is_empty() else ""]

static func compact(p: EnemyIntentPlan) -> String:
	if p == null or p.primary_intents.is_empty():
		return "无主动意图"
	if p.is_finished():
		return "意图已结束"
	var parts := PackedStringArray()
	for row in rows(p):
		var amount: int = row.remaining if row.allocated else row.cap
		parts.append("%s%s%d" % ["备" if row.fallback else "", row.label, amount])
	return " → ".join(parts)
