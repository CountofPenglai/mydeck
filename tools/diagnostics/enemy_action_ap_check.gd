extends Node

## 验证真实AP、意图额度与行动栈边界；不以规划报价代替最终支付。
var failures := 0
var behavior := TacticalEnemyBehavior.new()

func _ready() -> void:
	for kind in [EnemyIntentAction.Kind.CARD, EnemyIntentAction.Kind.BASIC_ATTACK, EnemyIntentAction.Kind.MOVE]:
		_test_insufficient(kind)
		_test_stale_cost(kind)
		_test_queued_ap_loss(kind)
	_test_free_step()
	_test_plan_actual_ap()
	_test_zero_cost()
	_test_forced_steps()
	print("ENEMY_ACTION_AP: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _fixture() -> BattleController:
	var c := EnemyReworkFixture.create([&"bandit_blade"])
	var u := c.enemy_units[0]
	# 这里手工构造持牌者检查通用费用闸门。无手牌路径由 enemy_move_cycle_check 覆盖。
	u.enemy_state.enemy_data.moves.clear()
	c.player_units[0].set_hex_cell(Vector2i(4, 4), c.map_data)
	c.player_units.assign([c.player_units[0]])
	c.units.assign([u, c.player_units[0]])
	# 费用重验样例检查首次减免已用完时的两步移动。
	u.first_step_available = false
	c.config.base_move_cells_per_ap = 1
	c.config.agility_per_move_cell = 0
	u.hand.assign([CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)])
	var stun := StunStatus.new()
	stun.stacks = 3
	u.add_status(stun)
	return c

func _action(c: BattleController, kind: int) -> EnemyIntentAction:
	var action := EnemyIntentAction.new()
	action.kind = kind
	action.targets = [c.player_units[0]]
	if kind == EnemyIntentAction.Kind.CARD:
		action.card = c.enemy_units[0].hand[0]
	elif kind == EnemyIntentAction.Kind.MOVE:
		action.cell = Vector2i(1, 4)
		action.path = c.get_movement_path(c.enemy_units[0], action.cell)
	return action

func _snapshot(c: BattleController) -> Array:
	var u := c.enemy_units[0]
	return [u.current_ap, u.cell, u.hand.duplicate(), u.discard_pile.duplicate(), c.player_units[0].get_current_health(), c.player_units[0].get_armor_stacks(), c.rng.state, u.get_status("stun").stacks]

func _test_free_step() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	u.first_step_available = true
	u.current_ap = 0
	var move := EnemyIntentAction.new()
	move.kind = EnemyIntentAction.Kind.MOVE
	move.cell = Vector2i(2, 4)
	move.path = c.get_movement_path(u, move.cell)
	var costs := EnemyMovementCosts.new(c, u)
	_check(costs.get_ap_cost(move.cell) == 0 and u.first_step_available, "enemy free move forecast is read-only")
	_check(behavior._execute_action(c, u, move, 0) and u.cell == move.cell, "enemy can walk with zero AP")
	_check(not u.first_step_available and u.current_ap == 0, "opening and ending share one free step")


func _test_insufficient(kind: int) -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	var action := _action(c, kind)
	u.current_ap = 1
	action.ap_cost = 0 # 故意留下过期低报价。
	var before := _snapshot(c)
	_check(not behavior._execute_action(c, u, action), "insufficient real AP rejects action %d" % kind)
	_check(_snapshot(c) == before and not c.is_resolving_actions(), "rejected action has no effects or payment %d" % kind)

func _test_stale_cost(kind: int) -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	var action := _action(c, kind)
	action.ap_cost = 1
	var before := _snapshot(c)
	_check(not behavior._execute_action(c, u, action, 1), "live cost cannot exceed intent budget %d" % kind)
	_check(_snapshot(c) == before, "budget rejection preserves actual state %d" % kind)
	var cost := EnemyActionRules.current_cost(c, u, action)
	_check(cost == 2, "fixture has two AP action %d" % kind)
	_check(behavior._execute_action(c, u, action, 2), "sufficient real AP and budget allow action %d" % kind)
	_check(u.current_ap == 4 - cost and action.ap_cost == cost, "actual cost paid exactly once %d" % kind)
	_check(u.get_status("stun").stacks == 3, "paid actions leave stun for the next turn start %d" % kind)

func _test_queued_ap_loss(kind: int) -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	var action := _action(c, kind)
	var before := _snapshot(c)
	# 在一个真实行动帧内提交下一行动，再模拟其执行前AP被移除。
	c.push_action_frame(BattleActionFrame.create(func() -> void:
		c.internal_action_submission_depth += 1
		_check(behavior._execute_action(c, u, action, 2), "action accepted before queued AP loss %d" % kind)
		c.internal_action_submission_depth -= 1
		u.current_ap = 0
	))
	before[0] = 0
	_check(_snapshot(c) == before, "execution rechecks AP after enqueue and produces no effects %d" % kind)
	_check(not c.is_resolving_actions() and c.cards_in_flight.is_empty(), "rejected queued action closes its frame %d" % kind)

func _test_plan_actual_ap() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	u.hand.append(CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE))
	u.hand.append(CardRegistry.get_card(CardIds.ENEMY_PARRY))
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([2, 2]), 1, 1)
	p.opening_movement_started = true
	p.prepare_execution(4, true)
	u.enemy_state.intent_plan = p
	_check(EnemyIntentExecutor.choose_action(c, u, behavior).action_started and u.current_ap == 2, "first intent spends two actual AP")
	_check(EnemyIntentExecutor.choose_action(c, u, behavior).action_started and u.current_ap == 0, "second intent spends remaining actual AP")
	_check(not EnemyIntentExecutor.choose_action(c, u, behavior).action_started, "fallback cannot spend nonexistent AP")
	_check(u.hand.size() == 1 and u.hand[0].card_id == CardIds.ENEMY_PARRY, "unpayable fallback leaves card in hand")
	c = _fixture()
	u = c.enemy_units[0]
	p = EnemyIntentPlan.new()
	p.configure(PackedInt32Array([2, 2]), 1, 1)
	p.opening_movement_started = true
	p.prepare_execution(4, true)
	u.enemy_state.intent_plan = p
	u.current_ap = 1
	var before := _snapshot(c)
	_check(not EnemyIntentExecutor.choose_action(c, u, behavior).action_started and _snapshot(c) == before, "allocated budgets never replenish actual AP lost before execution")

func _test_zero_cost() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	var card := CardRegistry.get_card(CardIds.ENEMY_PARRY)
	card.ap_cost = 0
	u.hand.assign([card])
	u.current_ap = 0
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([1, -1]), -1, 1)
	p.opening_movement_started = true
	u.enemy_state.intent_plan = p
	_check(EnemyIntentExecutor.choose_action(c, u, behavior).action_started, "zero AP still allows a genuinely free action")
	_check(u.current_ap == 0 and u.get_armor_stacks() > 0 and not u.hand.has(card), "free action resolves without inventing AP")
	_check(u.get_status("stun").stacks == 3, "free action does not decay stun")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ENEMY_ACTION_AP: FAIL " + label)

func _test_forced_steps() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	u.current_ap = 0
	var before := _snapshot(c)
	var steps := [
		{"type": "card", "card": u.hand[0], "targets": [c.player_units[0]]},
		{"type": "basic_attack", "target_id": c.player_units[0].unit_id},
		{"type": "move", "cell": Vector2i(1, 4)},
	]
	for step in steps:
		_check(not behavior._execute_step(c, u, step), "preparatory step cannot bypass actual AP: " + step.type)
	_check(_snapshot(c) == before, "rejected preparatory steps leave all gameplay state unchanged")
