extends RefCounted
class_name EnemyOpeningMovementPlanner

# 执行回合才评分可达落点，返回一次付费基础移动；不支付 AP，也不锁定后续攻击目标。
# 当前只参考首个声明的费用／射程及简单距离倾向，尚未模拟固定组合中的冲锋或回撤。

static func choose(controller: BattleController, unit: BattleUnitState, plan: EnemyIntentPlan) -> EnemyIntentAction:
	if not unit.can_start_voluntary_movement() or not unit.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": controller}):
		return null
	var reserve := 0
	var desired_range := unit.get_attack_range()
	# 为首个实际行动保留费用，而非给所有敌人预设相同的移动额度。
	for declaration in plan.declarations:
		if declaration.mode == EnemyIntentDeclaration.Mode.WAIT or declaration.planned_action_count == 0:
			continue
		if declaration.mode == EnemyIntentDeclaration.Mode.CORE:
			# 只读取费用与射程来评价移动收益，不调用核心解析器提前判定失败。
			for card in unit.hand:
				if card != null and card.intent_card_key == declaration.card_key:
					reserve = controller.get_card_ap_cost(unit, card)
					if card.target_type == CardEnums.TargetType.SINGLE:
						desired_range = card.card_range if card.override_range else maxi(1, unit.get_attack_range() + card.range_modifier)
					break
		else:
			reserve = controller.config.basic_attack_ap_cost
		break
	var budget := maxi(0, unit.current_ap - reserve)
	if budget <= 0:
		return null
	var keep_distance := EnemyTendencyRules.tags(unit).has("keep_distance")
	var best_cell := unit.cell
	# 原地作为基线；只有收益超过原地且抵扣移动成本后更优，才选择移动。
	var best_score := _score(controller, unit, unit.cell, desired_range, keep_distance)
	var best_cost := 0
	for cell in controller.get_reachable_cells_for_ap(unit, budget):
		if cell == unit.cell:
			continue
		var path := controller.get_movement_path(unit, cell)
		var cost := unit.get_move_ap_cost(controller._get_path_movement_cost(unit, path), controller.config)
		var score := _score(controller, unit, cell, desired_range, keep_distance) - float(cost) * 1.5
		if score > best_score:
			best_score = score
			best_cell = cell
			best_cost = cost
	if best_cell == unit.cell:
		return null
	var action := EnemyIntentAction.new()
	action.kind = EnemyIntentAction.Kind.MOVE
	action.label = "开场移动"
	action.cell = best_cell
	action.ap_cost = best_cost
	return action


static func _score(controller: BattleController, unit: BattleUnitState, cell: Vector2i, desired_range: int, keep_distance: bool) -> float:
	var distance := EnemyTendencyRules.nearest_distance(controller, unit, cell)
	if distance == 999:
		return 0.0
	var range_value := maxi(1, desired_range)
	var score := -4.0 * maxi(0, distance - range_value)
	if keep_distance:
		score -= 5.0 * maxi(0, mini(range_value, 3) - distance)
	if EnemyTendencyRules.tags(unit).has("defensive") and distance <= 1:
		score -= 2.0
	return score
