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
	_support_spacing()
	_blessed_charge()
	_sword()
	_diagonal_charge()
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


func _support_spacing() -> void:
	for id in [&"fish_priest", &"high_priest"]:
		var c := EnemyReworkFixture.create([id, &"fish_guard"])
		var u := c.current_unit
		var guard := c.enemy_units[1]
		guard.set_hex_cell(Vector2i(1, 4), c.map_data)
		var target := c.player_units[0]
		target.set_hex_cell(Vector2i(9, 4), c.map_data)
		u.enemy_state.intent_plan = EnemyMovePlanner.commit(c, u, null, 1)
		_expect(_step(c) and u.cell_distance_to(guard) <= 3 and u.cell_distance_to(target) < 6, "support keeps pace with the guard " + str(id))


func _guard() -> void:
	var c := _new(&"fish_champion")
	var a := c.current_unit
	var h := c.enemy_units[1]
	var p := c.enemy_units[2]
	var t := c.player_units[0]
	h.set_hex_cell(Vector2i(3, 5), c.map_data)
	p.set_hex_cell(Vector2i(2, 5), c.map_data)
	ChapterOneEnemyRules.on_battle_started(c)
	_expect(h.get_max_health() == 52 and h.has_status("guard"), "guard deployment")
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
	_expect(p.get_current_health() == p.get_max_health(), "different allies have independent limits")
	c.perform_strike(t, p)
	_expect(p.get_current_health() < p.get_max_health(), "the same ally is protected once")
	GuardStatus.temporary_layer(h)
	var prior := p.get_current_health()
	c.perform_strike(t, p)
	_expect(p.get_current_health() == prior, "second layer enables one more interception")
	c.perform_strike(t, p)
	_expect(p.get_current_health() < prior, "new layer keeps existing records")
	h.get_status("guard").on_turn_start(h)
	_expect(h.get_status("guard").stacks == 1, "extra layer expires")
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
	for active in [true, false]:
		var c := _new(&"fish_guard")
		var u := c.current_unit
		var p := c.enemy_units[2]
		var t := c.player_units[0]
		ChapterOneEnemyRules.on_battle_started(c)
		_expect(not _weights(c).has(&"guard_cover"), "no dry transfer")
		var water := Vector2i(2, 5)
		c.apply_base_surface_element(water, BattleSurfaceState.Element.WATER)
		p.set_current_health(5)
		_expect(_weights(c).get(&"guard_cover") == 28, "critical rescue")
		var hp := t.get_current_health()
		if active:
			_declare(c, &"guard_cover")
			_expect(_step(c) and u.current_ap == 1 and u.cell == water, "active transfer")
		else:
			_expect(GuardStatus.receiver(c, t, p, true) == u and u.cell != water, "preview leaves guard untouched")
			u.gain_armor(20)
			c.current_unit = t
			c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(t, p)))
			_expect(p.get_current_health() == 5 and u.current_ap == 4 and u.cell == water, "passive transfer")
		_expect(t.get_current_health() < hp, "strike after transfer active=%s" % active)
	var c := _new(&"fish_guard")
	ChapterOneEnemyRules.on_battle_started(c)
	var u := c.current_unit
	var t := c.player_units[0]
	var start := t.cell
	_declare(c, &"guard_bash")
	_expect(not _weights(c).has(&"guard_bash"), "spray interval")
	_expect(_step(c) and t.cell != start and c.surface_state.is_water(start), "spray pushes and wets")
	c = _new(&"fish_guard", 3)
	t = c.player_units[0]
	_declare(c, &"guard_stab")
	c.current_unit.enemy_state.intent_plan.opening_movement_started = true
	var hp := t.get_current_health()
	_expect(_step(c) and t.get_current_health() == hp - 7 and t.has_status("slow"), "guard reach three damage=%d slow=%s pos=%s" % [hp - t.get_current_health(), t.has_status("slow"), c.current_unit.cell])
	c = _new(&"fish_guard")
	u = c.current_unit
	ChapterOneEnemyRules.on_battle_started(c)
	_declare(c, &"guard_brace")
	u.enemy_state.intent_plan.opening_movement_started = true
	_expect(_step(c) and u.get_armor_stacks() == 6 and u.get_status("guard").stacks == 2, "temporary guard layer")


func _priest() -> void:
	var c := _new(&"fish_priest")
	var u := c.current_unit
	var ally := c.enemy_units[1]
	ally.set_current_health(6)
	_expect(_weights(c).get(&"priest_heal") == 10 and _weights(c).get(&"priest_tide") == 20, "bless or heal")
	_declare(c, &"priest_tide")
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.warning_cells.has(ally.cell) and d.warning_cells.size() == 19, "tide preannounced")
	# 唤雨祷歌先铺水，基础治疗 5 享受水格加成后向下取整为 7。
	_expect(_step(c) and u.current_ap == 2 and ally.get_current_health() == 13, "tide heals after flooding")
	for cell in d.warning_cells:
		_expect(BattleCombatConditions.on_water(c, cell), "water on empty announced cell")
	c = _new(&"fish_priest")
	u = c.current_unit
	_declare(c, &"priest_heal")
	_expect(_step(c), "bless")
	var id := "tide_blessing_" + str(u.unit_id)
	for target in c.enemy_units:
		if target.has_status(id):
			ally = target
	var boon := ally.get_status(id) as TideBlessingStatus
	_expect(boon != null and boon.charges == 1, "one charge")
	TideBlessingStatus.grant(u, ally, false)
	_expect(boon != null and boon.charges == 2 and boon.get_damage_bonus(ally, {"strike": true}) == 2, "stack blessing")
	c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(u, u, 999)))
	_expect(not ally.has_status(id), "death clears blessing")
	for wet in [true, false]:
		c = _new(&"fish_priest", 3)
		var t := c.player_units[0]
		var water := t.cell if wet else Vector2i(5, 4)
		c.apply_base_surface_element(water, BattleSurfaceState.Element.WATER)
		_declare(c, &"priest_strike")
		var hp := t.get_current_health()
		_expect(_step(c) and hp > t.get_current_health() and t.cell == water and t.has_status("ranger_rooted") == wet, "root or pull")


func _blessed_charge() -> void:
	var c := _new(&"fish_champion", 4)
	var u := c.current_unit
	var priest := c.enemy_units[2]
	var t := c.player_units[0]
	u.set_current_health(2)
	WarriorStanceService.enter_stance(c, u, {})
	u.enemy_state.last_move_id = &"champion_parry"
	TideBlessingStatus.grant(priest, u, false)
	TideBlessingStatus.grant(priest, u, false)
	var boon := u.get_status("tide_blessing_" + str(priest.unit_id)) as TideBlessingStatus
	_declare(c, &"champion_charge")
	var target_hp := t.get_current_health()
	_expect(_step(c) and boon.charges == 1 and u.get_current_health() == 2 + target_hp - t.get_current_health(), "charge consumes one lifesteal")
	var after := u.get_current_health()
	_expect(_step(c) and boon.charges == 0 and u.get_current_health() > after, "finisher consumes its own lifesteal")
	_expect(boon.stacks == 2 and u.get_current_health() == 2 + target_hp - t.get_current_health(), "weapon bonus remains after both charges")


func _sword() -> void:
	for mode in ["normal", "short", "interrupted"]:
		var c := _new(&"fish_champion")
		var u := c.current_unit
		var t := c.player_units[0]
		var w := _weights(c)
		_expect(u.get_agility() == 6 and u.get_move_distance(c.config) == 4, "champion sword agility and movement")
		_expect(w.size() == 1 and w.get(&"champion_parry") == 10, "sword set")
		_declare(c, &"champion_parry")
		if mode != "interrupted":
			_expect(_step(c) and u.get_armor_stacks() == 4 and WarriorStanceService.has_stance(u), "parry stance")
		u.turn_serial += 1
		u.current_ap = 3 if mode == "short" else 4
		t.set_hex_cell(Vector2i(7, 4), c.map_data)
		_declare(c, &"champion_charge")
		var before := t.get_current_health()
		_expect(_step(c) and u.enemy_state.active_weapon_index == 1 and t.get_current_health() < before, "charge and equip spear")
		_expect(u.get_agility() == 6 and u.get_move_distance(c.config) == 4, "champion spear agility and movement")
		var ap := u.current_ap
		var again := _step(c)
		_expect(again == (mode == "normal") and u.current_ap == (0 if again else ap), "independent finisher cost " + mode)
		_expect(WarriorStanceService.has_stance(u) == (mode == "short"), "stance consumed only by finisher " + mode)


func _diagonal_charge() -> void:
	var c := _new(&"fish_champion")
	var u := c.current_unit
	var t := c.player_units[0]
	_declare(c, &"champion_parry")
	_declare(c, &"champion_charge")
	t.set_hex_cell(Vector2i(6, 2), c.map_data)
	var plan := u.enemy_state.intent_plan
	var preview := EnemyMoveWarning.cells(c, u, plan.declarations[0])
	_expect(preview.tracking and preview.cells.has(t.cell), "spear tracks off-axis after declaration")
	var hp := t.get_current_health()
	_expect(_step(c) and hp > t.get_current_health() and u.current_ap == 2, "diagonal hit pays for one charge")
	_step(c)
	_expect(plan.declarations[1].completed_action_count == 0 and u.current_ap == 2, "walking after charge does not buy a finisher")


func _spear() -> void:
	var c := _new(&"fish_champion", 3)
	var u := c.current_unit
	u.enemy_state.switch_weapon()
	_expect(_weights(c).get(&"champion_double") == 20, "spear edge")
	_declare(c, &"champion_double")
	_expect(_step(c) and u.has_status("opportunity"), "spear opportunity")
	_expect(_weights(c).get(&"champion_cleave") == 24, "cleave follows spear")
	u.current_ap = 4
	_declare(c, &"champion_cleave")
	c.player_units[0].set_hex_cell(Vector2i(11, 8), c.map_data)
	_expect(_step(c) and u.enemy_state.active_weapon_index == 0, "empty area still switches")


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FISH_FORMATION: FAIL " + label)
