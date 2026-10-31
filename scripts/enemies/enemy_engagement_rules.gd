extends RefCounted
class_name EnemyEngagementRules

## 脱离交战距离时的接敌偏好，只选择开场移动；不改写已声明意图或赠送AP。
## 无攻击机会时允许让出部分防御预算，避免每回合原地叠甲／观望。
const MAX_APPROACH_AP := 2
const GAP_GAIN := 8.0
const AP_PENALTY := 1.5
const HAZARD_PENALTY := 3.0

static func enabled(u: BattleUnitState, plan: EnemyIntentPlan, distance: int) -> bool:
	if u.current_ap <= 0 or distance == 999 or distance <= maxi(1, u.get_attack_range()):
		return false
	if EnemyTendencyRules.distance_style(u) == &"ranged" and EnemyTendencyRules.tags(u).has("ranged_hold"):
		return false # 明确的据守型保留其阵地选择规则。
	for d in plan.declarations + [plan.fallback_declaration]:
		if d != null and d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
			return false # 公开承诺继续由原方案评分，不能因接敌改走向另一目标。
	return true

static func choose(c: BattleController, u: BattleUnitState, cells: Array[Vector2i], cost_at: Callable, distance_at: Callable) -> Dictionary:
	var preferred := maxi(1, u.get_attack_range())
	var gap := maxi(0, int(distance_at.call(u.cell)) - preferred)
	var best := {}
	var best_score := 0.0
	for cell in cells:
		var cost := int(cost_at.call(cell))
		if cell == u.cell or cost < 0 or cost > mini(MAX_APPROACH_AP, u.current_ap) or not BattlePathfinder.can_land(c, u, cell):
			continue
		# 到达射程后不再奖励贴近；同样能接敌时，远程会停在较外侧。
		var distance := int(distance_at.call(cell))
		var gain := gap - maxi(0, distance - preferred)
		if gain <= 0:
			continue
		var score := gain * GAP_GAIN - cost * AP_PENALTY - EnemyOpeningMovementPlanner.landing_damage(c, u, cell) * HAZARD_PENALTY
		if EnemyTendencyRules.distance_style(u) == &"ranged":
			score -= 3.0 * maxi(0, preferred - distance)
		if score > best_score:
			best = {"cell": cell, "cost": cost, "score": score}
			best_score = score
	return best
