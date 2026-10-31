extends RefCounted
class_name EnemySchemeDefinition

## 数据化方案只定义承诺、预算和权重规则；证明、执行、表现分别读取它。
var scheme_id: StringName
var label: String
var steps: Array[EnemySchemeStep] = []
var base_weight: float = 10.0
var weight_rule_ids: PackedStringArray = []

func to_dict() -> Dictionary:
	var categories := PackedInt32Array()
	var caps := PackedInt32Array()
	for step in steps:
		categories.append(step.category)
		caps.append(step.budget)
	return {"id": scheme_id, "label": label, "categories": categories, "caps": caps, "weight": base_weight, "definition": self}
