extends Node

var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_test_line()
	_test_spray()
	_test_spray_intervals()
	_test_rotation()
	_test_hungry()
	print("FISH_MOVE_CYCLE: %d failures" % failures)
	get_tree().quit(failures)


func _test_line() -> void:
	var map := BattleMapData.new()
	var origin := Vector2i(2, 3)
	for direction in 6:
		var cells := BattleHexLines.cells(map, origin, direction, 2)
		_check(cells.size() == 2 and BattleHexLines.through(map, origin, cells[1], 2) == cells, "axis " + str(direction))
	map.layout_rows = PackedStringArray([".......", ".......", ".......", "....#..", ".......", "......."])
	var area := BattleHexLines.cells(map, origin, 0, 3, 3)
	_check(area.size() == 7 and not area.has(Vector2i(5, 3)), "only middle line clipped")
	_check(BattleHexLines.through(map, origin, Vector2i(5, 3), 3).is_empty(), "no wall penetration")


func _fixture(id: StringName) -> BattleController:
	var c := EnemyReworkFixture.create([id])
	var t := c.player_units[0]
	var u := c.enemy_units[0]
	c.units.assign([u, t])
	c.player_units.assign([t])
	t.set_hex_cell(Vector2i(5, 4), c.map_data)
	return c


func _next(c: BattleController) -> bool:
	return behavior.choose_action({"controller": c}, c.enemy_units[0]).action_started


func _test_spray() -> void:
	var c := _fixture(&"harpoon_fish")
	var u := c.enemy_units[0]
	var t := c.player_units[0]
	var before := t.get_current_health()
	var start := u.cell
	var rng := c.rng.state
	var choices := EnemyMovePlanner.candidates(c, u)
	_check(choices.children.size() == 2 and choices.children[0].base_weight == 20, "dry land favors hide")
	_check(c.rng.state == rng and not BattleCombatConditions.on_water(c, start), "no preview side effects")
	u.enemy_state.runtime_state.harpoon_next = &"harpoon_hide"
	c._lock_enemy_intent(u)
	_check(u.enemy_state.last_move_id == &"harpoon_hide", "new water allows hide")
	_check(_next(c) and u.cell == start and t.get_current_health() < before, "no opening steps when aligned")
	for cell in BattleHexLines.cells(c.map_data, start, 0, 3):
		_check(BattleCombatConditions.on_water(c, cell), "all line cells become water " + str(cell))
	_check(_next(c) and u.get_armor_stacks() == 3 and BattleCombatConditions.on_water(c, u.cell), "move into fresh water and gain armor")
	_check(not _next(c), "stay on water")
	c.turn_order.assign([u, t])
	c.current_turn_index = 0
	c._request_turn_end(u)
	c.resolve_effect_queue()
	_check(u.has_status("river_blessing") and u.enemy_state.last_move_id == &"harpoon_pursuit", "end check precedes next declaration")


func _test_spray_intervals() -> void:
	var c := _fixture(&"harpoon_fish")
	var u := c.enemy_units[0]
	var target := c.player_units[0]
	var before := target.get_current_health()
	u.enemy_state.runtime_state.harpoon_next = &"harpoon_hide"
	c._lock_enemy_intent(u)
	var runner := c.resolution_runner
	runner.timing.enabled = true
	_check(_next(c) and target.get_current_health() < before and not BattleCombatConditions.on_water(c, target.cell), "damage first")
	runner.advance_presentation(.25)
	for cell in BattleHexLines.cells(c.map_data, u.cell, 0, 3):
		_check(BattleCombatConditions.on_water(c, cell), "one spray covers all cells in the same interval")
	runner.advance_presentation(.25)
	_check(not c.is_resolving_actions(), "empty tiles never add individual waits")


func _test_rotation() -> void:
	var c := _fixture(&"harpoon_fish")
	var u := c.enemy_units[0]
	u.enemy_state.runtime_state.harpoon_next = &"harpoon_pursuit"
	c.player_units[0].set_hex_cell(Vector2i(9, 4), c.map_data)
	c._lock_enemy_intent(u)
	_check(u.enemy_state.last_move_id == &"sprint_close" and u.enemy_state.runtime_state.harpoon_next == &"harpoon_pursuit", "sprint keeps rotation")
	c.player_units[0].set_hex_cell(Vector2i(5, 4), c.map_data)
	c._lock_enemy_intent(u)
	_check(u.enemy_state.last_move_id == &"harpoon_pursuit" and u.enemy_state.runtime_state.harpoon_next == &"harpoon_hide", "rotation at declaration")
	_check(_next(c) and _next(c) and u.current_ap == 0, "hook and follow through")
	FishMoveRules.record(u.enemy_state, &"curse")
	_check(u.enemy_state.runtime_state.harpoon_next == &"", "curse resets rotation")


func _test_hungry() -> void:
	var c := _fixture(&"hungry_fish")
	var u := c.enemy_units[0]
	var target := c.player_units[0]
	target.set_hex_cell(Vector2i(6, 4), c.map_data)
	c.apply_base_surface_element(target.cell, BattleSurfaceState.Element.WATER)
	var choices := EnemyMovePlanner.candidates(c, u)
	_check(choices.children.size() == 2 and choices.children[1].base_weight == 30, "pounce stacks two conditions")
	u.enemy_state.enemy_data.move_weights[&"fish_spray"] = 0
	c._lock_enemy_intent(u)
	_check(_next(c) and _next(c) and target.has_status("slow") and not target.has_status("stun"), "bite and slow")
	_check(EnemyMovePlanner.candidates(c, u).children.is_empty(), "pounce cannot repeat")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL " + message)
