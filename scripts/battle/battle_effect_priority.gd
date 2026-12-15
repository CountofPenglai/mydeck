extends RefCounted
class_name BattleEffectPriority

## 同一触发时点内的默认顺序；阶段边界、正文步骤与死亡检查不靠提高优先级表达。
const DEPLOYMENT := 400
const BENEFIT := 300
const PENALTY := 200
const SURFACE := 100

static func before(a: BattleResolutionEntry, b: BattleResolutionEntry) -> bool:
	if a.priority != b.priority:
		return a.priority > b.priority
	if a.sort_name != b.sort_name:
		return str(a.sort_name) < str(b.sort_name)
	return a.order < b.order

static func for_hook(effect: Resource, method_name: String) -> int:
	var overrides: Variant = effect.get("trigger_priorities")
	if overrides is Dictionary and overrides.has(method_name):
		return int(overrides[method_name])
	var value: Variant = effect.get("effect_priority")
	return BENEFIT if value == null or int(value) == 0 else int(value)
