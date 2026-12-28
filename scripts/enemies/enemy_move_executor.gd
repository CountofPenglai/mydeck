extends RefCounted
class_name EnemyMoveExecutor

## 每次只提交一个独立行动。下一次调用由控制器的 after_settlement 屏障触发，
## 此时上一张牌的派生效果和死亡检查均已完成，才能重新判断后续步骤。
static func choose(c: BattleController, u: BattleUnitState, behavior: TacticalEnemyBehavior) -> Dictionary:
	var plan := u.enemy_state.intent_plan
	EnemyIntentExecutor.complete_pending(u)
	if plan.is_finished():
		return {"action_started": false}
	EnemyIntentExecutor.begin_turn(u)
	# 公布疾跑后先付移动费用。下一次决策只按剩余 AP 和当前位置检查攻击，不能补交或赊欠。
	if plan.sprint_followup and not plan.sprint_attempted:
		plan.sprint_attempted = true
		if c.dash(u):
			return {"action_started": true}
	if not plan.opening_movement_started:
		plan.opening_movement_started = true
		if plan.move.move_id == &"paladin_press":
			var target := CathedralMoves.press(c, u, false).target as BattleUnitState
			plan.press_target = target.unit_id if target != null else -1
		var opening := BattlePlanningQueries.evaluate(c, func() -> EnemyIntentAction:
			return EnemyMovePosition.opening(c, u, plan.move)) as EnemyIntentAction
		if opening != null and behavior._execute_action(c, u, opening):
			return {"action_started": true}
	while plan.move_step < plan.declarations.size():
		if plan.move.move_id == &"siege_execution" and plan.move_step == 1 and not plan.order.passed_to_guard:
			plan.order.passed_to_guard = true
			if c.current_turn_index >= 0 and c.current_turn_index + 1 < c.turn_order.size():
				var next := c.turn_order[c.current_turn_index + 1]
				if SiegeOrders.member(next) and next.enemy_state.enemy_data.archetype_id == SiegeOrders.S and next.is_alive():
					return {"action_started": false, "handoff": true}
		var step := plan.declarations[plan.move_step]
		var action := BattlePlanningQueries.evaluate(c, func(): return _select_action(c, u, step)) as EnemyIntentAction
		if action == null:
			_fail_step(plan, step, &"no_legal_target")
			continue
		# 设置本次唯一授权，不用向手牌塞一张临时牌。基本费用受步骤预算限制，额外费用只看真实 AP。
		plan.pending_action = action
		plan.pending_declaration = step
		step.status = &"executing"
		if not EnemyActionRules.prepare(c, u, action):
			_fail_step(plan, step, &"unpayable")
			continue
		if behavior._execute_action(c, u, action):
			return {"action_started": true}
		_fail_step(plan, step, &"submission_failed")
	plan.paladin_marks.clear()
	if not plan.closing_started and (not plan.move.stand_after or plan.anchor_sweep):
		plan.closing_started = true
		var closing := EnemyMovePosition.reposition(c, u)
		if closing != null and behavior._execute_action(c, u, closing):
			return {"action_started": true}
	plan.finish()
	return {"action_started": false}


static func _select_action(c: BattleController, u: BattleUnitState, step: EnemyIntentDeclaration) -> EnemyIntentAction:
	# 锁路线的冲锋不能在被推走后重新选方向，未发动仍保留施咒次数。
	if step.card_id in [CardIds.ENEMY_RELIC_LANCE, CardIds.ENEMY_GOD_FALL, CardIds.CURSE_INDUSTRY_ASCENSION, CardIds.ENEMY_PENITENT_RIDE, CardIds.ENEMY_PENITENT_STAMPEDE] and step.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT and step.warning_origin != u.cell:
		return null
	if step.card_id in [CardIds.ENEMY_ABYSS_BITE, CardIds.ENEMY_ABYSS_RETURN, CardIds.ENEMY_CHAMPION_THRUST]:
		var current := u.enemy_state.intent_plan
		if current.followup_cancelled or current.declarations[current.move_step - 1].completed_action_count == 0:
			return null
	if u.enemy_state.intent_plan.move.move_id in [&"phalanx_echo", &"phalanx_crack"] and u.enemy_state.intent_plan.move_step > 0 and u.enemy_state.intent_plan.declarations[0].completed_action_count == 0:
		return null
	if not EnemyMoveAuthority.available(u, step.card_id):
		return null
	if step.card_id == CardIds.ENEMY_SPECTRAL_ORDER and SpectralRelics.recipient(c, u) == null:
		return null
	var card := CardRegistry.get_card(step.card_id)
	var actions: Array[EnemyIntentAction] = []
	var plan := u.enemy_state.intent_plan
	var choices := EnemyMovePosition.opening_options(c, u, plan.move, card, u.cell, step) if plan.move_step == 0 else EnemyMovePosition.options(c, u, card, u.cell, step)
	# 潜行中尚未公开中心时，同样按甲板覆盖和直接命中选点。已公开的中心不重新选。
	if step.card_id == CardIds.ENEMY_ABYSS_SINK and step.target_visibility != EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
		var center := AbyssScaleRules.sink_center(c, u, choices.map(func(option): return option.targets[0]))
		choices = choices.filter(func(option): return option.targets[0] == center)
	for choice in choices:
		var action := EnemyIntentAction.new()
		action.card = card
		action.targets = choice.targets
		action.play_context = choice.context
		action.score = EnemyCardPositionRules.score(c, u, card, action.targets, action.play_context, u.cell)
		actions.append(action)
	return EnemyTargetSelectionService.select_action(c, u, actions)


static func _fail_step(plan: EnemyIntentPlan, step: EnemyIntentDeclaration, reason: StringName) -> void:
	step.status = &"failed"
	step.failure_reason = reason
	plan.pending_action = null
	plan.pending_declaration = null
	plan.move_step += 1
