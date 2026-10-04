extends RefCounted
class_name EnemyDeclarationPlanner

# 保留既有调用入口，实际规划只由两层方案规划器负责，不再运行最高分或自动合并算法。
static func build(controller: BattleController, unit: BattleUnitState, round_number: int) -> EnemyIntentPlan:
	return EnemyIntentSchemePlanner.build(controller, unit, round_number)
