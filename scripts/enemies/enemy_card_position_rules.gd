extends RefCounted
class_name EnemyCardPositionRules

## 执行选点收益，与合法性分离；不抽随机、不改单位位置。
static func score(c: BattleController, u: BattleUnitState, card: CardData, targets: Array, choice: Dictionary, origin: Vector2i) -> float:
	if card.card_id == CardIds.ENEMY_ABYSS_HIDE:
		return AbyssScaleRules.hide_score(c, u, targets[0])
	if card.card_id == CardIds.ENEMY_LAKE_SPRING:
		return HighPriestRules.spring_score(c, u, targets[0])
	if card.card_id == CardIds.ENEMY_PRIEST_HEAL:
		return FishFormationRules.heal_score(targets[0])
	if card.card_id == CardIds.ENEMY_CHAMPION_CLEAVE:
		return 10.0 * FishChampionCleaveEffect.victims(c, u, origin, targets[0]).size()
	var destination: Vector2i = choice.get("landing_cell", origin)
	if card.card_id == CardIds.ENEMY_STILL_WATER_HIDE and targets.size() == 1 and targets[0] is Vector2i:
		destination = targets[0]
	if card.card_id in [CardIds.ENEMY_RETREAT_SHOT, CardIds.ENEMY_STILL_WATER_HIDE]:
		return minf(4.0, EnemyTendencyRules.nearest_distance(c, u, destination)) * 2.0 - EnemyOpeningMovementPlanner.landing_damage(c, u, destination) * 3.0 - c.map_data.get_distance(origin, destination) * 0.1
	if card.card_id in [CardIds.ENEMY_KRAKEN_AREA, CardIds.ENEMY_ANCHOR_SLAM] and targets.size() == 1:
		var result := 0.0
		for target in c.get_hostile_target_candidates(u):
			if c.map_data.get_distance(target.cell, targets[0]) <= 1:
				result += 10.0
		return result
	return -EnemyOpeningMovementPlanner.landing_damage(c, u, destination) * 3.0 if choice.has("landing_cell") else 0.0
