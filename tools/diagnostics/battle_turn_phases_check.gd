extends Node

class PhaseController extends BattleController:
	var reached_action := false
	func _finish_turn_start_action(unit: BattleUnitState) -> void:
		reached_action = unit != null and unit.is_alive()
		turn_flow_state = TurnFlowState.ACTIVE if reached_action else TurnFlowState.IDLE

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
	c.apply_base_surface_element(u.cell, BattleSurfaceState.Element.WATER)
	c.resolve_effect_queue()
	c.current_unit = u
	BattleTurnPhaseService.begin_turn(c, u)
	_expect(u.get_current_health() == 1 and not u.is_death_confirmed(), "enemy benefit heals before same-batch penalty; not clamped to zero first")
