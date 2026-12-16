extends Node

## 用真实角色状态与行动框架覆盖同名份数、时点及击杀归属。
var failures := 0


func _ready() -> void:
	_modifiers()
	_movement()
	_discounts()
	for mode in ["kill", "tenacity", "second", "dual"]:
		_judgment(mode)
	print("ORDINARY_REPORT: %d failures" % failures)
	get_tree().quit(failures)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("ORDINARY_REPORT: FAIL " + message)


func _new() -> BattleController:
	var c := EnemyReworkFixture.create([&"phalanx"])
	c.current_unit = c.player_units[0]
	c.current_unit.current_ap = 4
	c.current_unit.set_hex_cell(Vector2i(4, 4), c.map_data)
	return c


func _give(u: BattleUnitState, id: String, copies := 1) -> void:
	for i in copies:
		var curse := u.character_state.acquire_curse(CurseCatalog.find(id))
		curse.transform_to_report()
		curse.report_active = true
		u.add_curse_to_zone(curse)


func _modifiers() -> void:
	var c := _new()
	var u := c.current_unit
	var a := c.player_units[1]
	var hp := u.get_max_health()
	var bonus := u.get_damage_bonus()
	var reduction := u.get_damage_reduction()
	var threat := u.get_threat_level()
	_give(u, "unrest")
	c.push_action_frame(BattleActionFrame.create(u.notify_curse_battle_started))
	_expect(u.get_max_health() == maxi(1, hp - 12) and u.has_status("tenacity"), "unrest")
	_give(u, "isolation")
	_expect(u.get_damage_bonus() == bonus + 1, "isolated")
	a.is_deployed = true
	a.set_hex_cell(Vector2i(4, 5), c.map_data)
	_expect(u.get_damage_bonus() == bonus and u.get_damage_reduction() == reduction - 2, "isolated near ally")
	var ally_reduction := a.get_damage_reduction()
	_give(u, "martyrdom", 2)
	_expect(a.get_damage_reduction() == ally_reduction + 2 and u.get_threat_level() == threat + 2, "martyrdom aura")
	a.set_hex_cell(Vector2i(8, 4), c.map_data)
	_expect(a.get_damage_reduction() == ally_reduction, "aura updates")
	_give(a, "alms")
	_expect(a.modify_healing_received(3) == 1 and u.modify_healing_received(3) == 5, "alms")
	_give(u, "blood", 2)
	var armor := u.get_armor_stacks()
	_expect(u.modify_healing_received(6) == 2 and u.get_armor_stacks() == armor + 6, "blood after alms")


func _movement() -> void:
	var c := _new()
	var u := c.current_unit
	var hp := u.get_current_health()
	var bonus := u.get_damage_bonus()
	var distance := u.get_move_distance_per_ap(c.config)
	_give(u, "ascension")
	_give(u, "cripple", 2)
	_expect(u.get_move_distance_per_ap(c.config) == distance + 1 and u.get_damage_bonus() == bonus + 4, "before movement")
	c.force_move_away(u, c.enemy_units[0].cell, 1, c.enemy_units[0])
	_expect(u.cell == Vector2i(6, 4) and u.get_current_health() == hp, "enhanced forced movement")
	for i in 2:
		c.push_action_frame(BattleActionFrame.create(u.notify_movement_completed, [{"distance": 1, "forced": false}]))
	_expect(u.get_current_health() == hp - 4 and u.get_damage_bonus() == bonus, "first voluntary movement")
	_give(u, "drowning")
	c.push_action_frame(BattleActionFrame.create(u.notify_zone_turn_end))
	_expect(u.get_current_health() == hp - 6, "dry")
	c.apply_base_surface_element(u.cell, BattleSurfaceState.Element.WATER)
	c.push_action_frame(BattleActionFrame.create(u.notify_zone_turn_end))
	_expect(u.get_current_health() == hp - 2, "wet")


func _discounts() -> void:
	var c := _new()
	var u := c.current_unit
	var hp := u.get_current_health()
	_give(u, "possession", 3)
	u.hand.clear()
	for i in 2:
		u.hand.append(CardRegistry.get_card(CardIds.BATTLE_CHARGE).duplicate(true))
	c.push_action_frame(BattleActionFrame.create(u.notify_action_phase_started))
	_expect(c.get_card_ap_cost(u, u.hand[0]) == 1 and c.get_card_ap_cost(u, u.hand[1]) == 1, "different copies discounted once")
	u.hand.pop_back()
	c.push_action_frame(BattleActionFrame.create(u.notify_zone_turn_end))
	_expect(u.get_current_health() == hp - 3 and c.get_card_ap_cost(u, u.hand[0]) == 2, "unspent penalty and cleanup")


func _judgment(mode: String) -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.enemy_units[0]
	_give(u, "judgment", 2)
	if mode == "dual":
		u.character_state.weapon_equipment = load("res://resources/items/iron_rock_pair.tres").duplicate(true)
		u.equipment_runtime_states.clear()
	var hp := u.get_current_health()
	var ap := u.current_ap
	var attack := u.get_attack()
	var target_hp := t.get_current_health()
	if mode == "kill" or mode == "tenacity":
		t.set_current_health(1)
	if mode == "tenacity":
		t.add_status(TenacityStatus.new())
	if mode == "second":
		t.set_current_health(attack + 7)
	c.push_action_frame(BattleActionFrame.create(func():
		c.perform_strike(u, t)
		if mode == "second":
			c.perform_strike(u, t)))
	if mode == "kill":
		_expect(t.is_death_confirmed() and u.current_ap == ap + 2 and u.get_current_health() == hp, "first hit kill")
	else:
		_expect(u.get_current_health() == hp - 4 and u.current_ap == ap, "failed judgment " + mode)
		if mode == "dual":
			_expect(target_hp - t.get_current_health() == attack + 12, "dual bonus")
		if mode == "second":
			_expect(t.is_death_confirmed(), "second hit killed")
		if mode == "tenacity":
			_expect(t.get_current_health() == 1, "tenacity survived")
