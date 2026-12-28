extends Node

## 按公开招式驱动实际执行，验证受击归属、声明间隔、武器切换与真实费用。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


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


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("BASTION: FAIL " + label)


func _new(ids: Array[StringName], distance := 1) -> BattleController:
	var c := EnemyReworkFixture.create(ids, 2)
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(3 + distance, 4), c.map_data)
	c.player_units.assign([t])
	c.units.assign([t])
	c.units.append_array(c.enemy_units)
	c._rebuild_turn_order()
	return c


func _ready() -> void:
	_deployment()
	_dance()
	_rank()
	_volley()
	_charge()
	_sideways()
	_tracking_and_lances()
	_charge_damage()
	_interruption()
	_no_repeat()
	print("SPECTRAL: %d failures" % failures)
	get_tree().quit(failures)


func _scene(cursed := false, curse := "blood") -> BattleController:
	var c := _new([&"spectral_knight"], 3)
	var k := c.current_unit
	if cursed:
		k.enemy_state.battle_curse_id = curse
		EnemyCurseRules.install(k.enemy_state)
		k.turn_serial = 3
		c.battle_round = 3
	ChapterTwoEnemyRules.on_battle_started(c)
	return c


func _placement(c: BattleController, i: int, cell: Vector2i) -> void:
	var slots: Array = c.current_unit.enemy_state.runtime_state.relics
	for item in slots:
		if item.cell == cell:
			item.cell = slots[i].cell
			break
	slots[i].cell = cell


func _deployment() -> void:
	var c := _scene()
	var k := c.current_unit
	_expect(k.get_max_health() == 182 and k.get_attack() == 6 and k.get_agility() == 9 and k.get_move_distance(c.config) == 5, "panel")
	_expect(c.battle_objects.size() == 6, "six sleeping relics")
	for relic in c.battle_objects:
		_expect(not relic.blocks_movement() and not relic.blocks_line_of_sight(), "passable")
		for other in c.battle_objects:
			if relic != other:
				_expect(c.map_data.get_distance(relic.cell, other.cell) >= 2, "spread")
	_placement(c, 0, c.player_units[0].cell)
	_declare(c, &"spectral_dance")
	var first := c.enemy_units[1]
	_expect(first.cell != c.player_units[0].cell and first.cell_distance_to(c.player_units[0]) == 1, "relocate before warning")
	_expect(k.current_ap == 4 and first.get_current_health() == 5 and first.get_max_health() == 5 and first.is_flying() and not BattleMinionRules.blocks_victory(first), "free wake")
	c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(null, k, k.get_current_health()), [], 0, "骑士死亡"))
	_expect(not first.is_alive() and not c.enemy_units[2].is_alive(), "death recalls all")


func _start(c: BattleController) -> void:
	c.battle_round += 1
	c._rebuild_turn_order()
	c.current_unit.turn_serial += 1


func _act(c: BattleController, u: BattleUnitState) -> bool:
	c.current_unit = u
	u.current_ap = 4
	return u.enemy_state.enemy_data.behavior.choose_action({"controller": c}, u).action_started


func _dance() -> void:
	var c := _scene()
	var k := c.current_unit
	var t := c.player_units[0]
	_placement(c, 0, Vector2i(6, 3))
	_placement(c, 1, Vector2i(6, 5))
	_declare(c, &"spectral_dance")
	_start(c)
	var hp := t.get_current_health()
	var origin := k.cell
	_expect(_step(c) and k.current_ap == 2 and k.cell != origin and k.get_armor_stacks() == 8, "guard transfer")
	_expect(_step(c) and _step(c) and k.current_ap == 0, "two independent commands")
	for i in [1, 2]:
		var child := c.enemy_units[i]
		_expect(_act(c, child) and child.has_status("opportunity") and child.get_armor_stacks() == 4, "sword readies watch")
		c.push_action_frame(BattleActionFrame.create(func(): ChapterTwoEnemyRules.on_turn_ended(c, child), [], 0, "跨回合留场"))
		_expect(child.is_alive(), "guard persists")
	_expect(hp == t.get_current_health() and c.battle_objects.size() == 4, "watch is not an attack")
	var sword := c.enemy_units[1]
	sword.set_hex_cell(Vector2i(4, 4), c.map_data)
	c.current_unit = t
	c.turn_order.assign([sword, t])
	c.push_action_frame(BattleActionFrame.create(func():
		OpportunityStatus.interrupt(c, t, Vector2i(7, 4), {}, func(): pass)))
	_expect(not sword.is_alive() and hp > t.get_current_health(), "one opportunity consumes awakening")


func _rank() -> void:
	var c := _scene()
	var knight := c.current_unit
	_declare(c, &"spectral_rank")
	_start(c)
	var points := knight.enemy_state.intent_plan.relic_destinations
	_expect(points.size() == 3 and c.enemy_units.size() == 1, "three locked landings without wake")
	var first: int = points.keys()[0]
	var initial: Vector2i = knight.enemy_state.runtime_state.relics[first].cell
	c.spawn_battle_object(BattleObjectDefinition.Kind.RUBBLE, points[first])
	var hp := c.player_units[0].get_current_health()
	_expect(_step(c) and knight.current_ap == 1, "formation cost")
	_expect(knight.enemy_state.runtime_state.relics[first].cell == initial, "blocked placement skipped")
	_expect(hp - c.player_units[0].get_current_health() == 10, "only two successful areas hit")


func _volley() -> void:
	var c := _scene()
	var k := c.current_unit
	_placement(c, 4, Vector2i(8, 4))
	_placement(c, 5, Vector2i(9, 4))
	_declare(c, &"spectral_volley")
	_start(c)
	var bolt := c.enemy_units[1]
	_expect(c.turn_order.find(bolt) == c.turn_order.find(k) + 1, "bolt follows knight")
	c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(null, bolt, bolt.get_current_health()), [], 0, "击破"))
	var t := c.player_units[0]
	var hp := t.get_current_health()
	_expect(_step(c) and hp - t.get_current_health() == 8, "knight thrown strike")
	_expect(k.enemy_state.runtime_state.relics.size() == 7, "third lance")
	_expect(_step(c) and k.current_ap == 1, "dead bolt costs nothing")
	var other := c.enemy_units[2]
	var old := other.cell
	_expect(_act(c, other) and not other.is_alive() and old == other.cell, "shot then sleep without retreat")


func _charge() -> void:
	var c := _scene()
	var k := c.current_unit
	SpectralRelics.throw_lance(c, k, Vector2i(2, 1), Vector2i(3, 1))
	_declare(c, &"spectral_charge")
	_start(c)
	var plan := k.enemy_state.intent_plan
	_expect(plan.command_units.size() == 3, "all lances wake")
	_expect(_step(c) and _step(c) and _step(c) and k.current_ap == 0, "three lances only cost two orders")
	var ordered := 0
	for child in c.enemy_units:
		if child.combat_tags.has("spectral_relic") and child.enemy_state.runtime_state.ordered:
			ordered += 1
	_expect(ordered == 3 and c.turn_order.back().combat_tags.has("last_in_round"), "lance order")
	var first := c.enemy_units[1]
	_expect(_act(c, first) and not first.is_alive(), "one charge consumes awakening")


func _tracking_and_lances() -> void:
	var c := _scene()
	var k := c.current_unit
	var t := c.player_units[0]
	_placement(c, 2, Vector2i(1, 1))
	_placement(c, 3, Vector2i(9, 6))
	SpectralRelics.throw_lance(c, k, Vector2i(2, 1), Vector2i(3, 1))
	_declare(c, &"spectral_charge")
	_start(c)
	var rng := c.rng.state
	var first := EnemyIntentPresentation.area_warnings(c)
	var red := {}
	for row in first:
		if row.owner != k:
			red[row.owner] = row.cells.duplicate()
			_expect(not row.tracking, "lance is a red lane")
	_expect(red.size() == 3, "every awakened lance declares a fixed lane")
	t.set_hex_cell(Vector2i(6, 2), c.map_data)
	var rows := EnemyIntentPresentation.area_warnings(c)
	var knight_warning := rows.filter(func(row): return row.owner == k)[0] as Dictionary
	_expect(knight_warning.tracking and knight_warning.target == t and knight_warning.strong_cells.has(t.cell), "diagonal lock follows target on center line")
	for row in rows:
		if row.owner != k:
			_expect(not row.tracking and red[row.owner] == row.cells, "moving player cannot rotate a lance")
	_expect(c.rng.state == rng, "refresh never rerolls lanes")
	var values := BattleWarningDamage.amounts(c, knight_warning)
	var side := knight_warning.cells.filter(func(cell): return not knight_warning.strong_cells.has(cell))[0] as Vector2i
	_expect(values[t.cell] == values[side] + 3, "tracking center and wing preview")
	var hp := t.get_current_health()
	var damage := values[t.cell]
	_expect(_step(c) and hp - t.get_current_health() == damage, "knight hits new position for previewed damage")


func _charge_damage() -> void:
	var c := EnemyReworkFixture.create([&"spectral_knight"], 2)
	var t := c.player_units[0]
	var ally := c.player_units[1]
	t.threat_level_modifier = 5
	ally.is_deployed = true
	ally.set_hex_cell(Vector2i(6, 3), c.map_data)
	_declare(c, &"spectral_charge")
	var warning := EnemyIntentPresentation.area_warnings(c)[0]
	var values := BattleWarningDamage.amounts(c, warning)
	var center := values[t.cell]
	var side := values[ally.cell]
	var hp := t.get_current_health()
	var ally_hp := ally.get_current_health()
	_expect(warning.target == t and center - side == 3, "one center target and one ally on the wing")
	_expect(_step(c) and hp - t.get_current_health() == center and ally_hp - ally.get_current_health() == side,
		"one charge deals distinct damage in both lanes")


func _sideways() -> void:
	for mode in ["ice", "earth", "dry"]:
		var c := _new([&"spectral_knight"], 3)
		var k := c.current_unit
		var t := c.player_units[0]
		var line := SpectralKnightRules.charge(c, k, t)
		var side := SpectralKnightRules.predicted_landings(c, k, line)[0]
		var start := t.cell
		if mode == "ice":
			c.apply_base_surface_element(side, BattleSurfaceState.Element.WATER)
			c.apply_base_surface_element(side, BattleSurfaceState.Element.AIR)
		elif mode == "earth":
			c.apply_base_surface_element(start, BattleSurfaceState.Element.EARTH)
		var projected := SpectralKnightRules.predicted_landings(c, k, line)[0]
		_expect(t.cell == start and c.map_data.get_distance(start, projected) == {"dry": 1, "ice": 3, "earth": 0}[mode], "side prediction " + mode)
		_declare(c, &"spectral_charge")
		_expect(_step(c) and t.cell == projected, "actual side landing " + mode)


func _interruption() -> void:
	var c := _scene()
	var k := c.current_unit
	_declare(c, &"spectral_charge")
	_start(c)
	k.current_ap = 3
	_expect(_step(c) and _step(c) and not _step(c), "only first order affordable")
	var last := c.enemy_units[2]
	_expect(not _act(c, last) and last.is_alive(), "uncommanded lance waits")


func _no_repeat() -> void:
	var c := _scene(true)
	_expect(c.battle_objects.size() == 6 and c.current_unit.enemy_state.curse_move == null, "no fourth-turn codex")
	var weights := _weights(c)
	_expect(weights.size() == 4, "four declarations")
	_declare(c, &"spectral_dance")
	_expect(not _weights(c).has(&"spectral_dance"), "last declaration excluded")
