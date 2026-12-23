extends Node

# 新声明系统集成诊断：验证真实手牌、目标公式、开场移动预算与完整结算时机。
# 固定模板与通用类别均走新规划链路；指定牌契约仅使用显式 card:ID 配置。
var _exit_code := 0
var _controllers: Array[BattleController] = []

class BlockSkills extends StatusEffect:
	func can_use_action_category(_unit: BattleUnitState, category: int, _context: Dictionary = {}) -> bool:
		return category != CardEnums.ActionCategory.SKILL_CARD

class Immobile extends StatusEffect:
	func can_start_voluntary_movement(_unit: BattleUnitState) -> bool:
		return false

# 故意追加两层行动帧，验证下一次敌人决策确实等到最深层的手牌变化完成。
class DescendantBehavior extends EnemyBehavior:
	var calls := 0
	var saw_settled := false
	func choose_action(context: Dictionary = {}, enemy = null) -> Dictionary:
		var c := context.controller as BattleController
		calls += 1
		if calls == 1:
			c.push_action_frame(BattleActionFrame.create(func():
				c.push_action_frame(BattleActionFrame.create(func(): enemy.hand.clear()))))
			return {"action_started": true}
		saw_settled = enemy.hand.is_empty()
		c.phase = BattleController.Phase.DEPLOYMENT
		return {"action_started": false}

# 分别观察移动付费和 AP 行动收尾，确保两处回调发生时意图预算都尚未提前分配。
class MovementObserver extends StatusEffect:
	var saw_unallocated := false
	var saw_finalization := false
	func on_dash_paid(unit: BattleUnitState, _context: Dictionary = {}) -> void:
		saw_unallocated = not unit.enemy_state.intent_plan.execution_prepared
	func on_ap_action_completed(unit: BattleUnitState, _spent: int, _context: Dictionary = {}) -> void:
		saw_finalization = not unit.enemy_state.intent_plan.execution_prepared

class DiscardAfterHeal extends StatusEffect:
	# 显式制造回合末治疗，不依赖已经撤下的圣杯被动。
	func on_turn_end(unit: BattleUnitState, context: Dictionary = {}) -> void:
		context.controller.heal_unit(unit, unit, 2, "测试治疗")
	func on_after_heal_received(unit: BattleUnitState, context: Dictionary = {}) -> void:
		var c := context.get("controller") as BattleController
		c.enqueue_effect(func(): unit.hand.clear(), [], 0, "diagnostic healing descendant")

class ClearDeckOnBattleStart extends EquipmentEffect:
	var before_draw := false
	func on_battle_started(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
		var c := context.get("controller") as BattleController
		c.push_action_frame(BattleActionFrame.create(func():
			c.push_action_frame(BattleActionFrame.create(func():
				var enemy := c.enemy_units[0]
				before_draw = enemy.hand.is_empty() and not enemy.draw_pile.is_empty()
				enemy.draw_pile.clear()))))


func _ready() -> void:
	# A missing module is reported as an assertion, never as a parse-error red.
	var required := ["enemy_intent_declaration", "enemy_tendency_rules", "enemy_behavior_rules",
		"enemy_target_selection_service", "enemy_core_intent_resolver", "enemy_opening_movement_planner"]
	for module in required:
		if not ResourceLoader.exists("res://scripts/enemies/%s.gd" % module):
			_check(false, "missing intent subsystem: " + module)
	if _exit_code == 0:
		_test_identity_and_contract()
		_test_target_formula()
		_test_availability_and_virtual_hand()
		_test_runtime_budget()
		_test_catalog_configuration()
		_test_impossible_behaviors()
		_test_late_and_heavy_targets()
		_test_real_opening_movement()
		_test_state_and_tag_isolation()
		_test_lock_after_turn_end_descendants()
		_test_heavy_configuration()
		_test_initial_lock_after_opening_effects()
		_test_coordination_versions()
		_test_review_regressions()
		_test_settled_combo_scope()
		_test_projected_target_restrictions()
	_controllers.clear()
	print("ENEMY_INTENT_V2_DIAG: completed")
	get_tree().quit(_exit_code)


func _test_identity_and_contract() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	var card := _card("contract", 2)
	var copy := card.duplicate(true) as CardData
	copy.card_name = "renamed copy"
	enemy.hand = [card, copy]
	var matcher = load("res://scripts/enemies/enemy_intent_card_matcher.gd")
	_check(matcher.find_in_hand(enemy, &"contract").size() == 2, "stable kind survives renamed entity")
	var declaration = load("res://scripts/enemies/enemy_intent_declaration.gd").new()
	declaration.card_id = &"contract"
	declaration.category = EnemyIntentCategory.Type.UTILITY
	declaration.mode = 1
	var resolver = load("res://scripts/enemies/enemy_core_intent_resolver.gd")
	enemy.hand = [copy]
	# 预算只是上限；部署阶段尚未获得回合AP，不能把预算当成实际资源。
	enemy.current_ap = 0
	var resolved: Dictionary = resolver.resolve(c, enemy, declaration, 2)
	_check(resolved.action == null and resolved.failure_reason == &"unpayable", "core rejects zero actual AP despite allocated budget")
	enemy.current_ap = 2
	resolved = resolver.resolve(c, enemy, declaration, 2)
	_check(resolved.action != null and resolved.action.card == copy, "core uses same-kind surviving entity")
	enemy.hand.clear()
	enemy.draw_pile = [card]
	resolved = resolver.resolve(c, enemy, declaration, 2)
	_check(resolved.action == null and resolved.failure_reason == &"missing_card", "deck cannot rescue missing hand card")
	_check(declaration.failure_reason == &"", "query does not mutate declaration")
	enemy.hand = [card]
	resolved = resolver.resolve(c, enemy, declaration, 2)
	_check(resolved.action != null, "returned same-kind card succeeds at execution")
	_check(declaration.target_ids.is_empty() and declaration.target_cells.is_empty(), "ordinary core has no early target")


func _test_target_formula() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	enemy.enemy_state.enemy_data.set("intent_tags", PackedStringArray(["balanced", "finisher", "finisher"]))
	var rules = load("res://scripts/enemies/enemy_tendency_rules.gd")
	var selection = load("res://scripts/enemies/enemy_target_selection_service.gd")
	var a := BattleObjectState.create(10, BattleObjectDefinition.Kind.ELEMENTAL_TRAP, Vector2i(2, 0))
	var b := BattleObjectState.create(11, BattleObjectDefinition.Kind.ELEMENTAL_TRAP, Vector2i(4, 0))
	var d := BattleObjectState.create(12, BattleObjectDefinition.Kind.ELEMENTAL_TRAP, Vector2i(1, 0))
	enemy.cell = Vector2i.ZERO
	for target in [a, b, d]:
		target.definition = target.definition.duplicate(true)
		target.definition.max_health = 100
	a.current_health = 100
	b.current_health = 40
	d.current_health = 20
	d.threat_level = 0
	_check(selection.score(c, enemy, a) == 16, "full-health score 16")
	_check(selection.score(c, enemy, b) == 24, "finisher score 24; duplicate tag not stacked")
	_check(selection.score(c, enemy, d) == 22, "low-threat target can score 22")
	_check(selection.select(c, enemy, [a, b, d]) == b, "combined score chooses B")
	_check(selection.select(c, enemy, [a, d]) == d, "no hard highest-threat filter")
	for row in [[51, 0], [50, 12], [26, 12], [25, 24], [1, 24]]:
		b.current_health = row[0]
		_check(rules.target_modifier(enemy, b) == row[1], "exclusive finisher threshold %s" % row[0])
	a.definition.max_health = 1
	a.current_health = 1
	_check(rules.target_modifier(enemy, a) == 0, "one-durability trap is full health")
	enemy.enemy_state.enemy_data.set("intent_tags", PackedStringArray(["balanced"]))
	_check(selection.select(c, enemy, [a, b, d]) == a, "non-finisher has no health bias")
	a.threat_level = 0
	_check(selection.select(c, enemy, [a]) == a, "negative target score remains selectable")


func _test_availability_and_virtual_hand() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	var data := enemy.enemy_state.enemy_data
	data.set("intent_tags", PackedStringArray(["balanced"]))
	data.set("behavior_pool", PackedStringArray(["cards"]))
	enemy.hand.clear()
	var empty := EnemyIntentPlanner.build_plan(c, enemy, 2)
	_check(empty.primary_intents == PackedInt32Array([-1, -1]), "empty pool becomes wait, not zero-weight defense")
	var card := _card("one_copy", 1)
	enemy.hand = [card]
	var plan := EnemyIntentPlanner.build_plan(c, enemy, 2)
	var declarations: Array = plan.get("declarations")
	var promised := 0
	for declaration in declarations:
		if declaration.category == EnemyIntentCategory.Type.UTILITY:
			promised += 1
	_check(promised == 1, "one entity cannot promise two uses")
	_check(enemy.hand.size() == 1, "planning never consumes real hand")
	card.ap_cost = 4
	var entry := EnemyCardPoolEntry.new()
	entry.card = card
	var rating := EnemyCardIntentRating.new()
	rating.category = EnemyIntentCategory.Type.ATTACK
	entry.intent_ratings = [rating]
	data.deck_rule.tactical_entries = [entry]
	data.intent_scheme_ids = PackedStringArray(["all_out"])
	data.behavior_pool = PackedStringArray(["attack"])
	plan = EnemyIntentPlanner.build_plan(c, enemy, 2)
	plan.prepare_execution(4)
	_check(plan.scheme_id == &"all_out" and plan.get_current_budget() == 4, "high-cost card requires explicit 4+0 scheme")
	_check(plan.declarations[1].mode == EnemyIntentDeclaration.Mode.WAIT, "zero-cap WAIT does not promise a second card")


func _test_runtime_budget() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	enemy.enemy_state.enemy_data.set("behavior_pool", PackedStringArray(["cards"]))
	enemy.hand = [_card("budget", 1)]
	var plan := EnemyIntentPlanner.build_plan(c, enemy, 2)
	enemy.enemy_state.intent_plan = plan
	plan.reduce_public_intent_budget(0, true, 1, 4)
	enemy.current_ap = 4
	var behavior := enemy.enemy_state.enemy_data.behavior
	behavior.on_turn_start({"controller": c}, enemy)
	_check(enemy.current_ap == 3, "theft unavailable before movement")
	_check(not plan.execution_prepared, "no allocation before opening movement completes")
	enemy.current_ap -= 2 # 模拟疾跑已扣除 2 AP。
	plan.call("prepare_execution", enemy.current_ap, true)
	var total := plan.residual_ap
	for allocation in plan.primary_allocations:
		total += allocation
	_check(total == 1, "movement remainder allocated without double theft")


func _test_catalog_configuration() -> void:
	for state in [ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 9), ChapterTwoEnemyCatalog.create_enemy(&"gray_shield_guard", 9)]:
		_check(not state.enemy_data.get("intent_tags").is_empty(), "enemy file declares tags")
		_check(state.enemy_data.moves.size() == 2 and state.enemy_data.behavior_pool.is_empty(), "both chapters use configured moves")
		for stack in state.deck:
			_check(not StringName(stack.card_data.get("card_id")).is_empty(), "all generated enemy cards have stable keys")


func _test_impossible_behaviors() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	_place(c, enemy, c.player_units[0], 1)
	enemy.enemy_state.enemy_data.behavior_pool = PackedStringArray(["cards"])
	var card := _card("unavailable_area", 1)
	card.target_type = CardEnums.TargetType.AREA
	enemy.hand = [card]
	var plan := EnemyIntentPlanner.build_plan(c, enemy, 2)
	_check(plan.primary_intents == PackedInt32Array([-1, -1]), "area without any legal area cannot become available via enemy proximity")
	card.target_type = CardEnums.TargetType.NONE
	enemy.statuses.append(BlockSkills.new())
	plan = EnemyIntentPlanner.build_plan(c, enemy, 2)
	_check(plan.primary_intents == PackedInt32Array([-1, -1]), "action-category prohibition is hard zero")


func _test_late_and_heavy_targets() -> void:
	var c := _controller(2)
	var enemy: BattleUnitState = c.enemy_units[0]
	enemy.current_ap = 6
	var a: BattleUnitState = c.player_units[0]
	var b: BattleUnitState = c.player_units[1]
	_place(c, enemy, a, 1)
	for cell in c.map_data.get_all_cells():
		if cell != a.cell and c.map_data.get_distance(enemy.cell, cell) == 2:
			b.set_hex_cell(cell, c.map_data)
			b.is_deployed = true
			break
	var card := (load("res://resources/cards/monster_cards/pack_hunt.tres") as CardData).duplicate(true) as CardData
	card.override_range = true
	card.card_range = 7
	enemy.hand = [card]
	enemy.enemy_state.enemy_data.intent_tags = PackedStringArray(["balanced"])
	enemy.enemy_state.enemy_data.behavior_pool = PackedStringArray(["attack"])
	var plan := EnemyIntentPlanner.build_plan(c, enemy, 2)
	var declaration := plan.declarations[0]
	_check(declaration.target_ids.is_empty(), "normal core does not expose a planning victim")
	var result := EnemyBehaviorRules.resolve(c, enemy, declaration, 2)
	_check(result.action != null and result.action.targets[0] == a, "normal execution chooses current nearest equal-threat target")
	a.character_state.current_health = 0
	result = EnemyBehaviorRules.resolve(c, enemy, declaration, 2)
	_check(result.action != null and result.action.targets[0] == b, "next action targets changed battlefield")
	declaration.target_selection_timing = EnemyIntentDeclaration.TargetTiming.DECLARATION_UNIT
	declaration.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
	declaration.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
	declaration.target_ids = PackedInt64Array([a.unit_id])
	result = EnemyBehaviorRules.resolve(c, enemy, declaration, 2)
	_check(result.action == null, "heavy locked victim cannot be replaced after death")
	declaration.target_selection_timing = EnemyIntentDeclaration.TargetTiming.DECLARATION_AREA
	declaration.target_cells = [a.cell]
	_check(EnemyCoreIntentResolver.matches_locked_targets(declaration, [a.cell]), "fixed area is accepted")
	_check(not EnemyCoreIntentResolver.matches_locked_targets(declaration, [b.cell]), "fixed area does not follow a new target")


func _test_real_opening_movement() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	_place(c, enemy, c.player_units[0], 5)
	c.config = c.config.duplicate() as BattleConfig
	c.config.base_movement = 2
	c.config.agility_per_move_cell = 0
	enemy.enemy_state.enemy_data.intent_tags = PackedStringArray(["aggressive"])
	enemy.enemy_state.enemy_data.behavior_pool = PackedStringArray(["cards"])
	var card := _card("movement_followup", 1)
	enemy.hand = [card]
	var plan := EnemyIntentPlanner.build_plan(c, enemy, 2)
	enemy.enemy_state.intent_plan = plan
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = enemy
	enemy.current_ap = 6
	var observer := MovementObserver.new()
	enemy.statuses.append(observer)
	var behavior := enemy.enemy_state.enemy_data.behavior
	behavior.on_turn_start({"controller": c}, enemy)
	var movement := EnemyOpeningMovementPlanner.choose(c, enemy, plan)
	_check(movement != null, "distant enemy plans useful opening movement")
	if movement == null:
		return
	var start := enemy.cell
	var result := behavior.choose_action({"controller": c}, enemy)
	_check(result.action_started and enemy.cell != start, "real movement action executed")
	_check(not plan.execution_prepared and observer.saw_unallocated and observer.saw_finalization, "allocation waits through movement and AP-finalization stack")
	var remaining := enemy.current_ap
	var after_move := enemy.cell
	behavior.choose_action({"controller": c}, enemy)
	var allocated := plan.residual_ap
	for amount in plan.primary_allocations:
		allocated += amount
	_check(plan.execution_prepared and allocated == remaining, "actual post-movement AP allocated once")
	_check(enemy.cell == after_move, "no second automatic opening move")


func _test_state_and_tag_isolation() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	var original_hand := enemy.hand.duplicate()
	enemy.enemy_state.enemy_data.behavior_states = [{"id": "self_preservation", "health_at_most": 0.5}, {"id": "hunt"}]
	enemy.enemy_state.current_health = enemy.get_max_health()
	_check(EnemyBehaviorStateService.choose_state(c, enemy) == &"hunt", "healthy state")
	enemy.enemy_state.current_health = 1
	EnemyIntentPlanner.build_plan(c, enemy, 2)
	_check(enemy.enemy_state.behavior_state_id == &"self_preservation", "state updates at declaration")
	_check(enemy.hand == original_hand, "state transition never replaces real deck/hand")
	_check(not EnemyTendencyRules.validate(PackedStringArray(["balanced", "aggressive"])).is_empty(), "conflicting styles diagnosed")
	_check(EnemyTendencyRules.validate(PackedStringArray(["balanced", "finisher", "finisher"])).is_empty(), "duplicate tags accepted but deduplicated")


func _test_lock_after_turn_end_descendants() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	enemy.enemy_state.enemy_data.behavior_pool = PackedStringArray(["cards"])
	enemy.enemy_state.current_health -= 5
	enemy.hand = [_card("must_disappear_before_lock", 1)]
	enemy.statuses.append(DiscardAfterHeal.new())
	c.current_unit = null # Do not advance another unit after this isolated real frame.
	c.phase = BattleController.Phase.BATTLE
	c.push_action_frame(BattleActionFrame.create(Callable(BattleTurnPhaseService, "collect_end"), [c, enemy], 0, "turn-end fixture", null,
		Callable(c, "_finish_turn_end_action"), [enemy]))
	_check(enemy.hand.is_empty(), "turn-end heal descendant discarded hand")
	_check(enemy.enemy_state.intent_plan.primary_intents == PackedInt32Array([-1, -1]), "new plan sees completed turn-end descendant, not stale hand")


func _test_heavy_configuration() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	var has_options := false
	for property in enemy.enemy_state.enemy_data.get_property_list():
		has_options = has_options or property.name == "behavior_options"
	_check(has_options, "enemy configuration can declare heavy target timing")
	if not has_options:
		return
	_place(c, enemy, c.player_units[0], 1)
	var card := (load("res://resources/cards/monster_cards/pack_hunt.tres") as CardData).duplicate(true) as CardData
	enemy.hand = [card]
	enemy.enemy_state.enemy_data.behavior_pool = PackedStringArray(["attack"])
	enemy.enemy_state.enemy_data.behavior_pool = PackedStringArray(["card:" + String(card.card_id)])
	enemy.enemy_state.enemy_data.set("behavior_options", {card.card_id: {"target_visibility": 1, "target_kind": 1, "target_source": 1}})
	var plan := EnemyIntentPlanner.build_plan(c, enemy, 2)
	_check(plan.declarations[0].target_ids == PackedInt64Array([c.player_units[0].unit_id]), "configured heavy card locks and publicly exposes its target")


func _test_initial_lock_after_opening_effects() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	_place(c, enemy, c.player_units[0], 2)
	enemy.enemy_state.enemy_data.behavior_pool = PackedStringArray(["cards"])
	var player: BattleUnitState = c.player_units[0]
	player.character_state.weapon_equipment = player.character_state.weapon_equipment.duplicate(true)
	var stack := CardStack.new()
	stack.card_data = CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)
	enemy.enemy_state.deck = [stack]
	var observer := ClearDeckOnBattleStart.new()
	player.character_state.weapon_equipment.trigger_effects.append(observer)
	_check(c.start_battle(), "real battle can start")
	_check(observer.before_draw and enemy.draw_pile.is_empty() and enemy.hand.is_empty(), "opening descendant resolved before initial draw")
	_check(enemy.enemy_state.intent_plan.primary_intents == PackedInt32Array([-1, -1]), "initial declaration follows complete opening effects")


func _test_coordination_versions() -> void:
	var c := _controller(1, 2)
	var provider: BattleUnitState = c.enemy_units[0]
	var consumer: BattleUnitState = c.enemy_units[1]
	var target: BattleUnitState = c.player_units[0]
	var source := EnemyIntentDeclaration.new()
	source.coordination_id = &"hunt"
	source.provided_coordination_tag = &"dragged"
	source.declaration_serial = 5
	provider.enemy_state.intent_serial = 5
	var follow := EnemyIntentDeclaration.new()
	follow.coordination_id = &"hunt"
	follow.required_coordination_tag = &"dragged"
	# Consumer must reference one precise public promise, never an arbitrary
	# same-name action from a later provider turn.
	var has_reference := false
	for property in follow.get_property_list():
		has_reference = has_reference or property.name == "partner_serial"
	_check(has_reference, "coordination stores the referenced declaration version")
	if not has_reference:
		return
	follow.set("partner_id", provider.unit_id)
	follow.set("partner_serial", 5)
	_check(not EnemyCoordinationService.requirement_met(c, consumer, follow), "promise alone is not a completed coordination result")
	var action := EnemyIntentAction.new()
	action.targets = [target]
	var coordination = load("res://scripts/enemies/enemy_coordination_service.gd")
	if coordination.has_method("capture_before_action"):
		coordination.capture_before_action(action)
	EnemyCoordinationService.record_completed_action(provider, source, action)
	_check(not EnemyCoordinationService.requirement_met(c, consumer, follow), "no-op pull must not publish dragged fact")
	target.cell += Vector2i(1, 0)
	EnemyCoordinationService.record_completed_action(provider, source, action)
	_check(EnemyCoordinationService.requirement_met(c, consumer, follow), "completed matching promise is available")
	provider.enemy_state.intent_serial = 6
	_check(EnemyCoordinationService.requirement_met(c, consumer, follow), "provider next declaration does not rewrite consumer existing commitment")
	target.cell += Vector2i(1, 0)
	_check(not EnemyCoordinationService.requirement_met(c, consumer, follow), "target moved again so cooperation position is no longer satisfied")
	target.cell -= Vector2i(1, 0)
	source.declaration_serial = 6
	EnemyCoordinationService.record_completed_action(provider, source, action)
	_check(not EnemyCoordinationService.requirement_met(c, consumer, follow), "later same-name action cannot impersonate referenced declaration")


func _test_review_regressions() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	_place(c, enemy, c.player_units[0], 5)
	enemy.enemy_state.enemy_data.behavior_pool = PackedStringArray(["basic_attack"])
	enemy.statuses.append(Immobile.new())
	var plan := EnemyIntentPlanner.build_plan(c, enemy, 2)
	_check(plan.primary_intents == PackedInt32Array([-1, -1]), "immobile out-of-range basic attack is hard zero")
	enemy.statuses.clear()
	_place(c, enemy, c.player_units[0], 1)
	enemy.ranger_state.active_weapon_lock_slot = "offhand"
	plan = EnemyIntentPlanner.build_plan(c, enemy, 2)
	_check(plan.primary_intents == PackedInt32Array([-1, -1]), "disabled attack mode is hard zero even in range")
	enemy.ranger_state.active_weapon_lock_slot = ""
	_place(c, enemy, c.player_units[0], 5)
	enemy.enemy_state.enemy_data.behavior_pool = PackedStringArray(["cards"])
	var card := _card("same_kind", 1)
	var expensive := card.duplicate(true) as CardData
	expensive.ap_cost = 99
	enemy.hand = [card, expensive]
	plan = EnemyIntentPlanner.build_plan(c, enemy, 2)
	var promises := 0
	for declaration in plan.declarations + [plan.fallback_declaration]:
		if declaration.category == EnemyIntentCategory.Type.UTILITY:
			promises += 1
	_check(promises == 1, "virtual accounting cannot reuse one affordable entity")
	card.target_type = CardEnums.TargetType.SINGLE
	card.override_range = true
	card.card_range = 1
	enemy.hand = [card]
	var player: BattleUnitState = c.player_units[0]
	c.surface_state.create_advanced_surface(player.cell, BattleSurfaceState.Element.STEAM, c.battle_round)
	c.enter_ranger_stealth(player, "availability fixture")
	_check(c.is_unit_concealed(player), "concealment fixture is active")
	_check(not EnemyIntentCandidateFilter.has_possible_target(c, enemy, card, 10), "reachable origin cannot bypass concealed target")
	var trap_action := EnemyIntentAction.new()
	trap_action.kind = EnemyIntentAction.Kind.BASIC_ATTACK
	trap_action.targets = [BattleObjectState.create(900, BattleObjectDefinition.Kind.ELEMENTAL_TRAP, player.cell)]
	_check(trap_action.is_valid(), "basic attack submission accepts hostile trap targets")
	enemy.enemy_state.enemy_data.intent_tags = PackedStringArray(["aggressive", "defensive"])
	card.target_type = CardEnums.TargetType.NONE
	plan = EnemyIntentPlanner.build_plan(c, enemy, 2)
	_check(plan.primary_intents == PackedInt32Array([-1, -1]), "invalid style configuration cannot execute stacked styles")
	var declaration := EnemyIntentDeclaration.new()
	declaration.planned_action_count = 2
	declaration.status = &"executing"
	enemy.enemy_state.intent_plan = plan
	plan.pending_declaration = declaration
	plan.pending_action = EnemyIntentAction.new()
	EnemyIntentExecutor.complete_pending(enemy)
	_check(declaration.status == &"pending", "multi-action declaration returns to pending until complete")
	var behavior := DescendantBehavior.new()
	enemy.enemy_state.enemy_data.behavior = behavior
	enemy.hand = [_card("clear_me", 1)]
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = enemy
	c._queue_enemy_decision(enemy)
	_check(behavior.calls == 2 and behavior.saw_settled, "next decision waits for nested action-frame descendants")


func _test_settled_combo_scope() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	enemy.current_ap = 6
	var setup_card := _card("setup_kind", 1)
	var payoff := _card("payoff_kind", 1)
	var setup_entry := EnemyCardPoolEntry.new()
	setup_entry.card = setup_card
	var setup_rating := EnemyCardIntentRating.new()
	setup_rating.category = EnemyIntentCategory.Type.UTILITY
	setup_rating.base_score = 80
	setup_rating.provided_tags = PackedStringArray(["ready"])
	setup_entry.intent_ratings = [setup_rating]
	var payoff_entry := EnemyCardPoolEntry.new()
	payoff_entry.card = payoff
	var payoff_rating := EnemyCardIntentRating.new()
	payoff_rating.category = EnemyIntentCategory.Type.ATTACK
	payoff_rating.required_tags = PackedStringArray(["ready"])
	payoff_entry.intent_ratings = [payoff_rating]
	enemy.enemy_state.enemy_data.deck_rule.tactical_entries = [setup_entry, payoff_entry]
	enemy.enemy_state.enemy_data.behavior_pool = PackedStringArray(["cards"])
	enemy.hand = [setup_card, payoff]
	var plan := EnemyIntentPlanner.build_plan(c, enemy, 2)
	enemy.enemy_state.intent_plan = plan
	_check(plan.declarations[0].category == EnemyIntentCategory.Type.UTILITY and plan.declarations[1].category == EnemyIntentCategory.Type.ATTACK, "planning projects setup tag to later different-kind intent")
	plan.prepare_execution(6)
	_check(plan.execution_groups.size() == 2, "combo dependency never merges incompatible AP groups")
	_check(EnemyBehaviorRules.resolve(c, enemy, plan.declarations[1], 2).action == null, "unsettled setup cannot satisfy payoff")
	plan.pending_declaration = plan.declarations[0]
	plan.pending_action = EnemyIntentAction.new()
	plan.pending_action.provided_tags = PackedStringArray(["ready"])
	EnemyIntentExecutor.complete_pending(enemy)
	plan.complete_current_group()
	_check(EnemyBehaviorRules.resolve(c, enemy, plan.declarations[1], 2).action != null, "settled setup tag survives crossing AP group boundary")
	plan.complete_current_group()
	_check(EnemyBehaviorRules.resolve(c, enemy, plan.declarations[1], 2).action != null, "settled tags are also available to fallback")


func _test_projected_target_restrictions() -> void:
	var c := _controller()
	var enemy: BattleUnitState = c.enemy_units[0]
	var player: BattleUnitState = c.player_units[0]
	_place(c, enemy, player, 4)
	c.battle_objects.clear()
	var card := _card("projected_target", 1)
	card.target_type = CardEnums.TargetType.SINGLE
	card.override_range = true
	card.card_range = 6
	card.effect = CardEffect.new()
	card.effect.uses_strike = true
	var weapon := EquipmentData.new()
	weapon.range_type = EquipmentData.WeaponRangeType.RANGED
	weapon.attack_range = 6
	enemy.enemy_state.enemy_data.weapon_equipment = weapon
	player.distortion_state.permanent_fields.append("night_veil")
	_check(not EnemyIntentCandidateFilter.has_possible_target(c, enemy, card, 10), "projected origin retains card-target protection")
	player.distortion_state.permanent_fields.clear()
	var path := c.map_data.get_line(enemy.cell, player.cell)
	var origin := path[1]
	c.battle_objects.append(BattleObjectState.create(901, BattleObjectDefinition.Kind.RUBBLE, path[2]))
	var context := {"targeting_origin": origin}
	_check(not c._targets_are_valid(enemy, card, [player], false, "", CardEnums.CardPlayMode.NORMAL, context), "projected ranged card respects blocked LOS")
	_check(not c.can_basic_attack_target(enemy, player, origin), "projected basic attack respects blocked LOS")
	c.battle_objects.clear()
	_check(c._targets_are_valid(enemy, card, [player], false, "", CardEnums.CardPlayMode.NORMAL, context), "same projected attack becomes legal when LOS clears")


func _place(c: BattleController, enemy: BattleUnitState, player: BattleUnitState, distance: int) -> void:
	for first in c.map_data.get_all_cells():
		for second in c.map_data.get_all_cells():
			if c.map_data.get_distance(first, second) != distance:
				continue
			enemy.set_hex_cell(first, c.map_data)
			player.set_hex_cell(second, c.map_data)
			enemy.is_deployed = true
			player.is_deployed = true
			return


func _card(key: String, cost: int) -> CardData:
	var card := CardData.new()
	card.card_name = key
	card.set("card_id", StringName(key))
	card.ap_cost = cost
	card.target_type = CardEnums.TargetType.NONE
	return card


func _controller(player_count: int = 1, enemy_count: int = 1) -> BattleController:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.players = [load("res://resources/characters/battle_warrior_state.tres") as CharacterState]
	if player_count == 2:
		scenario.players.append((scenario.players[0]).duplicate(true) as CharacterState)
	scenario.enemies = [ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 871)]
	if enemy_count == 2:
		scenario.enemies.append(ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 872))
	# 持牌敌人的历史用例需要显式创建牌池，正式敌人改用独立招式。
	for state in scenario.enemies:
		state.enemy_data.moves.clear()
		state.enemy_data.deck_rule = EnemyDeckRule.new()
		state.enemy_data.behavior_pool = PackedStringArray(["cards"])
	var c := BattleController.new()
	c.setup(scenario)
	_controllers.append(c)
	return c


func _check(ok: bool, message: String) -> void:
	if not ok:
		_exit_code = 1
		push_error("ENEMY_INTENT_V2_DIAG: " + message)
