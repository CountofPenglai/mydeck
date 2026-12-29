extends Node

## 验证真实AP、意图额度与行动栈边界；不以规划报价代替最终支付。
var failures := 0
var behavior := TacticalEnemyBehavior.new()

func _ready() -> void:
	for kind in [EnemyIntentAction.Kind.CARD, EnemyIntentAction.Kind.BASIC_ATTACK, EnemyIntentAction.Kind.MOVE]:
		_test_insufficient(kind)
		_test_stale_cost(kind)
		_test_queued_ap_loss(kind)
	_test_shared_walk_budget()
	_test_player_walk_and_dash()
	_test_interrupted_walk()
	_test_plan_actual_ap()
	_test_zero_cost()
	_test_forced_steps()
	_test_opening_sprint()
	_test_control()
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
	# 速度 2、已走 1 格。再走两格需要支付疾跑，速度 1 时疾跑向下取整为 0。
	c.config = c.config.duplicate() as BattleConfig
	c.config.base_movement = 2
	c.config.agility_per_move_cell = 0
	u.movement_spent = 1
	u.hand.assign([CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)])
	var stun := StunStatus.new()
	u.enemy_state.enemy_data.stun_resistance = 4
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

func _test_shared_walk_budget() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	u.movement_spent = 0
	u.current_ap = 0
	var move := EnemyIntentAction.new()
	move.kind = EnemyIntentAction.Kind.MOVE
	move.cell = Vector2i(2, 4)
	move.path = c.get_movement_path(u, move.cell)
	var costs := EnemyMovementCosts.new(c, u)
	_check(costs.get_ap_cost(move.cell) == 0 and u.movement_spent == 0, "enemy free move forecast is read-only")
	_check(behavior._execute_action(c, u, move, 0) and u.cell == move.cell, "enemy can walk with zero AP")
	_check(u.movement_spent == 1 and u.current_ap == 0, "opening and ending share the same movement pool")


func _test_player_walk_and_dash() -> void:
	var c := EnemyReworkFixture.create([&"bandit_blade"])
	var u := c.player_units[0]
	c.current_unit = u
	u.start_turn(c.config)
	for agility in [0, 2, 3, 5, 6, 11]:
		var value := u.get_move_distance(c.config, agility - u.get_agility())
		_check(value == 2 + floori(agility / 3.0), "agility breakpoint %d" % agility)
	var speed := u.get_move_distance(c.config)
	var charge := ChargeCardEffect.new()
	var start := u.cell
	var ap := u.current_ap
	_check(c.move_unit_to_cell(u, start + Vector2i.RIGHT) and c.move_unit_to_cell(u, start), "can walk in segments")
	_check(u.remaining_movement(c.config) == speed - 2 and u.current_ap == ap, "segments share distance without AP")
	_check(not c.move_unit_to_cell(u, start + Vector2i.DOWN * (speed - 1)) and u.current_ap == ap and u.dash_distance == 0, "far click cannot buy a dash")
	_check(c.dash(u) and u.remaining_movement(c.config) == speed - 2 + floori(speed * .5), "dash adds half of base speed, rounded down")
	_check(not c.dash(u) and u.current_ap == ap - 2, "dash once")
	_check(charge.modify_effective_range(u, "", 0) == 4, "charge ignores spent distance and dash")
	_check(c.apply_card_path_movement_to_cell(u, start + Vector2i.RIGHT, 1) and u.movement_spent == 2, "card movement has its own budget")
	_check(c.force_move_toward(u, start, 1) == 1 and u.movement_spent == 2, "forced movement has its own budget")
	u.start_turn(c.config)
	_check(u.remaining_movement(c.config) == speed and u.dash_distance == 0, "own turn restores distance and dash")
	var freeze := RangerMoveSurchargeStatus.new()
	u.add_status(freeze)
	u.current_ap = 2
	_check(not c.dash(u) and freeze.stacks == 1 and u.current_ap == 2, "insufficient AP preserves surcharge")
	u.current_ap = 3
	_check(c.dash(u) and u.current_ap == 0 and freeze.stacks == 0, "surcharge consumed only on paid dash")
	u.start_turn(c.config)
	var discount := NextMoveApDiscountStatus.new()
	discount.discount_amount = 2
	u.add_status(discount)
	u.current_ap = 0
	_check(c.dash(u) and not c.dash(u) and u.current_ap == 0 and discount.stacks == 0, "free dash still uses its one opportunity")
	c.config = c.config.duplicate() as BattleConfig
	c.config.base_movement = 4
	c.config.agility_per_move_cell = 0
	u.start_turn(c.config)
	speed = u.get_move_distance(c.config)
	u.movement_spent = speed
	u.add_status(CrippleStatus.new())
	var slowed := u.get_move_distance(c.config)
	_check(slowed == 2 and c.dash(u) and u.remaining_movement(c.config) == 1, "slowing after walking cannot borrow from a new dash")
	u.remove_status("cripple")
	_check(u.remaining_movement(c.config) == 1, "recovering speed does not refund walked distance")


func _test_interrupted_walk() -> void:
	var c := EnemyReworkFixture.create([&"bandit_blade"])
	var guard := c.enemy_units[0]
	var u := c.player_units[0]
	c.current_unit = u
	u.start_turn(c.config)
	u.set_hex_cell(guard.cell + Vector2i.RIGHT, c.map_data)
	guard.add_status(OpportunityStatus.new())
	var start := u.cell
	_check(c.move_unit_to_cell(u, start + Vector2i.RIGHT), "opportunity movement starts")
	_check(u.cell == start and u.movement_spent == 0, "interrupted before stepping spends no distance")
	# 进入触发区后被拉到中心，牵引不消耗普通移动距离。
	guard.trap_limit_modifier = 1
	var first := start + Vector2i.RIGHT
	var wire := c.trap_controller.place_movement_trap(guard, first + Vector2i.RIGHT, BattleObjectDefinition.Kind.SNARE_TRAP)
	_check(wire != null and c.move_unit_to_cell(u, first + Vector2i.RIGHT), "walk crosses a wire")
	_check(u.cell == first + Vector2i.RIGHT and u.has_status("ranger_rooted") and u.movement_spent == 1, "trap charges only completed steps")
	_check(not c.can_dash(u) and c.get_movement_costs(u).is_empty(), "root blocks walking and dashing")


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


func _test_opening_sprint() -> void:
	for ap in [4, 3]:
		var c := EnemyReworkFixture.create([&"gray_shield_guard"], 2)
		var u := c.current_unit
		var t := c.player_units[0]
		t.set_hex_cell(Vector2i(8, 4), c.map_data)
		c._lock_enemy_intent(u)
		var plan := u.enemy_state.intent_plan
		_check(plan.sprint_followup and plan.get_headline().begins_with("疾跑＋一刀"), "declare follow-up only on configured moves")
		u.current_ap = ap
		var hp := t.get_current_health()
		var predicted := EnemyIntentPresentation.movement(c, u)
		_check(behavior.choose_action({"controller": c}, u).action_started and u.current_ap == ap - 2 and u.dash_distance > 0, "dash spends first")
		_check(predicted == u.walk_range(c.config) and predicted == EnemyIntentPresentation.movement(c, u), "dash paid once matches preview")
		for i in 4:
			if not behavior.choose_action({"controller": c}, u).action_started:
				break
		_check((t.get_current_health() < hp) == (ap == 4), "recheck AP after dash")
	var c := EnemyReworkFixture.create([&"gray_shield_guard"], 2)
	var u := c.current_unit
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(11, 4), c.map_data)
	c._lock_enemy_intent(u)
	_check(u.enemy_state.intent_plan.move.move_id == &"sprint_close", "too far for dash attack")
	t.set_hex_cell(Vector2i(8, 4), c.map_data)
	var hp := t.get_current_health()
	for i in 3:
		if not behavior.choose_action({"controller": c}, u).action_started:
			break
	_check(u.cell_distance_to(t) == 1 and t.get_current_health() == hp and u.current_ap == 2, "sprint close never adds a strike")


func _test_control() -> void:
	var c := EnemyReworkFixture.create([&"bandit_blade"])
	var u := c.player_units[0]
	c.current_unit = u
	var stun := StunStatus.new()
	stun.stacks = 3
	u.add_status(stun)
	u.start_turn(c.config)
	_check(StunStatus.progress(u) == "3/4" and u.current_ap == u.get_max_ap(c.config), "partial stun survives without AP loss")
	u.add_status(StunStatus.new())
	u.add_status(StunStatus.new())
	_check(u.get_status("stun").stacks == 0 and not StunStatus.consume_skip(u), "pending stun does not refresh or cancel current turn")
	u.start_turn(c.config)
	_check(StunStatus.consume_skip(u) and not StunStatus.consume_skip(u), "exactly one skipped phase")
	var distance := u.get_move_distance(c.config)
	u.add_status(SlowStatus.new(1))
	_check(u.get_move_distance(c.config) == distance - 1, "slow reduces distance")
	u.grant_dash(c.config)
	u.add_status(SlowStatus.new(5))
	_check(u.get_move_distance(c.config) == 1 and u.dash_distance == floori((distance - 1) * .5), "slow floor and purchased sprint")
	u.get_status("slow").on_turn_end(u)
	_check(u.get_status("slow").stacks == 5, "lose one slow at end of turn")
