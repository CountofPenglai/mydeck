extends Node

class PhaseController extends BattleController:
	var reached_action := false
	func _finish_turn_start_action(unit: BattleUnitState) -> void:
		reached_action = unit != null and unit.is_alive()
		turn_flow_state = TurnFlowState.ACTIVE if reached_action else TurnFlowState.IDLE

class OpeningObserver extends EquipmentEffect:
	var order: Array[int] = []
	var initial_size := -1
	var initial_action := 0
	var draw_action := 0
	var draw_count := 0
	var before_deal := -1
	func on_battle_started(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
		var controller: BattleController = context.controller
		order.append(effect_priority)
		initial_size = owner.hand.size()
		initial_action = controller.get_current_action_id()
		if effect_priority == BattleEffectPriority.DEPLOYMENT:
			controller.enqueue_trigger(func():
				owner.move_draw_card_to_hand(owner.draw_pile.back()), [], 300, "额外入手")
	func on_card_drawn(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, _card: CardData, context: Dictionary = {}) -> void:
		if context.get("phase") == "opening_hand":
			if draw_count == 0:
				before_deal = _owner.hand.size() - _owner.get_starting_hand_size(context.controller.config)
			draw_action = context.controller.get_current_action_id()
			draw_count += 1

## 把正面效果的优先级与祭司的具体被动分开验证。
class StartHeal extends StatusEffect:
	var before := -1
	func _init() -> void:
		status_id = "test_start_heal"
		display_name = "回合开始治疗"
		trigger_priorities = {"on_turn_start": BattleEffectPriority.BENEFIT}
	func on_turn_start(unit: BattleUnitState, context: Dictionary = {}) -> void:
		before = unit.get_current_health()
		context.controller.heal_unit(unit, unit, 2)


class PhaseObserver extends StatusEffect:
	var events: Array[String] = []
	var start_id := 0
	var draw_id := 0
	var lethal := false
	var rescue := false
	func _init() -> void:
		status_id = "phase_observer"
		display_name = "PhaseObserver"
	func on_turn_start(unit: BattleUnitState, context: Dictionary = {}) -> void:
		var c: BattleController = context.controller
		start_id = c.get_current_action_id()
		events.append("start")
		if lethal:
			c.lose_life(unit, unit, 999)
		c.enqueue_trigger(func():
			events.append("start descendant")
			if rescue:
				c.heal_unit(unit, unit, 3), [], 300, "Start descendant")
	func on_card_drawn(_unit: BattleUnitState, _card: CardData, context: Dictionary = {}) -> void:
		var c: BattleController = context.controller
		draw_id = c.get_current_action_id()
		events.append("draw")

var failures := 0

func _ready() -> void:
	_check_phase(false, false)
	_check_phase(true, true)
	_check_phase(true, false)
	_check_opening()
	_check_opening_draw()
	_check_turn_draws()
	_check_enemy_priority()
	print("BATTLE_TURN_PHASES: %d failures" % failures)
	get_tree().quit(failures)

func _fixture() -> Dictionary:
	var c := PhaseController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	var u: BattleUnitState = c.player_units[0]
	u.character_state.weapon_equipment = null
	u.statuses.clear()
	u.hand.clear()
	u.discard_pile.clear()
	u.draw_pile.clear()
	for index in 8:
		u.draw_pile.append(CardRegistry.get_card(CardIds.BATTLE_SLAM))
	u.set_current_health(2)
	c.current_unit = u
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.START_PENDING
	return {"c": c, "u": u}

func _check_phase(lethal: bool, rescue: bool) -> void:
	var f := _fixture()
	var status := PhaseObserver.new()
	status.lethal = lethal
	status.rescue = rescue
	f.u.add_status(status)
	BattleTurnPhaseService.begin_turn(f.c, f.u)
	_expect(status.events.slice(0, 2) == ["start", "start descendant"], "start descendants precede draw")
	if lethal and not rescue:
		_expect(f.u.is_death_confirmed() and f.u.hand.is_empty() and not f.c.reached_action, "dead unit never draws or acts")
	else:
		_expect(status.draw_id > status.start_id and status.events.has("draw"), "draw is a separate action phase")
		_expect(f.c.reached_action and f.u.turn_serial == 1, "turn initialized once and enters action")
		if rescue:
			_expect(f.u.get_current_health() == 3, "same-batch rescue continues into draw")

func _check_opening() -> void:
	var f := _fixture()
	f.u.character_state.weapon_equipment = load("res://resources/items/ceremonial_sword_shield.tres").duplicate(true)
	f.c.phase = BattleController.Phase.DEPLOYMENT
	BattleTurnPhaseService.initialize_current_weapon(f.c, f.u)
	_expect(not f.u.has_used_battle_action("opening_weapon_entry"), "deployment cannot claim opening entry")
	f.c.phase = BattleController.Phase.BATTLE
	f.c.push_action_frame(BattleActionFrame.create(func():
		BattleTurnPhaseService.initialize_current_weapon(f.c, f.u)
		BattleTurnPhaseService.initialize_current_weapon(f.c, f.u)))
	var block: StatusEffect = f.u.get_status("block")
	_expect(block != null and block.stacks == 1, "one formal battle entry even if requested twice")

func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("BATTLE_TURN_PHASES: FAIL " + message)

func _check_enemy_priority() -> void:
	var f := _fixture()
	var c: BattleController = f.c
	var u: BattleUnitState = c.enemy_units[0]
	u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"fish_priest", u.unit_id)
	u.set_hex_cell(Vector2i(3, 4), c.map_data)
	u.set_current_health(1)
	u.statuses.clear()
	var anomaly := DruidDelayedDamageStatus.new()
	anomaly.stacks = 2
	u.add_status(anomaly)
	var benefit := StartHeal.new()
	u.add_status(benefit)
	c.surface_state.clear()
	c.current_unit = u
	BattleTurnPhaseService.begin_turn(c, u)
	_expect(benefit.before == 1 and u.get_current_health() == 1 and not u.is_death_confirmed(), "enemy benefit heals before same-batch penalty")
	_expect(BattleCombatConditions.on_water(c, u.cell), "priest puts water under itself")
	u.remove_status("test_start_heal")
	u.set_current_health(5)
	BattleTurnPhaseService.begin_turn(c, u)
	_expect(u.get_current_health() == 5 and u.hand.is_empty(), "standing in water does not restore passive healing or enemy draw")


func _check_turn_draws() -> void:
	var f := _fixture()
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	for leftover in [4, 1, 0]:
		var before := u.hand.size()
		BattleTurnPhaseService.begin_turn(c, u)
		_expect(u.hand.size() == before + 2, "player draws two even on first turn")
		u.current_ap = leftover
		c.push_action_frame(BattleActionFrame.create(c._resolve_turn_end_action, [u]))
		_expect(u.current_ap == 0 and u.hand.size() == before + 2, "unused AP expires without drawing")
		c.turn_flow_state = BattleController.TurnFlowState.START_PENDING


func _check_opening_draw() -> void:
	var c := PhaseController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	var unit := c.player_units[0]
	var early := OpeningObserver.new()
	early.effect_priority = BattleEffectPriority.DEPLOYMENT
	var late := OpeningObserver.new()
	late.effect_priority = BattleEffectPriority.BENEFIT
	late.order = early.order
	var gear := EquipmentData.new()
	gear.trigger_effects.assign([late, early])
	unit.character_state.weapon_equipment = gear
	unit.prepare_battle_deck(c.rng)
	_expect(unit.hand.is_empty() and not unit.draw_pile.is_empty(), "prepare deck without drawing")
	var count := mini(unit.draw_pile.size(), unit.get_starting_hand_size(c.config) + 1)
	c.phase = BattleController.Phase.BATTLE
	c.push_action_frame(BattleActionFrame.create(Callable(BattleTurnPhaseService, "collect_opening"), [c]))
	_expect(early.order == [400, 300] and early.initial_size == 0 and late.initial_size == 0, "deployment precedes benefits in the same batch")
	_expect(early.before_deal == 1 and early.draw_count == count - 1 and early.draw_action > early.initial_action, "opening cards are additional and initial draw has a separate action")
	var size := unit.hand.size()
	unit.draw_opening_hand(c.config, c.rng)
	_expect(unit.hand.size() == size, "opening hand dealt once")
