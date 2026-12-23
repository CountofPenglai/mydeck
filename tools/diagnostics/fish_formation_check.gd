extends Node

## 按公开招式驱动实际执行，验证受击归属、声明间隔、武器切换与真实费用。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_pool()
	_guard()
	_dual_guard()
	_guard_actions()
	_priest()
	_sword()
	_spear()
	print("FISH_FORMATION: %d failures" % failures)
	get_tree().quit(failures)


func _pool() -> void:
	var seen := {}
	for encounter in ChapterOneEnemyCatalog.STRONG_ENCOUNTERS:
		var members: Array = encounter.enemies
		var pair := str(members)
		_expect(members.size() == 2 and not seen.has(pair), "strong pair is unique")
		_expect(members[encounter.empowered_slot] == (&"fish_champion" if members.has(&"fish_champion") else &"fish_priest"), "explicit strongest")
		seen[pair] = true
	_expect(seen.size() == 3, "three strong pairs")


func _new(id: StringName, distance := 1) -> BattleController:
	var c := EnemyReworkFixture.create([id, &"fish_guard", &"fish_priest"])
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(3 + distance, 4), c.map_data)
	c.player_units.assign([t])
	c.units.assign([t, c.enemy_units[0], c.enemy_units[1], c.enemy_units[2]])
	c.enemy_units[1].set_hex_cell(Vector2i(3, 6), c.map_data)
	c.enemy_units[2].set_hex_cell(Vector2i(2, 6), c.map_data)
	c._rebuild_turn_order()
	return c


func _weights(c: BattleController) -> Dictionary:
	var before := c.rng.state
	var weights := {}
	for node in EnemyMovePlanner.candidates(c, c.current_unit).children:
		weights[node.node_id] = node.base_weight
	_expect(c.rng.state == before, "read-only decision")
	return weights


func _declare(c: BattleController, key: StringName) -> void:
	var u := c.current_unit
	var data := u.enemy_state.enemy_data
	var weights := data.move_weights
	data.move_weights = {key: 10}
	c._lock_enemy_intent(u)
	data.move_weights = weights
	_expect(u.enemy_state.last_move_id == key, "declaration " + key)


func _step(c: BattleController) -> bool:
	return behavior.choose_action({"controller": c}, c.current_unit).action_started


func _guard() -> void:
	var c := _new(&"fish_champion")
	var a := c.current_unit
	var h := c.enemy_units[1]
	var p := c.enemy_units[2]
	var t := c.player_units[0]
	h.set_hex_cell(Vector2i(3, 5), c.map_data)
	p.set_hex_cell(Vector2i(2, 5), c.map_data)
	ChapterOneEnemyRules.on_battle_started(c)
	_expect(h.get_max_health() == 25 and h.has_status("guard"), "guard deployment")
	var hp := h.get_current_health()
	c.perform_strike_with_options(t, a, null, 0, 1.0, "范围", "", {"area_strike": true})
	_expect(h.get_current_health() == hp and a.get_current_health() < a.get_max_health(), "area strike does not redirect")
	var before := a.get_current_health()
	c.apply_damage(t, a, 1, "单体法术")
	_expect(a.get_current_health() == before - 1 and h.get_current_health() == hp, "spell not intercepted")
	h.gain_armor(15)
	c.perform_strike(t, a)
	_expect(h.get_armor_stacks() < 15 and a.get_current_health() == before - 1, "guard uses own armor")
	c.perform_strike(t, p)
	_expect(p.get_current_health() < p.get_max_health(), "one shared use per round")
	c.battle_round += 1
	var second := p.get_current_health()
	c.perform_strike(t, p)
	_expect(p.get_current_health() == second, "refresh on new round")
	c.battle_round += 1
	h.set_hex_cell(Vector2i(9, 6), c.map_data)
	c.perform_strike(t, p)
	_expect(p.get_current_health() < second, "distance breaks guard")


func _dual_guard() -> void:
	var c := _new(&"fish_champion")
	var a := c.current_unit
	var g := c.enemy_units[1]
	var other := c.enemy_units[2]
	var t := c.player_units[0]
	g.set_hex_cell(Vector2i(3, 5), c.map_data)
	other.set_hex_cell(Vector2i(2, 4), c.map_data)
	c.turn_order.assign([other, g, a, t])
	g.add_status(GuardStatus.new())
	other.add_status(GuardStatus.new())
	t.character_state.weapon_equipment = load("res://resources/items/iron_rock_pair.tres").duplicate(true)
	t.equipment_runtime_states.clear()
	var profile := t.build_strike_profile_object()
	_expect(profile.add_offhand, "dual fixture")
	var before := other.get_current_health()
	var predicted := profile.primary_base_damage + profile.primary_damage_bonus + profile.offhand_base_damage + profile.offhand_damage_bonus
	c.perform_strike(t, a)
	_expect(a.get_current_health() == a.get_max_health() and before - other.get_current_health() == predicted, "both segments hit first guard")
	_expect(g.get_current_health() == g.get_max_health() and (g.get_status("guard") as GuardStatus).used_round < 0, "no linked redirect")
	c.perform_strike(t, a)
	_expect(g.get_current_health() < g.get_max_health(), "second independent attack may use next guard")


func _guard_actions() -> void:
	var c := _new(&"fish_guard")
	var u := c.current_unit
	var t := c.player_units[0]
	_expect(_weights(c).get(&"guard_cover") == 20, "restore cover")
	_declare(c, &"guard_cover")
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.target_ids.size() == 1, "ally announced")
	_expect(_step(c) and u.get_armor_stacks() == 5 and u.current_ap == 2, "walk then shield")
	_expect(not _step(c), "keeps formation on closing")
	c = _new(&"fish_guard")
	u = c.current_unit
	_declare(c, &"guard_cover")
	var locked := u.enemy_state.intent_plan.declarations[0].target_ids
	for ally in c.enemy_units:
		if locked.has(ally.unit_id):
			ally.set_hex_cell(Vector2i(10, 5), c.map_data)
	_step(c)
	_expect(u.get_armor_stacks() == 0 and not u.enemy_state.action_uses.has(CardIds.ENEMY_GUARD_COVER), "no substitution for unreachable ally")
	c = _new(&"fish_guard")
	u = c.current_unit
	t = c.player_units[0]
	t.gain_armor(20)
	_declare(c, &"guard_bash")
	_expect(not _weights(c).has(&"guard_bash"), "bash interval")
	_expect(_step(c) and t.has_status("stun") and t.get_armor_stacks() == 15, "stun after full block")
	c = _new(&"fish_guard", 2)
	t = c.player_units[0]
	_declare(c, &"guard_stab")
	var hp := t.get_current_health()
	_expect(_step(c) and t.get_current_health() == hp - 5, "guard reach two")


func _priest() -> void:
	var c := _new(&"fish_priest")
	var u := c.current_unit
	var ally := c.enemy_units[1]
	_expect(not _weights(c).has(&"priest_heal") and _weights(c).get(&"priest_tide") == 20, "no healing at full health")
	_declare(c, &"priest_tide")
	_expect(_weights(c).get(&"priest_tide") == 10, "water half after ally bonus")
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.warning_cells.has(ally.cell) and d.warning_cells.size() == 7, "tide preannounced")
	ally.set_hex_cell(Vector2i(10, 5), c.map_data)
	_expect(_step(c) and u.current_ap == 2, "tide paid")
	for cell in d.warning_cells:
		_expect(BattleCombatConditions.on_water(c, cell), "water on empty announced cell")
	c = _new(&"fish_priest")
	u = c.current_unit
	ally = c.enemy_units[1]
	u.set_current_health(u.get_max_health() - 2)
	_expect(_weights(c).get(&"priest_heal") == 5, "light wound")
	ally.set_current_health(6)
	_expect(_weights(c).get(&"priest_heal") == 20, "priority heal ally")
	_declare(c, &"priest_heal")
	_expect(_step(c) and ally.get_current_health() == 10 and u.current_ap == 3, "actual heal")
	_expect(not _weights(c).has(&"priest_heal"), "heal interval")
	c = _new(&"fish_priest")
	var t := c.player_units[0]
	var hp := t.get_current_health()
	_declare(c, &"priest_strike")
	_expect(_step(c) and c.current_unit.get_armor_stacks() == 3 and hp - t.get_current_health() == 6, "staff and three armor")


func _sword() -> void:
	var c := _new(&"fish_champion")
	var u := c.current_unit
	var t := c.player_units[0]
	var w := _weights(c)
	_expect(w.size() == 3 and w.get(&"champion_parry") == 15 and not w.has(&"champion_recall"), "sword set")
	_declare(c, &"champion_parry")
	_expect(not _weights(c).has(&"champion_parry"), "parry interval")
	_expect(_step(c) and u.get_armor_stacks() == 8 and u.get_status_damage_bonus() == 0, "parry bonus waits")
	u.turn_serial += 1
	u.current_ap = 4
	FishChampionRules.on_turn_started(c, u)
	var before := t.get_current_health()
	_declare(c, &"champion_thrust")
	_expect(_step(c) and before - t.get_current_health() == 10, "parry + finisher + spear")
	_expect(u.enemy_state.active_weapon_index == 1 and not WarriorStanceService.has_stance(u), "completed switch")
	c = _new(&"fish_champion", 4)
	_expect(_weights(c).get(&"champion_thrust") == 20, "approach bonus")
	_declare(c, &"champion_thrust")
	c.current_unit.current_ap = 0
	_step(c)
	_expect(c.current_unit.enemy_state.active_weapon_index == 0, "interrupted switch")
	c = _new(&"fish_champion")
	t = c.player_units[0]
	before = t.get_current_health()
	_declare(c, &"champion_cleave")
	_expect(_step(c) and before - t.get_current_health() == 6, "sword cleave")


func _spear() -> void:
	for key in [&"champion_charge", &"champion_double", &"champion_recall"]:
		var c := _new(&"fish_champion", 2)
		var u := c.current_unit
		u.enemy_state.switch_weapon()
		var t := c.player_units[0]
		var w := _weights(c)
		_expect(w.size() == 3 and w.get(&"champion_charge") == 20, "spear set")
		t.set_current_health(ceili(t.get_max_health() * 0.5) + 2)
		var before := t.get_current_health()
		_declare(c, key)
		_expect(_step(c) and before - t.get_current_health() == {&"champion_charge": 6, &"champion_double": 11, &"champion_recall": 5}[key], "spear damage " + key)
		_expect(u.enemy_state.active_weapon_index == (0 if key == &"champion_recall" else 1), "weapon after " + key)


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FISH_FORMATION: FAIL " + label)
