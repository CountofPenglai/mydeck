extends Node
var _exit_code := 0

func _ready() -> void:
	_test_unarmed_fallback()
	_test_next_card_damage_bonus(WarriorWeaponTestFixture.create("heavy_greatsword").u)
	_test_core_weapons()
	_test_burst_weapons()
	_test_tide_and_clockwork()
	_test_ember_alternate_origin()
	print("WARRIOR_WEAPONS: completed")
	get_tree().quit(_exit_code)

func _test_core_weapons() -> void:
	var f := WarriorWeaponTestFixture.create("ceremonial_sword_shield")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var e: BattleUnitState = f.e
	_expect(u.get_armor_stacks() == 5 and u.get_armor_limit() == u.get_strength() + 3, "ceremonial initial entry")
	c.push_action_frame(BattleActionFrame.create(func(): c.apply_damage(e, u, 5, "test", {"strike": true})))
	_expect(WarriorStanceService.has_stance(u) and u.get_status("block") == null, "fully absorbed attack enters stance")
	_expect(u.get_equipment_actions().is_empty(), "sword shield has no old prepare")
	WarriorStanceService.end_stance(c, u)
	u.gain_armor(1)
	c.push_action_frame(BattleActionFrame.create(func():
		c.apply_damage(e, u, 1, "first", {"attack": true})
		c.apply_damage(e, u, 4, "last", {"attack": true})))
	_expect(not WarriorStanceService.has_stance(u), "later unabsorbed segment prevents stance")
	u.gain_armor(4)
	c.push_action_frame(BattleActionFrame.create(func():
		c.apply_damage(e, u, 3, "absorbed", {"attack": true})
		c.lose_life(u, u, 1)))
	_expect(WarriorStanceService.has_stance(u), "unrelated life payment does not invalidate defense")
	f = WarriorWeaponTestFixture.create("mountain_cleaver")
	c = f.c; u = f.u; e = f.e
	WarriorStanceService.enter_stance(c, u)
	var health := u.get_current_health()
	c.push_action_frame(BattleActionFrame.create(func(): c.apply_damage(e, u, 1)))
	_expect(health - u.get_current_health() == 3, "cleaver incoming +2 before defense")
	u.add_status(BlockStatus.new())
	health = u.get_current_health()
	c.push_action_frame(BattleActionFrame.create(func(): c.apply_damage(e, u, 3)))
	_expect(u.get_current_health() == health, "cleaver vulnerability remains blockable")
	f = WarriorWeaponTestFixture.create("lion_greatsword")
	c = f.c; u = f.u; e = f.e
	_expect(f.weapon.back_face == null, "iron oath has no inverted face")
	var without_stance := u.build_strike_profile_object().primary_damage_bonus
	WarriorStanceService.enter_stance(c, u)
	_expect(without_stance - u.build_strike_profile_object().primary_damage_bonus == 2, "iron oath ordinary damage +2")
	c.push_action_frame(BattleActionFrame.create(func():
		for index in 3:
			c.perform_strike(u, e)
		c.switch_prepared_weapon(u)))
	_expect(u.get_armor_stacks() == 3, "three strikes award armor once even after switch")
	c.push_action_frame(BattleActionFrame.create(func(): c.switch_prepared_weapon(u)))
	u.draw_pile.assign([CardRegistry.get_card(CardIds.BATTLE_SLAM), CardRegistry.get_card(CardIds.BATTLE_SLAM)])
	var before := u.discard_pile.size()
	c.push_action_frame(BattleActionFrame.create(func(): u.notify_equipment_turn_start({"controller": c})))
	_expect(u.discard_pile.size() == before + 2 and not WarriorStanceService.has_stance(u), "iron oath start mills two then ends stance")
	_expect(u.get_armor_stacks() == 3, "milling grants no attack armor")

func _test_unarmed_fallback() -> void:
	var state := CharacterState.new()
	state.character_data = CharacterData.new()
	state.character_data.base_attack_range = 4
	var profile := state.build_strike_profile_object("unarmed")
	var options := state.get_attack_weapon_options()
	if profile.primary_base_damage != 1 or profile.primary_range != 1:
		_fail("WARRIOR_WEAPONS: unarmed strike profile is not 1 damage / 1 range")
	if state.get_attack_range("unarmed") != 1:
		_fail("WARRIOR_WEAPONS: unarmed attack range inherited the character template")
	if options.size() != 1 \
			or int(options[0].get("base_damage", 0)) != 1 \
			or int(options[0].get("range", 0)) != 1:
		_fail("WARRIOR_WEAPONS: unarmed weapon option is not 1 damage / 1 range")


func _test_next_card_damage_bonus(warrior: BattleUnitState) -> void:
	warrior.pending_next_card_damage_bonus = 0
	warrior.active_card_damage_bonuses.clear()
	var card_a := CardData.new()
	var card_b := CardData.new()
	warrior.gain_next_card_damage_bonus(3)
	warrior.bind_next_card_damage_bonus(card_a)
	warrior.gain_next_card_damage_bonus(2)
	if warrior.get_next_card_damage_bonus({"source": card_a}) != 3:
		_fail("WARRIOR_WEAPONS: active card damage bonus incorrect")
	if warrior.get_next_card_damage_bonus({"source": card_b}) != 0:
		_fail("WARRIOR_WEAPONS: next-card bonus leaked to another card")
	warrior.finish_next_card_damage_bonus(card_a)
	if warrior.pending_next_card_damage_bonus != 2:
		_fail("WARRIOR_WEAPONS: bonus gained during a card did not remain pending")
	warrior.bind_next_card_damage_bonus(card_b)
	warrior.finish_next_card_damage_bonus(card_b)



func _expect(ok: bool, message: String) -> void:
	if not ok:
		_fail("WARRIOR_WEAPONS: " + message)

func _fail(message: String) -> void:
	_exit_code = 1
	push_error(message)

func _test_burst_weapons() -> void:
	var f := WarriorWeaponTestFixture.create("iron_rock_pair")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var e: BattleUnitState = f.e
	var amounts: Array[int] = []
	var strike_ids: Array[int] = []
	c.basic_attack_triggered.connect(func(ctx: Dictionary): strike_ids.append(int(ctx.strike_id)))
	c.push_action_frame(BattleActionFrame.create(func():
		for index in 3:
			amounts.append(c.perform_strike(u, e))
		_expect(not c.can_activate_equipment_action(u, u.get_equipment_actions({"controller": c})[0].effect), "cannot switch midway through card")))
	_expect(amounts.size() == 3 and amounts[0] == amounts[1] and amounts[1] == amounts[2], "first action empowers every hit")
	_expect(strike_ids.size() == 3 and strike_ids[0] != strike_ids[1] and strike_ids[1] != strike_ids[2], "each independent strike has unique identity")
	var action: Dictionary = u.get_equipment_actions({"controller": c})[0]
	_expect(not c.can_activate_equipment_action(u, action.effect), "three hits still count as one action")
	for i in 2:
		c.push_action_frame(BattleActionFrame.create(func(): amounts.append(c.perform_strike(u, e))))
	_expect(amounts[3] == amounts[0] and amounts[3] - amounts[4] == 6, "second action grants +3 to both hands, third has no bonus")
	_expect(c.can_activate_equipment_action(u, action.effect), "two completed actions unlock free switch")
	c.activate_equipment_action(u, action.effect)
	c.push_action_frame(BattleActionFrame.create(func(): c.switch_prepared_weapon(u)))
	_expect(u.get_equipment_runtime_state(f.weapon).get_counter(IronRockPairEffect.REMAINING) == 2, "recut restores two bursts")
	f = WarriorWeaponTestFixture.create("ember_iron_greataxe")
	c = f.c; u = f.u; e = f.e
	var runtime := u.get_equipment_runtime_state(f.weapon)
	runtime.set_counter(EmberIronGreataxeEffect.EMBERS, 6)
	e.enemy_state.damage_reduction = 2
	e.gain_armor(3)
	WarriorStanceService.enter_stance(c, u)
	c.push_action_frame(BattleActionFrame.create(func():
		var context := {"controller": c}
		var scope := WarriorStanceService.begin_finisher(c, u, context)
		_expect(scope == WarriorStanceService.begin_finisher(c, u, context), "nested ember finisher shares snapshot")
		# 新弃牌产生的余烬不属于已消费快照；切出不取消已取得的爆发。
		u.draw_pile.assign([CardRegistry.get_card(CardIds.BATTLE_SLAM)])
		u.mill_cards(1, context)
		c.enqueue_effect(Callable(c, "switch_prepared_weapon"), [u], 0, "切出")))
	_expect(1000 - e.get_current_health() == 7, "six embers fixed 12 minus reduction2 armor3")
	_expect(runtime.get_counter(EmberIronGreataxeEffect.EMBERS) == 1, "new embers retained after snapshot and switch")
	_expect(u.get_armor_stacks() == 0 and not WarriorStanceService.has_stance(u), "no old cutout armor and finisher ends")

func _test_tide_and_clockwork() -> void:
	for count in [1, 2, 3]:
		var f := WarriorWeaponTestFixture.create("molten_blackstone_pair")
		var c: BattleController = f.c
		var u: BattleUnitState = f.u
		var e: BattleUnitState = f.e
		var runtime := u.get_equipment_runtime_state(f.weapon)
		_expect(u.get_damage_reduction() == 1 and u.get_threat_level() == 1, "tide baseline defense")
		WarriorStanceService.enter_stance(c, u)
		_expect(u.get_damage_reduction() == 2 and u.get_threat_level() == 2, "stance boosts tide defense and threat")
		for index in count:
			u.add_status(BlockStatus.new())
			c.push_action_frame(BattleActionFrame.create(func():
				c.apply_damage(e, u, 10, "attack", {"attack": true})
				c.apply_damage(e, u, 0, "second part", {"attack": true})
				c.apply_damage(e, u, 0, "surface", {"environmental": true})))
		_expect(runtime.get_counter(MoltenBlackstoneEffect.TIDES) == count, "attack group grants one tide even when blocked")
		c.push_action_frame(BattleActionFrame.create(func(): c.switch_prepared_weapon(u)))
		var receiver := u.character_state.weapon_equipment
		var buff: EquipmentTideBuff = u.get_equipment_runtime_state(receiver).get_data("tide_buff")
		_expect(buff != null and buff.amount == count and buff.remaining_turns == count, "tide amount equals duration")
		var before := u.build_strike_profile_object().primary_damage_bonus
		c.current_unit = e
		c.push_action_frame(BattleActionFrame.create(func(): e.notify_equipment_turn_end({"controller": c})))
		_expect(buff.remaining_turns == count, "other turn does not tick tide")
		c.current_unit = u
		for index in count:
			c.push_action_frame(BattleActionFrame.create(func(): u.notify_equipment_turn_end({"controller": c})))
		_expect(before - u.build_strike_profile_object().primary_damage_bonus == count and buff.amount == 0, "own ends expire exact tide bonus")
		buff.apply(receiver, 3)
		c.push_action_frame(BattleActionFrame.create(func(): c.switch_prepared_weapon(u)))
		_expect(buff.amount == 0, "receiver switching out clears tide immediately")
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var e: BattleUnitState = f.e
	var runtime := u.get_equipment_runtime_state(f.weapon)
	var profile := u.build_strike_profile_object()
	_expect(profile.primary_base_damage == 6 and not profile.add_offhand and u.get_damage_reduction() == 1, "clockwork axe6 shield1 no offhand attack")
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, e)))
	_expect(WarriorStanceService.has_stance(u), "clockwork strike enters stance")
	u.draw_pile.assign([CardRegistry.get_card(CardIds.BATTLE_SLAM)])
	var before := u.hand.size()
	var ap := u.current_ap
	var action: Dictionary = u.get_equipment_actions({"controller": c})[0]
	_expect(c.activate_equipment_action(u, action.effect), "clockwork startup")
	_expect(u.hand.size() == before + 1 and u.current_ap == ap + 1 and not WarriorStanceService.has_stance(u), "startup draws and refunds after end")
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, e)))
	_expect(not WarriorStanceService.has_stance(u), "entry quota spent even after startup")
	WarriorStanceService.enter_stance(c, u)
	c.push_action_frame(BattleActionFrame.create(func():
		WarriorStanceService.begin_finisher(c, u, {"controller": c})))
	_expect(u.current_ap == ap + 1, "refund quota shared between cards and startup")
	c.push_action_frame(BattleActionFrame.create(func(): c.switch_prepared_weapon(u)))
	u.start_turn(c.config)
	c.push_action_frame(BattleActionFrame.create(func(): c.switch_prepared_weapon(u)))
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, e)))
	_expect(WarriorStanceService.has_stance(u) and runtime.get_counter(ClockworkGearEffect.ENTRY_TURN) == u.turn_serial, "reserve crossing own turn refreshes quota")
	ap = u.current_ap
	c.push_action_frame(BattleActionFrame.create(func():
		WarriorStanceService.begin_finisher(c, u, {"controller": c})
		c.switch_prepared_weapon(u)))
	_expect(u.current_ap == ap + 1, "qualified refund retained after switching out")
	c.push_action_frame(BattleActionFrame.create(func(): c.switch_prepared_weapon(u)))
	u.start_turn(c.config)
	c.current_unit = e
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, e)))
	_expect(not WarriorStanceService.has_stance(u), "off-turn strike cannot enter stance")
	WarriorStanceService.enter_stance(c, u)
	ap = u.current_ap
	c.push_action_frame(BattleActionFrame.create(func(): WarriorStanceService.begin_finisher(c, u, {"controller": c})))
	_expect(u.current_ap == ap, "off-turn finisher cannot refund")

func _test_ember_alternate_origin() -> void:
	var f := WarriorWeaponTestFixture.create("ember_iron_greataxe")
	var ally: BattleUnitState = f.c.player_units[1]
	ally.is_deployed = true
	ally.set_hex_cell(Vector2i(6, 4), f.c.map_data)
	f.e.set_hex_cell(Vector2i(7, 4), f.c.map_data)
	# 活根等敌方召唤物仅属于units，不在遭遇enemy_units表。
	f.c.enemy_units.erase(f.e)
	var origin := DruidBorrowedOriginStatus.new()
	origin.status_id = "diagnostic_origin"
	origin.source_unit = ally
	origin.source_turn_serial = ally.turn_serial
	f.u.add_status(origin)
	f.u.get_equipment_runtime_state(f.weapon).set_counter(EmberIronGreataxeEffect.EMBERS, 2)
	WarriorStanceService.enter_stance(f.c, f.u)
	f.c.push_action_frame(BattleActionFrame.create(func():
		WarriorStanceService.begin_finisher(f.c, f.u, {"controller": f.c})
		f.c.switch_prepared_weapon(f.u)))
	_expect(f.e.get_current_health() == 996, "ember burst includes alternate weapon origin after switching out")
