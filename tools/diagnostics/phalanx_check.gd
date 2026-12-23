extends Node

var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_tracking()
	_impact()
	_fixed()
	_mobility()
	_stealth()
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
	_check(u.get_current_health() == 66 and u.get_agility() == 2 and u.get_strength() == 6, "stats")
	return c


func _declare(c: BattleController, id: StringName) -> EnemyIntentPlan:
	var u := c.enemy_units[0]
	var data := u.enemy_state.enemy_data
	var before := data.move_weights
	data.move_weights = {id: 10}
	c._lock_enemy_intent(u)
	data.move_weights = before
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
	_check(a.get_current_health() == 100 and b.get_current_health() == 84, "diagonal dodge and collateral")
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
	_check(_next(c) and a.get_current_health() == 84 and b.get_current_health() == 89, "line wins overlap, shockwave only once")
	c.map_data.layout_rows = PackedStringArray(["............", "............", "............", "............", "......#.....", "............", "............", "............", "............"])
	var zones := PhalanxAttackEffect.aimed(c.map_data, Vector2i(3, 4), Vector2i(7, 4), CardIds.ENEMY_PHALANX_HAMMER)
	_check(zones.line.back() == Vector2i(5, 4) and zones.area.has(Vector2i(5, 3)) and not zones.area.has(Vector2i(7, 4)), "last floor before wall is impact")


func _fixed() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	_declare(c, &"phalanx_echo")
	var warnings := EnemyIntentPresentation.area_warnings(c)
	_check(not warnings.is_empty() and not warnings[0].tracking, "red rings")
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(4, 4), c.map_data)
	c.player_units[1].set_hex_cell(Vector2i(8, 4), c.map_data)
	var latest := EnemyIntentPresentation.area_warnings(c)
	_check(not latest.is_empty() and latest[0].cells == warnings[0].cells, "fixed warning")
	_check(_next(c) and not _next(c) and u.current_ap == 1, "fixed echo launches and stands")
	_check(c.player_units[0].get_current_health() == 91 and c.player_units[0].has_status("stun") and c.player_units[1].get_current_health() == 100, "inner stun at original center, outside safe")
	c = _fixture()
	c.player_units[1].set_hex_cell(Vector2i(7, 4), c.map_data)
	_declare(c, &"phalanx_echo")
	_check(_next(c) and c.player_units[0].get_current_health() == 85 and c.player_units[1].get_current_health() == 85 and not c.player_units[0].has_status("stun"), "outer damage at two and four")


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
	_declare(c, &"wander")
	_check(_next(c) and u.voluntary_steps == 3 and not u.permits_steps(1), "three steps including free movement")
	_check(not c.move_unit_to_cell(u, Vector2i(7, 4)), "direct submission also capped")
	u.start_turn(c.config)
	_check(u.permits_steps(3), "own turn reset")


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
