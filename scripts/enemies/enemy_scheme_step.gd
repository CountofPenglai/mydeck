extends RefCounted
class_name EnemySchemeStep

## 约束牌种而非提前锁定实体。空card_id使用类别；category=-2为任意真实牌。
var card_id: StringName
var category: int = EnemyIntentCategory.Type.ATTACK
var budget: int = 2
var explicit_area: bool = false
var inherit_slot: int = -1

static func create(id: StringName, kind: int = 2, ap: int = 2, previous: int = -1, area: bool = false) -> EnemySchemeStep:
	var step := EnemySchemeStep.new()
	step.card_id = id
	step.category = kind
	step.budget = ap
	step.inherit_slot = previous
	step.explicit_area = area
	return step
