extends RefCounted
class_name EnemyIntentSchemeRules

# 通用方案只绑定行动类别、顺序与预算，不绑定卡牌或目标；权重为首版测试值。
const IDS := ["double_attack", "guard_attack", "buff_attack", "curse_attack", "heavy_guard", "all_out"]
const ROWS := [
	["连续进攻", [2, 2], [2, 2]], ["稳步进攻", [1, 2], [2, 2]],
	["强化进攻", [3, 2], [2, 2]], ["咒害压制", [4, 2], [2, 2]],
	["重击守备", [2, 1], [3, 1]], ["全力进攻", [2, -1], [4, 0]],
]

static func definitions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in range(IDS.size()):
		result.append({"id": StringName(IDS[i]), "label": ROWS[i][0], "categories": PackedInt32Array(ROWS[i][1]), "caps": PackedInt32Array(ROWS[i][2]), "weight": 10.0})
	return result

static func label(id: StringName) -> String:
	var specialized := ChapterOneIntentSchemeCatalog.find(id)
	if specialized != null:
		return specialized.label
	var index := IDS.find(String(id))
	return ROWS[index][0] if index >= 0 else "自由方案"

static func category_weight(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, occurrences: Dictionary = {}, spatial_summary: Dictionary = {}) -> float:
	return maxf(0.0, EnemyBehaviorRules.base_weight(u, d) + category_modifier(c, u, d.category, spatial_summary) \
		- 3.0 * int(occurrences.get(d.category, 0)))

static func category_modifier(c: BattleController, u: BattleUnitState, category: int, spatial_summary: Dictionary = {}) -> float:
	# 固定组合与自由类别使用同一套标签/状态/配置修正，不叠加旧 profile。
	return EnemyTendencyRules.intent_modifier(c, u, category, spatial_summary) + EnemyBehaviorStateService.modifier(u, category) \
		+ float(u.enemy_state.enemy_data.intent_category_modifiers.get(category, 0.0))
