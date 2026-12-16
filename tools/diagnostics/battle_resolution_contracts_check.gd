extends Node

## 真实出牌／回合入口的结算契约回归，覆盖死亡保护、正文依赖和正负触发排序。
class ObservedController extends BattleController:
	var watched_target: BattleUnitState
	var trace: Array[String] = []
	var confirmed_at_surface := false
	func apply_base_surface_element(cell: Vector2i, element: int, source_context: Dictionary = {}) -> int:
		if watched_target != null and cell == watched_target.cell:
			trace.append("surface")
			confirmed_at_surface = watched_target.is_death_confirmed()
		return super.apply_base_surface_element(cell, element, source_context)

class DamageObserver extends StatusEffect:
	var card_id: StringName
	var surface_seen_early := false
	func _init() -> void:
		status_id = "resolution_damage_observer"
	func on_after_damage_taken(unit: BattleUnitState, context: Dictionary = {}) -> void:
		var damage := context.get("damage_context") as DamageContext
		var card := damage.metadata.get("source_card") as CardData if damage != null else null
		if card == null or card.card_id != card_id:
			return
		var c := context.controller as ObservedController
		c.trace.append("damage")
		surface_seen_early = not c.surface_state.get_readable_elements(unit.cell).is_empty()
		c.enqueue_trigger(func():
			c.trace.append("child")
			c.enqueue_trigger(func():
				c.trace.append("grandchild")
				surface_seen_early = surface_seen_early or not c.surface_state.get_readable_elements(unit.cell).is_empty()))

class CardObserver extends CurseEffect:
	func on_after_card_played(_owner: BattleUnitState, _curse: CurseInstance, _card: CardData, context: Dictionary = {}) -> void:
		(context.controller as ObservedController).trace.append("card_complete")

class EndWitness extends StatusEffect:
	var health := -1
	var wave := -1
	func _init() -> void:
		status_id = "resolution_end_witness"
		display_name = "A地表时点观察"
		effect_priority = BattleEffectPriority.SURFACE
	func on_turn_end(unit: BattleUnitState, _context: Dictionary = {}) -> void:
		health = unit.get_current_health()
		wave = unit.curse_wave

class PriorityWitness extends CurseEffect:
	var read_value: Callable
	var values: Array = []
	func _init() -> void:
		effect_priority = 250
	func on_battle_started(_owner: BattleUnitState, _curse: CurseInstance, _context: Dictionary = {}) -> void:
		values.append(read_value.call())
	func on_battle_finished(_owner: BattleUnitState, _curse: CurseInstance, _victory: bool, _context: Dictionary = {}) -> void:
		values.append(read_value.call())
	func on_action_category_used(_owner: BattleUnitState, _curse: CurseInstance, _category: int, _context: Dictionary = {}) -> void:
		values.append(read_value.call())

# 独立的历史时序样例仍可覆盖正负分支，不通过冒险目录发放旧牌。
class PriorityFixture extends CurseInstance:
	func is_active_in_curse_zone() -> bool:
		return true

class ActionBenefit extends CurseEffect:
	func on_action_phase_started(owner: BattleUnitState, _curse: CurseInstance, _context: Dictionary = {}) -> void:
		owner.current_ap += 1

var failures := 0
var assertions := 0

func _ready() -> void:
	for reverse in [false, true]:
		_test_priest_death_order(reverse)
	_test_prevented_guard_death()
	_test_bottle_death_batch()
	for card_id in [&"enemy_013", &"enemy_014"]:
		for mode in ["normal", "lethal", "absorbed"]:
			_test_damage_then_surface(card_id, mode)
	for state in [CurseInstance.State.REPORT, CurseInstance.State.FRUIT]:
		for reverse in [false, true]:
			_test_end_priorities(state, reverse)
	_test_action_phase_penalty()
	_test_stateful_curse_priorities()
	print("BATTLE_RESOLUTION_CONTRACTS: %d assertions, %d failures" % [assertions, failures])
	get_tree().quit(failures)

func _fixture() -> ObservedController:
	var c := ObservedController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	for unit in c.units:
		unit.statuses.clear()
		unit.curse_zone.clear()
		unit.is_deployed = true
		unit.set_current_health(unit.get_max_health())
	return c

func _enemy(c: BattleController, kind: StringName, id: int, cell: Vector2i) -> BattleUnitState:
	var unit := BattleUnitState.new()
	unit.setup_enemy(id, ChapterOneEnemyCatalog.create_enemy(kind, id), 24.0)
	unit.battle_controller = c
	unit.is_deployed = true
	unit.statuses.clear()
	unit.set_current_health(1)
	unit.set_hex_cell(cell, c.map_data)
	c.units.append(unit)
	c.enemy_units.append(unit)
	return unit

func _test_priest_death_order(reverse: bool) -> void:
	var c := _fixture()
	var source := c.player_units[0]
	var guard := _enemy(c, &"harpoon_fish", 501, Vector2i(4, 3))
	var priest := _enemy(c, &"high_priest", 502, Vector2i(5, 3))
	SoulLinkStatus.cast(c, priest, [priest, guard])
	priest.add_status(TenacityStatus.new())
	c.push_action_frame(BattleActionFrame.create(func():
		for target in ([priest, guard] if reverse else [guard, priest]):
			c.lose_life(source, target, 1, "同批范围伤害")))
	_check(guard.is_death_confirmed(), "guard death confirmed, reverse=%s" % reverse)
	_check(priest.is_death_confirmed() and priest.get_current_health() == 0,
		"priest consumes protection before guard backlash, reverse=%s" % reverse)
	_check(c.death_service.pending.is_empty(), "backlash death chain drains")

func _test_prevented_guard_death() -> void:
	var c := _fixture()
	var guard := _enemy(c, &"harpoon_fish", 501, Vector2i(4, 3))
	var priest := _enemy(c, &"high_priest", 502, Vector2i(5, 3))
	SoulLinkStatus.cast(c, priest, [priest, guard])
	guard.add_status(TenacityStatus.new())
	priest.gain_armor(3)
	priest.curse_wave = 2
	c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(c.player_units[0], guard, 1)))
	_check(not guard.is_death_confirmed() and guard.get_current_health() == 1, "tenacity prevents guard death")
	_check(priest.get_current_health() == 1 and priest.get_armor_stacks() == 3 and priest.curse_wave == 2,
		"prevented guard death neither clears priest benefits nor causes backlash")

func _test_bottle_death_batch() -> void:
	var c := _fixture()
	var ranger: BattleUnitState
	for unit in c.player_units:
		if unit.is_ranger(): ranger = unit
	_check(ranger != null, "sample has ranger for real area card")
	if ranger == null: return
	for unit in c.enemy_units:
		unit.set_hex_cell(Vector2i(7, 6), c.map_data)
	var center := Vector2i(4, 3)
	var guard := _enemy(c, &"harpoon_fish", 601, center)
	var priest := _enemy(c, &"high_priest", 602, Vector2i(5, 3))
	SoulLinkStatus.cast(c, priest, [priest, guard])
	priest.add_status(TenacityStatus.new())
	ranger.set_hex_cell(Vector2i(1, 3), c.map_data)
	ranger.current_ap = 10
	c.current_unit = ranger
	# 空载投掷避免后续地表伤害掩盖死亡批次中的问题。
	var card := CardRegistry.get_card(&"ranger_005")
	# 使用实际卡牌ID，不让名称或路径改动改变测试所指的牌。
	_check(card != null and card.effect is RangerExoticBottleCardEffect, "bottle card identity")
	if card == null or not card.effect is RangerExoticBottleCardEffect: return
	ranger.hand.append(card)
	_check(c.play_card(ranger, card, [center], {"bottle_payload": []}), "bottle can play")
	_check(guard.is_death_confirmed() and priest.is_death_confirmed(), "real area card preserves death protection then backlash order")

func _test_damage_then_surface(card_id: StringName, mode: String) -> void:
	var c := _fixture()
	var source := c.enemy_units[0]
	var target := c.player_units[0]
	c.current_unit = source
	source.current_ap = 10
	source.set_hex_cell(Vector2i(3, 4), c.map_data)
	target.set_hex_cell(Vector2i(2, 4), c.map_data)
	c.watched_target = target
	var observer := DamageObserver.new()
	observer.card_id = card_id
	target.add_status(observer)
	_add_test_curse(source, CardObserver.new(), "出牌完成观察")
	if mode == "lethal": target.set_current_health(1)
	if mode == "absorbed": target.gain_armor(99)
	var before := target.get_current_health()
	var card := CardRegistry.get_card(card_id)
	source.hand.append(card)
	var label := "%s/%s" % [card_id, mode]
	_check(c.play_card(source, card, [target]), label + " can play")
	var element := BattleSurfaceState.Element.FIRE if card_id == &"enemy_013" else BattleSurfaceState.Element.WATER
	_check(c.surface_state.get_readable_elements(target.cell).has(element), label + " applies surface even after death/zero damage")
	if mode != "absorbed":
		_check(c.trace == ["damage", "child", "grandchild", "surface", "card_complete"], label + " ordered trace: " + str(c.trace))
		_check(not observer.surface_seen_early, label + " damage subtree cannot observe later surface")
	else:
		_check(target.get_current_health() == before, label + " fixture absorbs damage")
		_check(c.trace.find("surface") < c.trace.find("card_complete"), label + " surface precedes card completion")
	_check(c.confirmed_at_surface == (mode == "lethal"), label + " death check precedes surface step")
	_check(not c.is_resolving_actions() and not c.resolution_runner.has_pending_effects(), label + " fully settles")

func _test_end_priorities(state: int, reverse: bool) -> void:
	var c := _fixture()
	var unit := c.player_units[0]
	c.current_unit = unit
	for id in (["gospel", "gluttony"] if reverse else ["gluttony", "gospel"]):
		_add_curse(unit, id, state)
	var threshold := 3 if state == CurseInstance.State.REPORT else 5
	unit.curse_wave = threshold - 1
	var before := unit.get_current_health()
	var witness := EndWitness.new()
	unit.add_status(witness)
	c.push_action_frame(BattleActionFrame.create(Callable(BattleTurnPhaseService, "collect_end"), [c, unit]))
	var label := "state=%d reverse=%s" % [state, reverse]
	_check(unit.curse_wave == threshold and unit.get_current_health() == before - 1, "benefit precedes Gospel loss: " + label)
	_check(witness.wave == threshold and witness.health == before - 1, "surface priority follows benefit and penalty: " + label)

func _test_action_phase_penalty() -> void:
	var c := _fixture()
	var unit := c.player_units[0]
	_add_curse(unit, "possession", CurseInstance.State.REPORT).depth = 3
	# 名称排序会把夺舍放在此收益前，必须由数值优先级先处理获得AP，再处理扣除。
	_add_test_curse(unit, ActionBenefit.new(), "饕餮测试收益")
	unit.current_ap = 0
	c.push_action_frame(BattleActionFrame.create(func(): unit.notify_action_phase_started({"controller": c})))
	_check(unit.current_ap == 0, "action-phase AP benefit settles before possession penalty")

func _test_stateful_curse_priorities() -> void:
	for state in [CurseInstance.State.REPORT, CurseInstance.State.FRUIT]:
		var c := _fixture()
		var unit := c.player_units[0]
		_add_curse(unit, "offspring", state)
		var hostile: bool = state == CurseInstance.State.REPORT
		var witness := PriorityWitness.new()
		witness.read_value = func(): return c.get_curse_roots(unit, hostile).size()
		_add_test_curse(unit, witness, "中间优先级观察")
		c.push_action_frame(BattleActionFrame.create(func(): unit.notify_curse_battle_started({"controller": c})))
		_check(c.get_curse_roots(unit, hostile).size() == 1, "offspring creates the expected root faction")
		_check(witness.values == [0 if hostile else 1], "hostile root uses penalty priority; friendly root uses benefit priority")

	for state in [CurseInstance.State.REPORT, CurseInstance.State.FRUIT]:
		var c := _fixture()
		var unit := c.player_units[0]
		var curse := _add_curse(unit, "unbound", state)
		var penalty: bool = state == CurseInstance.State.REPORT
		var witness := PriorityWitness.new()
		unit.curse_wave = 0
		witness.read_value = func():
			return (unit.get_curse_runtime_state(curse, false).get("unbound_locked", []) as Array).size() if penalty else unit.curse_wave
		_add_test_curse(unit, witness, "中间优先级观察")
		c.push_action_frame(BattleActionFrame.create(func(): unit.notify_action_category_used(CardEnums.ActionCategory.MOVE, {"controller": c})))
		_check(witness.read_value.call() == 1, "unbound locks the category or grants the resource")
		_check(witness.values == [0 if penalty else 1], "unbound category restriction and resource reward have different priorities")

	for penalty in [true, false]:
		var c := _fixture()
		var unit := c.player_units[0]
		var curse := _add_curse(unit, "unrest", CurseInstance.State.FRUIT)
		if penalty:
			unit.get_curse_runtime_state(curse)["unrest_triggered_this_battle"] = true
		else:
			curse.persistent_data["max_health_penalty_pending"] = true
			unit.character_state.persistent_max_health_modifier -= 2
		var before := unit.character_state.persistent_max_health_modifier
		var witness := PriorityWitness.new()
		witness.read_value = func(): return unit.character_state.persistent_max_health_modifier
		_add_test_curse(unit, witness, "中间优先级观察")
		c.push_action_frame(BattleActionFrame.create(func(): unit.notify_curse_battle_finished(true, {"controller": c})))
		_check(unit.character_state.persistent_max_health_modifier == before + (-2 if penalty else 2), "unrest applies loss or restores maximum health")
		_check(witness.values == [before if penalty else before + 2], "unrest maximum-health loss follows benefits; restoration precedes penalties")


func _add_curse(unit: BattleUnitState, id: String, state: int) -> CurseInstance:
	var curse := PriorityFixture.new()
	var original := load("res://resources/curses/%s.tres" % id) as CurseDefinition
	curse.definition = original.duplicate(true)
	if id in ["possession", "unrest", "gluttony"]:
		var effect := CoreCurseEffect.new()
		effect.curse_id = id
		if id == "possession":
			effect.trigger_priorities = {"on_action_phase_started": BattleEffectPriority.PENALTY}
		curse.definition.effect = effect
	curse.state = state
	curse.depth = 1
	unit.curse_zone.append(curse)
	return curse

func _add_test_curse(unit: BattleUnitState, effect: CurseEffect, label: String) -> void:
	var definition := CurseDefinition.new()
	definition.curse_id = "resolution_observer"
	definition.display_name = label
	definition.effect = effect
	var curse := CurseInstance.new()
	curse.definition = definition
	curse.state = CurseInstance.State.REPORT
	curse.report_active = true
	unit.curse_zone.append(curse)

func _check(ok: bool, message: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		printerr("BATTLE_RESOLUTION_CONTRACTS: FAIL " + message)
