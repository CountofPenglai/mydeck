extends Node

var failures := 0
const MOMENTUM := CardEnums.CardPlayMode.MOMENTUM

func _ready() -> void:
	_payments()
	_abyss()
	_finishers()
	_dual()
	print("TALENT_WARRIOR: %d failures" % failures)
	get_tree().quit(failures)


func _check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		printerr("TALENT_WARRIOR: FAIL " + text)


func _payments() -> void:
	var f := WarriorWeaponTestFixture.create("heavy_greatsword")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var e: BattleUnitState = f.e
	var card := load("res://resources/cards/wound_forged_bulwark.tres").duplicate() as CardData
	u.character_state.learned_talents = PackedStringArray(["veteran", "blood_throne"])
	u.discard_pile.append(card)
	u.current_ap = 0
	var hp := u.get_current_health()
	_check(c.can_play_card_with_mode(u, card, MOMENTUM), "free first")
	_check(not c.play_card(u, card, [e], {}, MOMENTUM) and WarriorTalentRules.veteran(u, MOMENTUM), "invalid target")
	_check(c.play_card(u, card, [u], {}, MOMENTUM), "first momentum")
	_check(u.hand.has(card) and not u.has_card_in_exile(card) and u.current_ap == 0 and hp == u.get_current_health(), "free and returned")
	u.discard_card(card)
	u.set_current_health(6)
	_check(not c.can_play_card_with_mode(u, card, MOMENTUM), "cannot die from deficit")
	u.set_current_health(7)
	_check(c.play_card(u, card, [u], {}, MOMENTUM) and u.has_card_in_exile(card) and u.get_current_health() == 1 and u.current_ap == 0, "pay momentum with HP")
	u.start_turn(c.config)
	_check(WarriorTalentRules.veteran(u, MOMENTUM), "resets")
	card = card.duplicate()
	u.hand.append(card)
	u.set_current_health(6)
	u.current_ap = 0
	_check(not c.can_play_card_with_mode(u, card, CardEnums.CardPlayMode.NORMAL), "two AP short")
	u.current_ap = 1
	_check(c.play_card(u, card, [u]) and u.current_ap == 0 and u.get_current_health() == 3, "one AP plus three life")
	_check(WarriorTalentRules.veteran(u, MOMENTUM), "normal does not consume")


func _abyss() -> void:
	for veteran in [false, true]:
		var f := WarriorWeaponTestFixture.create("heavy_greatsword")
		var c: BattleController = f.c
		var u: BattleUnitState = f.u
		var card := load("res://resources/cards/wound_forged_bulwark.tres").duplicate() as CardData
		u.discard_pile.append(card)
		if veteran:
			u.character_state.learned_talents = PackedStringArray(["veteran"])
		c.surface_state.set_base_element(u.cell, BattleSurfaceState.Element.WATER)
		var cost := 1 if veteran else 3
		_check(c.get_card_ap_cost_for_mode(u, card, MOMENTUM) == cost - 1, "water alone has no AP tax")
		f.e.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"abyss_scale", 17)
		u.current_ap = cost - 1
		_check(not c.can_play_card_with_mode(u, card, MOMENTUM) and not c.can_preview_card_targets(u, card, [u], "", MOMENTUM), "check combined AP")
		_check(not c.play_card(u, card, [u], {}, MOMENTUM) and u.current_ap == cost - 1 and u.discard_pile.has(card), "reject partial payment")
		u.current_ap = cost
		_check(c.play_card(u, card, [u], {}, MOMENTUM) and u.current_ap == 0, "pay abyss once")
		_check(not c._is_abyss_card_surcharge_pending(u, card), "surcharge consumed")


func _finishers() -> void:
	var f := WarriorWeaponTestFixture.create("heavy_greatsword")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var e: BattleUnitState = f.e
	u.character_state.learned_talents = PackedStringArray(["immortal", "wrath"])
	u.set_current_health(8)
	var before := e.get_current_health()
	WarriorStanceService.enter_stance(c, u)
	for i in 2:
		c.push_action_frame(BattleActionFrame.create(func(): WarriorStanceService.begin_finisher(c, u)))
		_check(WarriorStanceService.has_stance(u) == (i == 0), "retain first only")
	_check(u.get_current_health() == 12 and e.get_current_health() == before - 8, "heal once wrath twice")
	var base := u.build_strike_profile_object().primary_damage_bonus
	u.character_state.learned_talents = PackedStringArray(["blood_finisher", "war_god"])
	_check(u.build_strike_profile_object().primary_damage_bonus == base + 2, "war god bonus in weapon profile")
	u.prepare_battle_deck(c.rng)
	var hand := u.hand.size()
	var ap := u.current_ap
	WarriorStanceService.enter_stance(c, u)
	for i in 2:
		c.push_action_frame(BattleActionFrame.create(func(): WarriorStanceService.begin_finisher(c, u)))
	_check(u.get_current_health() == 8 and u.current_ap == ap + 2 and u.hand.size() == hand + 2, "blood triggers twice")
	_check(WarriorStanceService.has_stance(u) and u.get_damage_reduction() >= 2, "war god")


func _dual() -> void:
	var f := WarriorWeaponTestFixture.create("iron_rock_pair")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var e: BattleUnitState = f.e
	var first: EquipmentData = f.weapon
	var second := load("res://resources/items/mountain_cleaver.tres").duplicate(true) as EquipmentData
	u.character_state.reserve_weapon_equipment = second
	WarriorStanceService.enter_stance(c, u)
	var before := u.build_strike_profile_object()
	u.character_state.learned_talents = PackedStringArray(["master_arms", "swap_training"])
	var profile := u.build_strike_profile_object()
	_check(profile.primary_damage_bonus == before.primary_damage_bonus + 3 and profile.primary_base_damage == before.primary_base_damage, "passive only")
	_check(u.get_equipment_actions().size() == 1, "reserve active hidden")
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, e)))
	var ap := u.current_ap
	c.push_action_frame(BattleActionFrame.create(func(): c.switch_prepared_weapon(u)))
	_check(u.character_state.weapon_equipment == second and u.current_ap == ap + 1, "swap once")
	_check(u.get_equipment_runtime_state(first).get_counter(IronRockPairEffect.REMAINING) == 2, "reserve recut")
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, e)))
	_check(u.get_equipment_runtime_state(first).get_counter(IronRockPairEffect.REMAINING) == 1, "independent counters")
