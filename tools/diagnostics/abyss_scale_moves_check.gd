extends Node

## 预警与发动使用同一敌人，分别改变位置、额外费用、坚韧及甲板占用。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_charge()
	_coast()
	_hunt()
	_sink()
	_hide()
	_feast()
	print("ABYSS_SCALE: %d failures" % failures)
	get_tree().quit(failures)


func _new() -> BattleController:
	var c := EnemyReworkFixture.create([&"abyss_scale"])
	var t := c.player_units[0]
	c.player_units.assign([t])
	c.units.assign([t, c.current_unit])
	c._rebuild_turn_order()
	ChapterOneEnemyRules.on_battle_started(c)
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


func _charge() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	c.map_data.layout_rows = PackedStringArray(["............", "............", "............", "............", "........#...", "............", "............", "............", "............"])
	t.set_hex_cell(Vector2i(6, 5), c.map_data)
	_declare(c, &"abyss_charge")
	var d := u.enemy_state.intent_plan.declarations[0]
	t.set_hex_cell(Vector2i(6, 4), c.map_data)
	var area := EnemyMoveWarning.cells(c, u, d)
	_expect(area.get("tracking", false) and area.cells.back() == Vector2i(7, 4), "charge tracks up to reef")
	var hp := t.get_current_health()
	_expect(_step(c) and u.cell == Vector2i(7, 4), "cross target and stop before reef")
	_expect(u.get_current_health() == 94 and hp - t.get_current_health() == 8, "reef damage and hit")
	_expect(not _step(c) and u.current_ap == 1, "reef prevents otherwise legal bite")
	_expect(_weights(c).get(&"abyss_charge") == 5, "repeat penalty")


func _coast() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	u.set_hex_cell(Vector2i(7, 4), c.map_data)
	t.set_hex_cell(Vector2i(10, 4), c.map_data)
	var before := t.get_current_health()
	u.enter_stealth()
	_declare(c, &"abyss_charge")
	_expect(_weights(c).get(&"abyss_charge") == 10, "hidden branch ignores repeat penalty")
	_expect(_step(c) and u.cell == Vector2i(11, 4), "coast is not a reef")
	_expect(before - t.get_current_health() == 12 and not u.is_stealthed(), "ambush charge")
	_expect(_step(c) and before - t.get_current_health() == 18 and u.current_ap == 0, "separate bite without multiplier")


func _hunt() -> void:
	for ap in [3, 4]:
		var c := _new()
		var u := c.current_unit
		var t := c.player_units[0]
		var before := t.get_current_health()
		u.current_ap = ap
		_declare(c, &"abyss_hunt")
		_expect(EnemyMovePosition.reserve(c, u, u.enemy_state.intent_plan.move, 4) == 4, "one abyss surcharge")
		_expect(_step(c) and u.cell_distance_to(t) == 1 and before - t.get_current_health() == 6, "hunt approaches two steps")
		_step(c)
		_expect(before - t.get_current_health() == (12 if ap == 4 else 6), "bite gated by AP " + str(ap))


func _sink() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(1, 4), c.map_data)
	_declare(c, &"abyss_sink")
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.warning_cells.has(t.cell) and AbyssScaleRules.is_deck(c, d.warning_origin), "ship forecast")
	t.set_hex_cell(Vector2i(10, 4), c.map_data)
	_expect(_step(c) and not AbyssScaleRules.is_deck(c, d.warning_origin), "empty center still sinks")
	var count := 0
	for cell in c.map_data.get_all_cells():
		count += int(AbyssScaleRules.is_deck(c, cell))
	_expect(count == 26 and u.cell_distance_to(t) > 1, "only one tile sinks")
	for cell in c.map_data.get_all_cells():
		c.surface_state.set_terrain(cell, BattleSurfaceState.Terrain.ABYSS)
	_expect(not _weights(c).has(&"abyss_sink"), "exhausted deck disabled")


func _hide() -> void:
	var c := _new()
	var u := c.current_unit
	var origin := u.cell
	_declare(c, &"abyss_hide")
	_expect(_step(c) and u.is_stealthed() and u.cell != origin and c.map_data.get_distance(origin, u.cell) <= 5, "dive and hide")
	_expect(u.cell_distance_to(c.player_units[0]) >= 2 and not _step(c), "stand clear")
	var w := _weights(c)
	_expect(w.size() == 2 and w.get(&"abyss_charge") == 10 and w.get(&"abyss_sink") == 10, "two hidden moves only")
	_declare(c, &"abyss_sink")
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.warning_cells.is_empty(), "no early area while hidden")
	u.leave_stealth()
	_expect(not d.warning_cells.is_empty(), "reveal publishes locked cells")


func _feast() -> void:
	for mode in ["ap", "range", "heal", "tenacity", "lethal", "execute"]:
		var c := _new()
		var u := c.current_unit
		var t := c.player_units[0]
		var threshold := floori(t.get_max_health() * 0.25)
		t.set_current_health(threshold + 3)
		_expect(_weights(c).get(&"abyss_gluttony") == 100, "soft execute")
		t.set_current_health(threshold + 2)
		_expect(_weights(c).get(&"abyss_gluttony") == 500, "hard execute")
		_declare(c, &"abyss_gluttony")
		match mode:
			"ap": u.current_ap = 2
			"range": t.set_hex_cell(Vector2i(10, 4), c.map_data)
			"heal": t.set_current_health(t.get_max_health())
			"tenacity": t.add_status(TenacityStatus.new())
			"lethal":
				t.set_current_health(1)
				t.add_status(TenacityStatus.new())
		_step(c)
		var failed: bool = mode in ["ap", "range"]
		_expect(EnemyMoveAuthority.available(u, CardIds.ENEMY_ABYSS_GLUTTONY) == failed, "feast limit " + mode)
		_expect(u.get_current_health() == (100 if failed or mode == "execute" else 85), "backlash " + mode)
		_expect(t.is_death_confirmed() == (mode == "execute"), "death check " + mode)
		if not failed:
			_expect(u.current_ap == 1, "curse ignores abyss surcharge")


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ABYSS_SCALE: FAIL " + label)
