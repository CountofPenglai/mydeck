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
	_codex(false)
	_codex(true)
	_wing_copy()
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
	_expect(k.get_max_health() == 64 and k.get_attack() == 6 and k.get_agility() == 8, "panel")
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
	_expect(k.current_ap == 4 and first.get_current_health() == 4 and first.is_flying() and not BattleMinionRules.blocks_victory(first), "free wake")
	c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(null, k, 64), [], 0, "骑士死亡"))
	_expect(not first.is_alive() and c.battle_objects.size() == 6, "death recalls all")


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
	_expect(_step(c) and k.current_ap == 2, "dance strike")
	_expect(_step(c) and _step(c) and k.current_ap == 0, "two independent commands")
	for i in [1, 2]:
		var child := c.enemy_units[i]
		var before := child.cell
		_expect(_act(c, child) and child.cell != before, "sword attack then move")
		c.push_action_frame(BattleActionFrame.create(func(): ChapterTwoEnemyRules.on_turn_ended(c, child), [], 0, "消散"))
		_expect(child.is_death_confirmed(), "expiry")
	_expect(hp - t.get_current_health() == 20 and c.battle_objects.size() == 6, "dance 6+6+8")


func _rank() -> void:
	var c := _scene()
	var k := c.current_unit
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(4, 4), c.map_data)
	_placement(c, 2, Vector2i(6,4))
	_placement(c, 3, Vector2i(7,4))
	_declare(c, &"spectral_rank")
	_start(c)
	var hp := t.get_current_health()
	_expect(_step(c) and t.has_status("stun") and _step(c) and _step(c), "rank stun and orders")
	var lance := c.enemy_units[1]
	_expect(c.turn_order.back().combat_tags.has("last_in_round"), "lances last")
	_declare(c, &"spectral_volley")
	_expect(_act(c, lance) and _act(c, c.enemy_units[2]), "new preview preserves orders")
	_expect(hp - t.get_current_health() == 18, "rank 6+5+7")


func _volley() -> void:
	var c := _scene()
	var k := c.current_unit
	_placement(c, 4, Vector2i(7, 4))
	_placement(c, 5, Vector2i(8, 4))
	_declare(c, &"spectral_volley")
	_start(c)
	var start := k.cell
	var bolt := c.enemy_units[1]
	c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(null, bolt, 4), [], 0, "击破"))
	_expect(_step(c) and k.get_armor_stacks() == 6 and k.cell != start and c.map_data.get_distance(start, k.cell) <= 4, "volley transfer")
	_expect(_step(c) and k.current_ap == 1, "no command cost for destroyed bolt")
	var t := c.player_units[0]
	var hp := t.get_current_health()
	_expect(_act(c, c.enemy_units[2]) and hp - t.get_current_health() == 3, "bolt shot")


func _codex(destroy: bool) -> void:
	var c := _scene(true)
	var k := c.current_unit
	var t := c.player_units[0]
	_placement(c, 6, Vector2i(7, 4))
	_expect(_weights(c).keys() == [&"curse_blood"], "fourth turn window")
	_declare(c, &"curse_blood")
	_start(c)
	var codex := c.enemy_units[1]
	if destroy:
		c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(null, codex, 4), [], 0, "击破法典"))
	var hp := t.get_current_health()
	_expect(_step(c) and hp - t.get_current_health() == 12, "original cast")
	if not destroy:
		_expect(_step(c) and k.current_ap == 3, "codex command")
		_expect(_act(c,codex) and hp - t.get_current_health() == 24 and codex.get_current_health() == 4, "independent free copy")
	else:
		_expect(SpectralRelics.recipient(c,k) == null and k.current_ap == 4, "no copy")
	c.current_unit = k
	_expect(not _weights(c).has(&"curse_blood"), "one cast")


func _wing_copy() -> void:
	var c := _scene(true, "ascension")
	var knight := c.current_unit
	_placement(c, 6, Vector2i(7, 4))
	_declare(c, &"curse_ascension")
	_start(c)
	var codex := c.enemy_units[1]
	var hp := knight.get_current_health()
	_expect(_step(c) and hp - knight.get_current_health() == 3, "original wing cost")
	_expect(_step(c) and codex.enemy_state.runtime_state.ordered, "wing command")
	_expect(_act(c, codex) and codex.get_current_health() == 4, "wing copy casts from codex without duplicate cost")
	_expect(not _act(c, codex), "one order produces one copy")


func _no_repeat() -> void:
	var c := _scene(true)
	var k := c.current_unit
	_declare(c, &"curse_blood")
	_start(c)
	k.set_current_health(5)
	_step(c)
	_expect(not _weights(c).has(&"curse_blood") and not c.enemy_units[1].enemy_state.runtime_state.ordered, "no retry, no unpaid copy")
