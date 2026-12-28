extends Node

var failures := 0
var events: Array[String] = []
var first_scope: WarriorFinisherScope

func _ready() -> void:
	_check_nested()
	_check_pause()
	_check_lock()
	_check_plain_nested()
	_check_cards()
	_check_finisher_chain()
	print("WARRIOR_STANCE: %d failures" % failures)
	get_tree().quit(failures)

func _fixture() -> BattleController:
	var c := BattleController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	c.phase = BattleController.Phase.BATTLE
	for u in c.player_units:
		u.statuses.clear()
		u.character_state.weapon_equipment = null
	c.current_unit = c.player_units[0]
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	return c

func _check_nested() -> void:
	var c := _fixture()
	var u: BattleUnitState = c.player_units[0]
	c.push_action_frame(BattleActionFrame.create(func():
		_expect(WarriorStanceService.enter_stance(c, u), "first entry")
		_expect(not WarriorStanceService.enter_stance(c, u), "repeat entry is inert")
		first_scope = WarriorStanceService.begin_finisher(c, u)
		first_scope.additions.append(func():
			_expect(WarriorStanceService.has_stance(u), "stance during additions")
			events.append("addition"))
		first_scope.rewards.append(func():
			_expect(not WarriorStanceService.has_stance(u), "reward after stance ended")
			events.append("reward"))
		c.enqueue_trigger(func():
			c.push_action_frame(BattleActionFrame.create(func():
				_expect(WarriorStanceService.begin_finisher(c, u) == first_scope, "nested scope shared")
				_expect(WarriorStanceService.has_stance(u), "nested frame retains stance")
				events.append("nested"))), [], 300, "nested trigger")))
	_expect(events == ["nested", "addition", "reward"], "nested frames before single finisher completion")
	_expect(not WarriorStanceService.has_stance(u) and c.resolution_runner.action_roots.is_empty(), "zero AP finisher cleans up")
	c.resolution_runner.reset()

func _check_pause() -> void:
	var c := _fixture()
	var u: BattleUnitState = c.player_units[0]
	var card := CardRegistry.get_card(CardIds.BATTLE_SLAM)
	u.hand.assign([card, CardRegistry.get_card(CardIds.BATTLE_SLAM)])
	c.push_action_frame(BattleActionFrame.create(func():
		WarriorStanceService.enter_stance(c, u)
		WarriorStanceService.begin_finisher(c, u)
		c.enqueue_trigger(func():
			c.resolution_runner.request_hand_card_choice(u, card, 0, 1, "choose", func(_cards: Array):
				_expect(WarriorStanceService.has_stance(u), "resumed choice retains stance")), [], 300, "choice")))
	_expect(c.resolution_runner.has_pending_hand_card_choice() and WarriorStanceService.has_stance(u), "pause holds finisher")
	var selected: Array[CardData] = []
	c.resolution_runner.submit_hand_card_choice(selected)
	_expect(not WarriorStanceService.has_stance(u), "choice descendants finish before ending")
	c.resolution_runner.reset()

func _check_lock() -> void:
	var c := _fixture()
	var u: BattleUnitState = c.player_units[0]
	var other: BattleUnitState = c.player_units[1]
	c.push_action_frame(BattleActionFrame.create(func():
		_expect(WarriorStanceService.begin_finisher(c, u) == null, "no stance no finisher")
		WarriorStanceService.enter_stance(c, u)
		WarriorStanceService.enter_stance(c, other)
		var a := WarriorStanceService.begin_finisher(c, u)
		var b := WarriorStanceService.begin_finisher(c, other)
		_expect(a != b and a.owner == u and b.owner == other, "owners isolated")))
	_expect(not WarriorStanceService.has_stance(u) and not WarriorStanceService.has_stance(other), "both scopes finish")
	WarriorStanceService.enter_stance(c, u)
	u.start_turn(c.config)
	_expect(WarriorStanceService.has_stance(u), "stance persists across turns")
	BattleDeathService.clear_battle_statuses(c.player_units)
	_expect(not WarriorStanceService.has_stance(u), "battle cleanup")
	c.resolution_runner.reset()

func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("WARRIOR_STANCE: FAIL " + message)

func _check_plain_nested() -> void:
	var c := _fixture()
	var u: BattleUnitState = c.player_units[0]
	var observed: Array[bool] = []
	c.push_action_frame(BattleActionFrame.create(func():
		WarriorStanceService.enter_stance(c, u)
		var scope := WarriorStanceService.begin_finisher(c, u)
		c.push_action_frame(BattleActionFrame.create(func():
			observed.append(WarriorStanceService.has_stance(u))
			observed.append(WarriorStanceService.begin_finisher(c, u) == scope)))
	))
	_expect(observed == [true, true] and not WarriorStanceService.has_stance(u), "plain nested action shares root finisher and ends only once")

func _check_cards() -> void:
	var f := WarriorWeaponTestFixture.create("heavy_greatsword")
	var card := CardRegistry.get_card(CardIds.DEFENSIVE_STANCE)
	f.u.character_state.reserve_weapon_equipment = null
	f.u.hand.assign([card])
	_expect(not card.has_momentum and f.c.play_card(f.u, card, [f.u]), "defensive stance playable without reserve or momentum")
	_expect(f.u.current_ap == 9 and WarriorStanceService.has_stance(f.u) and AttackDefenseStatus.amount(f.u, AttackDefenseStatus.REDUCTION) == 8, "defensive stance grants one action reduction")
	f = WarriorWeaponTestFixture.create("heavy_greatsword")
	card = CardRegistry.get_card(CardIds.BATTLE_CHARGE)
	f.u.discard_pile.assign([card])
	_expect(not card.has_momentum and not f.c.play_card(f.u, card, [f.e], {}, CardEnums.CardPlayMode.MOMENTUM), "charge has no momentum")
	f.u.discard_pile.clear()
	f.u.hand.assign([card])
	WarriorStanceService.enter_stance(f.c, f.u)
	var damage: int = f.u.build_strike_profile_object().primary_base_damage + f.u.build_strike_profile_object().primary_damage_bonus
	var start: Vector2i = f.u.cell
	_expect(f.c.play_card(f.u, card, [f.e.cell]), "charge in stance")
	_expect(f.u.cell == start + Vector2i(5, 0) and WarriorStanceService.has_stance(f.u) and 1000 - f.e.get_current_health() == damage + 3, "stance extends charge and empowers first contact")
	f = WarriorWeaponTestFixture.create("iron_rock_pair")
	card = CardRegistry.get_card(CardIds.GATHER_MOMENTUM_WHIRLWIND)
	f.u.hand.assign([card])
	_expect(f.c.play_card(f.u, card, [f.u]), "gather accepted")
	_expect(f.u.current_ap == 9 and f.u.get_armor_stacks() == 4 and WarriorStanceService.has_stance(f.u), "gather one AP four armor stance")
	_expect(f.u.get_equipment_runtime_state(f.weapon).get_counter(IronRockPairEffect.REMAINING) == 2, "gather does not consume strike charges")
	f = WarriorWeaponTestFixture.create("heavy_greatsword")
	card = CardRegistry.get_card(CardIds.GATHER_MOMENTUM_WHIRLWIND)
	f.u.discard_pile.assign([card])
	damage = (f.u.build_strike_profile_object().primary_base_damage + f.u.build_strike_profile_object().primary_damage_bonus)
	_expect(f.c.play_card(f.u, card, [], {"equipment_slot": "weapon"}, CardEnums.CardPlayMode.MOMENTUM), "whirlwind works without stance")
	_expect(f.u.current_ap == 8 and f.u.exiled_pile.has(card) and 1000 - f.e.get_current_health() == damage, "plain whirlwind pays two AP no finisher bonus")
	f = WarriorWeaponTestFixture.create("clockwork_gear_pair")
	card = CardRegistry.get_card(CardIds.WARRIOR_ADVANCE_RETREAT)
	f.u.hand.assign([card])
	_expect(f.c.play_card(f.u, card, [f.e], {"equipment_slot": "weapon"}), "advance with clockwork accepted")
	_expect(f.u.get_armor_stacks() == 4 and WarriorStanceService.has_stance(f.u) and f.u.current_ap == 8, "mid-strike stance cannot change paid ordinary mode to finisher")

class FinisherProbe extends StatusEffect:
	var after_strike := false
	var during_stance := false
	var completion: Dictionary = {}
	func _init() -> void:
		status_id = "finisher_probe"
		display_name = "FinisherProbe"
		effect_priority = 400
	func on_after_strike(unit: BattleUnitState, context: Dictionary = {}) -> void:
		if after_strike: return
		after_strike = true
		during_stance = WarriorStanceService.has_stance(unit)
		var c: BattleController = context.controller
		c.lose_life(unit, unit, 999)
		c.push_action_frame(BattleActionFrame.create(func(): c.heal_unit(unit, unit, 3)))
	func on_ap_action_completed(unit: BattleUnitState, _spent: int, _context: Dictionary = {}) -> void:
		completion = {"stance": WarriorStanceService.has_stance(unit), "ap": unit.current_ap, "stun": unit.get_status("stun").stacks, "hp": unit.get_current_health()}

func _check_finisher_chain() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var probe := FinisherProbe.new()
	var stun := StunStatus.new()
	stun.stacks = 3
	f.u.add_status(stun)
	f.u.add_status(probe)
	WarriorStanceService.enter_stance(f.c, f.u)
	var card := CardRegistry.get_card(CardIds.GATHER_MOMENTUM_WHIRLWIND)
	f.u.discard_pile.assign([card])
	_expect(f.c.play_card(f.u, card, [], {"equipment_slot": "weapon"}, CardEnums.CardPlayMode.MOMENTUM), "integrated whirlwind accepted")
	_expect(probe.during_stance and f.u.get_current_health() == 3 and not f.u.is_death_confirmed(), "nested strike healing completes while stance retained")
	_expect(probe.completion == {"stance": false, "ap": 9, "stun": 3, "hp": 3}, "finisher and refund precede AP completion")
	_expect(stun.stacks == 3 and not f.c.is_resolving_actions(), "stun remains after the full chain")
