extends Node

var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_tracking()
	_impact()
	_fixed()
	_mobility()
	_stealth()
	_cycle()
	_without_name()
	_throw_range()
	_broken()
	_funeral()
	print("PHALANX: %d failures" % failures)
	get_tree().quit(failures)


func _fixture() -> BattleController:
	var c := EnemyReworkFixture.create([&"phalanx"])
	var u := c.enemy_units[0]
	var t := c.player_units[0]
	var b := c.player_units[1]
	c.units.assign([u, t, b])
	c.player_units.assign([t, b])
	for player in c.player_units:
		player.character_state = null
		player.enemy_state = EnemyState.new()
		player.enemy_state.enemy_data = EnemyData.new()
		player.enemy_state.enemy_data.base_max_health = 100
		player.enemy_state.current_health = 100
		player.is_deployed = true
	t.set_hex_cell(Vector2i(5, 4), c.map_data)
	b.set_hex_cell(Vector2i(6, 4), c.map_data)
	t.threat_level_modifier = 2
	_check(u.get_current_health() == 120 and u.get_agility() == 3 and StunStatus.resistance(u) == 4 and u.get_strength() == 6, "stats")
	return c


func _declare(c: BattleController, id: StringName) -> EnemyIntentPlan:
	var u := c.enemy_units[0]
	var slot := PhalanxAttackEffect.CYCLE.find(id)
	if slot < 0:
		slot = PhalanxAttackEffect.BROKEN.find(id)
		var fault := StatusEffect.new()
		fault.status_id = String(id)
		u.add_status(fault)
	u.enemy_state.runtime_state.phalanx_next = slot
	c._lock_enemy_intent(u)
	_check(u.enemy_state.last_move_id == id, "declared " + str(id))
	return u.enemy_state.intent_plan


func _next(c: BattleController) -> bool:
	return behavior.choose_action({"controller": c}, c.enemy_units[0]).action_started


func _tracking() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	var a := c.player_units[0]
	var b := c.player_units[1]
	var plan := _declare(c, &"phalanx_hammer")
	var before := c.rng.state
	var warnings := EnemyIntentPresentation.area_warnings(c)
	_check(warnings.size() == 1 and warnings[0].tracking and warnings[0].cells.has(a.cell) and warnings[0].cells.has(b.cell), "yellow line")
	b.threat_level_modifier = 5
	_check(EnemyTargetSelectionService.first_threat(c, u) == b, "threat changes")
	a.set_hex_cell(Vector2i(4, 2), c.map_data)
	var moved := EnemyIntentPresentation.area_warnings(c)
	_check(not moved.is_empty() and moved[0].center == a.cell and moved[0].cells != warnings[0].cells, "locked direction follows A not B")
	a.set_hex_cell(Vector2i(6, 3), c.map_data)
	a.enter_stealth()
	_check(c.rng.state == before and plan.declarations[0].target_ids == PackedInt64Array([a.unit_id]), "preview preserves lock and RNG")
	_check(_next(c) and not _next(c) and u.current_ap == 0, "hammer paid")
	_check(a.get_current_health() == 100 and b.get_current_health() == 81, "diagonal dodge and collateral")
	_check(a.is_stealthed(), "aim without contact cannot reveal")
	_check(EnemyIntentPresentation.area_warnings(c).is_empty(), "warning cleared")
	for child in EnemyMovePlanner.candidates(c, u).children:
		_check(child.node_id != &"phalanx_hammer", "one turn interval")


func _impact() -> void:
	var c := _fixture()
	var a := c.player_units[0]
	var b := c.player_units[1]
	a.set_hex_cell(Vector2i(7, 4), c.map_data)
	b.set_hex_cell(Vector2i(8, 3), c.map_data)
	var step := _declare(c, &"phalanx_hammer").declarations[0]
	var area := EnemyMoveWarning.cells(c, c.current_unit, step)
	_check(area.cells.has(b.cell), "shockwave shown beyond hammer line")
	_check(_next(c) and a.get_current_health() == 81 and b.get_current_health() == 88, "line wins overlap, shockwave only once")
	c.map_data.layout_rows = PackedStringArray(["............", "............", "............", "............", "......#.....", "............", "............", "............", "............"])
	var zones := PhalanxAttackEffect.aimed(c.map_data, Vector2i(3, 4), Vector2i(7, 4), CardIds.ENEMY_PHALANX_HAMMER)
	_check(zones.inner.back() == Vector2i(5, 4) and zones.area.has(Vector2i(5, 3)) and not zones.area.has(Vector2i(8, 4)), "last floor before wall is impact")


func _fixed() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	_declare(c, &"phalanx_echo")
	var warnings := EnemyIntentPresentation.area_warnings(c)
	_check(not warnings.is_empty() and not warnings[0].tracking, "red rings")
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(4, 4), c.map_data)
	c.player_units[1].set_hex_cell(Vector2i(9, 4), c.map_data)
	var latest := EnemyIntentPresentation.area_warnings(c)
	_check(not latest.is_empty() and latest[0].cells == warnings[0].cells, "fixed warning")
	_check(_next(c) and not _next(c) and u.current_ap == 1, "fixed echo launches and stands")
	_check(c.player_units[0].get_current_health() == 91 and c.player_units[0].has_status("stun") and c.player_units[1].get_current_health() == 100, "inner stun at original center, outside safe")
	c = _fixture()
	c.player_units[1].set_hex_cell(Vector2i(7, 4), c.map_data)
	_declare(c, &"phalanx_echo")
	_check(_next(c) and c.player_units[0].get_current_health() == 84 and c.player_units[1].get_current_health() == 84 and not c.player_units[0].has_status("stun"), "outer damage at two and four")


func _mobility() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	c.player_units[1].set_hex_cell(Vector2i(7, 4), c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(6, 4), c.map_data)
	_declare(c, &"phalanx_press")
	_check(EnemyIntentPresentation.area_warnings(c)[0].cells.has(c.player_units[0].cell), "press predicts from landing")
	_check(_next(c) and u.voluntary_steps == 2 and u.current_ap == 2, "two-step press inside one paid action")
	_check(c.player_units[0].get_current_health() == 88 and c.player_units[0].has_status("stun"), "press damage and stun")
	c = _fixture()
	u = c.enemy_units[0]
	c.player_units[0].set_hex_cell(Vector2i(9, 4), c.map_data)
	c.player_units[1].set_hex_cell(Vector2i(9, 3), c.map_data)
	_declare(c, &"phalanx_press")
	_check(_next(c) and u.voluntary_steps == 3 and u.permits_steps(1), "press without old three-step limit")


func _stealth() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	u.enter_stealth()
	var plan := _declare(c, &"phalanx_hammer")
	_check(EnemyIntentPresentation.area_warnings(c).is_empty() and plan.declarations[0].target_ids.is_empty(), "concealed declaration")
	c.player_units[1].threat_level_modifier = 5
	u.leave_stealth()
	_check(plan.declarations[0].target_ids == PackedInt64Array([c.player_units[1].unit_id]), "lock at reveal")


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error("FAIL " + message)
		failures += 1


func _cycle() -> void:
	var c := _fixture()
	var u := c.current_unit
	ChapterOneEnemyRules.on_battle_started(c)
	_check(u.has_status("phalanx_mechanism"), "mechanism shown from deployment")
	for id in PhalanxAttackEffect.BROKEN:
		var move := ChapterOneEnemyRules.move_for(u, id)
		_check(not RulesTextFormatter.format_enemy_data(u.enemy_state.enemy_data).contains(move.label), "do not show broken moves in advance")
	for i in 8:
		var slot := i % 4
		var broken := String(PhalanxAttackEffect.BROKEN[slot])
		var expected: StringName = PhalanxAttackEffect.BROKEN[slot] if u.has_status(broken) else PhalanxAttackEffect.CYCLE[slot]
		var label := ChapterOneEnemyRules.move_for(u, PhalanxAttackEffect.BROKEN[slot]).label
		var seen: Dictionary = u.enemy_state.runtime_state.get("revealed_faults", {})
		_check(RulesTextFormatter.format_enemy_unit(u).contains(label) == seen.has(PhalanxAttackEffect.BROKEN[slot]), "fault status does not reveal moves")
		c._lock_enemy_intent(u)
		_check(RulesTextFormatter.format_enemy_unit(u).contains(label) == u.has_status(broken), "reveal only with declaration")
		_check(u.enemy_state.last_move_id == expected, "skip advances, fault replaces same slot " + str(i))
		u.turn_serial = i + 1
		ChapterOneEnemyRules.on_turn_ended(c, u)
		PhalanxAttackEffect.malfunction(c, u)
		var count := 0
		for id in PhalanxAttackEffect.BROKEN:
			count += int(u.has_status(String(id)))
		_check(count == mini(3, (i + 1) / 2), "one new fault every two own turns")
	c = _fixture()
	u = c.current_unit
	u.enemy_state.runtime_state.phalanx_next = 3
	c.player_units[0].set_hex_cell(Vector2i(10, 4), c.map_data)
	c.player_units[1].set_hex_cell(Vector2i(10, 5), c.map_data)
	c._lock_enemy_intent(u)
	_check(u.enemy_state.last_move_id == &"sprint_close" and u.enemy_state.runtime_state.phalanx_next == 3, "sprint preserves slot")


func _without_name() -> void:
	for move in [&"phalanx_press", &"phalanx_hammer", &"phalanx_derail"]:
		var c := _fixture()
		var u := c.current_unit
		var t := c.player_units[0]
		t.set_hex_cell(Vector2i(11, 4), c.map_data)
		c.player_units[1].is_deployed = false
		var d := _declare(c, move).declarations[0]
		_expect_direction(c, u, t, d, move)


func _expect_direction(c: BattleController, u: BattleUnitState, t: BattleUnitState, d: EnemyIntentDeclaration, move: StringName) -> void:
	_check(d.target_ids.is_empty() and not d.warning_cells.is_empty(), "direction without name " + move)
	_check(_next(c), "directional cast " + move)
	if move == &"phalanx_press":
		_check(u.cell == Vector2i(6, 4), "advance without reachable target")
	else:
		_check(t.get_current_health() < 100 and not t.has_status("stun"), "shockwave can reach beyond center " + move)


func _throw_range() -> void:
	var c := _fixture()
	var u := c.current_unit
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(11, 4), c.map_data)
	c.player_units[1].is_deployed = false
	c.map_data.high_ground.append(u.cell)
	c.apply_base_surface_element(u.cell, BattleSurfaceState.Element.AIR)
	var plan := _declare(c, &"phalanx_derail")
	_check(plan.declarations[0].target_ids.has(t.unit_id), "throw range includes height and wind")
	u.add_status(RangerBlindStatus.new())
	_check(not _next(c) and not u.enemy_state.runtime_state.has("hammer_cell") and u.current_ap == 4, "blind invalidates named throw before payment")
	c = _fixture()
	t = c.player_units[0]
	u = c.current_unit
	c.map_data.high_ground.append(u.cell)
	_declare(c, &"phalanx_derail")
	_check(_next(c) and t.get_current_health() == 82, "high ground applies once to thrown damage")
	PhalanxAttackEffect.retrieve(c, u)
	_check(t.get_current_health() == 72, "return is not another throw")


func _broken() -> void:
	for id in PhalanxAttackEffect.BROKEN + [&"phalanx_overturn"]:
		var c := _fixture()
		var u := c.current_unit
		var t := c.player_units[0]
		var d := _declare(c, id).declarations[0]
		_check(not EnemyMoveWarning.cells(c, u, d).is_empty(), "warning " + id)
		_check(_next(c) and t.get_current_health() < 100, "paid attack " + id)
		match id:
			&"phalanx_derail":
				_check(t.get_current_health() == 84 and u.enemy_state.runtime_state.has("hammer_cell"), "thrown hammer remains")
				u.set_hex_cell(Vector2i(2, 4), c.map_data)
				var hp := t.get_current_health()
				PhalanxAttackEffect.retrieve(c, u)
				_check(hp - t.get_current_health() == 10 and not u.enemy_state.runtime_state.has("hammer_cell"), "return includes landing")
			&"phalanx_shatter", &"phalanx_overturn":
				var broken: bool = id == &"phalanx_shatter"
				_check(t.get_current_health() == (78 if broken else 83) and u.has_status("phalanx_exposure"), "gear and disk")
				var before := u.get_current_health()
				c.apply_damage(t, u, 4, "正面", {"attack": true})
				t.set_hex_cell(Vector2i(1, 4), c.map_data)
				c.apply_damage(t, u, 4, "背面", {"attack": true})
				_check(before - u.get_current_health() == (16 if broken else 12), "exposure angle")
			&"phalanx_crack":
				_check(not t.has_status("stun") and c.player_units[1].cell.x == 8, "broken bell pushes")
			&"phalanx_brake":
				_check(not t.has_status("stun") and u.cell == Vector2i(9, 4), "brake ignores units")


func _funeral() -> void:
	for ap in [2, 3]:
		var c := _fixture()
		var u := c.current_unit
		var s := u.enemy_state
		s.battle_curse_id = "blood"
		EnemyCurseRules.install(s)
		var plan := _declare(c, &"phalanx_echo")
		_check(plan.declarations.size() == 2 and plan.get_slot_cap(1) == 0, "funeral shares one slot")
		var id := StringName(s.curse_move.action_ids[0])
		u.current_ap = ap
		c.player_units[0].set_hex_cell(Vector2i(10, 4), c.map_data)
		c.player_units[1].set_hex_cell(Vector2i(10, 5), c.map_data)
		_check(_next(c) == (ap >= 3) and EnemyMoveAuthority.available(u, id), "bell first")
		_check(_next(c) == (ap >= 3) and EnemyMoveAuthority.available(u, id) == (ap < 3), "curse after empty bell")
		_check(s.runtime_state.phalanx_next == 0, "fourth slot completed")
