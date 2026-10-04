extends Node

# 通用意图契约诊断：真实预算、目标承诺与动态选牌，不以源码字符串代替行为。
var failures := 0

class ResourceDrain extends CardEffect:
	var following: CardData
	func play(context: Dictionary = {}, _targets: Array = []) -> void:
		var c := context.controller as BattleController
		var u := context.user as BattleUnitState
		c.push_action_frame(BattleActionFrame.create(func():
			c.push_action_frame(BattleActionFrame.create(func():
				u.current_ap = 0
				following.ap_cost = 3))))

class RefusedPayment extends CardEffect:
	func pay_play_cost(context: Dictionary = {}) -> bool:
		(context.controller as BattleController).rng.randi()
		return false

func _ready() -> void:
	_test_budgets()
	_test_targets()
	_test_generic_actions()
	_test_zero_cost_execution()
	_test_descendant_resource_change()
	print("ENEMY_GENERIC_INTENTS_DIAG: completed; failures=%d" % failures)
	get_tree().quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _test_budgets() -> void:
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([2, 2]), 1, 1)
	p.prepare_execution(4)
	check(p.execution_groups.size() == 2, "same category stays in two independent pools")
	if not p.has_method("configure_scheme"):
		check(false, "configurable budgets required")
		return
	p.call("configure_scheme", PackedInt32Array([2, 1]), PackedInt32Array([3, 1]), 2, 1, &"heavy")
	p.prepare_execution(3)
	check(p.primary_allocations == PackedInt32Array([3, 0]), "3+1 with actual AP 3 allocates 3+0")
	p.complete_current_group()
	check(p.get_current_budget() == 0, "first failure cannot fund next primary")
	p.complete_current_group()
	check(p.get_current_budget() == 2, "fallback receives at most two returned AP")
	p.call("configure_scheme", PackedInt32Array([2, -1]), PackedInt32Array([4, 0]), 2, 1, &"all_out")
	check(p.reduce_public_intent_budget(1, false, 1, 4) == 0, "zero cap cannot be stolen")
	check(p.reduce_public_intent_budget(0, false, 1, 4) == 1, "four AP slot can be reduced")
	p.prepare_execution(4)
	check(p.primary_allocations == PackedInt32Array([3, 0]), "theft reduces total and cap exactly once")
	p.call("configure_scheme", PackedInt32Array([2, 2, 1]), PackedInt32Array([2, 2, 2]), 2, 1, &"")
	p.prepare_execution(5)
	check(p.primary_allocations == PackedInt32Array([2, 2, 1]), "extra slot allocated in order")
	p.call("configure_scheme", PackedInt32Array([2, 2]), PackedInt32Array([4]), 2, 1, &"bad")
	check(p.is_finished(), "invalid cap shape safely refuses plan")

func _test_descendant_resource_change() -> void:
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.enemies = [ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 424)]
	var c := BattleController.new()
	c.setup(s)
	var u: BattleUnitState = c.enemy_units[0]
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = u
	u.current_ap = 4
	var setup := CardData.new()
	setup.card_id = &"drain_setup"
	setup.target_type = CardEnums.TargetType.NONE
	setup.ap_cost = 1
	var follow := setup.duplicate(true) as CardData
	follow.card_id = &"paid_follow"
	var free := follow.duplicate(true) as CardData
	free.card_id = &"free_follow"
	free.ap_cost = 0
	var effect := ResourceDrain.new()
	effect.following = follow
	setup.effect = effect
	var entries: Array[EnemyCardPoolEntry] = []
	for card in [setup, follow, free]:
		var entry := EnemyCardPoolEntry.new()
		entry.card = card
		var rating := EnemyCardIntentRating.new()
		rating.category = 3 if card == setup else 1
		entry.intent_ratings = [rating]
		entries.append(entry)
	u.enemy_state.enemy_data.deck_rule.tactical_entries = entries
	u.hand = [setup, follow, free]
	var p := u.enemy_state.intent_plan
	p.configure(PackedInt32Array([3, 1]), -1, 1)
	p.opening_movement_started = true
	p.declarations[0].planned_action_count = 1
	var behavior := u.enemy_state.enemy_data.behavior as TacticalEnemyBehavior
	var first := behavior.choose_action({"controller": c}, u)
	check(first.action_started and u.current_ap == 0 and follow.ap_cost == 3, "nested descendants settle AP drain and fee increase")
	check(p.execution_groups[1].remaining_ap == 2, "later public budget remains despite AP drain")
	var second := behavior.choose_action({"controller": c}, u)
	check(second.action_started and u.hand.has(follow) and not u.hand.has(free), "execution rechecks actual AP/fee and selects same-category free alternative")
	var refused := CardData.new()
	refused.card_id = &"refused_payment"
	refused.target_type = CardEnums.TargetType.NONE
	refused.ap_cost = 1
	refused.effect = RefusedPayment.new()
	u.hand = [refused]
	u.current_ap = 3
	var random_state := c.rng.state
	var public_intents := p.primary_intents.duplicate()
	var public_caps := p.primary_budget_caps.duplicate()
	check(not c.play_card(u, refused, []), "failed extra payment refuses action")
	check(u.current_ap == 3 and u.hand.has(refused) and c.rng.state == random_state, "payment rollback restores AP hand and RNG")
	check(u.enemy_state.intent_plan == p and p.primary_intents == public_intents and p.primary_budget_caps == public_caps, "payment rollback neither rebuilds nor redraws public plan")

func _test_targets() -> void:
	if not ResourceLoader.exists("res://scripts/enemies/enemy_intent_target_rules.gd"):
		check(false, "independent target rules required")
		return
	var rules = load("res://scripts/enemies/enemy_intent_target_rules.gd")
	var d := EnemyIntentDeclaration.new()
	var a := BattleUnitState.new()
	var b := BattleUnitState.new()
	a.unit_id = 101
	b.unit_id = 102
	d.set("target_visibility", 1)
	d.set("target_kind", 1)
	d.target_ids = PackedInt64Array([101])
	check(rules.matches(d, [a], null), "explicit identity accepted")
	a.cell = Vector2i(9, 8)
	check(rules.matches(d, [a], null) and not rules.matches(d, [b], null), "explicit unit does not follow old cell or replace identity")
	d.set("target_kind", 2)
	d.target_cells = [Vector2i(1, 2)]
	check(rules.matches(d, [Vector2i(1, 2)], null) and not rules.matches(d, [Vector2i(2, 2)], null), "explicit region remains fixed")
	d.set("target_visibility", 0)
	check(rules.matches(d, [Vector2i(2, 2)], null), "implicit area reselects")
	d.set("target_kind", 1)
	check(rules.matches(d, [b], null), "implicit unit reselects")
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([2, 2]), -1, 1)
	p.declarations[0].completed_action_count = 1
	p.declarations[0].actual_target_ids = PackedInt64Array([102])
	d.target_source = EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL
	d.inherit_slot = 0
	check(rules.matches(d, [b], p) and not rules.matches(d, [a], p), "inherit uses actual result, not reference")
	d.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
	check(not rules.matches(d, [b], p), "inherit cannot overwrite explicit promise")
	p.declarations[0].actual_target_ids = PackedInt64Array([101])
	check(rules.matches(d, [a], p), "inherit and explicit promise may agree")

func _test_generic_actions() -> void:
	if not ResourceLoader.exists("res://scripts/enemies/enemy_generic_intent_rules.gd"):
		check(false, "generic execution rules missing")
		return
	var rules = load("res://scripts/enemies/enemy_generic_intent_rules.gd")
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.enemies = [ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 123)]
	var c := BattleController.new()
	c.setup(s)
	var u: BattleUnitState = c.enemy_units[0]
	u.current_ap = 4
	u.enemy_state.enemy_data.behavior_pool = PackedStringArray(["utility"])
	var a := CardData.new()
	a.card_id = &"generic_a"
	a.ap_cost = 2
	a.target_type = CardEnums.TargetType.NONE
	var b := a.duplicate(true) as CardData
	b.card_id = &"generic_b"
	u.hand = [a]
	var d := EnemyIntentDeclaration.new()
	d.mode = EnemyIntentDeclaration.Mode.NORMAL
	d.category = EnemyIntentCategory.Type.UTILITY
	d.behavior_id = &"utility"
	var evidence: Dictionary = rules.evaluate(c, u, d, {"budget": 2, "projected_ap": 4})
	check(evidence.available and evidence.card == a, "planning uses real available entity")
	var used := {a.get_instance_id(): true}
	check(not rules.evaluate(c, u, d, {"budget": 2, "projected_ap": 4, "virtual_used_entities": used}).available, "virtual occupancy excludes same entity")
	u.hand = [b]
	var result: Dictionary = rules.resolve(c, u, d, 2)
	check(result.action != null and result.action.card == b, "generic reselects another card of same category")
	u.current_ap = 1
	check(rules.resolve(c, u, d, 3).action == null, "actual AP restricts advertised budget")
	u.current_ap = 3
	check(rules.resolve(c, u, d, 1).action == null, "slot budget restricts actual AP")
	b.ap_cost = 1
	check(rules.resolve(c, u, d, 1).action != null, "exact current cost allowed")
	b.ap_cost = 2
	var cheap := b.duplicate(true) as CardData
	cheap.card_id = &"cheap"
	cheap.ap_cost = 0
	u.hand.append(cheap)
	u.current_ap = 0
	result = rules.resolve(c, u, d, 0)
	check(result.action != null and result.action.card == cheap, "same-category free alternative allowed")
	d.category = EnemyIntentCategory.Type.DEFEND
	check(rules.resolve(c, u, d, 2).action == null, "cannot replace defense with utility")

func _test_zero_cost_execution() -> void:
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.enemies = [ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 123)]
	var c := BattleController.new()
	c.setup(s)
	var u: BattleUnitState = c.enemy_units[0]
	c.phase = BattleController.Phase.BATTLE
	c.current_unit = u
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	u.current_ap = 0
	u.hand.clear()
	u.enemy_state.enemy_data.behavior_pool = PackedStringArray(["utility"])
	for i in range(9):
		var card := CardData.new()
		card.card_id = StringName("zero_%d" % i)
		card.ap_cost = 0
		card.target_type = CardEnums.TargetType.NONE
		u.hand.append(card)
	var p := u.enemy_state.intent_plan
	p.configure_scheme(PackedInt32Array([3, -1]), PackedInt32Array([2, 0]), -1, 1, &"")
	var d := EnemyIntentDeclaration.new()
	d.mode = EnemyIntentDeclaration.Mode.NORMAL
	d.category = 3
	d.planned_action_count = 8
	p.declarations = [d, EnemyIntentDeclaration.new()]
	p.fallback_declaration = EnemyIntentDeclaration.new()
	p.opening_movement_started = true
	p.prepare_execution(0)
	var behavior := TacticalEnemyBehavior.new()
	var started := 0
	for i in range(12):
		if EnemyIntentExecutor.choose_action(c, u, behavior).action_started:
			started += 1
	check(started == 8 and u.hand.size() == 1, "free actions execute at zero AP but stop after eight")
	check(p.is_finished() and u.current_ap == 0, "wait slot and fallback do not grant action or AP")
